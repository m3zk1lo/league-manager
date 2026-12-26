-- ============================================================
-- Passo 13: MAGLIE E STEMMA GRATIS
-- Prima e seconda maglia con disegno e colori a scelta, stemma con forma, disegno e colori a scelta: tutto gratis.
-- Niente terza maglia. Anche l'immagine propria è gratis (resta l'approvazione dell'admin).
-- ============================================================

create or replace function public.lm_negozio() returns jsonb language sql immutable as $$
  select '{"maglia":[{"id":"unita","nome":"Tinta unita","prezzo":0},{"id":"strisce","nome":"Strisce","prezzo":0},
      {"id":"righe","nome":"Righe orizzontali","prezzo":0},{"id":"scacchi","nome":"Scacchi","prezzo":0},{"id":"fascia","nome":"Fascia","prezzo":0},
      {"id":"meta","nome":"Metà e metà","prezzo":0},{"id":"spalle","nome":"Spalle colorate","prezzo":0},{"id":"fulmine","nome":"Fulmine","prezzo":0}],
    "forma":[{"id":"classico","nome":"Classico","prezzo":0},{"id":"tondo","nome":"Tondo","prezzo":0},{"id":"moderno","nome":"Moderno","prezzo":0},
      {"id":"diamante","nome":"Diamante","prezzo":0},{"id":"antico","nome":"Antico","prezzo":0},{"id":"ovale","nome":"Ovale","prezzo":0}],
    "disegno":[{"id":"pieno","nome":"Pieno","prezzo":0},{"id":"diviso","nome":"Diviso","prezzo":0},{"id":"strisce","nome":"Strisce","prezzo":0},
      {"id":"banda","nome":"Banda","prezzo":0},{"id":"croce","nome":"Croce","prezzo":0},{"id":"stella","nome":"Stella","prezzo":0}],
    "slot":0,"immagine":0}'::jsonb $$;

-- la seconda maglia c'è per tutti (colori invertiti se non ancora scelta)
update public.club set maglia2 = jsonb_build_object('d', 'unita', 'c1', colore2, 'c2', colore1) where maglia2 is null;

create or replace function public.lm_salva_maglia(p_slot int, p_disegno text, p_c1 text, p_c2 text, p_usa_img boolean default false) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club();
begin
  if p_slot not in (1, 2) then raise exception 'Maglia non valida'; end if;
  if p_c1 !~ '^#[0-9a-fA-F]{6}$' or p_c2 !~ '^#[0-9a-fA-F]{6}$' then raise exception 'Colore non valido'; end if;
  if public.lm_prezzo_oggetto('maglia', p_disegno) is null then raise exception 'Disegno sconosciuto'; end if;
  execute format('update public.club set %I = $1 where id = $2', case p_slot when 1 then 'maglia' else 'maglia2' end)
    using jsonb_build_object('d', p_disegno, 'c1', lower(p_c1), 'c2', lower(p_c2)), cid;
  if p_slot = 1 then update public.club set maglia_usa_img = p_usa_img and (maglia_img is not null or maglia_img_attesa is not null) where id = cid; end if;
  return 'Maglia salvata';
end $$;

-- colori dello stemma e del club: si cambiano quando si vuole
create or replace function public.lm_cambia_colori(p_c1 text, p_c2 text) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club();
begin
  if p_c1 !~ '^#[0-9a-fA-F]{6}$' or p_c2 !~ '^#[0-9a-fA-F]{6}$' then raise exception 'Colore non valido'; end if;
  update public.club set colore1 = lower(p_c1), colore2 = lower(p_c2) where id = cid;
  return 'Colori salvati';
end $$;

create or replace function public.lm_admin_decidi(p_club int, p_tipo text, p_ok boolean) returns text
language plpgsql volatile security definer set search_path = public as $$
declare c public.club;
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
  return case when p_ok then 'Approvata' else 'Rifiutata' end;
end $$;

-- le aste non ci sono più (al loro posto arriva il mercato vero): niente rilanci né aste nuove
update public.impostazioni set valore = 'false'::jsonb where chiave = 'aste';
do $$ begin perform cron.unschedule(jobid) from cron.job where jobname = 'lm-aste'; exception when others then null; end $$;

select 'Maglie e stemma gratis' as fatto;
