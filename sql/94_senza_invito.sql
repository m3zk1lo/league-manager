-- Niente più invito: chi apre il gioco si registra ed entra. Va eseguito dopo il 83. Si può rieseguire senza danni.
-- Per chiudere le iscrizioni: Admin › Gioco › Iscrizioni.

create or replace function public.lm_invito_valido(p_codice text) returns text
language sql stable security definer set search_path = public as $$ select '*'::text $$;
grant execute on function public.lm_invito_valido(text) to anon, authenticated;

create or replace function public.lm_crea_manager(p_nick text, p_paese text, p_codice text) returns public.manager
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager;
begin
  if uid is null then raise exception 'Devi accedere prima'; end if;
  if exists (select 1 from public.manager where id = uid) then raise exception 'Hai già un profilo da manager'; end if;
  p_nick := trim(p_nick);
  if p_nick !~ '^[A-Za-z0-9_.À-ÿ ]{3,16}$' then raise exception 'Il nome deve avere da 3 a 16 lettere o numeri'; end if;
  if exists (select 1 from public.manager where lower(nick) = lower(p_nick)) then raise exception 'Questo nome è già usato'; end if;
  if not exists (select 1 from public.categorie where paese = p_paese) then raise exception 'Paese non disponibile'; end if;
  insert into public.manager (id, nick, paese, approvato, bloccato) values (uid, p_nick, p_paese, true, false) returning * into m;
  return m;
end $$;
revoke all on function public.lm_crea_manager(text, text, text) from public, anon;
grant execute on function public.lm_crea_manager(text, text, text) to authenticated;

select 'Fatto: ora si entra senza invito' as esito;
