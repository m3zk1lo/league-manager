CREATE OR REPLACE FUNCTION public.lm_fine_stagione()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
end $function$

