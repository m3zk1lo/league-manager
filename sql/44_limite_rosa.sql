-- Limite di rosa: 25 posti solo per chi ha 23 anni o più. Gli Under 23 non occupano posto.
-- Va eseguito dopo sql/43. Si può rieseguire.
create or replace function public.lm_posti(p_club int) returns int
language sql stable as $$ select ((select count(*) from public.giocatori where club_id = p_club and eta >= 23)
  + (select count(*) from public.aste a join public.giocatori g on g.id = a.giocatore_id where a.leader = p_club and not a.chiusa and g.eta >= 23))::int $$;

-- vero se quel giocatore non ci sta più: ha 23+ anni e i 25 posti sono finiti
create or replace function public.lm_pieno(p_club int, p_eta int) returns boolean
language sql stable as $$ select p_eta >= 23 and public.lm_posti(p_club) >= 25 $$;


create or replace function public.lm_offerta(p_giocatore bigint, p_tipo text, p_subito bigint, p_rate_n int, p_rata bigint, p_stip bigint, p_anni int) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; g public.giocatori; v public.club; F jsonb := public.lm_mercato_fase();
  t public.trattative; val bigint; fine timestamptz; iniz timestamptz; avviso text; tester boolean := public.lm_e_tester();
begin
  select * into c from public.club where id = cid;
  if c.id is null then raise exception 'Non alleni nessun club'; end if;
  if p_tipo not in ('acquisto','prestito') then raise exception 'Tipo di offerta sconosciuto'; end if;
  if not (F->>'aperto')::boolean then
    if tester then avviso := 'Fatto (sei un tester). Agli altri ora non sarebbe permesso: il mercato è chiuso.';
    else raise exception 'Il mercato è chiuso%', coalesce(': riapre il ' || to_char((F->>'apre')::timestamptz at time zone 'Europe/Rome', 'DD/MM HH24:MI'), ' fino alla prossima stagione'); end if;
  end if;
  perform pg_advisory_xact_lock(p_giocatore);
  perform public.lm_trattative_decidi(p_giocatore);   -- chiude l'asta se il tempo è già finito
  select * into g from public.giocatori where id = p_giocatore;
  if g.id is null or g.club_id is null then raise exception 'Giocatore non trovato'; end if;
  if g.club_id = cid then raise exception 'È già tuo'; end if;
  select * into v from public.club where id = g.club_id;
  if v.manager_id is not null then raise exception 'Questo club ha un manager vero: proponigli uno scambio'; end if;
  if g.prestito_da is not null then raise exception 'È già in prestito: non si può trattare'; end if;
  if public.lm_rango(g) <= 2 then raise exception 'Non è in vendita: è uno dei 2 migliori della squadra'; end if;
  if (select count(*) from public.giocatori where club_id = v.id) <= 16 then raise exception 'Il club ha la rosa corta: non vende'; end if;
  if not tester and exists (select 1 from public.offesi where venditore = v.id and compratore = cid and fino > now()) then
    raise exception 'Il club è offeso per un''offerta troppo bassa: riprova dal %', (select to_char(fino at time zone 'Europe/Rome', 'DD/MM HH24:MI') from public.offesi where venditore = v.id and compratore = cid); end if;
  if public.lm_pieno(cid, g.eta) then
    if tester then avviso := coalesce(avviso || ' ', 'Fatto (sei un tester). ') || 'Agli altri ora non sarebbe permesso: hai già 25 giocatori da 23 anni in su.';
    else raise exception 'Hai già 25 giocatori da 23 anni in su: vendine uno o prendi un Under 23'; end if;
  end if;
  p_subito := coalesce(p_subito, 0); p_rate_n := coalesce(p_rate_n, 0); p_rata := coalesce(p_rata, 0); p_stip := coalesce(p_stip, 0); p_anni := coalesce(p_anni, 2);
  if p_subito < 0 or p_rata < 0 or p_stip < 0 or p_subito > 2000000000 or p_rata > 200000000 or p_stip > 200000000 or p_rate_n not between 0 and 12 or p_anni not between 1 and 4 then raise exception 'Cifre non valide'; end if;
  if p_rate_n = 0 or p_rata = 0 then p_rate_n := 0; p_rata := 0; end if;
  if p_tipo = 'prestito' then p_rate_n := 0; p_rata := 0; p_stip := 0; end if;
  val := public.lm_val_offerta(p_subito, p_rate_n, p_rata);
  if p_tipo = 'acquisto' and val <= 0 then raise exception 'Offri qualcosa'; end if;
  if p_tipo = 'acquisto' and p_stip <= 0 then raise exception 'Scrivi lo stipendio che offri al giocatore'; end if;
  if p_rate_n > 0 and p_subito < (p_subito + p_rate_n * p_rata) * 0.3 then raise exception 'Almeno il 30%% va pagato subito'; end if;
  if c.soldi < p_subito then raise exception 'Non hai abbastanza soldi per la parte subito'; end if;

  select * into t from public.trattative where giocatore_id = g.id and compratore = cid and stato = 'attesa';
  if t.id is not null then
    if t.tipo <> p_tipo then raise exception 'Hai un''offerta di altro tipo: ritirala prima'; end if;
    if val < t.valore_off or p_stip < coalesce(t.stip_off, 0) or (val = t.valore_off and p_stip = coalesce(t.stip_off, 0)) then
      raise exception 'Puoi solo alzare: aumenta la cifra al club o lo stipendio'; end if;
    update public.trattative set subito = p_subito, rate_n = p_rate_n, rata = p_rata, valore_off = val, stip_off = p_stip, anni = p_anni, migliorata = true where id = t.id;
  else
    insert into public.trattative (giocatore_id, venditore, compratore, manager, tipo, subito, rate_n, rata, valore_off, stip_off, anni)
      values (g.id, v.id, cid, auth.uid(), p_tipo, p_subito, p_rate_n, p_rata, val, p_stip, p_anni) returning * into t;
  end if;
  -- orologio: 4 minuti; nell'ultimo minuto torna a 1 minuto, al massimo 10 minuti dall'inizio
  select min(x.inizio), max(x.risposta_il) into iniz, fine from public.trattative x where x.giocatore_id = g.id and x.stato = 'attesa' and x.inizio is not null;
  if iniz is null then iniz := now(); fine := now() + interval '4 minutes';
  elsif fine - now() < interval '1 minute' then fine := greatest(fine, least(now() + interval '1 minute', iniz + interval '10 minutes')); end if;
  update public.trattative set inizio = iniz, risposta_il = fine where giocatore_id = g.id and stato = 'attesa';
  return jsonb_build_object('id', t.id, 'scade', fine, 'avviso', avviso);
end $$;

create or replace function public.lm_trattative_decidi(p_giocatore bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare g public.giocatori; t record; x jsonb; y jsonb; gn text; vn text; win bigint; wpunti numeric; wstip bigint; wanni int; wmsg text; corta boolean;
  buoni bigint[] := '{}'; cn text; soldi bigint; testo text;
begin
  perform pg_advisory_xact_lock(p_giocatore);
  if not exists (select 1 from public.trattative where giocatore_id = p_giocatore and stato = 'attesa') then return; end if;
  if exists (select 1 from public.trattative where giocatore_id = p_giocatore and stato = 'attesa' and risposta_il > now()) then return; end if;
  select * into g from public.giocatori where id = p_giocatore;
  gn := g.nome || ' ' || g.cognome;
  select nome into vn from public.club where id = g.club_id;
  corta := (select count(*) from public.giocatori where club_id = g.club_id) <= 16;
  for t in select tr.*, m.tester or m.admin as prova from public.trattative tr join public.manager m on m.id = tr.manager
            where tr.giocatore_id = g.id and tr.stato = 'attesa' order by m.reputazione desc, tr.creata loop
    if t.venditore <> g.club_id then update public.trattative set stato = 'scaduta', nota = 'Il giocatore ha cambiato squadra' where id = t.id; continue; end if;
    if corta then
      update public.trattative set stato = 'saltata', nota = 'Il club ha la rosa corta: non vende più' where id = t.id;
      perform public.lm_posta(t.manager, '❌', vn, 'Trattativa saltata: ' || gn, 'Il club ha la rosa corta e non vende più.', 'mercato', t.id);
      continue;
    end if;
    x := public.lm_club_risposta(g, t.compratore, t.tipo, t.subito, t.rate_n, t.rata);
    select c.soldi into soldi from public.club c where c.id = t.compratore and c.manager_id = t.manager;
    if soldi is null then update public.trattative set stato = 'ritirata', nota = 'Hai lasciato il club' where id = t.id; continue; end if;
    if (x->>'ok')::boolean and soldi < t.subito then x := jsonb_build_object('ok', false, 'msg', 'Non avevi più i soldi per la parte subito.'); end if;
    if (x->>'ok')::boolean and not t.prova and public.lm_pieno(t.compratore, g.eta) then x := jsonb_build_object('ok', false, 'msg', 'Avevi già 25 giocatori da 23 anni in su.'); end if;
    if not (x->>'ok')::boolean then
      testo := x->>'msg';
      if coalesce((x->>'offeso')::boolean, false) and not t.prova then
        insert into public.offesi values (t.venditore, t.compratore, now() + interval '7 days') on conflict (venditore, compratore) do update set fino = excluded.fino;
        testo := testo || ' L''offerta era troppo bassa: per 7 giorni non trattano più con te.';
      end if;
      update public.trattative set stato = 'rifiutata', nota = testo where id = t.id;
      perform public.lm_posta(t.manager, '❌', vn, 'Il club dice no: ' || gn, testo, 'mercato', t.id);
      continue;
    end if;
    y := public.lm_giocatore_risposta(g, t.compratore, t.manager, t.tipo, t.stip_off);
    if y->>'es' <> 'si' then
      testo := 'Il giocatore: «' || (y->>'msg') || '»';
      update public.trattative set stato = 'saltata', nota = testo where id = t.id;
      perform public.lm_posta(t.manager, '💔', gn, 'Non viene: ' || gn, 'Il club accettava. ' || testo
        || coalesce((select E'\nNon gli piace: ' || string_agg(e, ', ') from jsonb_array_elements_text(y->'no') e), ''), 'mercato', t.id);
      continue;
    end if;
    buoni := array_append(buoni, t.id);
    if win is null or (y->>'punti')::numeric > wpunti then
      win := t.id; wpunti := (y->>'punti')::numeric; wstip := t.stip_off; wanni := t.anni; wmsg := y->>'msg';
    end if;
  end loop;
  if win is null then return; end if;
  select k.nome into cn from public.trattative tr join public.club k on k.id = tr.compratore where tr.id = win;
  for t in select * from public.trattative where id = any(buoni) and id <> win loop
    update public.trattative set stato = 'persa', nota = 'Ha scelto il ' || cn where id = t.id;
    perform public.lm_posta(t.manager, '📉', gn, 'Ha scelto un''altra squadra: ' || gn,
      'La tua offerta andava bene, ma ha preferito il ' || cn || ': stipendio, squadra e spazio gli convengono di più. I tuoi soldi non sono stati toccati.', 'mercato', t.id);
  end loop;
  perform public.lm_trattativa_esegui(win, greatest(10, round(wstip / 38.0))::int, coalesce(wanni, 2));
  update public.trattative set nota = wmsg where id = win;
end $$;

create or replace function public.lm_trattativa_esegui(p_id bigint, p_stip int, p_anni int) returns void
language plpgsql volatile security definer set search_path = public as $$
declare t public.trattative; g public.giocatori; vn text; cn text; gn text; o record;
begin
  select * into t from public.trattative where id = p_id for update;
  select * into g from public.giocatori where id = t.giocatore_id for update;
  if (select soldi from public.club where id = t.compratore) < t.subito then raise exception 'Non hai più abbastanza soldi per la parte subito'; end if;
  if public.lm_pieno(t.compratore, g.eta) and not coalesce((select tester or admin from public.manager where id = t.manager), false) then raise exception 'Hai già 25 giocatori da 23 anni in su: vendine uno o prendi un Under 23'; end if;
  select nome into vn from public.club where id = t.venditore; select nome into cn from public.club where id = t.compratore;
  gn := g.nome || ' ' || g.cognome;
  if t.subito > 0 then
    perform public.lm_movimento(t.compratore, case when t.tipo = 'prestito' then 'Prestito: ' else 'Acquisto: ' end || gn, -t.subito);
    perform public.lm_movimento(t.venditore, 'Cessione: ' || gn, t.subito);
  end if;
  if t.rate_n > 0 then insert into public.rate (da_club, a_club, rata, restanti, voce) values (t.compratore, t.venditore, t.rata, t.rate_n, 'Rata: ' || gn); end if;
  if t.tipo = 'prestito' then
    update public.giocatori set club_id = t.compratore, prestito_da = t.venditore, prestito_stagione = public.lm_stagione_n() where id = g.id;
  else
    update public.giocatori set club_id = t.compratore, stipendio = p_stip, contratto_fino = public.lm_stagione_n() + p_anni - 1 where id = g.id;
  end if;
  update public.trattative set stato = 'fatta' where id = t.id;
  for o in select * from public.trattative where giocatore_id = g.id and id <> t.id and stato in ('attesa','controfferta','accettata') loop
    update public.trattative set stato = 'persa', nota = 'Il giocatore è andato a un altro club' where id = o.id;
    perform public.lm_posta(o.manager, '📉', vn, 'Hai perso ' || gn, 'È andato al ' || cn || '. I tuoi soldi non sono stati toccati.', 'mercato', o.id);
  end loop;
  perform public.lm_posta(t.manager, '🤝', 'Segreteria', case when t.tipo = 'prestito' then 'Preso in prestito: ' else 'Acquistato: ' end || gn,
    gn || ' (' || g.ruolo || ') è nella tua rosa' || case when t.tipo = 'prestito' then ' fino alla fine della stagione' else '' end || '. Gioca dalla prossima partita.', 'mercato', t.id);
end $$;

create or replace function public.lm_firma_svincolato(p_giocatore bigint, p_anni int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; g public.giocatori; s public.svincolati; st int;
begin
  if p_anni not between 1 and 3 then raise exception 'Contratto da 1 a 3 stagioni'; end if;
  select * into c from public.club where id = cid for update;
  if c.id is null then raise exception 'Non alleni nessun club'; end if;
  select * into s from public.svincolati where giocatore_id = p_giocatore for update;
  if s.giocatore_id is null or s.fino < now() then raise exception 'Il giocatore non è più svincolato'; end if;
  if s.paese <> c.paese then raise exception 'Puoi firmare solo svincolati del tuo paese'; end if;
  select * into g from public.giocatori where id = p_giocatore;
  if public.lm_pieno(cid, g.eta) then raise exception 'Hai già 25 giocatori da 23 anni in su: vendine uno o prendi un Under 23'; end if;
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and cid in (p.casa, p.trasferta)) then raise exception 'Aspetta la fine della tua partita'; end if;
  st := round(public.lm_stipendio(g.gen) * 1.1 / 10) * 10;
  update public.giocatori set club_id = cid, stipendio = st, contratto_fino = public.lm_stagione_n() + p_anni - 1, fiato = 100 where id = g.id;
  delete from public.svincolati where giocatore_id = g.id;
  perform public.lm_posta(auth.uid(), '✍️', 'Segreteria', 'Firmato: ' || g.nome || ' ' || g.cognome,
    'Lo svincolato ' || g.nome || ' ' || g.cognome || ' (' || g.ruolo || ') è nella tua rosa. Stipendio ' || public.lm_eur((st * 38)::bigint) || ' a stagione, contratto per ' || p_anni || ' stagion' || case when p_anni = 1 then 'e' else 'i' end || '.', 'mercato');
  return 'Firmato!';
end $$;

create or replace function public.lm_prendi_giovane(p_giocatore bigint) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); y public.giovani;
begin
  select * into y from public.giovani where club_id = cid and giocatore_id = p_giocatore for update;
  if y.club_id is null or y.scade < now() then raise exception 'Nessun ragazzo da prendere'; end if;
  update public.giocatori set club_id = cid where id = y.giocatore_id;
  delete from public.giovani where giocatore_id = y.giocatore_id;
  return 'È in rosa!';
end $$;

-- vendite ai club del computer (solo se già installate)
do $v$ begin
  if to_regclass('public.offerte_cpu') is not null then
    execute $q$create or replace function public.lm_compratore_cpu(g public.giocatori, p_importo bigint) returns int
language sql volatile security definer set search_path = public as $$
  select c.id from public.club c
   where c.manager_id is null and c.paese = (select paese from public.club where id = g.club_id)
     and abs(public.lm_livello(c.id) - public.lm_livello(g.club_id)) <= 1
     and c.soldi >= p_importo and not public.lm_pieno(c.id, g.eta) and c.id <> g.club_id
   order by random() limit 1 $$;$q$;
    execute $q$create or replace function public.lm_offerta_cpu_esegui(p_id bigint, p_importo bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare o public.offerte_cpu; g public.giocatori; gn text; cn text; netto bigint;
begin
  select * into o from public.offerte_cpu where id = p_id for update;
  select * into g from public.giocatori where id = o.giocatore_id for update;
  if g.club_id <> o.venditore then raise exception 'Il giocatore non è più tuo'; end if;
  if (select count(*) from public.giocatori where club_id = o.venditore) <= 16 then raise exception 'Non puoi scendere sotto 16 giocatori'; end if;
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and o.venditore in (p.casa, p.trasferta)) then raise exception 'Aspetta la fine della tua partita'; end if;
  if (select soldi from public.club where id = o.club) < p_importo or public.lm_pieno(o.club, g.eta) then
    update public.offerte_cpu set stato = 'ritirata', nota = 'Il club non può più permetterselo' where id = o.id;
    raise exception 'Il club non può più permetterselo: offerta ritirata';
  end if;
  gn := g.nome || ' ' || g.cognome; select nome into cn from public.club where id = o.club;
  netto := round(p_importo * 0.9);
  perform public.lm_movimento(o.club, 'Acquisto: ' || gn, -p_importo);
  perform public.lm_movimento(o.venditore, 'Cessione: ' || gn || ' (tassa 10%)', netto);
  update public.giocatori set club_id = o.club, lista_prezzo = null, lista_dal = null where id = g.id;
  update public.offerte_cpu set stato = 'fatta', importo = p_importo where id = o.id;
  update public.offerte_cpu set stato = 'ritirata', nota = 'Il giocatore è stato venduto' where giocatore_id = g.id and id <> o.id and stato in ('attesa','controfferta');
  perform public.lm_posta(o.manager, '🤝', 'Segreteria', 'Venduto: ' || gn,
    gn || ' è passato al ' || cn || ' per ' || public.lm_eur(p_importo) || '. Ti arrivano ' || public.lm_eur(netto) || ' (tassa 10%).', 'mercato', o.id);
end $$;$q$;
  end if;
end $v$;

select 'Limite di rosa aggiornato' as fatto;
