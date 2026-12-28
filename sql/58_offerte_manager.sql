-- 58: offerte tra manager (tutti i tipi di acquisto e di prestito). Si può rieseguire.
create table if not exists public.offerte_mgr (
  id bigserial primary key,
  giocatore_id bigint not null references public.giocatori(id) on delete cascade,
  venditore int not null references public.club(id) on delete cascade, venditore_mgr uuid not null,
  compratore int not null references public.club(id) on delete cascade, manager uuid not null,
  tipo text not null, cifra bigint not null default 0, anticipo bigint not null default 0, rate_n int not null default 0,
  bonus bigint not null default 0, partite int not null default 0, perc int not null default 0, scambio_id bigint,
  riscatto bigint not null default 0, controris bigint not null default 0, stip_perc int not null default 100, stipendio bigint not null default 0,
  stato text not null default 'attesa',   -- attesa | chiesto | fatta | rifiutata | persa | saltata | ritirata | scaduta
  richiesta text, giri int not null default 0, vista_il timestamptz, scade timestamptz not null, nota text,
  creata timestamptz not null default now(), chiusa_il timestamptz,
  stagione int, premio_pagato boolean not null default false, riscatta boolean not null default false,
  finita boolean not null default false, contro_fino timestamptz);
create index if not exists offerte_mgr_g on public.offerte_mgr (giocatore_id) where stato in ('attesa','chiesto');
alter table public.offerte_mgr enable row level security;
revoke all on public.offerte_mgr from anon, authenticated;

create table if not exists public.offm_rivendita (
  giocatore_id bigint primary key references public.giocatori(id) on delete cascade,
  a_club int not null references public.club(id) on delete cascade,
  da_club int not null references public.club(id) on delete cascade, perc int not null);
alter table public.offm_rivendita enable row level security;
revoke all on public.offm_rivendita from anon, authenticated;

alter table public.rate add column if not exists tassa boolean not null default false;

create or replace function public.lm_offm_prestito(p_tipo text) returns boolean language sql immutable as $$
  select p_tipo in ('secco','oneroso','diritto','obbligo','cond','contro') $$;

-- quanto va pagato subito
create or replace function public.lm_offm_oggi(o public.offerte_mgr) returns bigint language sql immutable as $$
  select case when o.tipo = 'rate' then o.anticipo else o.cifra end $$;

-- percentuale sulla rivendita: la paga chi vende, se era stata promessa
create or replace function public.lm_riv(p_giocatore bigint, p_venditore int, p_netto bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare r public.offm_rivendita; q bigint; gn text;
begin
  select * into r from public.offm_rivendita where giocatore_id = p_giocatore;
  if r.giocatore_id is null then return; end if;
  if r.da_club = p_venditore and p_netto > 0 then
    q := p_netto * r.perc / 100;
    select nome || ' ' || cognome into gn from public.giocatori where id = p_giocatore;
    perform public.lm_movimento(p_venditore, 'Percentuale rivendita: ' || gn, -q);
    perform public.lm_movimento(r.a_club, 'Percentuale rivendita: ' || gn, q);
  end if;
  delete from public.offm_rivendita where giocatore_id = p_giocatore;
end $$;

-- il venditore è collegato: 4 minuti, se no 24 ore
create or replace function public.lm_offm_tempo(p_mgr uuid) returns interval
language sql stable security definer set search_path = public as $$
  select case when exists (select 1 from public.manager where id = p_mgr and visto_ora > now() - interval '5 minutes')
    then interval '4 minutes' else interval '24 hours' end $$;

create or replace function public.lm_offm_scadute() returns void
language plpgsql volatile security definer set search_path = public as $$
declare o record;
begin
  for o in update public.offerte_mgr x set stato = 'scaduta', chiusa_il = now(),
             nota = case when x.stato = 'chiesto' then 'Non hai risposto alla richiesta in tempo.' else 'Il venditore non ha risposto in tempo.' end
            where x.stato in ('attesa','chiesto') and x.scade <= now() returning x.* loop
    perform public.lm_posta(o.manager, '⌛', 'Mercato', 'Offerta scaduta: ' || (select nome || ' ' || cognome from public.giocatori where id = o.giocatore_id),
      o.nota || ' I tuoi soldi non sono stati toccati.', 'offm', o.id);
  end loop;
end $$;

-- ---------- fare o cambiare un'offerta ----------
create or replace function public.lm_offm_offri(p_giocatore bigint, p jsonb) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; g public.giocatori; v public.club; F jsonb := public.lm_mercato_fase();
  tester boolean := public.lm_e_tester(); o public.offerte_mgr; old public.offerte_mgr; gn text; nick text; nuova boolean;
begin
  select * into c from public.club where id = cid;
  if c.id is null then raise exception 'Non alleni nessun club'; end if;
  if not (F->>'aperto')::boolean and not tester then raise exception 'Il mercato è chiuso'; end if;
  perform public.lm_offm_scadute();
  select * into g from public.giocatori where id = p_giocatore;
  if g.id is null or g.club_id is null then raise exception 'Giocatore non trovato'; end if;
  if g.club_id = cid then raise exception 'È già tuo'; end if;
  select * into v from public.club where id = g.club_id;
  if v.manager_id is null then raise exception 'Questo club è del computer: usa l''offerta normale'; end if;
  if g.prestito_da is not null then raise exception 'È in prestito: non si può trattare'; end if;
  o.tipo := p->>'tipo';
  if coalesce(o.tipo, '') not in ('acq','rate','bonus','riv','scambio','secco','oneroso','diritto','obbligo','cond','contro') then raise exception 'Tipo di offerta sconosciuto'; end if;
  o.cifra := case when o.tipo = 'secco' then 0 else coalesce((p->>'cifra')::bigint, 0) end;
  o.anticipo := case when o.tipo = 'rate' then coalesce((p->>'anticipo')::bigint, 0) else 0 end;
  o.rate_n := case when o.tipo = 'rate' then coalesce((p->>'rate')::int, 0) else 0 end;
  o.bonus := case when o.tipo = 'bonus' then coalesce((p->>'bonus')::bigint, 0) else 0 end;
  o.partite := case when o.tipo in ('bonus','cond') then coalesce((p->>'partite')::int, 0) else 0 end;
  o.perc := case when o.tipo = 'riv' then coalesce((p->>'perc')::int, 0) else 0 end;
  o.scambio_id := case when o.tipo = 'scambio' then (p->>'mio')::bigint end;
  o.riscatto := case when o.tipo in ('diritto','obbligo','cond','contro') then coalesce((p->>'riscatto')::bigint, 0) else 0 end;
  o.controris := case when o.tipo = 'contro' then coalesce((p->>'controris')::bigint, 0) else 0 end;
  o.stip_perc := case when public.lm_offm_prestito(o.tipo) then coalesce((p->>'stip')::int, 100) else 100 end;
  o.stipendio := case when public.lm_offm_prestito(o.tipo) then 0 else coalesce((p->>'stipendio')::bigint, 0) end;
  if least(o.cifra, o.anticipo, o.bonus, o.riscatto, o.controris, o.stipendio) < 0
     or greatest(o.cifra, o.bonus, o.riscatto, o.controris) > 2000000000 or o.stipendio > 200000000 then raise exception 'Cifre non valide'; end if;
  if o.tipo in ('acq','rate','bonus','riv','oneroso') and o.cifra <= 0 then raise exception 'Scrivi la cifra'; end if;
  if o.tipo = 'rate' and (o.rate_n not between 1 and 12 or o.anticipo < o.cifra * 0.3 or o.anticipo >= o.cifra) then raise exception 'Subito almeno il 30%%, il resto in rate (massimo 12)'; end if;
  if o.tipo = 'bonus' and (o.bonus <= 0 or o.partite not between 1 and 38) then raise exception 'Scrivi bonus e partite'; end if;
  if o.tipo = 'cond' and o.partite not between 1 and 38 then raise exception 'Scrivi il numero di partite'; end if;
  if o.tipo = 'riv' and o.perc not between 1 and 50 then raise exception 'Percentuale non valida'; end if;
  if o.tipo in ('diritto','obbligo','cond','contro') and o.riscatto <= 0 then raise exception 'Scrivi la cifra del riscatto'; end if;
  if o.tipo = 'contro' and o.controris <= o.riscatto then raise exception 'Il controriscatto deve essere più alto del riscatto'; end if;
  if o.stip_perc not in (0, 50, 100) then raise exception 'Quota stipendio non valida'; end if;
  if not public.lm_offm_prestito(o.tipo) and o.stipendio <= 0 then raise exception 'Scrivi lo stipendio che offri al giocatore'; end if;
  if o.tipo = 'scambio' and not exists (select 1 from public.giocatori where id = o.scambio_id and club_id = cid and prestito_da is null) then
    raise exception 'Scegli un tuo giocatore da dare in cambio'; end if;
  if c.soldi < public.lm_offm_oggi(o) then raise exception 'Non hai abbastanza soldi per la parte subito'; end if;
  if not tester and public.lm_pieno(cid, g.eta) and not (o.tipo = 'scambio' and (select eta from public.giocatori where id = o.scambio_id) >= 23) then
    raise exception 'Hai già 25 giocatori da 23 anni in su'; end if;

  select * into old from public.offerte_mgr where giocatore_id = g.id and compratore = cid and stato in ('attesa','chiesto') for update;
  nuova := old.id is null;
  if not nuova then
    update public.offerte_mgr set stato = 'ritirata', chiusa_il = now(), nota = 'Cambiata con una nuova offerta' where id = old.id;
  end if;
  insert into public.offerte_mgr (giocatore_id, venditore, venditore_mgr, compratore, manager, tipo, cifra, anticipo, rate_n, bonus, partite, perc, scambio_id, riscatto, controris, stip_perc, stipendio, giri, scade)
    values (g.id, v.id, v.manager_id, cid, auth.uid(), o.tipo, o.cifra, o.anticipo, o.rate_n, o.bonus, o.partite, o.perc, o.scambio_id, o.riscatto, o.controris, o.stip_perc, o.stipendio,
      coalesce(old.giri, 0), now() + public.lm_offm_tempo(v.manager_id)) returning * into o;
  gn := g.nome || ' ' || g.cognome;
  select m.nick into nick from public.manager m where m.id = auth.uid();
  perform public.lm_posta(v.manager_id, '📬', nick || ' · ' || c.nome, case when nuova then 'Offerta per ' else 'Offerta cambiata per ' end || gn,
    'Rispondi in Mercato → Vendi. Hai ' || case when o.scade - now() < interval '1 hour' then '4 minuti.' else '24 ore.' end, 'offm', o.id);
  return jsonb_build_object('id', o.id, 'scade', o.scade,
    'avviso', case when not (F->>'aperto')::boolean then 'Fatto (sei un tester). Agli altri ora non sarebbe permesso: il mercato è chiuso.' end);
end $$;

create or replace function public.lm_offm_ritira(p_id bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  update public.offerte_mgr set stato = 'ritirata', chiusa_il = now() where id = p_id and manager = auth.uid() and stato in ('attesa','chiesto');
  if not found then raise exception 'Offerta non più aperta'; end if;
end $$;

create or replace function public.lm_offm_viste() returns void
language sql volatile security definer set search_path = public as $$
  update public.offerte_mgr set vista_il = now() where venditore_mgr = auth.uid() and stato = 'attesa' and vista_il is null $$;

-- ---------- l'affare: soldi, giocatore, avvisi ----------
create or replace function public.lm_offm_esegui(p_id bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare o public.offerte_mgr; g public.giocatori; s public.giocatori; gn text; cn text; vn text; oggi bigint; netto bigint; st int := public.lm_stagione_n(); x record;
begin
  select * into o from public.offerte_mgr where id = p_id;
  select * into g from public.giocatori where id = o.giocatore_id;
  gn := g.nome || ' ' || g.cognome;
  select nome into cn from public.club where id = o.compratore; select nome into vn from public.club where id = o.venditore;
  oggi := public.lm_offm_oggi(o); netto := oggi * 9 / 10;
  if oggi > 0 then
    perform public.lm_movimento(o.compratore, case when public.lm_offm_prestito(o.tipo) then 'Prestito: ' else 'Acquisto: ' end || gn, -oggi);
    perform public.lm_movimento(o.venditore, 'Cessione: ' || gn || ' (tassa 10%)', netto);
  end if;
  perform public.lm_riv(g.id, o.venditore, case when public.lm_offm_prestito(o.tipo) then 0 else netto end);
  if o.tipo = 'rate' then
    insert into public.rate (da_club, a_club, rata, restanti, voce, tassa) values (o.compratore, o.venditore, (o.cifra - o.anticipo) / o.rate_n, o.rate_n, 'Rata: ' || gn, true);
  end if;
  if public.lm_offm_prestito(o.tipo) then
    update public.giocatori set club_id = o.compratore, prestito_da = o.venditore, prestito_stagione = st, lista_prezzo = null, lista_dal = null,
      contratto_fino = greatest(contratto_fino, st + 1) where id = g.id;
  else
    update public.giocatori set club_id = o.compratore, lista_prezzo = null, lista_dal = null,
      stipendio = greatest(10, round(o.stipendio / 38.0))::int, contratto_fino = greatest(contratto_fino, st + 1) where id = g.id;
  end if;
  if o.tipo = 'riv' then
    insert into public.offm_rivendita values (g.id, o.venditore, o.compratore, o.perc)
      on conflict (giocatore_id) do update set a_club = excluded.a_club, da_club = excluded.da_club, perc = excluded.perc;
  end if;
  if o.tipo = 'scambio' then
    select * into s from public.giocatori where id = o.scambio_id;
    perform public.lm_riv(s.id, o.compratore, 0);
    update public.giocatori set club_id = o.venditore, lista_prezzo = null, lista_dal = null, contratto_fino = greatest(contratto_fino, st + 1) where id = s.id;
    for x in update public.offerte_mgr set stato = 'persa', chiusa_il = now(), nota = 'Il giocatore ha cambiato squadra'
              where stato in ('attesa','chiesto') and (giocatore_id = s.id or scambio_id = s.id) and id <> o.id returning manager, id loop
      perform public.lm_posta(x.manager, '📉', 'Mercato', 'Offerta chiusa: ' || s.nome || ' ' || s.cognome, 'Il giocatore ha cambiato squadra.', 'offm', x.id);
    end loop;
  end if;
  update public.offerte_mgr set stato = 'fatta', chiusa_il = now(), stagione = st, finita = not public.lm_offm_prestito(o.tipo) and o.tipo <> 'bonus' where id = o.id;
  update public.offerte_cpu set stato = 'ritirata', nota = 'Il giocatore ha cambiato squadra' where giocatore_id = g.id and stato in ('attesa','controfferta');
  for x in update public.offerte_mgr set stato = 'persa', chiusa_il = now(), nota = 'È andato al ' || cn
            where stato in ('attesa','chiesto') and id <> o.id and (giocatore_id = g.id or scambio_id = g.id) returning manager, id loop
    perform public.lm_posta(x.manager, '📉', vn, 'Hai perso ' || gn, 'È andato al ' || cn || '. I tuoi soldi non sono stati toccati.', 'offm', x.id);
  end loop;
  perform public.lm_posta(o.manager, '🤝', vn, 'Affare fatto: ' || gn, gn || ' è nella tua rosa' || case when public.lm_offm_prestito(o.tipo) then ' in prestito fino a fine stagione' else '' end || '. Gioca dalla prossima partita.', 'offm', o.id);
  perform public.lm_posta(o.venditore_mgr, '🤝', cn, 'Affare fatto: ' || gn, gn || ' passa al ' || cn || case when netto > 0 then '. Ti arrivano ' || public.lm_eur(netto) || ' (tassa 10%).' else '.' end, 'offm', o.id);
end $$;

-- ---------- il venditore risponde: accetta | rifiuta | chiedi ----------
create or replace function public.lm_offm_rispondi(p_id bigint, p_azione text, p_testo text default null) returns text
language plpgsql volatile security definer set search_path = public as $$
declare o public.offerte_mgr; g public.giocatori; s public.giocatori; y jsonb; gn text; vn text; why text; prova boolean;
begin
  perform public.lm_offm_scadute();
  select * into o from public.offerte_mgr where id = p_id and venditore_mgr = auth.uid();
  if o.id is null then raise exception 'Offerta non trovata'; end if;
  perform pg_advisory_xact_lock(o.giocatore_id);
  select * into o from public.offerte_mgr where id = p_id for update;
  if o.stato <> 'attesa' then raise exception 'Offerta non più aperta'; end if;
  select * into g from public.giocatori where id = o.giocatore_id for update;
  gn := g.nome || ' ' || g.cognome; select nome into vn from public.club where id = o.venditore;
  if p_azione = 'rifiuta' then
    update public.offerte_mgr set stato = 'rifiutata', chiusa_il = now(), vista_il = coalesce(vista_il, now()), nota = 'Il venditore ha detto no' where id = o.id;
    perform public.lm_posta(o.manager, '❌', vn, 'Rifiutata: ' || gn, 'Il ' || vn || ' ha detto no. I tuoi soldi non sono stati toccati.', 'offm', o.id);
    return 'Offerta rifiutata';
  end if;
  if p_azione = 'chiedi' then
    if o.giri >= 2 then raise exception 'Hai già chiesto di più due volte'; end if;
    why := left(public.lm_pulisci(trim(coalesce(p_testo, ''))), 200);
    if why = '' then raise exception 'Scrivi cosa vuoi'; end if;
    update public.offerte_mgr set stato = 'chiesto', richiesta = why, giri = giri + 1, vista_il = coalesce(vista_il, now()), scade = now() + public.lm_offm_tempo(o.manager) where id = o.id;
    perform public.lm_posta(o.manager, '💬', vn, 'Chiede di più per ' || gn, '«' || why || '». Cambia l''offerta in Mercato → Le mie.', 'offm', o.id);
    return 'Richiesta mandata';
  end if;
  if p_azione <> 'accetta' then raise exception 'Azione sconosciuta'; end if;
  if g.club_id <> o.venditore or g.prestito_da is not null or (select manager_id from public.club where id = o.venditore) is distinct from o.venditore_mgr
     or (select manager_id from public.club where id = o.compratore) is distinct from o.manager then
    raise exception 'L''offerta non è più valida'; end if;
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and (o.venditore in (p.casa, p.trasferta) or o.compratore in (p.casa, p.trasferta))) then
    raise exception 'Aspettate la fine delle partite in corso'; end if;
  if o.tipo <> 'scambio' and (select count(*) from public.giocatori where club_id = o.venditore) <= 16 then raise exception 'Non puoi scendere sotto 16 giocatori'; end if;
  if (select soldi from public.club where id = o.compratore) < public.lm_offm_oggi(o) then raise exception 'Chi compra non ha più i soldi: rifiuta l''offerta'; end if;
  select coalesce(m.tester or m.admin, false) into prova from public.manager m where m.id = o.manager;
  if o.tipo = 'scambio' then
    select * into s from public.giocatori where id = o.scambio_id;
    if s.id is null or s.club_id <> o.compratore or s.prestito_da is not null then raise exception 'Il giocatore offerto in cambio non c''è più'; end if;
  end if;
  if not prova and public.lm_pieno(o.compratore, g.eta) and not (o.tipo = 'scambio' and s.eta >= 23) then raise exception 'La rosa di chi compra è piena'; end if;
  -- ora decide il giocatore (e, nello scambio, anche quello dato in cambio)
  y := public.lm_giocatore_risposta(g, o.compratore, o.manager, case when public.lm_offm_prestito(o.tipo) then 'prestito' else 'acquisto' end, o.stipendio);
  if y->>'es' = 'si' and o.tipo = 'scambio' then
    y := public.lm_giocatore_risposta(s, o.venditore, o.venditore_mgr, 'acquisto', s.stipendio * 38 * 2);
    if y->>'es' <> 'si' then why := s.nome || ' ' || s.cognome || ' non vuole andare: «' || (y->>'msg') || '»'; end if;
  elsif y->>'es' <> 'si' then why := gn || ' non viene: «' || (y->>'msg') || '»';
  end if;
  if why is not null then
    update public.offerte_mgr set stato = 'saltata', chiusa_il = now(), vista_il = coalesce(vista_il, now()), nota = why where id = o.id;
    perform public.lm_posta(o.manager, '💔', gn, 'Trattativa saltata: ' || gn, why, 'offm', o.id);
    perform public.lm_posta(o.venditore_mgr, '💔', gn, 'Trattativa saltata: ' || gn, why, 'offm', o.id);
    return why;
  end if;
  update public.offerte_mgr set vista_il = coalesce(vista_il, now()) where id = o.id;
  perform public.lm_offm_esegui(o.id);
  return 'Affare fatto!';
end $$;

-- ---------- riscatto e controriscatto ----------
create or replace function public.lm_offm_riscatta(p_id bigint, p_si boolean) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  update public.offerte_mgr set riscatta = coalesce(p_si, false)
   where id = p_id and manager = auth.uid() and stato = 'fatta' and not finita and tipo in ('diritto','contro');
  if not found then raise exception 'Non si può più decidere'; end if;
end $$;

create or replace function public.lm_offm_ricompra(p_id bigint) returns text
language plpgsql volatile security definer set search_path = public as $$
declare o public.offerte_mgr; g public.giocatori; gn text;
begin
  select * into o from public.offerte_mgr where id = p_id and venditore_mgr = auth.uid() for update;
  if o.id is null or o.contro_fino is null or o.contro_fino < now() then raise exception 'Il tempo per ricomprarlo è finito'; end if;
  select * into g from public.giocatori where id = o.giocatore_id for update;
  if g.club_id is distinct from o.compratore or g.prestito_da is not null then raise exception 'Il giocatore non è più lì'; end if;
  if (select manager_id from public.club where id = o.venditore) is distinct from auth.uid() then raise exception 'Non alleni più quel club'; end if;
  if (select soldi from public.club where id = o.venditore) < o.controris then raise exception 'Non hai abbastanza soldi'; end if;
  gn := g.nome || ' ' || g.cognome;
  perform public.lm_movimento(o.venditore, 'Controriscatto: ' || gn, -o.controris);
  perform public.lm_movimento(o.compratore, 'Controriscatto: ' || gn || ' (tassa 10%)', o.controris * 9 / 10);
  update public.giocatori set club_id = o.venditore, lista_prezzo = null, lista_dal = null where id = g.id;
  update public.offerte_mgr set contro_fino = null where id = o.id;
  perform public.lm_posta(o.manager, '↩️', 'Mercato', 'Ricomprato: ' || gn, 'Il vecchio club ha pagato il controriscatto di ' || public.lm_eur(o.controris) || '.', 'offm', o.id);
  return 'È di nuovo tuo';
end $$;

-- ogni giorno: bonus e, a stagione finita, i riscatti
create or replace function public.lm_offm_giorno() returns void
language plpgsql volatile security definer set search_path = public as $$
declare o public.offerte_mgr; g public.giocatori; gn text; n int; compra boolean; st int := public.lm_stagione_n();
begin
  for o in select * from public.offerte_mgr where stato = 'fatta' and not finita loop
    select * into g from public.giocatori where id = o.giocatore_id;
    gn := g.nome || ' ' || g.cognome;
    select count(*) into n from public.tabellino t join public.partite p on p.id = t.partita_id
      where t.giocatore_id = o.giocatore_id and t.club_id = o.compratore and p.inizio >= o.chiusa_il and not coalesce(p.amichevole, false);
    if o.tipo = 'bonus' then
      if n >= o.partite then
        perform public.lm_movimento(o.compratore, 'Bonus: ' || gn, -o.bonus);
        perform public.lm_movimento(o.venditore, 'Bonus: ' || gn || ' (tassa 10%)', o.bonus * 9 / 10);
        update public.offerte_mgr set premio_pagato = true, finita = true where id = o.id;
      elsif g.club_id is distinct from o.compratore then update public.offerte_mgr set finita = true where id = o.id;
      end if;
      continue;
    end if;
    if st <= o.stagione then continue; end if;
    update public.offerte_mgr set finita = true where id = o.id;
    if g.club_id is distinct from o.compratore or g.prestito_da is distinct from o.venditore then continue; end if;
    compra := o.tipo = 'obbligo' or (o.tipo = 'cond' and n >= o.partite) or (o.tipo in ('diritto','contro') and o.riscatta);
    if compra and o.tipo in ('diritto','contro') and (select soldi from public.club where id = o.compratore) < o.riscatto then
      compra := false;
      perform public.lm_posta(o.manager, '❌', 'Mercato', 'Riscatto non riuscito: ' || gn, 'Non avevi i soldi: il giocatore torna al suo club.', 'offm', o.id);
    end if;
    if not compra then continue; end if;   -- torna al suo club con il rientro dei prestiti
    perform public.lm_movimento(o.compratore, 'Riscatto: ' || gn, -o.riscatto);
    perform public.lm_movimento(o.venditore, 'Riscatto: ' || gn || ' (tassa 10%)', o.riscatto * 9 / 10);
    update public.giocatori set prestito_da = null, prestito_stagione = null, contratto_fino = greatest(contratto_fino, st + 1) where id = g.id;
    if o.tipo = 'contro' then update public.offerte_mgr set contro_fino = now() + interval '7 days' where id = o.id;
      perform public.lm_posta(o.venditore_mgr, '↩️', 'Mercato', 'Puoi ricomprare ' || gn, 'Hai 7 giorni: ' || public.lm_eur(o.controris) || '. Vai in Mercato → Vendi.', 'offm', o.id);
    end if;
    perform public.lm_posta(o.manager, '🤝', 'Mercato', 'Riscattato: ' || gn, gn || ' è tuo: ' || public.lm_eur(o.riscatto) || '.', 'offm', o.id);
  end loop;
end $$;

create or replace function public.lm_mercato_giorno() returns void
language plpgsql volatile security definer set search_path = public as $$
declare r record;
begin
  for r in select * from public.rate loop
    perform public.lm_movimento(r.da_club, r.voce, -r.rata);
    perform public.lm_movimento(r.a_club, r.voce, case when r.tassa then r.rata * 9 / 10 else r.rata end);
    if r.restanti <= 1 then delete from public.rate where id = r.id; else update public.rate set restanti = restanti - 1 where id = r.id; end if;
  end loop;
  perform public.lm_offm_giorno();
  update public.giocatori set club_id = prestito_da, prestito_da = null, prestito_stagione = null
   where prestito_da is not null and prestito_stagione < public.lm_stagione_n();
  perform public.lm_svincolati_rifornisci();
end $$;

create or replace function public.lm_mercato_sveglia() returns void
language plpgsql volatile security definer set search_path = public as $$
declare x record;
begin
  perform public.lm_offm_scadute();
  for x in select distinct giocatore_id from public.trattative where stato = 'attesa' and risposta_il <= now() order by 1 loop
    perform public.lm_trattative_decidi(x.giocatore_id);
  end loop;
end $$;

-- stipendi con la quota dei prestiti
create or replace function public.lm_monte_stipendi(p_club int) returns bigint
language sql stable security definer set search_path = public as $$
  select (coalesce((select sum(stipendio) from public.giocatori where club_id = p_club), 0)
    - coalesce((select sum(g.stipendio * (100 - o.stip_perc) / 100) from public.offerte_mgr o join public.giocatori g on g.id = o.giocatore_id
        where o.stato = 'fatta' and not o.finita and o.compratore = p_club and g.club_id = p_club and g.prestito_da = o.venditore), 0)
    + coalesce((select sum(g.stipendio * (100 - o.stip_perc) / 100) from public.offerte_mgr o join public.giocatori g on g.id = o.giocatore_id
        where o.stato = 'fatta' and not o.finita and o.venditore = p_club and g.club_id = o.compratore and g.prestito_da = p_club), 0))::bigint $$;

do $$
declare d text; a text;
begin
  for a in select unnest(array['public.lm_incassi(bigint)', 'public.lm_mio_club_info()']) loop
    d := pg_get_functiondef(to_regprocedure(a));
    if d is null then raise exception 'Funzione % non trovata', a; end if;
    d := regexp_replace(d, 'select coalesce\(sum\(stipendio\), 0\) into (tot|stip) from public\.giocatori where club_id = cid;', '\1 := public.lm_monte_stipendi(cid);');
    if d not like '%lm_monte_stipendi%' then raise exception 'Stipendi non trovati in %', a; end if;
    execute d;
  end loop;
  -- la percentuale sulla rivendita vale anche se si vende a un club del computer
  d := pg_get_functiondef('public.lm_offerta_cpu_esegui(bigint, bigint)'::regprocedure);
  if d not like '%lm_riv(%' then
    d := replace(d, $a$' (tassa 10%)', netto);$a$, $b$' (tassa 10%)', netto);
  perform public.lm_riv(g.id, o.venditore, netto);$b$);
    if d not like '%lm_riv(%' then raise exception 'Vendita al computer non trovata'; end if;
    execute d;
  end if;
end $$;

-- ---------- per il telefono ----------
create or replace function public.lm_offm_json(o public.offerte_mgr) returns jsonb
language sql stable security definer set search_path = public as $$
  select to_jsonb(o) - 'venditore_mgr' - 'manager' || jsonb_build_object(
    'mio', o.manager = auth.uid(), 'per_me', o.venditore_mgr = auth.uid(),
    'vista', case when o.manager = auth.uid() or o.venditore_mgr = auth.uid() then o.vista_il end, 'vista_il', null,
    'nick', (select nick from public.manager where id = o.manager), 'nick_v', (select nick from public.manager where id = o.venditore_mgr),
    'club', (select nome from public.club where id = o.compratore), 'club_v', (select nome from public.club where id = o.venditore),
    'g', (select jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta, 'gen', g.gen, 'stelle', g.stelle, 'valore', g.valore, 'stipendio', g.stipendio) from public.giocatori g where g.id = o.giocatore_id),
    'cambio', (select nome || ' ' || cognome || ' (' || ruolo || ')' from public.giocatori where id = o.scambio_id)) $$;

create or replace function public.lm_offm_lista() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('ora', now(),
    'aperte', coalesce((select jsonb_agg(public.lm_offm_json(o) order by o.creata desc) from public.offerte_mgr o where o.stato in ('attesa','chiesto') and o.scade > now()), '[]'::jsonb),
    'mie', coalesce((select jsonb_agg(public.lm_offm_json(o) order by o.creata desc) from public.offerte_mgr o
        where (o.manager = auth.uid() or o.venditore_mgr = auth.uid()) and o.stato not in ('attesa','chiesto')
          and not (o.stato = 'ritirata' and o.nota = 'Cambiata con una nuova offerta')
          and (o.chiusa_il > now() - interval '7 days' or (o.stato = 'fatta' and not o.finita) or o.contro_fino > now())), '[]'::jsonb)) $$;

create or replace function public.lm_mercato_vivo() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
begin
  if public.lm_mio_club() is null then return jsonb_build_object('ora', now(), 'aste', '[]'::jsonb); end if;
  perform public.lm_mercato_sveglia();
  return jsonb_build_object('ora', now(), 'aste', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'scade', a.scade, 'mio', a.mio) order by a.scade)
    from (select giocatore_id, max(risposta_il) scade, bool_or(manager = auth.uid()) mio from public.trattative where stato = 'attesa' group by 1) a
    join public.giocatori g on g.id = a.giocatore_id), '[]'::jsonb),
    'per_me', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'cognome', g.cognome, 'scade', o.scade) order by o.scade)
      from public.offerte_mgr o join public.giocatori g on g.id = o.giocatore_id where o.venditore_mgr = auth.uid() and o.stato = 'attesa'), '[]'::jsonb));
end $$;

revoke all on function public.lm_offm_prestito(text), public.lm_offm_oggi(public.offerte_mgr), public.lm_riv(bigint, int, bigint), public.lm_offm_tempo(uuid),
  public.lm_offm_scadute(), public.lm_offm_esegui(bigint), public.lm_offm_giorno(), public.lm_mercato_giorno(), public.lm_mercato_sveglia(),
  public.lm_monte_stipendi(int), public.lm_offm_json(public.offerte_mgr) from public, anon, authenticated;
revoke all on function public.lm_offm_offri(bigint, jsonb), public.lm_offm_ritira(bigint), public.lm_offm_viste(), public.lm_offm_rispondi(bigint, text, text),
  public.lm_offm_riscatta(bigint, boolean), public.lm_offm_ricompra(bigint), public.lm_offm_lista(), public.lm_mercato_vivo() from public, anon;
grant execute on function public.lm_offm_offri(bigint, jsonb), public.lm_offm_ritira(bigint), public.lm_offm_viste(), public.lm_offm_rispondi(bigint, text, text),
  public.lm_offm_riscatta(bigint, boolean), public.lm_offm_ricompra(bigint), public.lm_offm_lista(), public.lm_mercato_vivo() to authenticated;

select 'Offerte tra manager pronte' as risultato;
