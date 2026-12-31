-- Sito privato: inviti personali (un link per persona, vale una volta sola) e dati leggibili solo da chi è iscritto.
-- Si può rieseguire senza danni.

alter table public.inviti add column if not exists nome text;
alter table public.inviti add column if not exists usato_da uuid;
alter table public.inviti add column if not exists usato_il timestamptz;
-- il vecchio codice uguale per tutti non vale più
update public.inviti set attivo = false where nome is null;

create or replace function public.lm_iscritto() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.manager where id = auth.uid() and approvato) $$;
grant execute on function public.lm_iscritto() to anon, authenticated;

-- per la pagina di benvenuto: dice solo il nome dell'invitato, se il link è ancora buono
create or replace function public.lm_invito_valido(p_codice text) returns text
language sql stable security definer set search_path = public as $$
  select nome from public.inviti where attivo and usato_il is null and nome is not null and upper(codice) = upper(trim(p_codice)) $$;
grant execute on function public.lm_invito_valido(text) to anon, authenticated;

create or replace function public.lm_crea_manager(p_nick text, p_paese text, p_codice text) returns public.manager
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager;
begin
  if uid is null then raise exception 'Devi accedere prima'; end if;
  if exists (select 1 from public.manager where id = uid) then raise exception 'Hai già un profilo da manager'; end if;
  -- l'invito si consuma qui; se più sotto qualcosa non va, torna libero da solo
  update public.inviti set usi = usi + 1, usato_da = uid, usato_il = now()
    where attivo and usato_il is null and nome is not null and upper(codice) = upper(trim(p_codice));
  if not found then raise exception 'Invito non valido o già usato: chiedine uno a Luca'; end if;
  p_nick := trim(p_nick);
  if p_nick !~ '^[A-Za-z0-9_.À-ÿ ]{3,16}$' then raise exception 'Il nome deve avere da 3 a 16 lettere o numeri'; end if;
  if exists (select 1 from public.manager where lower(nick) = lower(p_nick)) then raise exception 'Questo nome è già usato'; end if;
  if not exists (select 1 from public.categorie where paese = p_paese) then raise exception 'Paese non disponibile'; end if;
  insert into public.manager (id, nick, paese, approvato, bloccato) values (uid, p_nick, p_paese, true, false) returning * into m;
  return m;
end $$;
revoke all on function public.lm_crea_manager(text, text, text) from public, anon;
grant execute on function public.lm_crea_manager(text, text, text) to authenticated;

create or replace function public.lm_admin_invita(p_nome text) returns text
language plpgsql volatile security definer set search_path = public as $$
declare c text; lettere text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
begin
  perform public.lm_solo_admin();
  p_nome := trim(p_nome);
  if length(p_nome) < 2 or length(p_nome) > 20 then raise exception 'Scrivi il nome (da 2 a 20 lettere)'; end if;
  select string_agg(substr(lettere, 1 + floor(random() * length(lettere))::int, 1), '') into c from generate_series(1, 10);
  insert into public.inviti (codice, nome) values (c, p_nome);
  perform public.lm_log('invito', jsonb_build_object('nome', p_nome));
  return c;
end $$;

create or replace function public.lm_admin_annulla_invito(p_codice text) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  update public.inviti set attivo = false where codice = p_codice and usato_il is null;
  if not found then raise exception 'Invito già usato o non trovato'; end if;
end $$;

create or replace function public.lm_admin_inviti() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  return jsonb_build_object(
    'inviti', coalesce((select jsonb_agg(jsonb_build_object('codice', i.codice, 'nome', i.nome, 'attivo', i.attivo,
        'usato_il', i.usato_il, 'nick', m.nick) order by i.creato_il desc)
      from public.inviti i left join public.manager m on m.id = i.usato_da where i.nome is not null), '[]'::jsonb),
    'attesa', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'nick', m.nick, 'email', u.email, 'creato_il', m.creato_il) order by m.creato_il)
       from public.manager m left join auth.users u on u.id = m.id where not m.approvato), '[]'::jsonb));
end $$;
revoke all on function public.lm_admin_invita(text), public.lm_admin_annulla_invito(text), public.lm_admin_inviti() from public, anon;
grant execute on function public.lm_admin_invita(text), public.lm_admin_annulla_invito(text), public.lm_admin_inviti() to authenticated;

-- i dati del gioco si leggono solo se si è iscritti.
-- Restano aperte solo nazioni, paesi e impostazioni (servono prima di iscriversi); ognuno vede sempre il proprio profilo.
do $$
declare t record;
begin
  for t in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and c.relkind in ('r','p') and c.relrowsecurity
             and c.relname not in ('nazioni','paesi','impostazioni','manager') loop
    execute format('drop policy if exists solo_iscritti on public.%I', t.relname);
    execute format('create policy solo_iscritti on public.%I as restrictive for select to anon, authenticated using ((select public.lm_iscritto()))', t.relname);
  end loop;
end $$;
drop policy if exists solo_iscritti on public.manager;
create policy solo_iscritti on public.manager as restrictive for select to anon, authenticated
  using (id = auth.uid() or (select public.lm_iscritto()));

-- alcune funzioni rispondevano a chiunque avesse fatto l'accesso: ora solo agli iscritti
do $$
declare f record; passa text;
begin
  for f in select p.proname as nome, p.oid::regprocedure::text as sig, pg_get_function_arguments(p.oid) as arg,
                  pg_get_function_identity_arguments(p.oid) as ident, pg_get_function_result(p.oid) as ris, p.proargnames as nomi, p.pronargs as n
           from pg_proc p join pg_namespace s on s.oid = p.pronamespace
           where s.nspname = 'public' and p.proname in ('lm_mercato_campionati','lm_offm_lista','lm_coppa_sfide','lm_spareggi','lm_mercato_trova') loop
    if exists (select 1 from pg_proc where proname = f.nome || '_dati' and pronamespace = 'public'::regnamespace) then continue; end if;
    select coalesce(string_agg(quote_ident(f.nomi[i]), ', ' order by i), '') into passa from generate_series(1, f.n) i;
    execute format('alter function %s rename to %I', f.sig, f.nome || '_dati');
    execute format('revoke all on function public.%I(%s) from public, anon, authenticated', f.nome || '_dati', f.ident);
    execute format($f$create function public.%I(%s) returns %s language plpgsql stable security definer set search_path = public as $w$
      begin
        if not public.lm_iscritto() then raise exception 'Serve un invito'; end if;
        return public.%I(%s);
      end $w$ $f$, f.nome, f.arg, f.ris, f.nome || '_dati', passa);
    execute format('revoke all on function public.%I(%s) from public, anon', f.nome, f.ident);
    execute format('grant execute on function public.%I(%s) to authenticated', f.nome, f.ident);
  end loop;
end $$;
