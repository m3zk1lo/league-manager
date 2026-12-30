-- Passo: DIVISE (prima, seconda, terza, portiere) e STEMMA FISSO. Si può rieseguire.
alter table public.club add column if not exists divise jsonb; -- {"1":{...},"4":{...}}; vuoto = quella di partenza

create or replace function public.lm_salva_divisa(p_n int, p_kit jsonb) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); k jsonb; f text;
begin
  if cid is null then raise exception 'Non hai un club'; end if;
  if p_n is null or p_n not between 1 and 4 then raise exception 'Divisa non valida'; end if;
  if p_kit is null or p_kit = 'null'::jsonb then
    update public.club set divise = nullif(coalesce(divise, '{}') - p_n::text, '{}') where id = cid;
    return 'Divisa di partenza';
  end if;
  if coalesce(p_kit->>'d', '') <> all (array['unita','strisce','fini','larghe','cerchi','meta','quarti','centrale','petto','diagonale','vu','spalle','fianchi','sfumata','scacchi','gessato'])
     or coalesce(p_kit->>'mn', '') <> all (array['base','secondo','modello'])
     or coalesce(p_kit->>'co', '') <> all (array['giro','vu','polo']) then
    raise exception 'Modello non valido';
  end if;
  foreach f in array array['a','b','t','s','z'] loop
    if coalesce(p_kit->>f, '') !~ '^#[0-9a-fA-F]{6}$' then raise exception 'Colore non valido'; end if;
  end loop;
  k := jsonb_build_object('d', p_kit->>'d', 'mn', p_kit->>'mn', 'co', p_kit->>'co', 'a', lower(p_kit->>'a'),
    'b', lower(p_kit->>'b'), 't', lower(p_kit->>'t'), 's', lower(p_kit->>'s'), 'z', lower(p_kit->>'z'));
  update public.club set divise = coalesce(divise, '{}') || jsonb_build_object(p_n::text, k) where id = cid;
  return 'Divisa salvata';
end $$;
revoke all on function public.lm_salva_divisa(int, jsonb) from public, anon;
grant execute on function public.lm_salva_divisa(int, jsonb) to authenticated;

-- un club lasciato torna alle divise di partenza
create or replace function public.lm_divise_reset() returns trigger language plpgsql as $$
begin
  if new.manager_id is distinct from old.manager_id then new.divise := null; end if;
  return new;
end $$;
drop trigger if exists lm_divise_reset on public.club;
create trigger lm_divise_reset before update of manager_id on public.club for each row execute function public.lm_divise_reset();

-- stemma fisso e niente immagini caricate
update public.club set stemma_forma = 'classico', stemma_usa_img = false, maglia_usa_img = false,
  stemma_img = null, stemma_img_attesa = null, maglia_img = null, maglia_img_attesa = null;
revoke execute on function public.lm_salva_stemma(text, text, boolean), public.lm_cambia_colori(text, text),
  public.lm_invia_immagine(text, text), public.lm_salva_maglia(int, text, text, text, boolean), public.lm_compra(text, text) from authenticated;

select 'Divise pronte' as esito;
