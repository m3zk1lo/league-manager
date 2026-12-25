-- =====================================================================
-- League Manager: La Scalata · Fine stagione
-- Quando tutte le partite di campionato e di coppa della stagione sono
-- finite (controllo ogni notte alle 4:30):
--  · si salvano i piazzamenti (servono per le coppe europee e le supercoppe);
--  · chi vince il girone prende il trofeo del campionato;
--  · salgono le prime 2 di ogni girone, scendono le ultime 4 (11ª-14ª);
--    nella prima categoria dalla 11ª alla 14ª scendono, nell'ultima nessuno scende;
--  · lo sponsor «Vincente» paga il premio promozione a chi sale;
--  · i giocatori invecchiano di un anno (il valore si ricalcola);
--  · la classifica delle associazioni riparte da zero;
--  · dopo 2 giorni parte la stagione nuova, con calendario e coppe.
-- Si può rieseguire: non fa niente finché la stagione non è finita.
-- =====================================================================

alter table public.stagioni add column if not exists nome text;

-- le coppe europee usano solo i piazzamenti della prima categoria (chi è appena salito va dopo)
create or replace function public.lm_crea_coppe(p_stagione int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare pa text; cid int; L int[]; prev int; pool jsonb := '{}'; usati int[] := '{}'; eu text; quanti int; k int; x int; giro int; ln_ int;
  kg int[] := array[2,4,6,8,10,12,14,16,18,20,22]; nomeP text; out_ text := '';
begin
  if exists (select 1 from public.coppe where stagione_id = p_stagione) then return 'Le coppe di questa stagione esistono già'; end if;
  select id into prev from public.stagioni where numero = (select numero - 1 from public.stagioni where id = p_stagione);
  for pa in select distinct paese from public.categorie loop
    -- Coppa Tricolore: le prime tre categorie
    insert into public.coppe (stagione_id, codice, nome, tipo, paese, colore, chi, premio_talenti, peso)
      values (p_stagione, 'ct', 'Coppa Tricolore', 'ko', pa, '#00c46a', 'le prime tre categorie', 15, 1) returning id into cid;
    select array_agg(c.id) into L from public.club c join public.gironi g on g.id = c.girone_id join public.categorie ca on ca.id = g.categoria_id where ca.paese = pa and ca.livello <= 3;
    update public.coppe set giorni = kg[12 - ceil(ln(array_length(L, 1)) / ln(2))::int:11] where id = cid;
    perform public.lm_tabellone(cid, L);
    -- Coppa del Campanile: dalla quarta categoria in giù
    insert into public.coppe (stagione_id, codice, nome, tipo, paese, colore, chi, premio_talenti, peso)
      values (p_stagione, 'cc', 'Coppa del Campanile', 'ko', pa, '#ff8a65', 'dalla quarta categoria in giù', 8, 1) returning id into cid;
    select array_agg(c.id) into L from public.club c join public.gironi g on g.id = c.girone_id join public.categorie ca on ca.id = g.categoria_id where ca.paese = pa and ca.livello >= 4;
    update public.coppe set giorni = kg[12 - ceil(ln(array_length(L, 1)) / ln(2))::int:11] where id = cid;
    perform public.lm_tabellone(cid, L);
    -- classifica della prima categoria: quella della stagione prima, se c'è, altrimenti per forza
    pool := pool || jsonb_build_object(pa, (select jsonb_agg(z.id order by z.o1, z.o2 desc) from (
      select c.id, coalesce(pz.posizione, 99) o1, public.lm_forza(c.id) o2 from public.club c join public.gironi g on g.id = c.girone_id
        join public.categorie ca on ca.id = g.categoria_id left join public.piazzamenti pz on pz.club_id = c.id and pz.stagione_id = prev and pz.livello = 1
        where ca.paese = pa and ca.livello = 1) z));
    -- Supercoppa Tricolore: campione e vincitrice della Coppa Tricolore della stagione prima
    if prev is not null and exists (select 1 from public.coppe where stagione_id = prev and codice = 'ct' and paese = pa and vincitore is not null) then
      insert into public.coppe (stagione_id, codice, nome, tipo, paese, colore, chi, premio_talenti, peso, n_turni, giorni)
        values (p_stagione, 'st', 'Supercoppa Tricolore', 'sup', pa, '#e879f9', 'campione e vincitrice della Coppa Tricolore', 8, 2, 1, array[1]) returning id into cid;
      x := (pool->pa->>0)::int;
      k := (select vincitore from public.coppe where stagione_id = prev and codice = 'ct' and paese = pa);
      if k = x then k := (pool->pa->>1)::int; end if;
      insert into public.coppa_posti values (cid, 1, 1, x), (cid, 1, 2, k);
      perform public.lm_turno_partite(cid, 1);
    end if;
  end loop;
  -- coppe europee: Campioni (le prime), Nazioni (vincitrici delle coppe e le seguenti), Continente (le seguenti); 16 squadre ciascuna
  foreach eu in array array['ccE', 'cnE', 'ccoE'] loop
    insert into public.coppe (stagione_id, codice, nome, tipo, paese, colore, chi, premio_talenti, peso, giorni, giorni_gironi)
      values (p_stagione, eu, case eu when 'ccE' then 'Coppa dei Campioni d''Europa' when 'cnE' then 'Coppa delle Nazioni' else 'Coppa del Continente' end,
        'eu', null, case eu when 'ccE' then '#f5c518' when 'cnE' then '#c0c7d1' else '#cd7f32' end,
        case eu when 'ccE' then 'le prime delle prime categorie' when 'cnE' then 'vincitrici delle coppe e le seguenti' else 'le seguenti delle prime categorie' end,
        case eu when 'ccE' then 25 when 'cnE' then 15 else 10 end, 3, array[15,19,23], array[3,5,7,9,11,13]) returning id into cid;
    L := '{}';
    if eu = 'cnE' and prev is not null then
      select coalesce(array_agg(vincitore), '{}') into L from public.coppe where stagione_id = prev and codice = 'ct' and vincitore is not null and not (vincitore = any(usati));
      usati := usati || L;
    end if;
    giro := 0;
    while coalesce(array_length(L, 1), 0) < 16 and giro < 14 loop
      giro := giro + 1;
      for pa in select distinct paese from public.categorie order by paese loop
        exit when coalesce(array_length(L, 1), 0) >= 16;
        for k in 0..13 loop
          x := (pool->pa->>k)::int;
          if x is not null and not (x = any(usati)) then L := L || x; usati := usati || x; exit; end if;
        end loop;
      end loop;
    end loop;
    perform public.lm_gironi_eu(cid, L);
  end loop;
  -- Supercoppa Continentale: vincitrici della Coppa dei Campioni e della Coppa delle Nazioni della stagione prima
  if prev is not null and (select count(*) from public.coppe where stagione_id = prev and codice in ('ccE', 'cnE') and vincitore is not null) = 2 then
    insert into public.coppe (stagione_id, codice, nome, tipo, paese, colore, chi, premio_talenti, peso, n_turni, giorni)
      values (p_stagione, 'scE', 'Supercoppa Continentale', 'sup', null, '#7dd3fc', 'vincitrici della Coppa dei Campioni e della Coppa delle Nazioni', 10, 2, 1, array[1]) returning id into cid;
    insert into public.coppa_posti select cid, 1, row_number() over (order by codice), vincitore from public.coppe where stagione_id = prev and codice in ('ccE', 'cnE');
    perform public.lm_turno_partite(cid, 1);
  end if;
  return (select count(*) from public.coppe where stagione_id = p_stagione) || ' coppe, ' ||
    (select count(*) from public.partite where coppa_id in (select id from public.coppe where stagione_id = p_stagione)) || ' partite create';
end $$;

-- la partenza di una stagione ora crea anche le coppe
create or replace function public.lm_avvia_stagione(p_numero int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare nuova public.stagioni; vecchia public.stagioni; tolte int := 0; esito text;
begin
  select * into nuova from public.stagioni where numero = p_numero;
  if nuova.id is null then raise exception 'La stagione % non esiste', p_numero; end if;
  if nuova.stato = 'attiva' then return nuova.nome || ' è già attiva: non faccio niente.'; end if;
  if exists (select 1 from public.partite where stato = 'in_corso') then
    raise exception 'C''è ancora una partita in corso: riprova tra qualche minuto';
  end if;
  for vecchia in select * from public.stagioni where stato = 'attiva' and id <> nuova.id loop
    delete from public.partite where stagione_id = vecchia.id;
    get diagnostics tolte = row_count;
    update public.stagioni set stato = 'finita' where id = vecchia.id;
  end loop;
  update public.classifica set giocate = 0, vinte = 0, pari = 0, perse = 0, gol_fatti = 0, gol_subiti = 0, punti = 0;
  update public.giocatori set fiato = 100, morale = 3 where club_id is not null;
  delete from public.partite where stagione_id = nuova.id;
  update public.stagioni set stato = 'attiva' where id = nuova.id;
  esito := public.lm_crea_calendario(nuova.id);
  esito := esito || ' ' || public.lm_crea_coppe(nuova.id);
  return 'Fatto: tolte ' || tolte || ' partite della stagione prima. ' || esito;
end $$;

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

revoke all on function public.lm_avvia_stagione(int) from public, anon, authenticated;
revoke all on function public.lm_fine_stagione() from public, anon, authenticated;
revoke all on function public.lm_crea_coppe(int) from public, anon, authenticated;

select cron.unschedule(jobid) from cron.job where jobname = 'lm-fine-stagione';
select cron.schedule('lm-fine-stagione', '30 3 * * *', 'select public.lm_fine_stagione()');

select public.lm_fine_stagione() as controllo, 'Fine stagione pronta' as esito;
