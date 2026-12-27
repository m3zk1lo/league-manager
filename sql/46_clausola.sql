-- Clausola per i big: i 2 più forti di ogni squadra del computer si comprano pagando 1 volta e mezzo il valore,
-- poi decide il giocatore. Va eseguito dopo sql/43, 44 e 45. Si può rieseguire.
-- la clausola: una volta e mezzo il valore
create or replace function public.lm_clausola(p_valore bigint) returns bigint language sql immutable as $$
  select (round(p_valore * 1.5 / 1000) * 1000)::bigint $$;

-- cosa dice un big: età, come va il suo club, spogliatoio, forza della tua squadra, stipendio
create or replace function public.lm_big_risposta(g public.giocatori, p_compra int, p_stip bigint) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare q numeric := coalesce(p_stip, 0)::numeric / greatest(1, g.stipendio * 38); diff numeric; tu int; p int := 0; s int;
  giocate int; pos int; att int; gir int; si text[] := '{}'; no text[] := '{}';
begin
  diff := public.lm_forza11(p_compra) - public.lm_forza11(g.club_id);
  tu := case when diff > 1 then 1 when diff < -1 then -1 else 0 end;
  -- stipendio
  if q >= 1.995 then p := p + 2; si := array_append(si, 'Lo stipendio è il doppio');
  elsif q >= 1.495 then p := p + 1; si := array_append(si, 'Lo stipendio mi piace');
  else p := p - 1; no := array_append(no, 'Lo stipendio non basta a muovermi'); end if;
  -- età
  if g.eta between 25 and 30 then
    if tu > 0 then p := p + 1; si := array_append(si, 'Sono al massimo e da te posso vincere');
    elsif tu < 0 then p := p - 2; no := array_append(no, 'Sono al massimo: non voglio scendere di livello'); end if;
  elsif g.eta <= 24 then
    if tu < 0 then p := p - 1; no := array_append(no, 'Sono giovane: con te temo di crescere meno');
    else p := p + 1; si := array_append(si, 'Sono giovane: da te posso crescere ancora'); end if;
  elsif q >= 1.995 then p := p + 1; si := array_append(si, 'A fine carriera lo stipendio conta molto'); end if;
  -- la tua squadra rispetto alla sua
  if tu > 0 then p := p + 1; si := array_append(si, 'La tua squadra è più forte');
  elsif tu < 0 then p := p - 1; no := array_append(no, 'La tua squadra è più debole'); end if;
  -- come va il suo club: posizione in classifica contro la forza
  select girone_id, classifica.giocate into gir, giocate from public.classifica where club_id = g.club_id;
  if coalesce(giocate, 0) >= 5 then
    select r.n into pos from (select club_id, row_number() over (order by vinte * 3 + pari desc, gol_fatti - gol_subiti desc, gol_fatti desc, club_id) n
      from public.classifica where girone_id = gir) r where r.club_id = g.club_id;
    select r.n into att from (select club_id, row_number() over (order by public.lm_forza11(club_id) desc, club_id) n
      from public.classifica where girone_id = gir) r where r.club_id = g.club_id;
    if pos >= att + 3 then p := p + 2; si := array_append(si, 'Sono deluso da come va il mio club');
    elsif pos <= 3 or pos <= att - 3 then p := p - 2; no := array_append(no, 'Il mio club va bene, sto bene qui'); end if;
  end if;
  -- spogliatoio
  if g.morale <= 2 then p := p + 2; si := array_append(si, 'Nello spogliatoio ci sono problemi'); end if;
  if p >= 2 then
    return jsonb_build_object('es', 'si', 'punti', p + q / 10, 'si', si, 'no', no, 'msg', 'Vengo.');
  end if;
  return jsonb_build_object('es', 'no', 'si', si, 'no', no,
    'msg', case when p >= 0 and q < 1.995 then 'Per venire devi alzare lo stipendio.' else 'Non vengo.' end);
end $$;
revoke execute on function public.lm_big_risposta(public.giocatori, int, bigint) from public, anon, authenticated;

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
  -- i 2 più forti di ogni squadra del computer: solo pagando la clausola
  if public.lm_rango(g) <= 2 then
    if p_tipo <> 'acquisto' then raise exception 'Non va in prestito: si prende solo con la clausola'; end if;
    if p_subito + p_rate_n * p_rata < public.lm_clausola(g.valore) then raise exception 'La clausola è di %', public.lm_eur(public.lm_clausola(g.valore)); end if;
  end if;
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

create or replace function public.lm_club_risposta(g public.giocatori, p_compra int, p_tipo text, p_subito bigint, p_rate_n int, p_rata bigint) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare rk int := public.lm_rango(g); gioca boolean; undicesimo int; prezzo bigint; val numeric; talento boolean; perche text;
  gap numeric; giovane boolean := g.eta <= 21; riserva boolean; quota numeric; minimo bigint;
begin
  if rk <= 2 and p_tipo = 'acquisto' then   -- clausola: se è pagata tutta il club non può dire di no
    if p_subito + p_rate_n * p_rata >= public.lm_clausola(g.valore) then return jsonb_build_object('ok', true); end if;
    return jsonb_build_object('ok', false, 'msg', 'La clausola è di ' || public.lm_eur(public.lm_clausola(g.valore)) || '.');
  end if;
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

create or replace function public.lm_giocatore_risposta(g public.giocatori, p_compra int, p_mgr uuid, p_tipo text, p_stip bigint) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cat_v int := public.lm_categoria(g.club_id); cat_m int := public.lm_categoria(p_compra); fl_m numeric; dif numeric;
  rk int := public.lm_rango(g); tit boolean; gioca boolean; undicesimo int; rp int; meglio int; n int; mia numeric; vet boolean; basso boolean;
  m numeric; chiede bigint; si text[] := '{}'; no text[] := '{}';
begin
  if public.lm_rango(g) <= 2 then return public.lm_big_risposta(g, p_compra, p_stip); end if;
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

select 'Clausola pronta' as fatto;
