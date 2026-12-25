-- =====================================================================
-- League Manager: La Scalata · Passo 3c: maglie e stemma
-- Negozio estetico a Talenti: disegni delle maglie, forme e disegni
-- dello stemma (si comprano una volta e restano tuoi), seconda e terza
-- maglia, un cambio di colori gratis a stagione. Maglia e stemma propri
-- caricati dal telefono (25 Talenti): li vede solo il club finché l'admin
-- non li approva; se li rifiuta i Talenti tornano indietro.
-- Mai stemmi o maglie di squadre vere. Si può rieseguire.
-- =====================================================================

alter table public.club add column if not exists maglia jsonb;              -- {"d":"strisce","c1":"#..","c2":"#.."}
alter table public.club add column if not exists maglia2 jsonb;
alter table public.club add column if not exists maglia3 jsonb;
alter table public.club add column if not exists colori_stagione int;       -- stagione del cambio colori gratis già usato
alter table public.club add column if not exists stemma_img text;           -- approvato: lo vedono tutti
alter table public.club add column if not exists maglia_img text;
alter table public.club add column if not exists stemma_img_attesa text;    -- caricato, in attesa dell'admin
alter table public.club add column if not exists maglia_img_attesa text;
alter table public.club add column if not exists stemma_usa_img boolean not null default false;
alter table public.club add column if not exists maglia_usa_img boolean not null default false;
alter table public.manager add column if not exists admin boolean not null default false;

update public.club set maglia = jsonb_build_object('d', case when stemma_disegno = 'strisce' then 'strisce' else 'unita' end, 'c1', colore1, 'c2', colore2)
 where maglia is null;

-- l'admin è Luca
update public.manager set admin = true where id in (select id from auth.users where lower(email) = 'mzkilo93@gmail.com');

create table if not exists public.club_oggetti (
  club_id int not null references public.club(id) on delete cascade,
  oggetto text not null,
  comprato_il timestamptz not null default now(),
  primary key (club_id, oggetto)
);
alter table public.club_oggetti enable row level security;
drop policy if exists leggi on public.club_oggetti;
create policy leggi on public.club_oggetti for select using (true);
revoke all on public.club_oggetti from anon, authenticated;
grant select on public.club_oggetti to anon, authenticated;

-- il catalogo (prezzi in Talenti, 0 = gratis)
create or replace function public.lm_negozio() returns jsonb language sql immutable as $$
  select '{"maglia":[{"id":"unita","nome":"Tinta unita","prezzo":0},{"id":"strisce","nome":"Strisce","prezzo":0},
      {"id":"righe","nome":"Righe orizzontali","prezzo":15},{"id":"scacchi","nome":"Scacchi","prezzo":15},{"id":"fascia","nome":"Fascia","prezzo":15},
      {"id":"meta","nome":"Metà e metà","prezzo":15},{"id":"spalle","nome":"Spalle colorate","prezzo":15},{"id":"fulmine","nome":"Fulmine","prezzo":20}],
    "forma":[{"id":"classico","nome":"Classico","prezzo":0},{"id":"tondo","nome":"Tondo","prezzo":10},{"id":"moderno","nome":"Moderno","prezzo":10},
      {"id":"diamante","nome":"Diamante","prezzo":10},{"id":"antico","nome":"Antico","prezzo":15},{"id":"ovale","nome":"Ovale","prezzo":10}],
    "disegno":[{"id":"pieno","nome":"Pieno","prezzo":0},{"id":"diviso","nome":"Diviso","prezzo":0},{"id":"strisce","nome":"Strisce","prezzo":0},
      {"id":"banda","nome":"Banda","prezzo":0},{"id":"croce","nome":"Croce","prezzo":8},{"id":"stella","nome":"Stella","prezzo":10}],
    "slot":20,"immagine":25}'::jsonb $$;

create or replace function public.lm_prezzo_oggetto(p_tipo text, p_id text) returns int
language sql immutable as $$ select (x->>'prezzo')::int from jsonb_array_elements(public.lm_negozio()->p_tipo) x where x->>'id' = p_id $$;

create or replace function public.lm_ha(p_club int, p_tipo text, p_id text) returns boolean
language sql stable as $$ select public.lm_prezzo_oggetto(p_tipo, p_id) = 0 or exists (select 1 from public.club_oggetti where club_id = p_club and oggetto = p_tipo || ':' || p_id) $$;

-- compra un disegno, una forma o la seconda/terza maglia
create or replace function public.lm_compra(p_tipo text, p_id text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); me public.manager; pr int;
begin
  if p_tipo = 'slot' then
    if p_id not in ('2', '3') then raise exception 'Maglia non valida'; end if;
    pr := (public.lm_negozio()->>'slot')::int;
  else
    pr := public.lm_prezzo_oggetto(p_tipo, p_id);
    if pr is null then raise exception 'Oggetto sconosciuto'; end if;
  end if;
  if exists (select 1 from public.club_oggetti where club_id = cid and oggetto = p_tipo || ':' || p_id) or pr = 0 then
    return jsonb_build_object('gia', true, 'prezzo', 0);
  end if;
  select * into me from public.manager where id = auth.uid() for update;
  if me.talenti < pr then raise exception 'Servono % Talenti', pr; end if;
  update public.manager set talenti = talenti - pr where id = me.id;
  insert into public.club_oggetti (club_id, oggetto) values (cid, p_tipo || ':' || p_id);
  if p_tipo = 'slot' then
    execute format('update public.club set maglia%s = jsonb_build_object(''d'', ''unita'', ''c1'', colore2, ''c2'', colore1) where id = $1', p_id) using cid;
  end if;
  return jsonb_build_object('gia', false, 'prezzo', pr, 'talenti', me.talenti - pr);
end $$;

-- salva una maglia (1, 2 o 3): disegno posseduto e due colori
create or replace function public.lm_salva_maglia(p_slot int, p_disegno text, p_c1 text, p_c2 text, p_usa_img boolean default false) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club;
begin
  if p_slot not in (1, 2, 3) then raise exception 'Maglia non valida'; end if;
  if p_c1 !~ '^#[0-9a-fA-F]{6}$' or p_c2 !~ '^#[0-9a-fA-F]{6}$' then raise exception 'Colore non valido'; end if;
  if not public.lm_ha(cid, 'maglia', p_disegno) then raise exception 'Prima compra questo disegno'; end if;
  select * into c from public.club where id = cid for update;
  if p_slot > 1 and not exists (select 1 from public.club_oggetti where club_id = cid and oggetto = 'slot:' || p_slot) then
    raise exception 'Prima sblocca questa maglia';
  end if;
  execute format('update public.club set %I = $1 where id = $2', case p_slot when 1 then 'maglia' when 2 then 'maglia2' else 'maglia3' end)
    using jsonb_build_object('d', p_disegno, 'c1', lower(p_c1), 'c2', lower(p_c2)), cid;
  if p_slot = 1 then update public.club set maglia_usa_img = p_usa_img and (maglia_img is not null or maglia_img_attesa is not null) where id = cid; end if;
  return 'Maglia salvata';
end $$;

-- stemma: forma e disegno posseduti (i colori sono quelli del club)
create or replace function public.lm_salva_stemma(p_forma text, p_disegno text, p_usa_img boolean default false) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club();
begin
  if not public.lm_ha(cid, 'forma', p_forma) then raise exception 'Prima compra questa forma'; end if;
  if not public.lm_ha(cid, 'disegno', p_disegno) then raise exception 'Prima compra questo disegno'; end if;
  update public.club set stemma_forma = p_forma, stemma_disegno = p_disegno,
    stemma_usa_img = p_usa_img and (stemma_img is not null or stemma_img_attesa is not null) where id = cid;
  return 'Stemma salvato';
end $$;

-- colori del club: un cambio gratis a stagione
create or replace function public.lm_cambia_colori(p_c1 text, p_c2 text) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; st int := public.lm_stagione_n();
begin
  if p_c1 !~ '^#[0-9a-fA-F]{6}$' or p_c2 !~ '^#[0-9a-fA-F]{6}$' then raise exception 'Colore non valido'; end if;
  select * into c from public.club where id = cid for update;
  if c.colori_stagione = st then raise exception 'Hai già usato il cambio colori di questa stagione'; end if;
  update public.club set colore1 = lower(p_c1), colore2 = lower(p_c2), colori_stagione = st,
    maglia = coalesce(maglia, '{}'::jsonb) || jsonb_build_object('c1', lower(p_c1), 'c2', lower(p_c2)) where id = cid;
  return 'Colori cambiati: hai usato il cambio gratis di questa stagione';
end $$;

-- immagine propria caricata (il file va nella cartella del club): costa 25 Talenti, aspetta l'admin
create or replace function public.lm_invia_immagine(p_tipo text, p_url text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); me public.manager; pr int := (public.lm_negozio()->>'immagine')::int; c public.club;
begin
  if p_tipo not in ('stemma', 'maglia') then raise exception 'Tipo non valido'; end if;
  if p_url !~ ('^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/club/' || cid || '/') then raise exception 'Immagine non valida'; end if;
  select * into c from public.club where id = cid for update;
  if (p_tipo = 'stemma' and c.stemma_img_attesa is not null) or (p_tipo = 'maglia' and c.maglia_img_attesa is not null) then
    raise exception 'C''è già un''immagine in attesa di approvazione';
  end if;
  select * into me from public.manager where id = auth.uid() for update;
  if me.talenti < pr then raise exception 'Servono % Talenti', pr; end if;
  update public.manager set talenti = talenti - pr where id = me.id;
  if p_tipo = 'stemma' then update public.club set stemma_img_attesa = p_url, stemma_usa_img = true where id = cid;
  else update public.club set maglia_img_attesa = p_url, maglia_usa_img = true where id = cid; end if;
  return jsonb_build_object('talenti', me.talenti - pr);
end $$;

-- admin: le immagini da guardare
create or replace function public.lm_admin_immagini() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not exists (select 1 from public.manager where id = auth.uid() and admin) then raise exception 'Solo per l''admin'; end if;
  return (select coalesce(jsonb_agg(x order by x->>'nome'), '[]') from (
    select jsonb_build_object('club', id, 'nome', nome, 'tipo', 'stemma', 'url', stemma_img_attesa) x from public.club where stemma_img_attesa is not null
    union all
    select jsonb_build_object('club', id, 'nome', nome, 'tipo', 'maglia', 'url', maglia_img_attesa) from public.club where maglia_img_attesa is not null) z);
end $$;

-- admin: approva o rifiuta (se rifiuta tornano i 25 Talenti)
create or replace function public.lm_admin_decidi(p_club int, p_tipo text, p_ok boolean) returns text
language plpgsql volatile security definer set search_path = public as $$
declare c public.club; pr int := (public.lm_negozio()->>'immagine')::int;
begin
  if not exists (select 1 from public.manager where id = auth.uid() and admin) then raise exception 'Solo per l''admin'; end if;
  select * into c from public.club where id = p_club for update;
  if p_tipo = 'stemma' and c.stemma_img_attesa is not null then
    if p_ok then update public.club set stemma_img = stemma_img_attesa, stemma_img_attesa = null where id = p_club;
    else update public.club set stemma_img_attesa = null, stemma_usa_img = stemma_img is not null and stemma_usa_img where id = p_club; end if;
  elsif p_tipo = 'maglia' and c.maglia_img_attesa is not null then
    if p_ok then update public.club set maglia_img = maglia_img_attesa, maglia_img_attesa = null where id = p_club;
    else update public.club set maglia_img_attesa = null, maglia_usa_img = maglia_img is not null and maglia_usa_img where id = p_club; end if;
  else
    raise exception 'Niente da decidere';
  end if;
  if not p_ok and c.manager_id is not null then update public.manager set talenti = talenti + pr where id = c.manager_id; end if;
  return case when p_ok then 'Approvata' else 'Rifiutata: 25 Talenti restituiti' end;
end $$;

-- chi può chiamare cosa
revoke all on function public.lm_compra(text, text) from public, anon;
revoke all on function public.lm_salva_maglia(int, text, text, text, boolean) from public, anon;
revoke all on function public.lm_salva_stemma(text, text, boolean) from public, anon;
revoke all on function public.lm_cambia_colori(text, text) from public, anon;
revoke all on function public.lm_invia_immagine(text, text) from public, anon;
revoke all on function public.lm_admin_immagini() from public, anon;
revoke all on function public.lm_admin_decidi(int, text, boolean) from public, anon;
grant execute on function public.lm_compra(text, text), public.lm_salva_maglia(int, text, text, text, boolean), public.lm_salva_stemma(text, text, boolean),
  public.lm_cambia_colori(text, text), public.lm_invia_immagine(text, text), public.lm_admin_immagini(), public.lm_admin_decidi(int, text, boolean) to authenticated;
grant execute on function public.lm_negozio() to anon, authenticated;

-- la cartella delle immagini (Supabase Storage): si legge da tutti, si scrive solo nella cartella del proprio club, max 3 MB
do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'storage') then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
      values ('club', 'club', true, 3145728, array['image/png', 'image/jpeg', 'image/webp'])
      on conflict (id) do update set public = true, file_size_limit = 3145728, allowed_mime_types = array['image/png', 'image/jpeg', 'image/webp'];
    drop policy if exists "lm club scrive" on storage.objects;
    drop policy if exists "lm club aggiorna" on storage.objects;
    create policy "lm club scrive" on storage.objects for insert to authenticated
      with check (bucket_id = 'club' and (storage.foldername(name))[1] = (select id::text from public.club where manager_id = auth.uid()));
    create policy "lm club aggiorna" on storage.objects for update to authenticated
      using (bucket_id = 'club' and (storage.foldername(name))[1] = (select id::text from public.club where manager_id = auth.uid()));
  end if;
end $$;

select 'Maglie e stemma pronti' as esito;
