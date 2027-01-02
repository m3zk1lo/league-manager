-- Mercato: l'admin lo apre, lo chiude o lo lascia automatico (calendario). Parte CHIUSO.
insert into public.impostazioni values ('mercato', '"chiuso"'::jsonb) on conflict (chiave) do nothing;

create or replace function public.lm_admin_mercato(p_stato text) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  if p_stato is null or p_stato not in ('aperto', 'chiuso', 'auto') then raise exception 'Scelta sconosciuta'; end if;
  insert into public.impostazioni values ('mercato', to_jsonb(p_stato)) on conflict (chiave) do update set valore = excluded.valore;
  perform public.lm_log('imposta', jsonb_build_object('mercato', p_stato));
end $$;
revoke all on function public.lm_admin_mercato(text) from public, anon;
grant execute on function public.lm_admin_mercato(text) to authenticated;

do $do$
declare f text;
begin
  select pg_get_functiondef('public.lm_mercato_fase()'::regprocedure) into f;
  if position('lm_imp(''mercato'')' in f) = 0 then
    if position('g := coalesce(g, 0);' in f) = 0 then raise exception 'lm_mercato_fase non è quella attesa'; end if;
    execute replace(f, 'g := coalesce(g, 0);', $x$g := coalesce(g, 0);
  if public.lm_imp('mercato') = '"chiuso"'::jsonb then
    return jsonb_build_object('aperto', false, 'fase', 'Mercato chiuso', 'g', g, 'apre', null, 'manuale', true);
  elsif public.lm_imp('mercato') = '"aperto"'::jsonb then
    return jsonb_build_object('aperto', true, 'fase', 'Mercato', 'g', g, 'fino', null, 'manuale', true);
  end if;$x$);
  end if;
end $do$;

select public.lm_mercato_fase();
