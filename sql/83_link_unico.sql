-- Un solo link del gioco, da mettere nella chat: chi lo apre si iscrive ed entra subito.
-- Prende il posto dei link per una persona sola. Va eseguito dopo il 82. Si può rieseguire senza danni.

alter table public.inviti add column if not exists gruppo boolean not null default false;
create unique index if not exists inviti_un_link on public.inviti (gruppo) where gruppo and attivo;
-- i link personali non ancora usati non valgono più
update public.inviti set attivo = false where not gruppo and usato_il is null and attivo;

create or replace function public.lm_nuovo_link() returns text
language plpgsql volatile security definer set search_path = public as $$
declare c text; lettere text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
begin
  update public.inviti set attivo = false where gruppo and attivo;
  select string_agg(substr(lettere, 1 + floor(random() * length(lettere))::int, 1), '') into c from generate_series(1, 10);
  insert into public.inviti (codice, nome, gruppo) values (c, 'Link del gioco', true);
  return c;
end $$;
revoke all on function public.lm_nuovo_link() from public, anon, authenticated;
select public.lm_nuovo_link() where not exists (select 1 from public.inviti where gruppo and attivo);

-- per la pagina di benvenuto: '*' vuol dire che il link è buono
create or replace function public.lm_invito_valido(p_codice text) returns text
language sql stable security definer set search_path = public as $$
  select '*'::text from public.inviti where gruppo and attivo and upper(codice) = upper(trim(p_codice)) $$;
grant execute on function public.lm_invito_valido(text) to anon, authenticated;

create or replace function public.lm_crea_manager(p_nick text, p_paese text, p_codice text) returns public.manager
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager;
begin
  if uid is null then raise exception 'Devi accedere prima'; end if;
  if exists (select 1 from public.manager where id = uid) then raise exception 'Hai già un profilo da manager'; end if;
  update public.inviti set usi = usi + 1 where gruppo and attivo and upper(codice) = upper(trim(p_codice));
  if not found then raise exception 'Il link non vale più: chiedi quello nuovo a Luca'; end if;
  p_nick := trim(p_nick);
  if p_nick !~ '^[A-Za-z0-9_.À-ÿ ]{3,16}$' then raise exception 'Il nome deve avere da 3 a 16 lettere o numeri'; end if;
  if exists (select 1 from public.manager where lower(nick) = lower(p_nick)) then raise exception 'Questo nome è già usato'; end if;
  if not exists (select 1 from public.categorie where paese = p_paese) then raise exception 'Paese non disponibile'; end if;
  insert into public.manager (id, nick, paese, approvato, bloccato) values (uid, p_nick, p_paese, true, false) returning * into m;
  return m;
end $$;
revoke all on function public.lm_crea_manager(text, text, text) from public, anon;
grant execute on function public.lm_crea_manager(text, text, text) to authenticated;

create or replace function public.lm_admin_cambia_link() returns text
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  perform public.lm_log('cambia_link', '{}'::jsonb);
  return public.lm_nuovo_link();
end $$;
revoke all on function public.lm_admin_cambia_link() from public, anon;
grant execute on function public.lm_admin_cambia_link() to authenticated;

create or replace function public.lm_admin_inviti() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  return jsonb_build_object(
    'link', (select codice from public.inviti where gruppo and attivo),
    'iscritti', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'nick', m.nick, 'admin', m.admin) order by m.creato_il desc)
       from public.manager m where m.approvato), '[]'::jsonb),
    'attesa', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'nick', m.nick, 'email', u.email, 'creato_il', m.creato_il) order by m.creato_il)
       from public.manager m left join auth.users u on u.id = m.id where not m.approvato), '[]'::jsonb));
end $$;
revoke all on function public.lm_admin_inviti() from public, anon;
grant execute on function public.lm_admin_inviti() to authenticated;

drop function if exists public.lm_admin_invita(text);
drop function if exists public.lm_admin_annulla_invito(text);
