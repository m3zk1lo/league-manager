-- =====================================================================
-- League Manager: La Scalata · allenamento semplice
-- Punti di squadra dopo ogni partita, li distribuisce il manager.
-- Si può rifare senza danni.
-- =====================================================================
alter table public.club add column if not exists punti_all int not null default 0;
alter table public.club add column if not exists punti_nuovi int not null default 0;

-- una volta sola: i punti già dei giocatori vanno alla squadra, niente più affiatamento e intensità
do $$
begin
  if not exists (select 1 from public.lm_versioni where nome = 'allenamento_semplice') then
    update public.club k set punti_all = punti_all + coalesce((select sum(punti) from public.giocatori g where g.club_id = k.id), 0)
      where k.manager_id is not null;
    update public.giocatori set punti = 0, intensita = 1, progresso = 0;
    update public.club set affiatamento = 50;
    update public.giocatori set ruolo_fatti = least(5, floor(ruolo_fatti * 5.0 / greatest(1, ruolo_serve))::int), ruolo_serve = 5
      where ruolo_nuovo is not null;
    insert into public.lm_versioni (nome) values ('allenamento_semplice');
  end if;
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'lm-affiatamento';
  end if;
end $$;

-- punti a fine partita: vinta 5, pari 4, persa 3, +1 ogni 3 livelli del centro allenamento.
-- Il ruolo nuovo avanza per chi ha giocato. Le amichevoli normali non contano.
create or replace function public.lm_trg_allena_partita() returns trigger
language plpgsql security definer set search_path = public as $$
declare i int; cid int; mio int; suo int;
begin
  if new.amichevole and not new.prova then return new; end if;
  for i in 1..2 loop
    cid := case i when 1 then new.casa else new.trasferta end;
    mio := case i when 1 then new.gol_casa else new.gol_trasferta end;
    suo := case i when 1 then new.gol_trasferta else new.gol_casa end;
    update public.club set
        punti_all = punti_all + p.n, punti_nuovi = punti_nuovi + p.n
      from (select (case when mio > suo then 5 when mio = suo then 4 else 3 end)
                   + coalesce((strutture->>'allen')::int, 1) / 3 as n from public.club where id = cid) p
      where id = cid and manager_id is not null;
  end loop;
  update public.giocatori g set ruolo_fatti = least(g.ruolo_serve, g.ruolo_fatti + 1)
    from public.risultati_segreti r
    where r.partita_id = new.id and r.voti ? g.id::text and g.ruolo_nuovo is not null and g.ruolo_fatti < g.ruolo_serve;
  return new;
end $$;
drop trigger if exists lm_allena_partita on public.partite;
create trigger lm_allena_partita after update of stato on public.partite for each row
  when (old.stato is distinct from 'finita' and new.stato = 'finita')
  execute function public.lm_trg_allena_partita();

create or replace function public.lm_ruolo_serve(p_da text, p_a text, p_eta int) returns int
language sql immutable as $$ select 5 $$;

-- abilità: quelle dei giocatori di movimento e quelle dei portieri
create or replace function public.lm_abilita() returns jsonb language sql immutable as $$
  select '[{"id":"tiro_fuori","nome":"Tiro da fuori","icona":"💥","cosa":"segna di più quando tira da lontano (+8/15/22%)"},
    {"id":"regista","nome":"Regista","icona":"🎯","cosa":"più azioni per la squadra (+2/4/6%) e più assist"},
    {"id":"muro","nome":"Muro","icona":"🧱","cosa":"meno azioni avversarie (−3/6/9%, max 2 muri)"},
    {"id":"velocista","nome":"Velocista","icona":"⚡","cosa":"contropiede quando gli avversari perdono palla (4/7/10%)"},
    {"id":"torre","nome":"Torre","icona":"🗼","cosa":"più gol di testa (+10/18/26%), meno gol di testa subiti"},
    {"id":"rigorista","nome":"Rigorista","icona":"⚽","cosa":"tira i rigori e li segna di più (+5/9/13%)"},
    {"id":"pararigori","nome":"Pararigori","icona":"🧤","por":true,"cosa":"para più rigori (+5/9/13%)"},
    {"id":"saracinesca","nome":"Saracinesca","icona":"🔒","por":true,"cosa":"prende meno gol (−2/4/6%)"},
    {"id":"uscite","nome":"Uscite alte","icona":"🙌","por":true,"cosa":"meno gol di testa e da angolo (−8/15/22%)"}]'::jsonb $$;

create or replace function public.lm_metti_punto(p_giocatore bigint, p_qualita int) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); g public.giocatori; q smallint[]; ng int; costo int; ho int;
begin
  select punti_all into ho from public.club where id = cid for update;
  select * into g from public.giocatori where id = p_giocatore and club_id = cid for update;
  if g.id is null then raise exception 'Giocatore non trovato'; end if;
  if p_qualita < 1 or p_qualita > 15 then raise exception 'Qualità non valida'; end if;
  costo := public.lm_costo_punto(g.eta, g.gen, g.potenziale);
  if costo is null then raise exception 'Dai 33 anni le qualità non crescono più: i punti valgono per le abilità'; end if;
  if ho < costo then raise exception 'Servono % punti (ne hai %): gioca un''altra partita', costo, ho; end if;
  q := g.qualita;
  if q[p_qualita] >= 99 then raise exception 'Questa qualità è già al massimo'; end if;
  q[p_qualita] := q[p_qualita] + 1;
  ng := public.lm_gen(g.ruolo, q);
  if ng > 95 then raise exception 'Ha raggiunto il massimo assoluto (95)'; end if;
  update public.giocatori set qualita = q, gen = ng, picco = greatest(coalesce(picco, 0), ng),
    stelle = public.lm_stelle(ng), valore = public.lm_valore(ng, eta) where id = g.id;
  update public.club set punti_all = punti_all - costo where id = cid;
  return jsonb_build_object('qualita', q[p_qualita], 'gen_prima', g.gen, 'gen', ng, 'stelle_prima', g.stelle, 'stelle', public.lm_stelle(ng), 'costo', costo);
end $$;

create or replace function public.lm_metti_abilita(p_giocatore bigint, p_abilita text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); g public.giocatori; a jsonb; lv int; cur int; need int; ho int;
begin
  select x into a from jsonb_array_elements(public.lm_abilita()) x where x->>'id' = p_abilita;
  if a is null then raise exception 'Abilità sconosciuta'; end if;
  select punti_all into ho from public.club where id = cid for update;
  select * into g from public.giocatori where id = p_giocatore and club_id = cid for update;
  if g.id is null then raise exception 'Giocatore non trovato'; end if;
  if coalesce((a->>'por')::boolean, false) <> (g.ruolo = 'POR') then raise exception 'Questa abilità non è per il suo ruolo'; end if;
  if ho < 1 then raise exception 'Nessun punto da mettere: gioca un''altra partita'; end if;
  lv := coalesce((g.abilita->>p_abilita)::int, 0);
  if lv >= 3 then raise exception 'Abilità già al massimo'; end if;
  cur := coalesce((g.abilita_punti->>p_abilita)::int, 0) + 1;
  need := 5 * (lv + 1);
  update public.club set punti_all = punti_all - 1 where id = cid;
  if cur >= need then
    update public.giocatori set abilita = abilita || jsonb_build_object(p_abilita, lv + 1), abilita_punti = abilita_punti - p_abilita where id = g.id;
    return jsonb_build_object('livello', lv + 1, 'nuovo', true);
  end if;
  update public.giocatori set abilita_punti = abilita_punti || jsonb_build_object(p_abilita, cur) where id = g.id;
  return jsonb_build_object('livello', lv, 'punti', cur, 'servono', need, 'nuovo', false);
end $$;

create or replace function public.lm_allen_visto() returns void
language sql volatile security definer set search_path = public as $$
  update public.club set punti_nuovi = 0 where id = public.lm_mio_club() $$;

create or replace function public.lm_mio_allenamento() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club;
begin
  select * into c from public.club where id = cid;
  return jsonb_build_object('punti', c.punti_all, 'nuovi', c.punti_nuovi, 'centro', coalesce((c.strutture->>'allen')::int, 1),
    'fisio', coalesce((c.strutture->>'fisio')::int, 1), 'abilita', public.lm_abilita(),
    'giocatori', (select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta,
        'gen', g.gen, 'stelle', g.stelle, 'qualita', g.qualita, 'fiato', g.fiato, 'infortunio_fino', g.infortunio_fino,
        'abilita', g.abilita, 'abilita_punti', g.abilita_punti,
        'ruolo_nuovo', g.ruolo_nuovo, 'ruolo_fatti', g.ruolo_fatti, 'ruolo_serve', g.ruolo_serve)
        order by public.lm_gruppo(g.ruolo) = 'ATT', public.lm_gruppo(g.ruolo) = 'CEN', public.lm_gruppo(g.ruolo) = 'DIF', g.gen desc), '[]')
      from public.giocatori g where g.club_id = cid));
end $$;

-- il fiato torna ogni ora: i giovani prima, un pizzico di caso, i fisioterapisti aiutano
create or replace function public.lm_recupero() returns void
language sql security definer set search_path = public as $$
  update public.giocatori g set fiato = least(100, g.fiato + round(
      (case when g.eta <= 23 then 10 when g.eta <= 29 then 8 else 6 end) + floor(random() * 5) - 2
      + 0.5 * (coalesce((k.strutture->>'fisio')::int, 1) - 1)))
    from public.club k where k.id = g.club_id and g.fiato < 100 $$;

-- le abilità dei portieri nella partita, e il calo dei 33 anni uguale per tutti
do $$
declare d text; a text; b text; k text;
begin
  d := pg_get_functiondef('public.lm_avanza(bigint,jsonb,integer)'::regprocedure);
  if position('saracinesca' in d) = 0 then
    -- rigore: il portiere di chi ha fatto fallo
    a := 'if r < (0.76 + case when lv > 0 then 0.01 + 0.04 * lv else 0 end) then';
    if position(a in d) = 0 then raise exception 'lm_avanza diversa dal previsto (rigore)'; end if;
    k := 'ids[(side - 1) * 11 + 1], ''pararigori'', fi[(side - 1) * 11 + 1])';
    d := replace(d, a, 'if r < (0.76 + case when lv > 0 then 0.01 + 0.04 * lv else 0 end'
      || ' - case when public.lm_ablv(ab, ' || k || ' > 0 then 0.01 + 0.04 * public.lm_ablv(ab, ' || k || ' else 0 end) then');
    -- tiri su azione
    a := '(0.02 + 0.08 * lv2) * 0.6 else 0 end)) then';
    if position(a in d) = 0 then raise exception 'lm_avanza diversa dal previsto (tiro)'; end if;
    d := replace(d, a, '(0.02 + 0.08 * lv2) * 0.6 else 0 end)'
      || ' * (1 - 0.02 * public.lm_ablv(ab, ids[(2 - side) * 11 + 1], ''saracinesca'', fi[(2 - side) * 11 + 1]))) then');
    -- contropiede
    a := 'if r < 0.22 then';
    if position(a in d) = 0 then raise exception 'lm_avanza diversa dal previsto (contropiede)'; end if;
    d := replace(d, a, 'if r < 0.22 * (1 - 0.02 * public.lm_ablv(ab, ids[(side - 1) * 11 + 1], ''saracinesca'', fi[(side - 1) * 11 + 1])) then');
    -- uscite alte sui colpi di testa e sugli angoli
    a := '-- torre in difesa: respinge i colpi di testa';
    if position(a in d) = 0 then raise exception 'lm_avanza diversa dal previsto (uscite)'; end if;
    b := $x$-- uscite alte del portiere
        kk := (2 - side) * 11 + 1; lv := public.lm_ablv(ab, ids[kk], 'uscite', fi[kk]);
        if come in ('testa', 'angolo') and lv > 0 and not fuori[kk] and random() < 0.01 + 0.07 * lv then
          select cognome into nm_a from public.giocatori where id = ids[kk];
          insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
            values (p.id, m, 'abilita', club_[3 - side], ids[kk], '🙌 ' || nm_a || ' esce in presa alta e ferma ' || nm, t0 + make_interval(secs => public.lm_secondi(m)),
              public.lm_abtag(ab, ids[kk], 'uscite'));
          continue;
        end if;
        $x$;
    d := replace(d, a, b || a);
    -- kk serve dopo per il testo del gol: si rimette com'era
    a := 'tx := (array[''GOL! '',''GOOOL! '',''RETE! ''])';
    if position(a in d) = 0 then raise exception 'lm_avanza diversa dal previsto (testo)'; end if;
    d := replace(d, a, 'kk := case come when ''testa'' then 2 when ''mischia'' then 3 else 1 end;' || chr(10) || '        ' || a);
    execute d;
  end if;

  d := pg_get_functiondef('public.lm_rigori(bigint)'::regprocedure);
  if position('pararigori' in d) = 0 then
    a := '  loop' || chr(10) || '    i := i + 1;';
    if position(a in d) = 0 then raise exception 'lm_rigori diversa dal previsto'; end if;
    b := $x$  -- il portiere pararigori abbassa i rigori degli altri
  pa := pa - coalesce((select 0.01 + 0.04 * max((abilita->>'pararigori')::numeric) from public.giocatori
    where club_id = p.trasferta and ruolo = 'POR' and public.lm_disponibile(infortunio_fino)), 0);
  pb := pb - coalesce((select 0.01 + 0.04 * max((abilita->>'pararigori')::numeric) from public.giocatori
    where club_id = p.casa and ruolo = 'POR' and public.lm_disponibile(infortunio_fino)), 0);
$x$;
    execute replace(d, a, b || a);
  end if;

  d := pg_get_functiondef('public.lm_contratti_fine(integer)'::regprocedure);
  d := replace(d, 'case g.intensita when 0 then -2 when 1 then -1 else 0 end', '-1');
  execute d;
end $$;

-- gli esercizi di squadra e l'intensità non ci sono più
revoke all on function public.lm_allena(text), public.lm_intensita(bigint, int) from public, anon, authenticated;
revoke all on function public.lm_trg_allena_partita(), public.lm_recupero() from public, anon, authenticated;
revoke all on function public.lm_allen_visto(), public.lm_mio_allenamento(), public.lm_metti_punto(bigint, int), public.lm_metti_abilita(bigint, text) from public, anon;
grant execute on function public.lm_allen_visto(), public.lm_mio_allenamento(), public.lm_metti_punto(bigint, int), public.lm_metti_abilita(bigint, text) to authenticated;

select 'Allenamento semplice pronto' as risultato;
