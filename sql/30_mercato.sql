-- ============================================================
-- Passo 14 (piano manageriale 3a): MERCATO VERO
-- Fasi del mercato, svincolati, trattative con i club del computer (acquisto con subito + rate, prestito),
-- più manager sullo stesso giocatore (vince l'offerta migliore alla scadenza), contratto con il giocatore.
-- Le trattative in corso sono visibili a tutti (giocatore, club, manager, scadenza e cifre di ogni offerta).
-- Regola tester: per tester e admin il mercato è sempre aperto e la risposta arriva in 1 minuto;
-- i costi in Talenti restano veri.
-- ============================================================

-- ---------- tabelle ----------
create table if not exists public.svincolati (
  giocatore_id bigint primary key references public.giocatori(id) on delete cascade,
  paese text not null, livello int not null, fino timestamptz not null
);
alter table public.svincolati enable row level security;
drop policy if exists "svincolati letti" on public.svincolati;
create policy "svincolati letti" on public.svincolati for select using (true);
grant select on public.svincolati to anon, authenticated;

create table if not exists public.trattative (
  id bigserial primary key,
  giocatore_id bigint not null references public.giocatori(id) on delete cascade,
  venditore int not null references public.club(id) on delete cascade,
  compratore int not null references public.club(id) on delete cascade,
  manager uuid not null references public.manager(id) on delete cascade,
  tipo text not null check (tipo in ('acquisto','prestito')),
  subito bigint not null default 0, rate_n int not null default 0, rata bigint not null default 0,
  valore_off bigint not null default 0,
  stato text not null default 'attesa',   -- attesa|controfferta|accettata|fatta|rifiutata|persa|ritirata|scaduta|saltata
  richiesta bigint, giri int not null default 0, migliorata boolean not null default false,
  risposta_il timestamptz, scade timestamptz, stip_richiesto int, tentativi int not null default 0,
  nota text, creata timestamptz not null default now()
);
create index if not exists trattative_g on public.trattative (giocatore_id, stato);
create index if not exists trattative_m on public.trattative (manager, creata desc);
alter table public.trattative enable row level security;
drop policy if exists "trattative mie" on public.trattative;
create policy "trattative mie" on public.trattative for select using (manager = auth.uid());
grant select on public.trattative to authenticated;

create table if not exists public.offesi (
  venditore int not null references public.club(id) on delete cascade,
  compratore int not null references public.club(id) on delete cascade,
  fino timestamptz not null, primary key (venditore, compratore)
);
alter table public.offesi enable row level security;

create table if not exists public.rate (
  id bigserial primary key,
  da_club int not null references public.club(id) on delete cascade,
  a_club int not null references public.club(id) on delete cascade,
  rata bigint not null, restanti int not null, voce text not null
);
alter table public.rate enable row level security;
drop policy if exists "rate mie" on public.rate;
create policy "rate mie" on public.rate for select using (da_club = public.lm_mio_club());
grant select on public.rate to authenticated;

alter table public.giocatori add column if not exists prestito_da int references public.club(id) on delete set null;
alter table public.giocatori add column if not exists prestito_stagione int;
alter table public.manager add column if not exists subito_giorno date;
alter table public.manager add column if not exists subito_n int not null default 0;

-- ---------- fasi del mercato ----------
-- g = giornate di campionato già iniziate nella stagione attiva
-- 0-3: aperto (pre-stagione ed estivo) · 4-11: chiuso · 12-14: aperto (invernale) · 15+: chiuso fino alla prossima stagione
create or replace function public.lm_giornata_ora(n int) returns timestamptz
language sql stable security definer set search_path = public as $$
  select min(p.inizio) from public.partite p join public.stagioni s on s.id = p.stagione_id and s.stato = 'attiva'
   where p.giornata = n and p.coppa_id is null and p.torneo_id is null and not p.amichevole $$;

create or replace function public.lm_mercato_fase() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare g int;
begin
  select count(distinct p.giornata) into g from public.partite p join public.stagioni s on s.id = p.stagione_id and s.stato = 'attiva'
   where p.giornata is not null and p.coppa_id is null and p.torneo_id is null and not p.amichevole and p.inizio <= now();
  g := coalesce(g, 0);
  if g <= 3 then return jsonb_build_object('aperto', true, 'fase', case when g = 0 then 'Pre-stagione' else 'Mercato estivo' end, 'g', g, 'fino', public.lm_giornata_ora(4));
  elsif g <= 11 then return jsonb_build_object('aperto', false, 'fase', 'Campionato', 'g', g, 'apre', public.lm_giornata_ora(12));
  elsif g <= 14 then return jsonb_build_object('aperto', true, 'fase', 'Mercato invernale', 'g', g, 'fino', public.lm_giornata_ora(15));
  else return jsonb_build_object('aperto', false, 'fase', 'Fine stagione', 'g', g, 'apre', null); end if;
end $$;

create or replace function public.lm_e_tester() returns boolean
language sql stable security definer set search_path = public as $$ select coalesce((select tester or admin from public.manager where id = auth.uid()), false) $$;

-- ---------- prezzi ----------
create or replace function public.lm_rango(g public.giocatori) returns int
language sql stable security definer set search_path = public as $$
  select (select count(*) from public.giocatori x where x.club_id = g.club_id and (x.gen > g.gen or (x.gen = g.gen and x.id < g.id))) + 1 $$;

create or replace function public.lm_prezzo_cpu(g public.giocatori) returns bigint
language sql stable security definer set search_path = public as $$
  select (round(g.valore
    * case when public.lm_rango(g) <= 5 then 1.3 when public.lm_rango(g) <= 11 then 1.1 else 0.9 end
    * case when g.eta <= 23 then 1.15 when g.eta >= 31 then 0.85 else 1 end
    * case when g.contratto_fino <= public.lm_stagione_n() then 0.8 else 1 end / 10000) * 10000)::bigint $$;

create or replace function public.lm_val_offerta(subito bigint, n int, rata bigint) returns bigint
language sql immutable as $$ select (subito + round(n * rata * 0.9))::bigint $$;

create or replace function public.lm_livello(p_club int) returns int
language sql stable security definer set search_path = public as $$
  select ca.livello from public.club c join public.gironi gi on gi.id = c.girone_id join public.categorie ca on ca.id = gi.categoria_id where c.id = p_club $$;

-- ---------- svincolati ----------
create or replace function public.lm_svincolati_rifornisci() returns int
language plpgsql volatile security definer set search_path = public as $$
declare ca record; n int; k int := 0; gid bigint;
begin
  delete from public.giocatori where id in (select giocatore_id from public.svincolati where fino < now()) and club_id is null;
  for ca in select * from public.categorie loop
    select count(*) into n from public.svincolati where paese = ca.paese and livello = ca.livello;
    while n < 4 loop
      gid := public.lm_crea_giocatore(null, public.lm_naz_giocatore(ca.paese, ca.livello),
        public.lm_pick(array['POR','DC','DC','TD','TS','CDC','CC','CC','COC','ED','ES','AD','AS','ATT','ATT']), ca.gen_min, greatest(ca.gen_min, ca.gen_max - 3));
      update public.giocatori set eta = public.lm_rnd(22, 33), offerta_per = null where id = gid;
      update public.giocatori set valore = public.lm_valore(gen, eta) where id = gid;
      insert into public.svincolati values (gid, ca.paese, ca.livello, now() + make_interval(days => public.lm_rnd(4, 9)));
      n := n + 1; k := k + 1;
    end loop;
  end loop;
  return k;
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
  if public.lm_posti(cid) >= 25 then raise exception 'Rosa piena: hai già 25 giocatori'; end if;
  if g.stelle > public.lm_max_stelle(cid) then raise exception 'Troppo forte per la tua categoria: al massimo % stelle', public.lm_max_stelle(cid); end if;
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and cid in (p.casa, p.trasferta)) then raise exception 'Aspetta la fine della tua partita'; end if;
  st := round(public.lm_stipendio(g.gen) * 1.1 / 10) * 10;
  update public.giocatori set club_id = cid, stipendio = st, contratto_fino = public.lm_stagione_n() + p_anni - 1, fiato = 100 where id = g.id;
  delete from public.svincolati where giocatore_id = g.id;
  perform public.lm_posta(auth.uid(), '✍️', 'Segreteria', 'Firmato: ' || g.nome || ' ' || g.cognome,
    'Lo svincolato ' || g.nome || ' ' || g.cognome || ' (' || g.ruolo || ') è nella tua rosa. Stipendio a giornata ' || public.lm_eur(st) || ', contratto per ' || p_anni || ' stagion' || case when p_anni = 1 then 'e' else 'i' end || '.', 'mercato');
  return 'Firmato!';
end $$;

-- ---------- trattative con i club del computer ----------
create or replace function public.lm_offerta(p_giocatore bigint, p_tipo text, p_subito bigint, p_rate_n int default 0, p_rata bigint default 0) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; g public.giocatori; v public.club; F jsonb := public.lm_mercato_fase(); val bigint; ris timestamptz; conc int; tid bigint; avviso text;
begin
  select * into c from public.club where id = cid;
  if c.id is null then raise exception 'Non alleni nessun club'; end if;
  if p_tipo not in ('acquisto','prestito') then raise exception 'Tipo di offerta sconosciuto'; end if;
  if not (F->>'aperto')::boolean then
    if public.lm_e_tester() then avviso := 'Fatto (sei un tester). Agli altri ora non sarebbe permesso: il mercato è chiuso' || coalesce(' fino al ' || to_char((F->>'apre')::timestamptz at time zone 'Europe/Rome', 'DD/MM HH24:MI'), '') || '.';
    else raise exception 'Il mercato è chiuso%', coalesce(': riapre il ' || to_char((F->>'apre')::timestamptz at time zone 'Europe/Rome', 'DD/MM HH24:MI'), ' fino alla prossima stagione'); end if;
  end if;
  select * into g from public.giocatori where id = p_giocatore;
  if g.id is null or g.club_id is null then raise exception 'Giocatore non trovato'; end if;
  if g.club_id = cid then raise exception 'È già tuo'; end if;
  select * into v from public.club where id = g.club_id;
  if v.manager_id is not null then raise exception 'Questo club ha un manager vero: proponigli uno scambio'; end if;
  if g.prestito_da is not null then raise exception 'È già in prestito: non si può trattare'; end if;
  if public.lm_rango(g) <= 2 then raise exception 'Non è in vendita: è uno dei 2 migliori della squadra'; end if;
  if (select count(*) from public.giocatori where club_id = v.id) <= 16 then raise exception 'Il club ha la rosa corta: non vende'; end if;
  if exists (select 1 from public.offesi where venditore = v.id and compratore = cid and fino > now()) then
    raise exception 'Il club è offeso per un''offerta troppo bassa: riprova dal %', (select to_char(fino at time zone 'Europe/Rome', 'DD/MM HH24:MI') from public.offesi where venditore = v.id and compratore = cid); end if;
  if public.lm_posti(cid) >= 25 then raise exception 'Rosa piena: hai già 25 giocatori'; end if;
  if g.stelle > public.lm_max_stelle(cid) then raise exception 'Troppo forte per la tua categoria: al massimo % stelle', public.lm_max_stelle(cid); end if;
  if exists (select 1 from public.trattative where giocatore_id = g.id and compratore = cid and stato in ('attesa','controfferta','accettata')) then raise exception 'Hai già un''offerta per lui: guardala in «Le mie trattative»'; end if;
  if p_subito < 0 or p_rata < 0 or p_rate_n not between 0 and 12 then raise exception 'Cifre non valide'; end if;
  if p_tipo = 'prestito' then p_rate_n := 0; p_rata := 0; end if;
  val := public.lm_val_offerta(p_subito, p_rate_n, p_rata);
  if val <= 0 and p_tipo = 'acquisto' then raise exception 'Offri qualcosa'; end if;
  if p_tipo = 'acquisto' and p_rate_n > 0 and p_subito < val * 0.3 then raise exception 'Almeno il 30%% va pagato subito'; end if;
  if c.soldi < p_subito then raise exception 'Non hai abbastanza soldi per la parte subito'; end if;
  select min(risposta_il), count(*) into ris, conc from public.trattative where giocatore_id = g.id and stato = 'attesa';
  if ris is null then ris := now() + case when public.lm_e_tester() then interval '1 minute' else interval '12 hours' end; end if;
  insert into public.trattative (giocatore_id, venditore, compratore, manager, tipo, subito, rate_n, rata, valore_off, risposta_il)
    values (g.id, v.id, cid, auth.uid(), p_tipo, p_subito, p_rate_n, p_rata, val, ris) returning id into tid;
  return jsonb_build_object('id', tid, 'risposta', ris, 'concorrenza', conc > 0, 'avviso', avviso);
end $$;

-- migliorare l'offerta: una volta sola (o dopo una controfferta)
create or replace function public.lm_migliora_offerta(p_id bigint, p_subito bigint, p_rate_n int default 0, p_rata bigint default 0) returns text
language plpgsql volatile security definer set search_path = public as $$
declare t public.trattative; val bigint; s bigint;
begin
  select * into t from public.trattative where id = p_id and manager = auth.uid() for update;
  if t.id is null then raise exception 'Trattativa non trovata'; end if;
  if t.tipo = 'prestito' then p_rate_n := 0; p_rata := 0; end if;
  if p_subito < 0 or p_rata < 0 or p_rate_n not between 0 and 12 then raise exception 'Cifre non valide'; end if;
  val := public.lm_val_offerta(p_subito, p_rate_n, p_rata);
  if t.tipo = 'acquisto' and p_rate_n > 0 and p_subito < val * 0.3 then raise exception 'Almeno il 30%% va pagato subito'; end if;
  select soldi into s from public.club where id = t.compratore;
  if s < p_subito then raise exception 'Non hai abbastanza soldi per la parte subito'; end if;
  if t.stato = 'attesa' then
    if t.migliorata then raise exception 'Hai già migliorato l''offerta una volta'; end if;
    if val <= t.valore_off then raise exception 'La nuova offerta deve valere di più'; end if;
    update public.trattative set subito = p_subito, rate_n = p_rate_n, rata = p_rata, valore_off = val, migliorata = true where id = t.id;
    return 'Offerta migliorata';
  elsif t.stato = 'controfferta' then
    if t.giri >= 3 then raise exception 'Hai finito i giri di trattativa'; end if;
    update public.trattative set subito = p_subito, rate_n = p_rate_n, rata = p_rata, valore_off = val, stato = 'attesa',
      risposta_il = now() + case when public.lm_e_tester() then interval '1 minute' else interval '12 hours' end where id = t.id;
    return 'Nuova offerta mandata';
  end if;
  raise exception 'Questa offerta non si può più cambiare';
end $$;

create or replace function public.lm_accetta_controfferta(p_id bigint) returns text
language plpgsql volatile security definer set search_path = public as $$
declare t public.trattative; s bigint; sub bigint;
begin
  select * into t from public.trattative where id = p_id and manager = auth.uid() and stato = 'controfferta' for update;
  if t.id is null then raise exception 'Nessuna controfferta da accettare'; end if;
  sub := greatest(0, t.richiesta - round(t.rate_n * t.rata * 0.9))::bigint;
  select soldi into s from public.club where id = t.compratore;
  if s < sub then raise exception 'Non hai abbastanza soldi: servono % subito', public.lm_eur(sub); end if;
  update public.trattative set subito = sub, valore_off = t.richiesta, stato = 'attesa', risposta_il = now() - interval '1 second' where id = t.id;
  perform public.lm_trattative_decidi(t.giocatore_id);
  return 'Controfferta accettata';
end $$;

create or replace function public.lm_ritira_offerta(p_id bigint) returns text
language plpgsql volatile security definer set search_path = public as $$
begin
  update public.trattative set stato = 'ritirata' where id = p_id and manager = auth.uid() and stato in ('attesa','controfferta','accettata');
  if not found then raise exception 'Niente da ritirare'; end if;
  return 'Offerta ritirata';
end $$;

-- risposta subito: 3 Talenti, max 5 al giorno, mai se c'è un'altra offerta
create or replace function public.lm_risposta_subito(p_id bigint) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare t public.trattative; me public.manager; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  select * into t from public.trattative where id = p_id and manager = auth.uid() and stato = 'attesa' for update;
  if t.id is null then raise exception 'Nessuna offerta in attesa'; end if;
  if exists (select 1 from public.trattative where giocatore_id = t.giocatore_id and stato = 'attesa' and id <> t.id) then
    raise exception 'C''è un''altra offerta: la società risponde a tutti alla scadenza'; end if;
  select * into me from public.manager where id = auth.uid() for update;
  if me.subito_giorno is distinct from oggi then me.subito_n := 0; end if;
  if me.subito_n >= 5 then raise exception 'Oggi hai già usato 5 risposte subito'; end if;
  if me.talenti < 3 then raise exception 'Servono 3 Talenti'; end if;
  update public.manager set talenti = talenti - 3, subito_giorno = oggi, subito_n = me.subito_n + 1 where id = me.id;
  update public.trattative set risposta_il = now() - interval '1 second' where id = t.id;
  perform public.lm_trattative_decidi(t.giocatore_id);
  return jsonb_build_object('talenti', me.talenti - 3, 'stato', (select stato from public.trattative where id = t.id));
end $$;

-- il club del computer decide: vince l'offerta che vale di più (pari: reputazione, poi chi è arrivato prima)
create or replace function public.lm_trattative_decidi(p_giocatore bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare g public.giocatori; t record; r bigint; vinta boolean := false; vn text; gn text; mg public.manager; lv_c int; lv_v int;
begin
  select * into g from public.giocatori where id = p_giocatore;
  if g.id is null then return; end if;
  gn := g.nome || ' ' || g.cognome;
  if exists (select 1 from public.trattative where giocatore_id = g.id and stato = 'attesa' and risposta_il > now()) then return; end if;
  select nome into vn from public.club where id = g.club_id;
  r := public.lm_prezzo_cpu(g);
  for t in select tr.* from public.trattative tr join public.manager m on m.id = tr.manager
            where tr.giocatore_id = g.id and tr.stato = 'attesa' order by tr.valore_off desc, m.reputazione desc, tr.creata loop
    if vinta then
      update public.trattative set stato = 'persa', nota = 'Il club ha scelto un''altra offerta' where id = t.id;
      perform public.lm_posta(t.manager, '📉', vn, 'Hai perso ' || gn, 'C''era un''offerta migliore della tua. I tuoi soldi non sono stati toccati.', 'mercato', t.id);
      continue;
    end if;
    if t.venditore <> g.club_id then update public.trattative set stato = 'scaduta', nota = 'Il giocatore ha cambiato squadra' where id = t.id; continue; end if;
    if t.tipo = 'prestito' then
      if public.lm_rango(g) > 11 and t.subito >= g.valore * 0.05 then
        vinta := true;
        update public.trattative set stato = 'accettata' where id = t.id;
        perform public.lm_trattativa_esegui(t.id, g.stipendio, 0);
      else
        update public.trattative set stato = 'rifiutata', nota = case when public.lm_rango(g) <= 11 then 'È un titolare: non lo prestano' else 'Il prestito vale almeno il 5% del valore' end where id = t.id;
        perform public.lm_posta(t.manager, '❌', vn, 'Prestito rifiutato: ' || gn, case when public.lm_rango(g) <= 11 then 'È un titolare: non lo prestano.' else 'Per il prestito vogliono almeno ' || public.lm_eur((round(g.valore * 0.05 / 10000) * 10000)::bigint) || '.' end, 'mercato', t.id);
      end if;
      continue;
    end if;
    if t.valore_off >= r then
      vinta := true;
      lv_c := public.lm_livello(t.compratore); lv_v := public.lm_livello(t.venditore);
      update public.trattative set stato = 'accettata', scade = now() + interval '48 hours',
        stip_richiesto = (round(g.stipendio * (1.10 + case when lv_c > lv_v then 0.15 else 0 end) / 10) * 10)::int where id = t.id;
      perform public.lm_posta(t.manager, '✅', vn, 'Offerta accettata per ' || gn,
        'Il club accetta! Ora devi firmare il contratto con il giocatore entro 48 ore (Mercato → Le mie trattative).', 'mercato', t.id);
    elsif t.valore_off < r * 0.6 then
      update public.trattative set stato = 'rifiutata', nota = 'Offerta troppo bassa: il club è offeso per 7 giorni' where id = t.id;
      insert into public.offesi values (t.venditore, t.compratore, now() + interval '7 days') on conflict (venditore, compratore) do update set fino = excluded.fino;
      perform public.lm_posta(t.manager, '😠', vn, 'Offerta offensiva per ' || gn, 'Il club si è offeso: per 7 giorni non vuole trattare con te.', 'mercato', t.id);
    elsif t.valore_off >= r * 0.8 and t.giri < 3 then
      vinta := true;
      update public.trattative set stato = 'controfferta', richiesta = r, giri = t.giri + 1 where id = t.id;
      perform public.lm_posta(t.manager, '🔄', vn, 'Controfferta per ' || gn, 'Il club chiede ' || public.lm_eur(r) || '. Puoi accettare, rilanciare o lasciar perdere.', 'mercato', t.id);
    else
      update public.trattative set stato = 'rifiutata', nota = 'Offerta troppo bassa' where id = t.id;
      perform public.lm_posta(t.manager, '❌', vn, 'Offerta rifiutata per ' || gn, 'Troppo bassa. Puoi riprovare con un''offerta nuova.', 'mercato', t.id);
    end if;
  end loop;
end $$;

-- esegue il trasferimento (soldi, rate, giocatore, avvisi)
create or replace function public.lm_trattativa_esegui(p_id bigint, p_stip int, p_anni int) returns void
language plpgsql volatile security definer set search_path = public as $$
declare t public.trattative; g public.giocatori; vn text; cn text; gn text; o record;
begin
  select * into t from public.trattative where id = p_id for update;
  select * into g from public.giocatori where id = t.giocatore_id for update;
  if (select soldi from public.club where id = t.compratore) < t.subito then raise exception 'Non hai più abbastanza soldi per la parte subito'; end if;
  if public.lm_posti(t.compratore) >= 25 then raise exception 'Rosa piena: hai già 25 giocatori'; end if;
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

-- contratto con il giocatore dopo il sì del club: 3 tentativi
create or replace function public.lm_contratto(p_id bigint, p_stipendio int, p_anni int) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare t public.trattative;
begin
  select * into t from public.trattative where id = p_id and manager = auth.uid() and stato = 'accettata' for update;
  if t.id is null then raise exception 'Nessun contratto da firmare'; end if;
  if p_anni not between 1 and 4 then raise exception 'Contratto da 1 a 4 stagioni'; end if;
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and t.compratore in (p.casa, p.trasferta)) then raise exception 'Aspetta la fine della tua partita'; end if;
  if p_stipendio >= t.stip_richiesto then
    perform public.lm_trattativa_esegui(t.id, p_stipendio, p_anni);
    return jsonb_build_object('ok', true, 'testo', 'Firmato! È nella tua rosa');
  end if;
  update public.trattative set tentativi = tentativi + 1 where id = t.id;
  if t.tentativi + 1 >= 3 then
    update public.trattative set stato = 'saltata', nota = 'Il giocatore non ha accettato il contratto' where id = t.id;
    return jsonb_build_object('ok', false, 'fine', true, 'testo', 'Il giocatore ha detto no per la terza volta: la trattativa è saltata');
  end if;
  return jsonb_build_object('ok', false, 'testo', 'Il giocatore vuole di più. Tentativi rimasti: ' || (2 - t.tentativi));
end $$;

-- ---------- lavori del server ----------
create or replace function public.lm_mercato_sveglia() returns void
language plpgsql volatile security definer set search_path = public as $$
declare x record;
begin
  for x in select distinct giocatore_id from public.trattative where stato = 'attesa' and risposta_il <= now() loop
    perform public.lm_trattative_decidi(x.giocatore_id);
  end loop;
  update public.trattative set stato = 'scaduta', nota = 'Contratto non firmato in 48 ore' where stato = 'accettata' and scade < now();
  update public.trattative set stato = 'scaduta', nota = 'Nessuna risposta alla controfferta' where stato = 'controfferta' and creata < now() - interval '4 days';
end $$;

create or replace function public.lm_mercato_giorno() returns void
language plpgsql volatile security definer set search_path = public as $$
declare r record;
begin
  for r in select * from public.rate loop
    perform public.lm_movimento(r.da_club, r.voce, -r.rata);
    perform public.lm_movimento(r.a_club, r.voce, r.rata);
    if r.restanti <= 1 then delete from public.rate where id = r.id; else update public.rate set restanti = restanti - 1 where id = r.id; end if;
  end loop;
  update public.giocatori set club_id = prestito_da, prestito_da = null, prestito_stagione = null
   where prestito_da is not null and prestito_stagione < public.lm_stagione_n();
  perform public.lm_svincolati_rifornisci();
end $$;

-- chi lascia il club perde le sue trattative aperte
create or replace function public.lm_trg_mercato_club() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.manager_id is not null and new.manager_id is distinct from old.manager_id then
    update public.trattative set stato = 'ritirata', nota = 'Hai lasciato il club' where compratore = new.id and stato in ('attesa','controfferta','accettata');
  end if;
  return new;
end $$;
drop trigger if exists lm_mercato_club on public.club;
create trigger lm_mercato_club after update of manager_id on public.club for each row execute function public.lm_trg_mercato_club();

-- ---------- per il telefono ----------
create or replace function public.lm_mercato_info() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); me public.manager;
begin
  select * into me from public.manager where id = auth.uid();
  return jsonb_build_object('fase', public.lm_mercato_fase(), 'tester', public.lm_e_tester(),
    'date', jsonb_build_object('g1', public.lm_giornata_ora(1), 'g4', public.lm_giornata_ora(4), 'g12', public.lm_giornata_ora(12), 'g15', public.lm_giornata_ora(15)),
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
end $$;

-- cerca: giocatori dei club del computer della mia categoria e di quella sopra
create or replace function public.lm_mercato_cerca(p_sopra boolean default false, p_reparto text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; lv int;
begin
  select * into c from public.club where id = cid;
  lv := public.lm_livello(cid) - case when p_sopra then 1 else 0 end;
  return coalesce((select jsonb_agg(x order by (x->>'top')::boolean, (x->>'gen')::int desc) from (
    select jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta, 'gen', g.gen, 'stelle', g.stelle,
      'valore', g.valore, 'nazione', g.nazione, 'club', k.nome, 'club_id', k.id, 'top', public.lm_rango(g) <= 2, 'prestito', g.prestito_da is not null,
      'contratto_fino', g.contratto_fino) x
    from public.giocatori g join public.club k on k.id = g.club_id join public.gironi gi on gi.id = k.girone_id join public.categorie ca on ca.id = gi.categoria_id
    where ca.paese = c.paese and ca.livello = lv and k.manager_id is null and k.id <> cid
      and (p_reparto is null or case when g.ruolo = 'POR' then 'POR' when g.ruolo in ('DC','TD','TS') then 'DIF' when g.ruolo in ('CDC','CC','COC','ED','ES') then 'CEN' else 'ATT' end = p_reparto)
    order by public.lm_rango(g) <= 2, g.gen desc limit 60) s), '[]'::jsonb);
end $$;

-- trattative in corso visibili a tutti, con le cifre: chi vuole può inserirsi con una sua offerta
create or replace function public.lm_trattative_pubbliche() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.club;
begin
  select * into c from public.club where id = public.lm_mio_club();
  return coalesce((select jsonb_agg(x order by x->>'scade') from (
    select jsonb_build_object('g', jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta, 'gen', g.gen, 'stelle', g.stelle, 'valore', g.valore, 'nazione', g.nazione),
      'club', v.nome, 'livello', public.lm_livello(v.id),
      'manager', jsonb_agg(jsonb_build_object('nick', m.nick, 'club', k.nome, 'stato', t.stato, 'mio', t.manager = auth.uid(),
        'tipo', t.tipo, 'subito', t.subito, 'rate_n', t.rate_n, 'rata', t.rata, 'valore', t.valore_off,
        'richiesta', t.richiesta, 'giri', t.giri, 'migliorata', t.migliorata) order by t.valore_off desc, t.creata),
      'migliore', max(t.valore_off) filter (where t.stato in ('attesa','controfferta')),
      'n', count(*), 'scade', min(coalesce(case when t.stato = 'attesa' then t.risposta_il end, t.scade, t.risposta_il)),
      'aperta', bool_or(t.stato = 'attesa')) x
    from public.trattative t join public.giocatori g on g.id = t.giocatore_id join public.club v on v.id = t.venditore
      join public.manager m on m.id = t.manager join public.club k on k.id = t.compratore
    where t.stato in ('attesa','controfferta','accettata') and v.paese = c.paese
    group by g.id, v.id) s), '[]'::jsonb);
end $$;

revoke all on function public.lm_offerta(bigint, text, bigint, int, bigint), public.lm_migliora_offerta(bigint, bigint, int, bigint), public.lm_accetta_controfferta(bigint),
  public.lm_ritira_offerta(bigint), public.lm_risposta_subito(bigint), public.lm_contratto(bigint, int, int), public.lm_firma_svincolato(bigint, int),
  public.lm_mercato_info(), public.lm_mercato_cerca(boolean, text), public.lm_mercato_fase(), public.lm_trattative_pubbliche() from public, anon;
grant execute on function public.lm_offerta(bigint, text, bigint, int, bigint), public.lm_migliora_offerta(bigint, bigint, int, bigint), public.lm_accetta_controfferta(bigint),
  public.lm_ritira_offerta(bigint), public.lm_risposta_subito(bigint), public.lm_contratto(bigint, int, int), public.lm_firma_svincolato(bigint, int),
  public.lm_mercato_info(), public.lm_mercato_cerca(boolean, text), public.lm_mercato_fase(), public.lm_trattative_pubbliche() to authenticated;
revoke all on function public.lm_trattative_decidi(bigint), public.lm_trattativa_esegui(bigint, int, int), public.lm_mercato_sveglia(), public.lm_mercato_giorno(),
  public.lm_svincolati_rifornisci(), public.lm_trg_mercato_club() from public, anon, authenticated;

select cron.unschedule(jobid) from cron.job where jobname in ('lm-mercato', 'lm-mercato-giorno');
select cron.schedule('lm-mercato', '* * * * *', 'select public.lm_mercato_sveglia()');
select cron.schedule('lm-mercato-giorno', '20 3 * * *', 'select public.lm_mercato_giorno()');
select public.lm_svincolati_rifornisci();

select 'Mercato pronto' as fatto;
