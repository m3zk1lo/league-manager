-- =====================================================================
-- La Scalata · AZZERA TUTTO. Resta solo l'account admin, senza squadra.
-- Cancella account, partite, mercato, chat, coppe, soldi, strutture e giocatori.
-- NON si torna indietro. I giocatori vengono rimessi dai file successivi.
-- =====================================================================
do $$
declare t text;
begin
  if (select count(*) from public.manager where admin) <> 1 then raise exception 'Deve esserci un solo admin: non cancello niente'; end if;
  if exists (select 1 from public.partite where stato = 'in_corso') then raise exception 'C''è una partita in corso: riprova tra 10 minuti'; end if;
  for t in select tablename from pg_tables where schemaname = 'public' and tablename not in
    ('paesi','nazioni','categorie','gironi','club','giocatori','manager','impostazioni','inviti','come_pago','push_chiavi','push_iscrizioni','esami_domande','nomi_vietati','lm_versioni','ue_nazione','ue_prima','prova_tempo')
  loop execute format('truncate table public.%I restart identity cascade', t); end loop;
end $$;
delete from public.giocatori;
update public.club set manager_id = null, strutture = '{"giov":1,"stadio":1,"medico":1,"fisio":1,"allen":1}'::jsonb,
  lavoro = null, lavoro_inizio = null, lavoro_fine = null, prezzo_campionato = 8, prezzo_coppe = 10, sponsor = null, sponsor_stagione = null,
  tv = null, tv_stagione = null, rosso_dal = null, tifosi_ultima = 0, affiatamento = 50, centro_livello = 1, allenato_il = null,
  punti_all = 0, punti_nuovi = 0, fiducia = 60, ultimatum = 0, obiettivo = null, divise = null, colori_stagione = null,
  stemma_img = null, maglia_img = null, stemma_img_attesa = null, maglia_img_attesa = null, stemma_usa_img = false, maglia_usa_img = false, arrivato_il = null;
delete from auth.users where id not in (select id from public.manager where admin);
update public.manager set tester = false, approvato = true, bloccato = false, talenti = 45, esperienza = 0, livello = 1, premio_giorno = null,
  reputazione = 0, patentino = 0, esame_il = null, cambi_stagione = null, cambi_n = 0, senza_club_dal = null, vinte = 0, pari = 0, perse = 0, n_trofei = 0;
update public.prova_tempo set attiva = false, stato = 'nessuna', pronti = '{}', ultimo = null, giorno = null, giorni = 0;
