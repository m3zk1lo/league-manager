-- ============================================================
-- Passo 26: MERCATO REALISTICO
-- Offerte a tutti i campionati, senza limite di stelle. L'offerta resta aperta 4 minuti (una nell'ultimo
-- minuto riporta il tempo a 1 minuto, al massimo 10). Allo scadere il club scarta le offerte troppo basse,
-- il giocatore sceglie tra le altre e passa subito di squadra. Si può rifare senza danni.
-- ============================================================
alter table public.trattative add column if not exists stip_off bigint;   -- stipendio offerto, a stagione
alter table public.trattative add column if not exists anni int;
alter table public.trattative add column if not exists inizio timestamptz;

-- le trattative del vecchio tipo ancora aperte si chiudono
update public.trattative set stato = 'scaduta', nota = 'Il mercato è cambiato: rifai l''offerta'
 where stato in ('attesa','controfferta','accettata') and stip_off is null;

drop function if exists public.lm_offerta(bigint, text, bigint, int, bigint);
drop function if exists public.lm_migliora_offerta(bigint, bigint, int, bigint);
drop function if exists public.lm_accetta_controfferta(bigint);
drop function if exists public.lm_risposta_subito(bigint);
drop function if exists public.lm_contratto(bigint, int, int);

create or replace function public.lm_piatto(t text) returns text language sql immutable as $$
  select translate(lower(coalesce(t, '')), 'àáâãäåèéêëìíîïòóôõöøùúûüçčćñńšśžźżýłđğșțřěůőűęąī', 'aaaaaaeeeeiiiioooooouuuucccnnsszzzyldgstreuoueai') $$;

-- forza di un club = media dei suoi 11 migliori
create or replace function public.lm_forza11(p_club int) returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(avg(gen), 50) from (select gen from public.giocatori where club_id = p_club order by gen desc limit 11) x $$;

create or replace function public.lm_categoria(p_club int) returns int language sql stable security definer set search_path = public as $$
  select gi.categoria_id from public.club c join public.gironi gi on gi.id = c.girone_id where c.id = p_club $$;

create or replace function public.lm_forza_campionato(p_cat int) returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(avg(public.lm_forza11(c.id)), 50) from public.club c join public.gironi gi on gi.id = c.girone_id where gi.categoria_id = p_cat $$;

-- ---------- cosa dice il club che vende ----------
create or replace function public.lm_club_risposta(g public.giocatori, p_compra int, p_tipo text, p_subito bigint, p_rate_n int, p_rata bigint) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare rk int := public.lm_rango(g); gioca boolean; undicesimo int; prezzo bigint; val numeric; talento boolean; perche text;
  gap numeric; giovane boolean := g.eta <= 21; riserva boolean; quota numeric; minimo bigint;
begin
  if p_tipo = 'prestito' then
    riserva := rk > 18;
    if rk <= 11 then return jsonb_build_object('ok', false, 'msg', 'È un titolare: non lo danno in prestito.'); end if;
    select gen into undicesimo from public.giocatori where club_id = p_compra order by gen desc offset 10 limit 1;
    gioca := g.gen >= coalesce(undicesimo, 0);
    if not gioca then return jsonb_build_object('ok', false, 'msg', 'Da te non sarebbe titolare. Lo prestano solo a chi lo fa giocare.'); end if;
    gap := public.lm_forza_campionato(public.lm_categoria(g.club_id)) - public.lm_forza_campionato(public.lm_categoria(p_compra));
    if gap >= 24 and not giovane and not (riserva and g.eta <= 23) and not (g.eta >= 30 and rk > 11) then
      return jsonb_build_object('ok', false, 'msg', 'Così in basso ci mandano solo i giovani.'); end if;
    quota := case when giovane and riserva then 0.02 when riserva then 0.05 else 0.10 end;
    minimo := (round(g.valore * quota / 1000) * 1000)::bigint;
    if p_subito < minimo then return jsonb_build_object('ok', false, 'msg', 'Per il prestito il club voleva almeno ' || public.lm_eur(minimo) || '.'); end if;
    return jsonb_build_object('ok', true);
  end if;
  talento := g.eta <= 21 and public.lm_stelle(least(95, g.gen + greatest(0, 24 - g.eta) * 2)) > public.lm_stelle(g.gen);
  prezzo := (round(g.valore
    * case when rk <= 5 then 1.3 when rk <= 11 then 1.1 when rk <= 18 then 0.9 else 0.75 end
    * case when g.eta <= 23 then 1.15 when g.eta >= 31 then 0.85 else 1 end
    * case when talento and rk > 11 then 1.15 else 1 end
    * case when p_rate_n > 0 then 1.05 else 1 end / 1000) * 1000)::bigint;
  val := p_subito + p_rate_n * p_rata * 0.9;
  if val >= prezzo then return jsonb_build_object('ok', true); end if;
  perche := case when rk <= 11 then 'è un titolare' when rk > 18 then 'da loro gioca poco' else 'è un cambio' end
    || case when talento then ', è un giovane che può crescere' when g.eta >= 31 then ', ha una certa età' else '' end;
  return jsonb_build_object('ok', false, 'offeso', val < prezzo * 0.6,
    'msg', 'Il club voleva ' || public.lm_eur(prezzo) || ', perché ' || perche || '.');
end $$;

-- ---------- cosa dice il giocatore ----------
create or replace function public.lm_giocatore_risposta(g public.giocatori, p_compra int, p_mgr uuid, p_tipo text, p_stip bigint) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cat_v int := public.lm_categoria(g.club_id); cat_m int := public.lm_categoria(p_compra); fl_m numeric; dif numeric;
  rk int := public.lm_rango(g); tit boolean; gioca boolean; undicesimo int; rp int; meglio int; n int; mia numeric; vet boolean; basso boolean;
  m numeric; chiede bigint; si text[] := '{}'; no text[] := '{}';
begin
  fl_m := public.lm_forza_campionato(cat_m);
  dif := public.lm_forza_campionato(cat_v) - fl_m;
  select gen into undicesimo from public.giocatori where club_id = p_compra order by gen desc offset 10 limit 1;
  gioca := g.gen >= coalesce(undicesimo, 0);
  tit := rk <= 11;
  select public.lm_rep_liv(reputazione) into rp from public.manager where id = p_mgr;
  rp := coalesce(rp, 0);
  mia := public.lm_forza11(p_compra);
  select count(*) filter (where public.lm_forza11(c.id) > mia), count(*) into meglio, n
    from public.club c join public.gironi gi on gi.id = c.girone_id where gi.categoria_id = cat_m;
  basso := meglio >= n * 2.0 / 3;
  if dif >= 3 then no := array_append(no, case when dif >= 15 then 'Scendo di parecchio' else 'Scendo di categoria' end);
  elsif dif <= -3 then si := array_append(si, 'Salgo di categoria');
  else si := array_append(si, 'È un campionato del mio livello'); end if;
  if gioca then si := array_append(si, case when tit then 'Da te gioco titolare' else 'Da te gioco di più' end);
  else no := array_append(no, 'Da te non sarei titolare'); end if;
  if meglio < n / 3.0 then si := array_append(si, 'Squadra da primi posti'); elsif basso then no := array_append(no, 'Squadra da zona bassa'); end if;
  if rp >= 3 then si := array_append(si, 'Mi fido dell''allenatore'); elsif rp = 0 then no := array_append(no, 'L''allenatore non lo conosco'); end if;
  -- veterano che gioca poco e da te troverebbe posto: ci pensa sempre
  vet := g.eta >= 30 and not tit and gioca;
  if vet then si := array_append(si, 'Alla mia età voglio ancora giocare'); end if;
  if p_tipo = 'prestito' then
    if not vet and dif >= 24 and g.eta >= 23 then return jsonb_build_object('es', 'no', 'msg', 'Così in basso in prestito non vado.', 'si', si, 'no', no); end if;
    if not vet and g.eta >= 28 and dif >= 15 then return jsonb_build_object('es', 'no', 'msg', 'Alla mia età non scendo in prestito.', 'si', si, 'no', no); end if;
    return jsonb_build_object('es', 'si', 'punti', 1 + (fl_m - 50) / 100, 'si', si, 'no', no,
      'msg', case when vet then 'Vengo: voglio ancora sentirmi un calciatore.' when g.eta <= 23 then 'Vengo: ho bisogno di giocare.' else 'Vengo: da voi trovo spazio.' end);
  end if;
  if dif >= 8 and tit and g.eta < 31 then return jsonb_build_object('es', 'no', 'msg', 'Sono un titolare, così in basso non scendo.', 'si', si, 'no', no); end if;
  if g.gen - fl_m >= 19 and g.eta < 33 and not vet then return jsonb_build_object('es', 'no', 'msg', 'Posso giocare molto più in alto.', 'si', si, 'no', no); end if;
  if not gioca and g.eta <= 23 then return jsonb_build_object('es', 'no', 'msg', 'Sono giovane, voglio giocare.', 'si', si, 'no', no); end if;
  if vet then
    m := 1 + greatest(0, dif) * 0.006 - (case when g.eta >= 33 then 0.1 else 0 end) - (case when rk > 18 then 0.05 else 0 end)
      + (case when basso then 0.03 else 0 end) + 0.04 - 0.03 * rp;
  else
    m := 1 + case when dif > 0 then dif * 0.025 else greatest(-0.15, dif * 0.02) end;
    m := m + case when gioca then (case when tit then 0 else -0.15 end) else 0.1 end;
    if g.eta <= 21 and gioca then m := m - 0.1; end if;
    if g.eta >= 32 then m := m + 0.15; no := array_append(no, 'Alla mia età voglio un buon contratto'); end if;
    m := m + case when meglio < n / 3.0 then -0.05 when basso then 0.05 else 0 end + 0.04 - 0.03 * rp;
  end if;
  chiede := (ceil((g.stipendio * 38) * greatest(case when vet then 0.85 else 0.9 end, m) / 1000.0) * 1000)::bigint;
  chiede := greatest(chiede, 1000);
  if coalesce(p_stip, 0) >= chiede then
    return jsonb_build_object('es', 'si', 'punti', p_stip::numeric / chiede, 'si', array_append(si, 'Lo stipendio mi va bene'), 'no', no,
      'msg', case when vet then 'Ci ho pensato: vengo, voglio giocare.' else 'Vengo.' end);
  end if;
  no := array_append(no, 'Lo stipendio è basso');
  if coalesce(p_stip, 0) >= chiede * 0.7 then
    return jsonb_build_object('es', 'ma', 'si', si, 'no', no, 'msg', 'Per venire voglio almeno ' || public.lm_eur(chiede) || ' a stagione.'); end if;
  return jsonb_build_object('es', 'no', 'si', si, 'no', no, 'msg', 'Con questo stipendio non vengo.');
end $$;

-- ---------- fare o alzare un'offerta ----------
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
  if public.lm_posti(cid) >= 25 then
    if tester then avviso := coalesce(avviso || ' ', 'Fatto (sei un tester). ') || 'Agli altri ora non sarebbe permesso: hai già 25 giocatori.';
    else raise exception 'Rosa piena: hai già 25 giocatori. Vendine uno prima'; end if;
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

-- ---------- allo scadere: il club scarta, il giocatore sceglie ----------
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
    if (x->>'ok')::boolean and not t.prova and public.lm_posti(t.compratore) >= 25 then x := jsonb_build_object('ok', false, 'msg', 'La tua rosa era già piena (25).'); end if;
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

-- come prima, ma i tester possono superare i 25
create or replace function public.lm_trattativa_esegui(p_id bigint, p_stip int, p_anni int) returns void
language plpgsql volatile security definer set search_path = public as $$
declare t public.trattative; g public.giocatori; vn text; cn text; gn text; o record;
begin
  select * into t from public.trattative where id = p_id for update;
  select * into g from public.giocatori where id = t.giocatore_id for update;
  if (select soldi from public.club where id = t.compratore) < t.subito then raise exception 'Non hai più abbastanza soldi per la parte subito'; end if;
  if public.lm_posti(t.compratore) >= 25 and not coalesce((select tester or admin from public.manager where id = t.manager), false) then raise exception 'Rosa piena: hai già 25 giocatori'; end if;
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

create or replace function public.lm_mercato_sveglia() returns void
language plpgsql volatile security definer set search_path = public as $$
declare x record;
begin
  for x in select distinct giocatore_id from public.trattative where stato = 'attesa' and risposta_il <= now() order by 1 loop
    perform public.lm_trattative_decidi(x.giocatore_id);
  end loop;
end $$;

-- ---------- svincolati senza limite di stelle ----------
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
  if public.lm_posti(cid) >= 25 then raise exception 'Rosa piena: hai già 25 giocatori'; end if;
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and cid in (p.casa, p.trasferta)) then raise exception 'Aspetta la fine della tua partita'; end if;
  st := round(public.lm_stipendio(g.gen) * 1.1 / 10) * 10;
  update public.giocatori set club_id = cid, stipendio = st, contratto_fino = public.lm_stagione_n() + p_anni - 1, fiato = 100 where id = g.id;
  delete from public.svincolati where giocatore_id = g.id;
  perform public.lm_posta(auth.uid(), '✍️', 'Segreteria', 'Firmato: ' || g.nome || ' ' || g.cognome,
    'Lo svincolato ' || g.nome || ' ' || g.cognome || ' (' || g.ruolo || ') è nella tua rosa. Stipendio ' || public.lm_eur((st * 38)::bigint) || ' a stagione, contratto per ' || p_anni || ' stagion' || case when p_anni = 1 then 'e' else 'i' end || '.', 'mercato');
  return 'Firmato!';
end $$;

-- ---------- per il telefono ----------
-- campionati e squadre, per i filtri
create or replace function public.lm_mercato_campionati() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by o, livello), '[]'::jsonb) from (
    select ca.id, ca.paese, pa.nome as pn, ca.livello, ca.nome, coalesce(pa.ordine, 50) o,
      (select jsonb_agg(jsonb_build_object('id', c.id, 'nome', c.nome) order by c.nome) from public.club c join public.gironi gi on gi.id = c.girone_id where gi.categoria_id = ca.id) as club
    from public.categorie ca left join public.paesi pa on pa.code = ca.paese) x where club is not null $$;

create or replace function public.lm_mercato_trova(p_nome text default null, p_cat int default null, p_club int default null, p_reparto text default null,
  p_eta int default null, p_stelle numeric default null, p_valore bigint default null) returns jsonb
language sql stable security definer set search_path = public as $$
  with f as (
    select g.id, g.gen, k.nome as club, ca.nome as camp
      from public.giocatori g join public.club k on k.id = g.club_id join public.gironi gi on gi.id = k.girone_id join public.categorie ca on ca.id = gi.categoria_id
     where k.manager_id is null and k.id <> coalesce(public.lm_mio_club(), 0)
       and (coalesce(p_nome, '') = '' or public.lm_piatto(g.nome || ' ' || g.cognome) like '%' || public.lm_piatto(trim(p_nome)) || '%')
       and (p_cat is null or ca.id = p_cat) and (p_club is null or k.id = p_club)
       and (p_reparto is null or case when g.ruolo = 'POR' then 'POR' when g.ruolo in ('DC','TD','TS') then 'DIF' when g.ruolo in ('CDC','CC','COC','ED','ES') then 'CEN' else 'ATT' end = p_reparto)
       and (p_eta is null or g.eta <= p_eta) and (p_stelle is null or g.stelle >= p_stelle) and (p_valore is null or g.valore <= p_valore))
  select jsonb_build_object('n', (select count(*) from f), 'lista', coalesce((
    select jsonb_agg(jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta, 'gen', g.gen, 'stelle', g.stelle,
        'pot', public.lm_stelle(least(95, g.gen + greatest(0, 24 - g.eta) * 2)), 'valore', g.valore, 'stipendio', g.stipendio, 'nazione', g.nazione,
        'club', s.club, 'camp', s.camp, 'rk', public.lm_rango(g), 'top', public.lm_rango(g) <= 2, 'prestito', g.prestito_da is not null) order by s.gen desc, s.id)
      from (select * from f order by gen desc, id limit 60) s join public.giocatori g on g.id = s.id), '[]'::jsonb)) $$;

-- tutte le offerte aperte, di tutti i paesi
create or replace function public.lm_trattative_pubbliche() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x->>'scade'), '[]'::jsonb) from (
    select jsonb_build_object('g', jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta, 'gen', g.gen, 'stelle', g.stelle,
        'pot', public.lm_stelle(least(95, g.gen + greatest(0, 24 - g.eta) * 2)), 'valore', g.valore, 'stipendio', g.stipendio, 'rk', public.lm_rango(g)),
      'club', v.nome, 'scade', max(t.risposta_il), 'ora', now(), 'mio', bool_or(t.manager = auth.uid()),
      'manager', jsonb_agg(jsonb_build_object('nick', m.nick, 'club', k.nome, 'mio', t.manager = auth.uid(), 'tipo', t.tipo,
        'subito', t.subito, 'rate_n', t.rate_n, 'rata', t.rata, 'valore', t.valore_off, 'stip', t.stip_off) order by t.valore_off desc, t.creata)) x
    from public.trattative t join public.giocatori g on g.id = t.giocatore_id join public.club v on v.id = t.venditore
      join public.manager m on m.id = t.manager join public.club k on k.id = t.compratore
    where t.stato = 'attesa'
    group by g.id, v.id) s $$;

-- chiamata ogni pochi secondi da chi è nel gioco: chiude le aste finite e dice quelle aperte
create or replace function public.lm_mercato_vivo() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
begin
  if public.lm_mio_club() is null then return jsonb_build_object('ora', now(), 'aste', '[]'::jsonb); end if;
  perform public.lm_mercato_sveglia();
  return jsonb_build_object('ora', now(), 'aste', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'scade', a.scade, 'mio', a.mio) order by a.scade)
    from (select giocatore_id, max(risposta_il) scade, bool_or(manager = auth.uid()) mio from public.trattative where stato = 'attesa' group by 1) a
    join public.giocatori g on g.id = a.giocatore_id), '[]'::jsonb));
end $$;

create or replace function public.lm_mercato_info() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cid int := public.lm_mio_club();
begin
  return jsonb_build_object('fase', public.lm_mercato_fase(), 'tester', public.lm_e_tester(),
    'date', jsonb_build_object('g1', public.lm_giornata_ora(1), 'g4', public.lm_giornata_ora(4), 'g12', public.lm_giornata_ora(18), 'g15', public.lm_giornata_ora(21)),
    'posti', public.lm_posti(cid), 'soldi', (select soldi from public.club where id = cid),
    'rate', coalesce((select jsonb_agg(jsonb_build_object('voce', voce, 'rata', rata, 'restanti', restanti)) from public.rate where da_club = cid), '[]'::jsonb),
    'trattative', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'tipo', t.tipo, 'stato', t.stato, 'subito', t.subito, 'rate_n', t.rate_n, 'rata', t.rata,
        'valore', t.valore_off, 'stip', t.stip_off, 'anni', t.anni, 'scade', t.risposta_il, 'nota', t.nota,
        'g', jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta, 'gen', g.gen, 'stelle', g.stelle, 'valore', g.valore, 'stipendio', g.stipendio,
          'pot', public.lm_stelle(least(95, g.gen + greatest(0, 24 - g.eta) * 2)), 'rk', public.lm_rango(g)),
        'club', (select nome from public.club where id = t.venditore)) order by t.creata desc)
      from public.trattative t join public.giocatori g on g.id = t.giocatore_id
      where t.manager = auth.uid() and (t.stato = 'attesa' or t.creata > now() - interval '7 days')), '[]'::jsonb));
end $$;

revoke all on function public.lm_piatto(text), public.lm_forza11(int), public.lm_categoria(int), public.lm_forza_campionato(int),
  public.lm_club_risposta(public.giocatori, int, text, bigint, int, bigint), public.lm_giocatore_risposta(public.giocatori, int, uuid, text, bigint),
  public.lm_trattative_decidi(bigint), public.lm_mercato_sveglia() from public, anon, authenticated;
revoke all on function public.lm_offerta(bigint, text, bigint, int, bigint, bigint, int), public.lm_firma_svincolato(bigint, int), public.lm_mercato_campionati(),
  public.lm_mercato_trova(text, int, int, text, int, numeric, bigint), public.lm_trattative_pubbliche(), public.lm_mercato_vivo(), public.lm_mercato_info() from public, anon;
grant execute on function public.lm_offerta(bigint, text, bigint, int, bigint, bigint, int), public.lm_firma_svincolato(bigint, int), public.lm_mercato_campionati(),
  public.lm_mercato_trova(text, int, int, text, int, numeric, bigint), public.lm_trattative_pubbliche(), public.lm_mercato_vivo(), public.lm_mercato_info() to authenticated;

select 'Mercato nuovo pronto' as fatto;
