-- =====================================================================
-- League Manager: La Scalata · Contratti, ritiri e giovanili
-- (banco approvato da Luca il 25/12)
--  · Contratti: si rinnova da 1 a 4 stagioni (32-33 anni max 2, da 34 max 1)
--    con uno stipendio più alto; chi scade senza rinnovo a fine stagione va
--    via gratis tra i liberi delle aste. Se la rosa scenderebbe sotto 16,
--    i migliori in scadenza restano per 1 stagione (+10% di stipendio).
--  · Ritiri: dai 34 anni (34: 10%, 35: 25%, 36: 45%, 37: 70%, 38+: 90%),
--    decisi il giorno dell'ultima giornata; a fine stagione lasciano la rosa.
--  · Giovanili: ogni lunedì il «ragazzo della settimana» (16-18 anni), più
--    bravo con le Giovanili più alte; gratis se c'è posto, va via dopo 7 giorni;
--    fino a 21 anni ogni punto messo in una qualità vale doppio.
--  · Rose sotto 16 giocatori (18 per i club CPU): si completano con giocatori nuovi.
-- Si può rieseguire.
-- =====================================================================

alter table public.giocatori add column if not exists ritiro boolean not null default false;
alter table public.giocatori add column if not exists potenziale int;
alter table public.stagioni add column if not exists ritiri_decisi boolean not null default false;

create table if not exists public.giovani (
  club_id int primary key references public.club(id) on delete cascade,
  giocatore_id bigint not null references public.giocatori(id) on delete cascade,
  arrivo timestamptz not null default now(),
  scade timestamptz not null
);
alter table public.giovani enable row level security;
drop policy if exists leggi on public.giovani;
create policy leggi on public.giovani for select using (club_id = (select id from public.club where manager_id = auth.uid()));
revoke all on public.giovani from anon, authenticated;
grant select on public.giovani to authenticated;

-- ---------- contratti ----------
create or replace function public.lm_max_anni(p_eta int) returns int
language sql immutable as $$ select case when p_eta >= 34 then 1 when p_eta >= 32 then 2 else 4 end $$;

create or replace function public.lm_richiesta(g public.giocatori, p_anni int) returns int
language sql immutable as $$
  select (round(g.stipendio * (1.10 + greatest(0, g.gen - 40) * 0.01)
    * case when g.eta >= 31 then 1 + p_anni * 0.05 else 1 + (4 - p_anni) * 0.03 end / 10) * 10)::int $$;

create or replace function public.lm_offerte_rinnovo(p_gioc bigint) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare g public.giocatori;
begin
  select * into g from public.giocatori where id = p_gioc and club_id = public.lm_mio_club();
  if g.id is null then raise exception 'Giocatore non trovato'; end if;
  return jsonb_build_object('max', public.lm_max_anni(g.eta), 'ritiro', g.ritiro, 'stagione', public.lm_stagione_n(),
    'richieste', (select jsonb_agg(public.lm_richiesta(g, a) order by a) from generate_series(1, 4) a));
end $$;

create or replace function public.lm_rinnova(p_gioc bigint, p_anni int) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare g public.giocatori; req int;
begin
  select * into g from public.giocatori where id = p_gioc and club_id = public.lm_mio_club() for update;
  if g.id is null then raise exception 'Giocatore non trovato'; end if;
  if g.ritiro then raise exception 'Si ritira a fine stagione: non si può rinnovare'; end if;
  if p_anni < 1 or p_anni > public.lm_max_anni(g.eta) then raise exception 'A % anni firma al massimo per % stagioni', g.eta, public.lm_max_anni(g.eta); end if;
  if g.contratto_fino + p_anni > public.lm_stagione_n() + 5 then raise exception 'Il contratto può arrivare al massimo a 5 stagioni da oggi'; end if;
  req := public.lm_richiesta(g, p_anni);
  update public.giocatori set stipendio = req, contratto_fino = contratto_fino + p_anni where id = g.id;
  return jsonb_build_object('stipendio', req, 'fino', g.contratto_fino + p_anni);
end $$;

-- ---------- ritiri ----------
create or replace function public.lm_decidi_ritiri(p_forza boolean default false) returns int
language plpgsql volatile security definer set search_path = public as $$
declare st public.stagioni; ultimo date; n int;
begin
  select * into st from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  if st.id is null or st.ritiri_decisi then return 0; end if;
  select max((inizio at time zone 'Europe/Rome')::date) into ultimo from public.partite where stagione_id = st.id and girone_id is not null;
  if not p_forza and (ultimo is null or (now() at time zone 'Europe/Rome')::date < ultimo) then return 0; end if;
  update public.giocatori set ritiro = true where club_id is not null and not ritiro and eta >= 34
    and random() < case when eta = 34 then 0.10 when eta = 35 then 0.25 when eta = 36 then 0.45 when eta = 37 then 0.70 else 0.90 end;
  get diagnostics n = row_count;
  update public.stagioni set ritiri_decisi = true where id = st.id;
  return n;
end $$;

-- ---------- rose da almeno 16 ----------
create or replace function public.lm_completa_rosa(p_club int) returns int
language plpgsql volatile security definer set search_path = public as $$
declare c public.club; ca public.categorie; n int; aggiunti int := 0; grp text; ru text; gid bigint; voluti int;
begin
  select * into c from public.club where id = p_club;
  voluti := case when c.manager_id is null then 18 else 16 end;   -- i club CPU tornano a 18
  select k.* into ca from public.gironi gi join public.categorie k on k.id = gi.categoria_id where gi.id = c.girone_id;
  loop
    select count(*) into n from public.giocatori where club_id = p_club;
    exit when n >= voluti;
    select x.g into grp from (values ('POR', 2), ('DIF', 5), ('CEN', 5), ('ATT', 4)) as x(g, voluti)
      order by (select count(*) from public.giocatori where club_id = p_club and public.lm_gruppo(ruolo) = x.g)::numeric / x.voluti limit 1;
    ru := case grp when 'POR' then 'POR' when 'DIF' then public.lm_pick(array['DC','DC','TD','TS'])
      when 'CEN' then public.lm_pick(array['CC','CC','CDC','COC','ED','ES']) else public.lm_pick(array['ATT','ATT','AD','AS']) end;
    gid := public.lm_crea_giocatore(p_club, public.lm_naz_giocatore(c.paese, ca.livello), ru, ca.gen_min, ca.gen_min + 6);
    aggiunti := aggiunti + 1;
  end loop;
  return aggiunti;
end $$;

-- ---------- a fine stagione: ritiri, contratti scaduti ----------
create or replace function public.lm_contratti_fine(p_numero int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare c record; g record; tenere int; nrit int; nvia int := 0; nfill int := 0;
begin
  delete from public.giocatori where ritiro and club_id is not null;
  get diagnostics nrit = row_count;
  -- i club CPU rinnovano sempre
  update public.giocatori gg set contratto_fino = p_numero + public.lm_rnd(1, 3)
    from public.club kk where kk.id = gg.club_id and kk.manager_id is null and gg.contratto_fino <= p_numero;
  -- i club dei manager: chi scade va via, ma la rosa non scende sotto 16
  for c in select id, paese from public.club where manager_id is not null loop
    tenere := greatest(0, 16 - (select count(*) from public.giocatori where club_id = c.id and contratto_fino > p_numero));
    for g in select id, contratto_fino from public.giocatori where club_id = c.id and contratto_fino <= p_numero order by gen desc loop
      if tenere > 0 then
        update public.giocatori set contratto_fino = p_numero + 1, stipendio = round(stipendio * 1.1 / 10) * 10 where id = g.id;
        tenere := tenere - 1;
      else
        update public.giocatori set club_id = null where id = g.id;
        perform public.lm_asta_gioco(c.paese, public.lm_livello_club(c.id), 'gioco', g.id);
        nvia := nvia + 1;
      end if;
    end loop;
  end loop;
  for c in select k.id from public.club k where (select count(*) from public.giocatori where club_id = k.id) < case when k.manager_id is null then 18 else 16 end loop
    nfill := nfill + public.lm_completa_rosa(c.id);
  end loop;
  return nrit || ' ritirati, ' || nvia || ' svincolati, ' || nfill || ' giocatori nuovi per completare le rose';
end $$;

-- ---------- giovanili ----------
create or replace function public.lm_nuovo_giovane(p_club int) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare c public.club; lv int; gmin int; gid bigint; e int; pot int;
begin
  select * into c from public.club where id = p_club;
  delete from public.giocatori where id in (select giocatore_id from public.giovani where club_id = p_club) and club_id is null;
  delete from public.giovani where club_id = p_club;
  lv := coalesce((c.strutture->>'giov')::int, 1);
  gmin := round(23 + 2.6 * lv)::int;
  gid := public.lm_crea_giocatore(null, public.lm_naz_giocatore(c.paese, 7), public.lm_pick(array['POR','DC','DC','TD','TS','CDC','CC','CC','COC','ED','ES','AD','AS','ATT','ATT']), gmin, gmin + 7);
  e := public.lm_rnd(16, 18);
  update public.giocatori set eta = e, potenziale = least(95, gen + public.lm_rnd(14, 22) + 2 * lv), valore = public.lm_valore(gen, e),
    stipendio = greatest(10, round(stipendio * 0.5 / 10) * 10), contratto_fino = public.lm_stagione_n() + 3, offerta_per = null
    where id = gid;
  insert into public.giovani (club_id, giocatore_id, scade) values (p_club, gid, now() + interval '7 days');
  return gid;
end $$;

create or replace function public.lm_giovani_settimana() returns int
language plpgsql volatile security definer set search_path = public as $$
declare c record; n int := 0;
begin
  for c in select id from public.club where manager_id is not null loop
    perform public.lm_nuovo_giovane(c.id); n := n + 1;
  end loop;
  -- quelli non presi e scaduti spariscono
  delete from public.giocatori where id in (select giocatore_id from public.giovani where scade < now()) and club_id is null;
  delete from public.giovani where scade < now();
  return n;
end $$;

create or replace function public.lm_prendi_giovane() returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); y public.giovani;
begin
  select * into y from public.giovani where club_id = cid for update;
  if y.club_id is null or y.scade < now() then raise exception 'Nessun ragazzo da prendere'; end if;
  if public.lm_posti(cid) >= 25 then raise exception 'Rosa piena: rosa più aste in cui sei primo fanno già 25'; end if;
  update public.giocatori set club_id = cid where id = y.giocatore_id;
  delete from public.giovani where club_id = cid;
  return 'È in rosa!';
end $$;

create or replace function public.lm_lascia_giovane() returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); y public.giovani;
begin
  select * into y from public.giovani where club_id = cid;
  if y.club_id is null then raise exception 'Nessun ragazzo'; end if;
  delete from public.giovani where club_id = cid;
  delete from public.giocatori where id = y.giocatore_id and club_id is null;
  return 'Lasciato andare: il prossimo arriva lunedì';
end $$;

-- fino a 21 anni un punto vale doppio; i ragazzi delle giovanili hanno un tetto (potenziale)
create or replace function public.lm_metti_punto(p_giocatore bigint, p_qualita int) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); g public.giocatori; q smallint[]; ng int; inc int;
begin
  select * into g from public.giocatori where id = p_giocatore and club_id = cid for update;
  if g.id is null then raise exception 'Giocatore non trovato'; end if;
  if g.punti < 1 then raise exception 'Nessun punto da mettere: allenati per riempire la barra'; end if;
  if p_qualita < 1 or p_qualita > 15 then raise exception 'Qualità non valida'; end if;
  if g.potenziale is not null and g.gen >= g.potenziale then raise exception 'Ha raggiunto il suo massimo (GEN %)', g.potenziale; end if;
  q := g.qualita;
  if q[p_qualita] >= 99 then raise exception 'Questa qualità è già al massimo'; end if;
  inc := case when g.eta <= 21 then 2 else 1 end;
  q[p_qualita] := least(99, q[p_qualita] + inc);
  ng := public.lm_gen(g.ruolo, q);
  update public.giocatori set qualita = q, punti = punti - 1, gen = ng, stelle = public.lm_stelle(ng), valore = public.lm_valore(ng, eta) where id = g.id;
  return jsonb_build_object('qualita', q[p_qualita], 'gen_prima', g.gen, 'gen', ng, 'stelle_prima', g.stelle, 'stelle', public.lm_stelle(ng), 'doppio', inc = 2);
end $$;

-- ---------- la fine stagione ora fa anche ritiri e contratti ----------
create or replace function public.lm_fine_stagione() returns text
language plpgsql volatile security definer set search_path = public as $$
declare st public.stagioni; g record; r record; lv record; ultima int; n_su int := 0; n_giu int := 0; nuova int; esito text;
  usc int[]; ent int[]; k int; i int; gid int;
begin
  select * into st from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  if st.id is null then return 'Nessuna stagione attiva'; end if;
  if not exists (select 1 from public.partite where stagione_id = st.id and not amichevole) then return 'La stagione non ha partite'; end if;
  if exists (select 1 from public.partite where stagione_id = st.id and not amichevole and stato <> 'finita') then return 'La stagione non è ancora finita'; end if;
  if exists (select 1 from public.coppe where stagione_id = st.id and stato <> 'finita') then return 'Ci sono ancora coppe in corso'; end if;
  if exists (select 1 from public.partite where stato = 'in_corso') then return 'C''è una partita in corso: riprovo più tardi'; end if;

  -- 1) piazzamenti
  delete from public.piazzamenti where stagione_id = st.id;
  insert into public.piazzamenti (stagione_id, club_id, paese, livello, posizione)
    select st.id, c.club_id, ca.paese, ca.livello,
      row_number() over (partition by c.girone_id order by c.punti desc, c.gol_fatti - c.gol_subiti desc, c.gol_fatti desc, c.vinte desc, random())
    from public.classifica c join public.gironi gi on gi.id = c.girone_id join public.categorie ca on ca.id = gi.categoria_id;

  -- 2) trofei del campionato
  insert into public.trofei (club_id, coppa, nome, colore, stagione_id)
    select pz.club_id, 'campionato', ca.nome || case when ca.n_gironi > 1 then ' · girone ' || gi.numero else '' end, '#ffd700', st.id
    from public.piazzamenti pz join public.club c on c.id = pz.club_id join public.gironi gi on gi.id = c.girone_id join public.categorie ca on ca.id = gi.categoria_id
    where pz.stagione_id = st.id and pz.posizione = 1;

  -- 3) chi sale e chi scende
  create temp table mov (club_id int primary key, paese text, da int, a int, girone_vecchio int) on commit drop;
  insert into mov
    select pz.club_id, pz.paese, pz.livello,
      case when pz.posizione <= 2 and pz.livello > 1 then pz.livello - 1
           when pz.posizione >= 11 and pz.livello < (select max(livello) from public.categorie where paese = pz.paese) then pz.livello + 1 end,
      c.girone_id
    from public.piazzamenti pz join public.club c on c.id = pz.club_id
    where pz.stagione_id = st.id;
  delete from mov where a is null;
  select count(*) filter (where a < da), count(*) filter (where a > da) into n_su, n_giu from mov;

  -- 4) i posti lasciati liberi in ogni girone si riempiono con chi arriva, a sorte
  for lv in select distinct paese, a as livello from mov loop
    select array_agg(club_id order by random()) into ent from mov where paese = lv.paese and a = lv.livello;
    k := 0;
    for g in select gi.id from public.gironi gi join public.categorie ca on ca.id = gi.categoria_id
             where ca.paese = lv.paese and ca.livello = lv.livello order by gi.numero loop
      select count(*) into i from mov where girone_vecchio = g.id;
      for i in 1..i loop
        k := k + 1;
        exit when k > coalesce(array_length(ent, 1), 0);
        update public.club set girone_id = g.id where id = ent[k];
        update public.classifica set girone_id = g.id where club_id = ent[k];
      end loop;
    end loop;
    -- se per qualche motivo ne restano, vanno nel girone con meno squadre
    while k < coalesce(array_length(ent, 1), 0) loop
      k := k + 1;
      select gi.id into gid from public.gironi gi join public.categorie ca on ca.id = gi.categoria_id
        where ca.paese = lv.paese and ca.livello = lv.livello order by (select count(*) from public.club c where c.girone_id = gi.id) limit 1;
      update public.club set girone_id = gid where id = ent[k];
      update public.classifica set girone_id = gid where club_id = ent[k];
    end loop;
  end loop;

  -- 5) premio promozione dello sponsor «Vincente»
  for r in select m.club_id from mov m join public.club c on c.id = m.club_id
           where m.a < m.da and c.manager_id is not null and c.sponsor = 'vincente' and c.sponsor_stagione = public.lm_stagione_n() loop
    perform public.lm_movimento(r.club_id, 'Premio sponsor: promozione!', ((public.lm_sponsor_info()->'vincente'->>'promozione')::bigint));
  end loop;

  -- 5b) ritiri e contratti scaduti (e rose rimesse almeno a 16)
  if not st.ritiri_decisi then perform public.lm_decidi_ritiri(true); end if;
  perform public.lm_contratti_fine(st.numero);

  -- 6) un anno in più per tutti i giocatori
  update public.giocatori set eta = eta + 1, valore = public.lm_valore(gen, eta + 1);

  -- 7) le associazioni ripartono da zero
  update public.associazioni set punti = 0;
  update public.membri set punti = 0;

  -- 8) la stagione nuova parte tra 2 giorni
  insert into public.stagioni (numero, inizio, stato, nome)
    values (st.numero + 1, (now() at time zone 'Europe/Rome')::date + 2, 'programmata', 'Stagione ' || (st.numero + 1))
    on conflict (numero) do update set inizio = excluded.inizio, stato = 'programmata';
  esito := public.lm_avvia_stagione(st.numero + 1);
  return st.nome || ' finita: ' || n_su || ' promosse, ' || n_giu || ' retrocesse. ' || esito;
end $$;


-- chi può chiamare cosa
revoke all on function public.lm_decidi_ritiri(boolean) from public, anon, authenticated;
revoke all on function public.lm_completa_rosa(int) from public, anon, authenticated;
revoke all on function public.lm_contratti_fine(int) from public, anon, authenticated;
revoke all on function public.lm_nuovo_giovane(int) from public, anon, authenticated;
revoke all on function public.lm_giovani_settimana() from public, anon, authenticated;
revoke all on function public.lm_fine_stagione() from public, anon, authenticated;
do $$ declare f text; begin
  foreach f in array array['lm_offerte_rinnovo(bigint)', 'lm_rinnova(bigint, int)', 'lm_prendi_giovane()', 'lm_lascia_giovane()', 'lm_metti_punto(bigint, int)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon';
    execute 'grant execute on function public.' || f || ' to authenticated';
  end loop;
end $$;

-- le sveglie: ogni lunedì alle 6 (ora italiana d'inverno) il ragazzo nuovo; ogni giorno il controllo dei ritiri
select cron.unschedule(jobid) from cron.job where jobname in ('lm-giovani', 'lm-ritiri');
select cron.schedule('lm-giovani', '0 5 * * 1', 'select public.lm_giovani_settimana()');
select cron.schedule('lm-ritiri', '0 4 * * *', 'select public.lm_decidi_ritiri()');

-- il primo ragazzo arriva subito a tutti i manager
select public.lm_giovani_settimana() as ragazzi_arrivati, 'Contratti, ritiri e giovanili pronti' as esito;
