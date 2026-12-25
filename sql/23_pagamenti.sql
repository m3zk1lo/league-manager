-- ============================================================
-- La Scalata · Passo 6b: pagamenti (pacchetti di Talenti e Pass della stagione)
-- Il pagamento lo fa Stripe; il server accredita solo quando Stripe conferma
-- (funzione stripe-webhook). Nessuna chiave segreta qui dentro.
-- ============================================================

-- i prodotti in vendita (prezzi in centesimi)
create or replace function public.lm_prodotti() returns jsonb language sql immutable as $$
  select '{"t60":{"nome":"60 Talenti","talenti":60,"cent":299},
    "t130":{"nome":"130 Talenti","talenti":130,"cent":499},
    "t280":{"nome":"280 Talenti","talenti":280,"cent":999},
    "t600":{"nome":"600 Talenti","talenti":600,"cent":1999},
    "t1600":{"nome":"1.600 Talenti","talenti":1600,"cent":4999},
    "pass":{"nome":"Pass della stagione","talenti":0,"cent":499}}'::jsonb $$;

create table if not exists public.acquisti (
  id bigserial primary key,
  manager_id uuid not null references public.manager(id) on delete cascade,
  prodotto text not null,
  cent int not null,
  talenti int not null default 0,
  stagione int,
  sessione text not null unique,
  creato timestamptz not null default now()
);
alter table public.acquisti enable row level security;
drop policy if exists "acquisti miei" on public.acquisti;
create policy "acquisti miei" on public.acquisti for select to authenticated using (manager_id = auth.uid());
grant select on public.acquisti to authenticated;

-- ---------- il percorso del Pass a pagamento ----------
create or replace function public.lm_pass_premi() returns jsonb language sql immutable as $$
  select '{"punti_gradino":400,"gradini":30,
    "gratis":{"3":["t",3],"6":["t",3],"9":["t",3],"10":["fiato",1],"12":["t",3],"15":["t",3],"18":["t",3],"20":["fiato",1],"21":["t",3],"24":["t",3],"25":["t",10],"27":["t",3],"30":["t",3]},
    "pass":{"1":["t",5],"2":["fiato",1],"3":["t",8],"4":["t",8],"5":["morale",1],"6":["fiato",1],"7":["t",8],"8":["t",8],"9":["t",8],"10":["fiato",1],
      "11":["t",8],"12":["morale",1],"13":["t",8],"14":["fiato",1],"15":["maglia",1],"16":["t",8],"17":["t",8],"18":["fiato",1],"19":["morale",1],"20":["forma",1],
      "21":["t",8],"22":["fiato",1],"23":["t",8],"24":["t",8],"25":["t",10],"26":["fiato",1],"27":["morale",1],"28":["t",8],"29":["fiato",1],"30":["t",10]},
    "fonti":{"accesso":[100,100],"partita":[100,1000],"vittoria":[100,1000],"allenamento":[20,100],"asta":[10,50],"amichevole":[30,60]}}'::jsonb $$;

create or replace function public.lm_mio_pass() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare st int := public.lm_stagione_n(); p public.pass; cfg jsonb := public.lm_pass_premi(); oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  insert into public.pass (manager_id, stagione) values (auth.uid(), st) on conflict do nothing;
  select * into p from public.pass where manager_id = auth.uid() and stagione = st;
  return jsonb_build_object('stagione', st, 'punti', p.punti, 'gradino', least((cfg->>'gradini')::int, p.punti / (cfg->>'punti_gradino')::int),
    'punti_gradino', cfg->'punti_gradino', 'gratis', cfg->'gratis', 'presi_gratis', to_jsonb(p.presi_gratis), 'premium', p.premium,
    'pass', cfg->'pass', 'presi_pass', to_jsonb(p.presi_pass),
    'fonti', cfg->'fonti', 'oggi', (select coalesce(jsonb_object_agg(fonte, punti), '{}') from public.pass_giorno where manager_id = auth.uid() and giorno = oggi),
    'fine', (select (s.inizio + 25) from public.stagioni s where s.numero = st),
    'primo', not exists (select 1 from public.acquisti a where a.manager_id = auth.uid() and a.prodotto <> 'pass'),
    'pagamenti', true);
end $$;

drop function if exists public.lm_ritira_pass(int);
create or replace function public.lm_ritira_pass(p_gradino int, p_traccia text default 'gratis') returns text
language plpgsql volatile security definer set search_path = public as $$
declare st int := public.lm_stagione_n(); p public.pass; cfg jsonb := public.lm_pass_premi(); x jsonb; testo text; oggi date := (now() at time zone 'Europe/Rome')::date;
  me public.manager; n int; cid int; dis text;
begin
  if p_traccia not in ('gratis', 'pass') then raise exception 'Percorso sconosciuto'; end if;
  select * into p from public.pass where manager_id = auth.uid() and stagione = st for update;
  if p.manager_id is null then raise exception 'Pass non trovato'; end if;
  if p_traccia = 'pass' and not p.premium then raise exception 'Questo premio è del Pass a pagamento'; end if;
  x := cfg->p_traccia->(p_gradino::text);
  if x is null then raise exception 'Nessun premio a questo gradino'; end if;
  if p.punti / (cfg->>'punti_gradino')::int < p_gradino then raise exception 'Arriva al gradino % per sbloccarlo', p_gradino; end if;
  if (p_traccia = 'gratis' and p_gradino = any(p.presi_gratis)) or (p_traccia = 'pass' and p_gradino = any(p.presi_pass)) then raise exception 'Già ritirato'; end if;
  if x->>0 = 'fiato' then
    -- la ricarica conta nel tetto di 3 al giorno
    select * into me from public.manager where id = auth.uid() for update;
    n := case when me.ricariche_giorno = oggi then me.ricariche_n else 0 end;
    if n >= 3 then raise exception 'Oggi hai già fatto 3 ricariche: ritiralo domani'; end if;
    update public.manager set ricariche_giorno = oggi, ricariche_n = n + 1 where id = me.id;
    testo := public.lm_applica_premio(auth.uid(), jsonb_build_object('k', 'fiato'));
  elsif x->>0 = 'morale' then
    testo := public.lm_applica_premio(auth.uid(), jsonb_build_object('k', 'morale'));
  elsif x->>0 = 'maglia' then
    testo := public.lm_applica_premio(auth.uid(), jsonb_build_object('k', 'maglia'));
  elsif x->>0 = 'forma' then
    -- una forma di stemma a pagamento che non hai (o 10 Talenti)
    cid := public.lm_mio_club();
    select f->>'id' into dis from jsonb_array_elements(public.lm_negozio()->'forma') f
      where (f->>'prezzo')::int > 0 and not exists (select 1 from public.club_oggetti o where o.club_id = cid and o.oggetto = 'forma:' || (f->>'id')) order by random() limit 1;
    if dis is null then update public.manager set talenti = talenti + 10 where id = auth.uid(); testo := 'Hai già tutte le forme: 10 Talenti';
    else
      insert into public.club_oggetti (club_id, oggetto) values (cid, 'forma:' || dis) on conflict do nothing;
      testo := 'Forma di stemma «' || (select f->>'nome' from jsonb_array_elements(public.lm_negozio()->'forma') f where f->>'id' = dis) || '» (in Il mio club → Maglie)';
    end if;
  else
    testo := public.lm_applica_premio(auth.uid(), jsonb_build_object('k', x->>0, 'v', (x->>1)::int));
  end if;
  if p_traccia = 'gratis' then
    update public.pass set presi_gratis = presi_gratis || p_gradino where manager_id = p.manager_id and stagione = st;
  else
    update public.pass set presi_pass = presi_pass || p_gradino where manager_id = p.manager_id and stagione = st;
  end if;
  return testo;
end $$;

-- ---------- prima del pagamento: controlli (la chiama la funzione checkout col login del manager) ----------
create or replace function public.lm_prepara_acquisto(p_prodotto text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare x jsonb := public.lm_prodotti()->p_prodotto; primo boolean; st int := public.lm_stagione_n();
begin
  if auth.uid() is null then raise exception 'Accedi di nuovo'; end if;
  if x is null then raise exception 'Prodotto sconosciuto'; end if;
  if not exists (select 1 from public.club where manager_id = auth.uid()) then raise exception 'Prima crea il tuo club'; end if;
  if p_prodotto = 'pass' then
    if exists (select 1 from public.pass where manager_id = auth.uid() and stagione = st and premium) then raise exception 'Hai già il Pass di questa stagione'; end if;
    return x || jsonb_build_object('descr', 'Percorso Pass della Stagione ' || st || ': Talenti, ricariche, maglia e stemma');
  end if;
  primo := not exists (select 1 from public.acquisti a where a.manager_id = auth.uid() and a.prodotto <> 'pass');
  return x || jsonb_build_object('descr', case when primo then 'Primo acquisto: Talenti doppi (' || ((x->>'talenti')::int * 2) || ')' else 'Talenti per La Scalata' end);
end $$;

-- ---------- dopo il pagamento: accredito (la chiama SOLO la funzione stripe-webhook) ----------
create or replace function public.lm_accredita(p_sessione text, p_manager uuid, p_prodotto text, p_cent int) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare x jsonb := public.lm_prodotti()->p_prodotto; t int := 0; st int := public.lm_stagione_n(); gia boolean;
begin
  if exists (select 1 from public.acquisti where sessione = p_sessione) then return jsonb_build_object('gia', true); end if;
  if x is null then raise exception 'Prodotto sconosciuto: %', p_prodotto; end if;
  if not exists (select 1 from public.manager where id = p_manager) then raise exception 'Manager sconosciuto'; end if;
  if p_cent < (x->>'cent')::int then raise exception 'Importo sbagliato: % invece di %', p_cent, x->>'cent'; end if;
  if p_prodotto = 'pass' then
    insert into public.pass (manager_id, stagione) values (p_manager, st) on conflict do nothing;
    select premium into gia from public.pass where manager_id = p_manager and stagione = st for update;
    if gia then
      t := 130;  -- Pass già attivo: al posto suo 130 Talenti
      update public.manager set talenti = talenti + t where id = p_manager;
    else
      update public.pass set premium = true where manager_id = p_manager and stagione = st;
    end if;
  else
    t := (x->>'talenti')::int;
    if not exists (select 1 from public.acquisti a where a.manager_id = p_manager and a.prodotto <> 'pass') then t := t * 2; end if;
    update public.manager set talenti = talenti + t where id = p_manager;
  end if;
  insert into public.acquisti (manager_id, prodotto, cent, talenti, stagione, sessione) values (p_manager, p_prodotto, p_cent, t, st, p_sessione);
  return jsonb_build_object('talenti', t, 'prodotto', p_prodotto);
end $$;

-- per l'admin: gli ultimi acquisti
create or replace function public.lm_admin_acquisti() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not coalesce((select admin from public.manager where id = auth.uid()), false) then raise exception 'Solo l''admin'; end if;
  return jsonb_build_object(
    'totale', (select coalesce(sum(cent), 0) from public.acquisti),
    'oggi', (select coalesce(sum(cent), 0) from public.acquisti where creato >= date_trunc('day', now() at time zone 'Europe/Rome') at time zone 'Europe/Rome'),
    'ultimi', (select coalesce(jsonb_agg(z), '[]') from (select a.creato, a.prodotto, a.cent, a.talenti, m.nick from public.acquisti a
       join public.manager m on m.id = a.manager_id order by a.creato desc limit 30) z));
end $$;

revoke all on function public.lm_prodotti() from public;
grant execute on function public.lm_prodotti() to anon, authenticated;
revoke all on function public.lm_mio_pass() from public, anon;
grant execute on function public.lm_mio_pass() to authenticated;
revoke all on function public.lm_ritira_pass(int, text) from public, anon;
grant execute on function public.lm_ritira_pass(int, text) to authenticated;
revoke all on function public.lm_prepara_acquisto(text) from public, anon;
grant execute on function public.lm_prepara_acquisto(text) to authenticated;
revoke all on function public.lm_admin_acquisti() from public, anon;
grant execute on function public.lm_admin_acquisti() to authenticated;
-- l'accredito: solo il server (service_role), mai dai telefoni
revoke all on function public.lm_accredita(text, uuid, text, int) from public, anon, authenticated;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'grant execute on function public.lm_accredita(text, uuid, text, int) to service_role';
  end if;
end $$;

select 'Pagamenti pronti sul database' as esito;
