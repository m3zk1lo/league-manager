-- =====================================================================
-- League Manager: La Scalata · Passo 3b: il club
-- Strutture (6 × 10 livelli, un lavoro alla volta, Talenti = finisci
-- subito), stadio con biglietti liberi per campionato e coppe, tifosi
-- che crescono con risultati e prezzi, sponsor (3 offerte) e diritti TV
-- (Sicura / Presenza) scelti una volta a stagione, stipendi e
-- manutenzione a giornata, regole del rosso (7 giorni, poi si vende il
-- più pagato). I soldi li muove solo il server. Si può rieseguire.
-- =====================================================================

alter table public.club add column if not exists strutture jsonb not null default '{"stadio":1,"allen":1,"medico":1,"giov":1,"negozio":1,"park":1}'::jsonb;
alter table public.club add column if not exists lavoro text;               -- struttura in costruzione
alter table public.club add column if not exists lavoro_inizio timestamptz;
alter table public.club add column if not exists lavoro_fine timestamptz;
alter table public.club add column if not exists prezzo_campionato smallint not null default 8;
alter table public.club add column if not exists prezzo_coppe smallint not null default 10;
alter table public.club add column if not exists sponsor text;              -- sicura | vincente | talenti
alter table public.club add column if not exists sponsor_stagione int;
alter table public.club add column if not exists tv text;                   -- sicura | presenza
alter table public.club add column if not exists tv_stagione int;
alter table public.club add column if not exists rosso_dal timestamptz;
alter table public.club add column if not exists tifosi_ultima int not null default 0;  -- variazione dell'ultima partita
alter table public.manager add column if not exists visto_il date;          -- ultimo giorno in cui è entrato (per la TV Presenza)

-- movimenti di soldi del club (li legge solo il proprio manager)
create table if not exists public.movimenti (
  id bigserial primary key,
  club_id int not null references public.club(id) on delete cascade,
  quando timestamptz not null default now(),
  voce text not null,
  importo bigint not null,
  partita_id bigint
);
create index if not exists movimenti_club_ix on public.movimenti (club_id, quando desc);
alter table public.movimenti enable row level security;
drop policy if exists leggi on public.movimenti;
create policy leggi on public.movimenti for select using (club_id in (select id from public.club where manager_id = auth.uid()));
revoke all on public.movimenti from anon, authenticated;
grant select on public.movimenti to authenticated;

-- ---------- regole fisse ----------
create or replace function public.lm_strutture_info() returns jsonb language sql immutable as $$
  select '{"stadio":{"nome":"Stadio","icona":"🏟️","cosa":"Più posti, più incassi","base":40000},
    "allen":{"nome":"Centro allenamento","icona":"🏋️","cosa":"Più progresso a ogni esercizio","base":25000},
    "medico":{"nome":"Centro medico","icona":"➕","cosa":"Infortuni più brevi, fiato più veloce","base":25000},
    "giov":{"nome":"Giovanili","icona":"🌱","cosa":"Il ragazzo della settimana arriva più forte","base":25000},
    "negozio":{"nome":"Negozio","icona":"🛍️","cosa":"Soldi in più a ogni partita in casa","base":20000},
    "park":{"nome":"Parcheggio","icona":"🅿️","cosa":"Più tifosi riescono a venire allo stadio","base":15000},
    "posti":[500,1000,2000,3500,5000,8000,12000,18000,25000,35000],
    "parcheggio":[600,1200,2400,4200,6000,9600,14400,21600,30000,42000],
    "ore":[1,3,6,12,24,36,48,72,96]}'::jsonb $$;

create or replace function public.lm_liv(c public.club, k text) returns int
language sql immutable as $$ select coalesce((c.strutture->>k)::int, 1) $$;

-- moltiplicatore dei soldi per categoria: ultima categoria del paese = 1, ogni categoria sopra ×1,5
create or replace function public.lm_fattore_cat(p_club int) returns numeric
language sql stable as $$
  select power(1.5, (select max(c2.livello) from public.categorie c2 where c2.paese = c.paese) - c.livello)
    from public.club k join public.gironi g on g.id = k.girone_id join public.categorie c on c.id = g.categoria_id where k.id = p_club $$;

-- spettatori e incassi di una partita in casa a un certo prezzo
create or replace function public.lm_incasso(c public.club, p int, coppa boolean) returns jsonb
language plpgsql stable as $$
declare I jsonb := public.lm_strutture_info(); want int; seats int; park int; n int; f numeric := case when coppa then 1.3 else 1 end;
begin
  want := round(c.tifosi * case when coppa then 1.25 else 1 end * greatest(0.15, least(1.35, 1.45 - p / (f * 10.0) * 0.55)));
  seats := (I->'posti'->>(public.lm_liv(c, 'stadio') - 1))::int;
  park := (I->'parcheggio'->>(public.lm_liv(c, 'park') - 1))::int;
  n := least(want, seats, park);
  return jsonb_build_object('vorrebbero', want, 'spettatori', n, 'posti', seats, 'parcheggio', park,
    'biglietti', n * p, 'negozio', round(n * public.lm_liv(c, 'negozio') * 0.6));
end $$;

create or replace function public.lm_prezzo_doro(c public.club, coppa boolean) returns int
language sql stable as $$
  select p from generate_series(1, 40) p order by ((public.lm_incasso(c, p, coppa)->>'biglietti')::int + (public.lm_incasso(c, p, coppa)->>'negozio')::int) desc, p limit 1 $$;

create or replace function public.lm_upkeep(c public.club) returns int
language sql immutable as $$ select (select sum(v::int * v::int * 150) from jsonb_each_text(c.strutture) x(k, v))::int $$;

-- sponsor e TV (cifre della Prima Categoria: salendo crescono)
create or replace function public.lm_sponsor_info() returns jsonb language sql immutable as $$
  select '{"sicura":{"nome":"Sicura","firma":60000,"giornata":4000,"premi":"niente premi","talenti":0},
    "vincente":{"nome":"Vincente","firma":20000,"giornata":1500,"premi":"+3.000 € a vittoria, +50.000 € se sali","vittoria":3000,"promozione":50000,"talenti":0},
    "talenti":{"nome":"Talenti","firma":30000,"giornata":2500,"premi":"niente premi","talenti":5},
    "tv_sicura":{"nome":"Sicura","giornata":3000,"cosa":"ogni giornata, sempre"},
    "tv_presenza":{"nome":"Presenza","giornata":4500,"cosa":"ogni giornata, ma solo nei giorni in cui entri nel gioco"}}'::jsonb $$;

create or replace function public.lm_stagione_n() returns int
language sql stable as $$ select coalesce((select numero from public.stagioni where stato = 'attiva' order by numero desc limit 1), 1) $$;

create or replace function public.lm_movimento(p_club int, p_voce text, p_importo bigint, p_partita bigint default null) returns void
language sql volatile security definer set search_path = public as $$
  update public.club set soldi = soldi + p_importo where id = p_club;
  insert into public.movimenti (club_id, voce, importo, partita_id) values (p_club, p_voce, p_importo, p_partita) $$;

-- ---------- per il telefono ----------
create or replace function public.lm_mio_club_info() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; f numeric; st int := public.lm_stagione_n(); stip bigint;
begin
  update public.manager set visto_il = (now() at time zone 'Europe/Rome')::date where id = auth.uid();
  select * into c from public.club where id = cid;
  f := public.lm_fattore_cat(cid);
  select coalesce(sum(stipendio), 0) into stip from public.giocatori where club_id = cid;
  return jsonb_build_object('club', jsonb_build_object('id', c.id, 'soldi', c.soldi, 'tifosi', c.tifosi, 'tifosi_ultima', c.tifosi_ultima,
      'strutture', c.strutture, 'lavoro', c.lavoro, 'lavoro_inizio', c.lavoro_inizio, 'lavoro_fine', c.lavoro_fine,
      'prezzo_campionato', c.prezzo_campionato, 'prezzo_coppe', c.prezzo_coppe, 'rosso_dal', c.rosso_dal,
      'sponsor', case when c.sponsor_stagione = st then c.sponsor end, 'tv', case when c.tv_stagione = st then c.tv end),
    'info', public.lm_strutture_info(), 'sponsor', public.lm_sponsor_info(), 'fattore', f,
    'incasso_campionato', public.lm_incasso(c, c.prezzo_campionato, false), 'incasso_coppe', public.lm_incasso(c, c.prezzo_coppe, true),
    'oro_campionato', public.lm_prezzo_doro(c, false), 'oro_coppe', public.lm_prezzo_doro(c, true),
    'stipendi', stip, 'manutenzione', public.lm_upkeep(c),
    'movimenti', (select coalesce(jsonb_agg(jsonb_build_object('quando', m.quando, 'voce', m.voce, 'importo', m.importo) order by m.quando desc), '[]')
      from (select * from public.movimenti where club_id = cid order by quando desc limit 30) m));
end $$;

-- stima incassi a un prezzo (per il cursore, senza salvare)
create or replace function public.lm_stima_incasso(p_prezzo int, p_coppa boolean) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.club;
begin
  select * into c from public.club where id = public.lm_mio_club();
  return public.lm_incasso(c, greatest(1, least(40, p_prezzo)), p_coppa);
end $$;

create or replace function public.lm_prezzo_biglietti(p_campionato int, p_coppe int) returns text
language plpgsql volatile security definer set search_path = public as $$
begin
  if p_campionato not between 1 and 40 or p_coppe not between 1 and 40 then raise exception 'Il prezzo va da 1 a 40 €'; end if;
  update public.club set prezzo_campionato = p_campionato, prezzo_coppe = p_coppe where id = public.lm_mio_club();
  return 'Prezzi salvati';
end $$;

-- inizia un lavoro (uno alla volta)
create or replace function public.lm_migliora(p_struttura text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; I jsonb := public.lm_strutture_info(); l int; costo bigint; ore int;
begin
  if not (I ? p_struttura) or p_struttura in ('posti', 'parcheggio', 'ore') then raise exception 'Struttura sconosciuta'; end if;
  select * into c from public.club where id = cid for update;
  if c.lavoro is not null then raise exception 'C''è già un lavoro in corso'; end if;
  if c.soldi < 0 then raise exception 'Sei in rosso: niente lavori finché non torni in positivo'; end if;
  l := public.lm_liv(c, p_struttura);
  if l >= 10 then raise exception 'Livello massimo'; end if;
  if p_struttura in ('negozio', 'park') and l >= public.lm_liv(c, 'stadio') then
    raise exception 'Prima porta lo Stadio al livello %', l + 1;
  end if;
  costo := (I->p_struttura->>'base')::bigint * l * l;
  if c.soldi < costo then raise exception 'Non hai abbastanza soldi: servono %', public.lm_eur(costo); end if;
  ore := (I->'ore'->>(l - 1))::int;
  perform public.lm_movimento(cid, 'Lavori: ' || (I->p_struttura->>'nome') || ' livello ' || (l + 1), -costo);
  update public.club set lavoro = p_struttura, lavoro_inizio = now(), lavoro_fine = now() + make_interval(hours => ore) where id = cid;
  return jsonb_build_object('struttura', p_struttura, 'livello', l + 1, 'fine', now() + make_interval(hours => ore), 'costo', costo);
end $$;

-- finisci subito con i Talenti: 1 Talento ogni 2 ore che mancano
create or replace function public.lm_finisci_subito() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; me public.manager; costo int;
begin
  select * into c from public.club where id = cid for update;
  if c.lavoro is null then raise exception 'Nessun lavoro in corso'; end if;
  costo := greatest(1, ceil(extract(epoch from (c.lavoro_fine - now())) / 7200.0)::int);
  select * into me from public.manager where id = auth.uid() for update;
  if me.talenti < costo then raise exception 'Servono % Talenti', costo; end if;
  update public.manager set talenti = talenti - costo where id = me.id;
  update public.club set lavoro_fine = now() where id = cid;
  perform public.lm_fine_lavori(cid);
  return jsonb_build_object('talenti', me.talenti - costo, 'costo', costo);
end $$;

-- un lavoro finito: sale il livello (e i posti dello stadio)
create or replace function public.lm_fine_lavori(p_club int) returns void
language plpgsql volatile security definer set search_path = public as $$
declare c public.club; l int; I jsonb := public.lm_strutture_info();
begin
  select * into c from public.club where id = p_club for update;
  if c.lavoro is null or c.lavoro_fine > now() then return; end if;
  l := public.lm_liv(c, c.lavoro) + 1;
  update public.club set strutture = strutture || jsonb_build_object(c.lavoro, l), lavoro = null, lavoro_inizio = null, lavoro_fine = null,
    posti = case when c.lavoro = 'stadio' then (I->'posti'->>(l - 1))::int else posti end,
    centro_livello = case when c.lavoro = 'allen' then l else centro_livello end
   where id = p_club;
end $$;

-- sponsor e TV: una scelta a stagione
create or replace function public.lm_firma_sponsor(p_sponsor text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; S jsonb := public.lm_sponsor_info()->p_sponsor; f numeric := public.lm_fattore_cat(cid); st int := public.lm_stagione_n(); firma bigint;
begin
  if p_sponsor not in ('sicura', 'vincente', 'talenti') then raise exception 'Sponsor sconosciuto'; end if;
  select * into c from public.club where id = cid for update;
  if c.sponsor_stagione = st then raise exception 'Lo sponsor si sceglie una volta a stagione'; end if;
  firma := round((S->>'firma')::numeric * f);
  update public.club set sponsor = p_sponsor, sponsor_stagione = st where id = cid;
  perform public.lm_movimento(cid, 'Sponsor ' || (S->>'nome') || ': firma', firma);
  if (S->>'talenti')::int > 0 then update public.manager set talenti = talenti + (S->>'talenti')::int where id = auth.uid(); end if;
  return jsonb_build_object('firma', firma, 'talenti', (S->>'talenti')::int);
end $$;

create or replace function public.lm_scegli_tv(p_tv text) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; st int := public.lm_stagione_n();
begin
  if p_tv not in ('sicura', 'presenza') then raise exception 'Scelta sconosciuta'; end if;
  select * into c from public.club where id = cid for update;
  if c.tv_stagione = st then raise exception 'I diritti TV si scelgono una volta a stagione'; end if;
  update public.club set tv = p_tv, tv_stagione = st where id = cid;
  return 'Diritti TV: ' || (public.lm_sponsor_info()->('tv_' || p_tv)->>'nome');
end $$;

-- cifre con il punto delle migliaia
create or replace function public.lm_eur(v bigint) returns text
language sql immutable as $$ select regexp_replace(abs(v)::text, '(\d)(?=(\d{3})+$)', '\1.', 'g') || ' €' $$;

-- ---------- i soldi di una giornata (alla fine di ogni partita, per i club con un manager) ----------
create or replace function public.lm_incassi(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; cid int; c public.club; f numeric; inc jsonb; S jsonb; st int := public.lm_stagione_n();
  vinta boolean; pari boolean; tot int; dt int; coppa boolean := false; oro int;
begin
  select * into p from public.partite where id = p_partita;
  foreach cid in array array[p.casa, p.trasferta] loop
    select * into c from public.club where id = cid for update;
    if c.manager_id is null then continue; end if;
    f := public.lm_fattore_cat(cid);
    vinta := (cid = p.casa and p.gol_casa > p.gol_trasferta) or (cid = p.trasferta and p.gol_trasferta > p.gol_casa);
    pari := p.gol_casa = p.gol_trasferta;
    -- stadio e negozio (solo in casa)
    if cid = p.casa then
      inc := public.lm_incasso(c, c.prezzo_campionato, coppa);
      perform public.lm_movimento(cid, 'Biglietti (' || (inc->>'spettatori') || ' spettatori)', (inc->>'biglietti')::bigint, p.id);
      if (inc->>'negozio')::int > 0 then perform public.lm_movimento(cid, 'Negozio', (inc->>'negozio')::bigint, p.id); end if;
    end if;
    -- sponsor
    if c.sponsor_stagione = st and c.sponsor is not null then
      S := public.lm_sponsor_info()->c.sponsor;
      perform public.lm_movimento(cid, 'Sponsor ' || (S->>'nome'), round((S->>'giornata')::numeric * f)::bigint, p.id);
      if vinta and (S ? 'vittoria') then perform public.lm_movimento(cid, 'Premio sponsor: vittoria', round((S->>'vittoria')::numeric * f)::bigint, p.id); end if;
    end if;
    -- TV
    if c.tv_stagione = st and c.tv is not null then
      S := public.lm_sponsor_info()->('tv_' || c.tv);
      if c.tv = 'sicura' or exists (select 1 from public.manager m where m.id = c.manager_id and m.visto_il = (p.inizio at time zone 'Europe/Rome')::date) then
        perform public.lm_movimento(cid, 'Diritti TV', round((S->>'giornata')::numeric * f)::bigint, p.id);
      end if;
    end if;
    -- stipendi e manutenzione
    select coalesce(sum(stipendio), 0) into tot from public.giocatori where club_id = cid;
    perform public.lm_movimento(cid, 'Stipendi', -tot, p.id);
    perform public.lm_movimento(cid, 'Manutenzione strutture', -public.lm_upkeep(c), p.id);
    -- tifosi: risultati e prezzi
    oro := public.lm_prezzo_doro(c, false);
    dt := case when vinta then 35 when pari then 5 else -20 end;
    if cid = p.casa then
      dt := dt + case when c.prezzo_campionato <= oro * 0.7 then 15 when c.prezzo_campionato >= oro * 1.4 then -15 else 0 end;
    end if;
    update public.club set tifosi = greatest(100, tifosi + dt), tifosi_ultima = dt where id = cid;
  end loop;
end $$;

-- ---------- ogni giorno: il rosso ----------
create or replace function public.lm_rosso_giorno() returns void
language plpgsql volatile security definer set search_path = public as $$
declare c record; g public.giocatori; prezzo bigint;
begin
  update public.club set rosso_dal = now() where soldi < 0 and rosso_dal is null and manager_id is not null;
  update public.club set rosso_dal = null where soldi >= 0 and rosso_dal is not null;
  update public.giocatori set morale = greatest(1, morale - 1) where club_id in (select id from public.club where rosso_dal is not null);
  for c in select id from public.club where rosso_dal <= now() - interval '7 days' and soldi < 0 loop
    select * into g from public.giocatori where club_id = c.id order by stipendio desc limit 1;
    if g.id is null or (select count(*) from public.giocatori where club_id = c.id) <= 16 then continue; end if;
    prezzo := g.valore / 2;
    update public.giocatori set club_id = null where id = g.id;
    perform public.lm_movimento(c.id, 'Vendita forzata: ' || g.cognome, prezzo);
  end loop;
end $$;

-- l'allenamento: il centro medico accorcia gli infortuni (−8% a livello)
create or replace function public.lm_allena(p_esercizio text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; g record; costo int; mul numeric; rischio numeric; giov numeric;
  guad int; nuovi int := 0; tot_punti int := 0; inf text[] := '{}'; aff int; quanti int := 0;
begin
  if p_esercizio not in ('att', 'dif', 'pos', 'fis') then raise exception 'Esercizio sconosciuto'; end if;
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and cid in (p.casa, p.trasferta)) then
    raise exception 'Durante la partita non ci si allena';
  end if;
  select * into c from public.club where id = cid for update;
  for g in select * from public.giocatori where club_id = cid and intensita > 0 and public.lm_disponibile(infortunio_fino) for update loop
    quanti := quanti + 1;
    costo := case g.intensita when 2 then 14 else 8 end;
    mul := case g.intensita when 2 then 1.7 else 1 end;
    rischio := case when g.fiato < 60 then case g.intensita when 2 then 0.12 else 0.06 end else 0 end;
    if random() < rischio then
      update public.giocatori set fiato = greatest(0, fiato - costo), infortunio_fino = now() + make_interval(secs => round((1 + floor(random() * 3)) * 86400 * (1 - 0.08 * (public.lm_liv(c, 'medico') - 1)))::int) where id = g.id;
      inf := inf || g.cognome;
      continue;
    end if;
    giov := case when g.eta <= 21 then 1.4 when g.eta <= 26 then 1.1 when g.eta <= 30 then 0.8 else 0.55 end;
    guad := round((10 + c.centro_livello * 2) * mul * giov * case when p_esercizio = 'pos' then 0.8 else 1 end);
    nuovi := (g.progresso + guad) / 100;
    tot_punti := tot_punti + nuovi;
    update public.giocatori set fiato = greatest(0, fiato - costo), progresso = (progresso + guad) % 100, punti = punti + nuovi where id = g.id;
  end loop;
  if quanti = 0 then raise exception 'Nessuno si allena: sono tutti a riposo o infortunati'; end if;
  aff := case when p_esercizio = 'pos' then 4 else 2 end;
  update public.club set affiatamento = least(100, affiatamento + aff), allenato_il = now() where id = cid;
  return jsonb_build_object('affiatamento', least(100, c.affiatamento + aff), 'piu', aff, 'punti', tot_punti, 'infortunati', to_jsonb(inf), 'allenati', quanti);
end $$;

-- il fiato torna da solo: 4% all'ora (8% a Riposo) + 0,5% per ogni livello del centro medico
create or replace function public.lm_recupero() returns void
language sql volatile security definer set search_path = public as $$
  update public.giocatori g set fiato = least(100, g.fiato + round((case when g.intensita = 0 then 8 else 4 end) + 0.5 * (coalesce((k.strutture->>'medico')::int, 1) - 1)))
    from public.club k where k.id = g.club_id and g.fiato < 100 $$;

-- la sveglia: ora chiude anche i conti della giornata e finisce i lavori
create or replace function public.lm_tick() returns text
language plpgsql volatile security definer set search_path = public as $$
declare r record; a int := 0; c int := 0;
begin
  for r in select id from public.partite where stato = 'programmata' and inizio <= now() + interval '1 minute' order by inizio limit 1000 loop
    perform public.lm_simula(r.id); a := a + 1;
  end loop;
  for r in select id from public.partite where stato = 'in_corso' and coalesce(fine, inizio + interval '12 minutes') <= now() order by inizio limit 2000 loop
    perform public.lm_chiudi(r.id); c := c + 1;
    perform public.lm_incassi(r.id);
  end loop;
  for r in select id from public.club where lavoro is not null and lavoro_fine <= now() loop
    perform public.lm_fine_lavori(r.id);
  end loop;
  delete from public.partite_stato where partita_id in (select id from public.partite where stato = 'finita' and fine < now() - interval '1 hour');
  return a || ' calcolate, ' || c || ' chiuse';
end $$;

-- chi può chiamare cosa
revoke all on function public.lm_tick() from public, anon, authenticated;
revoke all on function public.lm_recupero() from public, anon, authenticated;
revoke all on function public.lm_incassi(bigint) from public, anon, authenticated;
revoke all on function public.lm_rosso_giorno() from public, anon, authenticated;
revoke all on function public.lm_fine_lavori(int) from public, anon, authenticated;
revoke all on function public.lm_movimento(int, text, bigint, bigint) from public, anon, authenticated;
revoke all on function public.lm_allena(text) from public, anon;
revoke all on function public.lm_mio_club_info() from public, anon;
revoke all on function public.lm_stima_incasso(int, boolean) from public, anon;
revoke all on function public.lm_prezzo_biglietti(int, int) from public, anon;
revoke all on function public.lm_migliora(text) from public, anon;
revoke all on function public.lm_finisci_subito() from public, anon;
revoke all on function public.lm_firma_sponsor(text) from public, anon;
revoke all on function public.lm_scegli_tv(text) from public, anon;
grant execute on function public.lm_allena(text), public.lm_mio_club_info(), public.lm_stima_incasso(int, boolean), public.lm_prezzo_biglietti(int, int),
  public.lm_migliora(text), public.lm_finisci_subito(), public.lm_firma_sponsor(text), public.lm_scegli_tv(text) to authenticated;

-- la sveglia del rosso: ogni giorno alle 4 (ora del server)
select cron.unschedule(jobid) from cron.job where jobname = 'lm-rosso';
select cron.schedule('lm-rosso', '10 3 * * *', 'select public.lm_rosso_giorno()');

select 'Club e strutture pronti' as esito;
