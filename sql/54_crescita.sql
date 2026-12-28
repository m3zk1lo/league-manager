-- 54: crescita oltre i 24 anni, stelle extra, calo dai 33, ritiro a 37 e rinascita nel vivaio
alter table public.giocatori add column if not exists picco int;
alter table public.giovani add column if not exists rinato boolean not null default false;

-- quanti punti servono per mettere un +1 (null = non cresce più)
create or replace function public.lm_costo_punto(p_eta int, p_gen int, p_pot int) returns int
language sql immutable as $$
  select case when p_eta >= 33 then null
    else (case when p_eta <= 23 then 1 when p_eta <= 29 then 2 else 3 end) + (case when p_pot is not null and p_gen >= p_pot then 1 else 0 end) end $$;

create or replace function public.lm_metti_punto(p_giocatore bigint, p_qualita int) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); g public.giocatori; q smallint[]; ng int; inc int; costo int;
begin
  select * into g from public.giocatori where id = p_giocatore and club_id = cid for update;
  if g.id is null then raise exception 'Giocatore non trovato'; end if;
  if p_qualita < 1 or p_qualita > 15 then raise exception 'Qualità non valida'; end if;
  costo := public.lm_costo_punto(g.eta, g.gen, g.potenziale);
  if costo is null then raise exception 'Dai 33 anni non cresce più: allenalo forte per non farlo calare'; end if;
  if g.punti < costo then raise exception 'Servono % punti (ne ha %): continua ad allenarlo', costo, g.punti; end if;
  q := g.qualita;
  if q[p_qualita] >= 99 then raise exception 'Questa qualità è già al massimo'; end if;
  inc := case when g.eta <= 21 then 2 else 1 end;
  q[p_qualita] := least(99, q[p_qualita] + inc);
  ng := public.lm_gen(g.ruolo, q);
  if ng > 95 then raise exception 'Ha raggiunto il massimo assoluto (95)'; end if;
  update public.giocatori set qualita = q, punti = punti - costo, gen = ng, picco = greatest(coalesce(picco, 0), ng),
    stelle = public.lm_stelle(ng), valore = public.lm_valore(ng, eta) where id = g.id;
  return jsonb_build_object('qualita', q[p_qualita], 'gen_prima', g.gen, 'gen', ng, 'stelle_prima', g.stelle, 'stelle', public.lm_stelle(ng), 'doppio', inc = 2, 'costo', costo);
end $$;

-- alza (o abbassa) tutte le qualità di n: il livello cambia di n
create or replace function public.lm_sposta_livello(p_giocatore bigint, n int) returns void
language plpgsql volatile security definer set search_path = public as $$
declare g public.giocatori; q smallint[]; ng int;
begin
  select * into g from public.giocatori where id = p_giocatore;
  if g.id is null or n = 0 then return; end if;
  select array_agg(least(99, greatest(10, x.v + n))::smallint order by x.i) into q from unnest(g.qualita) with ordinality x(v, i);
  ng := public.lm_gen(g.ruolo, q);
  update public.giocatori set qualita = q, gen = ng, picco = greatest(coalesce(picco, 0), g.gen, ng),
    stelle = public.lm_stelle(ng), valore = public.lm_valore(ng, eta) where id = g.id;
end $$;

-- chi compie 37 anni si ritira: lo si sa il giorno dell'ultima giornata
create or replace function public.lm_decidi_ritiri(p_forza boolean default false) returns int
language plpgsql volatile security definer set search_path = public as $$
declare st public.stagioni; ultimo date; n int;
begin
  select * into st from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  if st.id is null or st.ritiri_decisi then return 0; end if;
  select max((inizio at time zone 'Europe/Rome')::date) into ultimo from public.partite where stagione_id = st.id and girone_id is not null;
  if not p_forza and (ultimo is null or (now() at time zone 'Europe/Rome')::date < ultimo) then return 0; end if;
  update public.giocatori set ritiro = true where club_id is not null and not ritiro and eta >= 36;
  get diagnostics n = row_count;
  update public.stagioni set ritiri_decisi = true where id = st.id;
  return n;
end $$;

-- il ritirato rinasce: stesso nome, 16 anni (15 qui: poi la fine stagione aggiunge un anno)
create or replace function public.lm_rinasci(p_giocatore bigint, p_numero int) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare v public.giocatori; c public.club; nid bigint; pot int;
begin
  select * into v from public.giocatori where id = p_giocatore;
  select * into c from public.club where id = coalesce(v.prestito_da, v.club_id);
  if c.id is null then return null; end if;
  pot := least(95, greatest(coalesce(v.picco, 0), v.gen, coalesce(v.potenziale, 0)));
  nid := public.lm_crea_giocatore(case when c.manager_id is null then c.id end, public.lm_naz_giocatore(c.paese, 7), v.ruolo, 41, 47);
  -- livello di ripartenza tra 40 e 48
  perform public.lm_sposta_livello(nid, public.lm_rnd(40, 48) - (select gen from public.giocatori where id = nid));
  update public.giocatori set nome = v.nome, cognome = v.cognome, nazione = v.nazione, naz2 = v.naz2, eta = 15, potenziale = pot, picco = gen,
    valore = public.lm_valore(gen, 16), stipendio = greatest(100, round(public.lm_stipendio(gen) * 0.5 / 100) * 100),
    contratto_fino = p_numero + 4, offerta_per = null
    where id = nid;
  if c.manager_id is not null then
    insert into public.giovani (club_id, giocatore_id, scade, rinato) values (c.id, nid, now() + interval '14 days', true);
    perform public.lm_posta(c.manager_id, '🌱', 'Settore giovanile', v.cognome || ' è rinato nel tuo vivaio',
      v.nome || ' ' || v.cognome || ' si è ritirato. È tornato a 16 anni nel tuo vivaio e può arrivare a ' || pot || '. Hai 14 giorni per prenderlo.', 'vivaio');
  end if;
  return nid;
end $$;

-- ---------- a fine stagione: calo, crescita dei club del computer, ritiri, contratti ----------
create or replace function public.lm_contratti_fine(p_numero int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare c record; g record; tenere int; nrit int := 0; nvia int := 0; nfill int := 0;
begin
  -- dai 33 anni si cala: a riposo 2, allenamento normale 1, forte niente
  for g in select id, intensita from public.giocatori where club_id is not null and not ritiro and eta between 33 and 35 loop
    perform public.lm_sposta_livello(g.id, case g.intensita when 0 then -2 when 1 then -1 else 0 end);
  end loop;
  -- i club del computer non si allenano: i loro crescono da soli fino al potenziale
  for g in select p.id, p.eta, p.gen, p.potenziale from public.giocatori p join public.club k on k.id = p.club_id
           where k.manager_id is null and p.eta <= 32 and not p.ritiro and p.potenziale > p.gen loop
    perform public.lm_sposta_livello(g.id, least(g.potenziale - g.gen, case when g.eta <= 23 then 3 else 1 end));
  end loop;
  -- chi compie 37 anni si ritira e rinasce
  for g in select id from public.giocatori where club_id is not null and (ritiro or eta >= 36) loop
    perform public.lm_rinasci(g.id, p_numero);
    delete from public.giocatori where id = g.id;
    nrit := nrit + 1;
  end loop;
  -- i club CPU rinnovano sempre
  update public.giocatori gg set contratto_fino = p_numero + public.lm_rnd(1, 3)
    from public.club kk where kk.id = gg.club_id and kk.manager_id is null and gg.contratto_fino <= p_numero;
  -- i club dei manager: chi scade va tra gli svincolati, ma la rosa non scende sotto 16
  for c in select id, paese from public.club where manager_id is not null loop
    tenere := greatest(0, 16 - (select count(*) from public.giocatori where club_id = c.id and contratto_fino > p_numero));
    for g in select id from public.giocatori where club_id = c.id and contratto_fino <= p_numero order by gen desc loop
      if tenere > 0 then
        update public.giocatori set contratto_fino = p_numero + 1, stipendio = round(stipendio * 1.1 / 10) * 10 where id = g.id;
        tenere := tenere - 1;
      else
        update public.giocatori set club_id = null where id = g.id;
        insert into public.svincolati (giocatore_id, paese, livello, fino)
          values (g.id, c.paese, public.lm_livello_club(c.id), now() + interval '7 days') on conflict (giocatore_id) do nothing;
        nvia := nvia + 1;
      end if;
    end loop;
  end loop;
  for c in select k.id from public.club k where (select count(*) from public.giocatori where club_id = k.id) < case when k.manager_id is null then 18 else 16 end loop
    nfill := nfill + public.lm_completa_rosa(c.id);
  end loop;
  return nrit || ' ritirati e rinati, ' || nvia || ' svincolati, ' || nfill || ' giocatori nuovi per completare le rose';
end $$;

-- i ragazzi nuovi del lunedì non cancellano i rinati
create or replace function public.lm_nuovo_giovane(p_club int) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare c public.club; lv int; gmin int; gid bigint; e int; pot int; F jsonb; i int;
begin
  select * into c from public.club where id = p_club;
  delete from public.giocatori where id in (select giocatore_id from public.giovani where club_id = p_club and not rinato) and club_id is null;
  delete from public.giovani where club_id = p_club and not rinato;
  lv := coalesce((c.strutture->>'giov')::int, 1);
  F := public.lm_giov_fascia(lv);
  for i in 1 .. (F->>'n')::int loop
    gmin := round(23 + 2.6 * lv)::int;
    gid := public.lm_crea_giocatore(null, public.lm_naz_giocatore(c.paese, 7), public.lm_pick(array['POR','DC','DC','TD','TS','CDC','CC','CC','COC','ED','ES','AD','AS','ATT','ATT']), gmin, gmin + 7);
    e := public.lm_rnd(16, 18);
    select least(95, greatest((F->>'pmin')::int, g.gen + 6, least((F->>'pmax')::int, g.gen + public.lm_rnd(14, 22) + 2 * lv)))
      into pot from public.giocatori g where g.id = gid;
    if (F->>'pmin')::int > 0 then pot := greatest((select gen + 6 from public.giocatori where id = gid), public.lm_rnd((F->>'pmin')::int, (F->>'pmax')::int)); end if;
    pot := least((F->>'pmax')::int, pot);
    update public.giocatori set eta = e, potenziale = pot, valore = public.lm_valore(gen, e),
      stipendio = greatest(10, round(stipendio * 0.5 / 10) * 10), contratto_fino = public.lm_stagione_n() + 3, offerta_per = null
      where id = gid;
    insert into public.giovani (club_id, giocatore_id, scade) values (p_club, gid, now() + interval '7 days');
  end loop;
  return gid;
end $$;

revoke all on function public.lm_costo_punto(int, int, int), public.lm_sposta_livello(bigint, int), public.lm_rinasci(bigint, int),
  public.lm_decidi_ritiri(boolean), public.lm_contratti_fine(int), public.lm_nuovo_giovane(int) from public, anon, authenticated;
revoke all on function public.lm_metti_punto(bigint, int) from public, anon;
grant execute on function public.lm_metti_punto(bigint, int) to authenticated;

select 'Crescita e rinascita pronte' as risultato;
