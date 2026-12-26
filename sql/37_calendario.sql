-- =====================================================================
-- La Scalata tra amici · Passo 21: CALENDARIO CORTO (4 orari al giorno)
-- 4 orari al giorno per tutti: 10:30, 14:00 e 21:30 campionato (3 giornate al giorno, 38 in 13 giorni),
-- 18:00 coppe (Coppa Italia nei giorni 1,3,5,8,11 + semifinali 14/16 e finale 18; Coppa Italia Serie C nei giorni
-- 2,4,6,7,9,10,12,13 = giorni delle coppe europee, che arrivano dopo; dal giorno 14 le europee alle 21:30).
-- Playoff, playout e spareggi dopo l'ultima giornata, la mattina e il primo pomeriggio (10:30 e 14:00).
-- Mercato: estivo giornate 1-3, invernale 18-20. Va eseguito DOPO i passi 19 e 20. Si può rifare.
-- =====================================================================

-- 1) il prossimo orario libero (ora italiana) almeno 45 minuti dopo; di base quelli degli spareggi: 10:30 e 14:00
drop function if exists public.lm_slot_dopo(timestamptz);
create or replace function public.lm_slot_dopo(p_ts timestamptz, p_ore time[] default array[time '10:30', time '14:00']) returns timestamptz
language sql stable as $$
  select min(x) from (
    select ((d + h) at time zone 'Europe/Rome') x
    from generate_series(((p_ts at time zone 'Europe/Rome')::date)::timestamp, ((p_ts at time zone 'Europe/Rome')::date + 3)::timestamp, interval '1 day') d,
         unnest(p_ore) h) s
  where x >= p_ts + interval '45 minutes' $$;

-- 2) calendario del campionato: 3 giornate al giorno (10:30, 14:00, 21:30), la giornata k nel giorno (k+2)/3
create or replace function public.lm_ora_giornata(p_inizio date, p_k int) returns timestamptz
language sql immutable as $$
  select ((p_inizio + (p_k + 2) / 3 - 1) + (array[time '10:30', time '14:00', time '21:30'])[(p_k - 1) % 3 + 1]) at time zone 'Europe/Rome' $$;

create or replace function public.lm_crea_calendario(p_stagione integer) returns text
language plpgsql security definer set search_path = public as $$
declare st public.stagioni; g record; t int[]; n int; r int; i int; a int; b int; rot int[]; n_part int := 0;
begin
  select * into st from public.stagioni where id = p_stagione;
  if st.id is null then raise exception 'Stagione non trovata'; end if;
  if exists (select 1 from public.partite where stagione_id = p_stagione and girone_id is not null) then
    return 'Il calendario di ' || st.nome || ' esiste già: non faccio niente.';
  end if;
  for g in select gi.id, c.livello from public.gironi gi join public.categorie c on c.id = gi.categoria_id loop
    select array_agg(id order by random()) into t from public.club where girone_id = g.id;
    n := array_length(t, 1);
    if n is null or n < 2 or n % 2 = 1 then continue; end if;
    rot := t;
    for r in 1..(n - 1) loop
      for i in 1..(n / 2) loop
        a := rot[i]; b := rot[n + 1 - i];
        -- metodo di Berger: casa e trasferta si alternano giornata dopo giornata
        if (i = 1 and r % 2 = 0) or (i > 1 and i % 2 = 0) then a := rot[n + 1 - i]; b := rot[i]; end if;
        insert into public.partite (stagione_id, girone_id, giornata, casa, trasferta, inizio)
          values (p_stagione, g.id, r, a, b, public.lm_ora_giornata(st.inizio, r)),
                 (p_stagione, g.id, r + n - 1, b, a, public.lm_ora_giornata(st.inizio, r + n - 1));
        n_part := n_part + 2;
      end loop;
      rot := array[rot[1]] || rot[n:n] || rot[2:n - 1];   -- metodo del cerchio
    end loop;
  end loop;
  return 'Calendario di ' || st.nome || ': ' || n_part || ' partite.';
end $$;

-- 3) le coppe nei loro giorni alle 18:00 (rit = giorni tra andata e ritorno)
create or replace function public.lm_cup_def(p_codice text) returns jsonb
language sql immutable as $$
  select case p_codice
    when 'ci' then '{"nomi":["Turno preliminare","Trentaduesimi","Sedicesimi","Ottavi di finale","Quarti di finale","Semifinali","Finale"],
      "formato":["secca","secca","secca","secca","secca","ar","secca"], "pari":["rig","rig","rig","rig","rig","rig","supp_rig"],
      "neutro":[false,false,false,false,false,false,true], "giorni":[1,3,5,8,11,14,18], "rit":[0,0,0,0,0,2,0]}'::jsonb
    when 'cic' then '{"nomi":["Primo turno","Secondo turno","Ottavi di finale","Quarti di finale","Semifinali","Finale"],
      "formato":["secca","secca","secca","secca","ar","ar"], "pari":["rig","rig","rig","rig","rig","supp_rig"],
      "neutro":[false,false,false,false,false,false], "giorni":[2,4,6,7,9,12], "rit":[0,0,0,0,1,1]}'::jsonb
  end $$;

-- 4) andata e ritorno: il ritorno, se non è fissato, va nell'orario libero dopo
drop function if exists public.lm_sp_crea(int, int, int, text, int, text, text, int, int, int, text, text, boolean, timestamptz);
create or replace function public.lm_sp_crea(p_stagione int, p_cat int, p_girone int, p_comp text, p_fase int, p_chiave text, p_nome text, p_ord int,
  p_a int, p_b int, p_formato text, p_pari text, p_neutro boolean, p_quando timestamptz, p_ritorno timestamptz default null) returns int
language plpgsql volatile security definer set search_path = public as $$
declare sid int;
begin
  insert into public.sp_sfide (stagione_id, categoria_id, girone_id, comp, fase, chiave, nome, ord, a, b, formato, pari, neutro, vince)
    values (p_stagione, p_cat, p_girone, p_comp, p_fase, p_chiave, p_nome, p_ord, p_a, p_b, p_formato, p_pari, p_neutro,
      case when p_b is null then p_a end)
    returning id into sid;
  if p_b is null then
    update public.sp_sfide set nota = 'Passa il turno senza giocare' where id = sid;
    return sid;
  end if;
  if p_formato = 'secca' then
    insert into public.partite (stagione_id, casa, trasferta, inizio, neutro, sfida_id, turno)
      values (p_stagione, p_a, p_b, p_quando, p_neutro, sid, 1);
  else
    -- andata in casa della peggio piazzata, ritorno in casa della meglio piazzata (o della testa di serie)
    insert into public.partite (stagione_id, casa, trasferta, inizio, neutro, sfida_id, turno)
      values (p_stagione, p_b, p_a, p_quando, false, sid, 1),
             (p_stagione, p_a, p_b, coalesce(p_ritorno, public.lm_slot_dopo(p_quando)), false, sid, 2);
  end if;
  return sid;
end $$;

-- 5) gli spareggi partono nel primo orario libero dopo l'ultima partita della categoria
create or replace function public.lm_sp_quando(p_stagione int, p_cat int) returns timestamptz
language sql stable security definer set search_path = public as $$
  select greatest(public.lm_slot_dopo(max(p.inizio)), public.lm_slot_dopo(now()))
  from public.partite p
  where p.stagione_id = p_stagione and not p.amichevole
    and (p.girone_id in (select id from public.gironi where categoria_id = p_cat)
      or p.sfida_id in (select id from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat)) $$;

-- 6) turno di coppa: il giorno della coppa alle 18:00, mai prima dell'orario dopo il turno precedente
create or replace function public.lm_cup_fase(p_coppa int, p_fase int) returns int
language plpgsql volatile security definer set search_path = public as $$
declare c public.coppe; st public.stagioni; d jsonb; L int[]; n int; j int := 0; q timestamptz; ult timestamptz; nome text; fin boolean; o int; m int; k int; sid int; rit timestamptz;
begin
  select * into c from public.coppe where id = p_coppa;
  select * into st from public.stagioni where id = c.stagione_id;
  d := public.lm_cup_def(c.codice);
  if p_fase > jsonb_array_length(d->'nomi') then return 0; end if;
  select array_agg(x.club_id order by x.rk) into L from (
    select ci.club_id, ci.rk from public.coppa_iscritte ci where ci.coppa_id = c.id and ci.entra = p_fase
    union
    select s.vince, ci.rk from public.sp_sfide s join public.coppa_iscritte ci on ci.coppa_id = c.id and ci.club_id = s.vince
      where s.coppa_id = c.id and s.fase = p_fase - 1) x;
  n := coalesce(array_length(L, 1), 0);
  update public.coppe set fase = p_fase where id = c.id;
  if n = 0 then return 0; end if;
  -- giorno: quello del calendario della coppa, mai prima del giorno dopo il turno precedente, alle 18:30
  select max(p.inizio) into ult from public.partite p join public.sp_sfide s on s.id = p.sfida_id where s.coppa_id = c.id;
  q := greatest((((st.inizio + (d->'giorni'->>(p_fase - 1))::int - 1) + time '18:00') at time zone 'Europe/Rome'),
                coalesce(public.lm_slot_dopo(ult, array[time '18:00']), '-infinity'), public.lm_slot_dopo(now(), array[time '18:00']));
  rit := case when (d->'rit'->>(p_fase - 1))::int > 0 then q + make_interval(days => (d->'rit'->>(p_fase - 1))::int) end;
  nome := c.nome || ' · ' || (d->'nomi'->>(p_fase - 1));
  fin := p_fase = jsonb_array_length(d->'nomi');
  o := n % 2;   -- numero dispari: la più in alto passa senza giocare
  if o = 1 then
    sid := public.lm_sp_crea(c.stagione_id, null, null, 'coppa', p_fase, 'f' || p_fase || '_0', nome, 0, L[1], null, 'secca', 'rig', false, q);
    update public.sp_sfide set coppa_id = c.id where id = sid;
  end if;
  m := n - o;
  for k in 1..(m / 2) loop   -- la k-esima più in alto contro la k-esima più in basso, in casa la più in alto
    j := j + 1;
    sid := public.lm_sp_crea(c.stagione_id, null, null, 'coppa', p_fase, case when fin then 'fin' else 'f' || p_fase || '_' || k end, nome, k,
      L[o + k], L[o + m + 1 - k], d->'formato'->>(p_fase - 1), d->'pari'->>(p_fase - 1), (d->'neutro'->>(p_fase - 1))::boolean, q, rit);
    update public.sp_sfide set coppa_id = c.id where id = sid;
  end loop;
  return j;
end $$;

-- 7) mercato con 38 giornate: estivo fino alla 3ª, chiuso 4ª-17ª, invernale 18ª-20ª, poi chiuso
create or replace function public.lm_mercato_fase() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare g int;
begin
  select count(distinct p.giornata) into g from public.partite p join public.stagioni s on s.id = p.stagione_id and s.stato = 'attiva'
   where p.giornata is not null and p.girone_id is not null and p.coppa_id is null and p.torneo_id is null and not p.amichevole and p.inizio <= now();
  g := coalesce(g, 0);
  if g <= 3 then return jsonb_build_object('aperto', true, 'fase', case when g = 0 then 'Pre-stagione' else 'Mercato estivo' end, 'g', g, 'fino', public.lm_giornata_ora(4));
  elsif g <= 17 then return jsonb_build_object('aperto', false, 'fase', 'Campionato', 'g', g, 'apre', public.lm_giornata_ora(18));
  elsif g <= 20 then return jsonb_build_object('aperto', true, 'fase', 'Mercato invernale', 'g', g, 'fino', public.lm_giornata_ora(21));
  else return jsonb_build_object('aperto', false, 'fase', 'Fine stagione', 'g', g, 'apre', null); end if;
end $$;

-- 8) date delle fasi del mercato (invernale dalla 18ª alla 20ª)
CREATE OR REPLACE FUNCTION public.lm_mercato_info()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare cid int := public.lm_mio_club(); me public.manager;
begin
  select * into me from public.manager where id = auth.uid();
  return jsonb_build_object('fase', public.lm_mercato_fase(), 'tester', public.lm_e_tester(),
    'date', jsonb_build_object('g1', public.lm_giornata_ora(1), 'g4', public.lm_giornata_ora(4), 'g12', public.lm_giornata_ora(18), 'g15', public.lm_giornata_ora(21)),
    'posti', public.lm_posti(cid), 'max_stelle', public.lm_max_stelle(cid), 'livello', public.lm_livello(cid),
    'subito_n', case when me.subito_giorno = (now() at time zone 'Europe/Rome')::date then me.subito_n else 0 end,
    'rate', coalesce((select jsonb_agg(jsonb_build_object('voce', voce, 'rata', rata, 'restanti', restanti)) from public.rate where da_club = cid), '[]'::jsonb),
    'trattative', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'tipo', t.tipo, 'stato', t.stato, 'subito', t.subito, 'rate_n', t.rate_n, 'rata', t.rata,
        'valore', t.valore_off, 'richiesta', t.richiesta, 'giri', t.giri, 'migliorata', t.migliorata, 'risposta_il', t.risposta_il, 'scade', t.scade,
        'stip_richiesto', t.stip_richiesto, 'tentativi', t.tentativi, 'nota', t.nota, 'creata', t.creata,
        'concorrenza', exists (select 1 from public.trattative o where o.giocatore_id = t.giocatore_id and o.id <> t.id and o.stato = 'attesa'),
        'g', jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta, 'gen', g.gen, 'stelle', g.stelle, 'valore', g.valore, 'stipendio', g.stipendio, 'nazione', g.nazione),
        'club', (select nome from public.club where id = t.venditore)) order by t.creata desc)
      from public.trattative t join public.giocatori g on g.id = t.giocatore_id
      where t.manager = auth.uid() and (t.stato in ('attesa','controfferta','accettata') or t.creata > now() - interval '7 days')), '[]'::jsonb));
end $function$;

revoke all on function public.lm_slot_dopo(timestamptz, time[]), public.lm_ora_giornata(date, int), public.lm_crea_calendario(int), public.lm_cup_fase(int, int),
  public.lm_sp_crea(int, int, int, text, int, text, text, int, int, int, text, text, boolean, timestamptz, timestamptz) from public, anon, authenticated;

select 'Calendario pronto' as esito;
