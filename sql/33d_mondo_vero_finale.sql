-- La Scalata tra amici · Passo 17 · parte finale

-- 8) soldi dei club, forza delle categorie, classifica vuota
update public.club c set soldi = greatest(3000000, round(0.12 * (select coalesce(sum(valore), 0) from public.giocatori where club_id = c.id) / 100000) * 100000);
update public.categorie k set
  gen_min = (select percentile_disc(0.1) within group (order by gen) from public.giocatori p join public.club c on c.id = p.club_id join public.gironi g on g.id = c.girone_id where g.categoria_id = k.id),
  gen_max = (select percentile_disc(0.9) within group (order by gen) from public.giocatori p join public.club c on c.id = p.club_id join public.gironi g on g.id = c.girone_id where g.categoria_id = k.id);
insert into public.classifica (club_id, girone_id) select id, girone_id from public.club on conflict do nothing;

-- 9) inviti e approvazione
create table if not exists public.inviti (
  codice text primary key, attivo boolean not null default true, usi int not null default 0, creato_il timestamptz not null default now());
alter table public.inviti enable row level security;
revoke all on public.inviti from anon, authenticated;
insert into public.inviti (codice) select 'SCALATA-' || upper(substr(md5(random()::text), 1, 5)) where not exists (select 1 from public.inviti where attivo);

drop function if exists public.lm_crea_manager(text, text);
create or replace function public.lm_crea_manager(p_nick text, p_paese text, p_codice text) returns public.manager
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager;
begin
  if uid is null then raise exception 'Devi accedere prima'; end if;
  if exists (select 1 from public.manager where id = uid) then raise exception 'Hai già un profilo da manager'; end if;
  if not exists (select 1 from public.inviti where attivo and upper(codice) = upper(trim(p_codice))) then
    raise exception 'Codice d''invito sbagliato: chiedilo a Luca'; end if;
  p_nick := trim(p_nick);
  if p_nick !~ '^[A-Za-z0-9_.À-ÿ ]{3,16}$' then raise exception 'Il nome deve avere da 3 a 16 lettere o numeri'; end if;
  if exists (select 1 from public.manager where lower(nick) = lower(p_nick)) then raise exception 'Questo nome è già usato'; end if;
  if not exists (select 1 from public.categorie where paese = p_paese) then raise exception 'Paese non disponibile'; end if;
  update public.inviti set usi = usi + 1 where upper(codice) = upper(trim(p_codice));
  insert into public.manager (id, nick, paese, approvato, bloccato) values (uid, p_nick, p_paese, false, true) returning * into m;
  return m;
end $$;
revoke all on function public.lm_crea_manager(text, text, text) from public, anon;
grant execute on function public.lm_crea_manager(text, text, text) to authenticated;

create or replace function public.lm_admin_inviti() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  return jsonb_build_object(
    'codice', (select codice from public.inviti where attivo order by creato_il desc limit 1),
    'attesa', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'nick', m.nick, 'email', u.email, 'creato_il', m.creato_il) order by m.creato_il)
       from public.manager m left join auth.users u on u.id = m.id where not m.approvato), '[]'::jsonb));
end $$;

create or replace function public.lm_admin_approva(p_manager uuid, p_si boolean) returns void
language plpgsql volatile security definer set search_path = public as $$
declare n text;
begin
  perform public.lm_solo_admin();
  select nick into n from public.manager where id = p_manager and not approvato;
  if n is null then raise exception 'Richiesta non trovata'; end if;
  if p_si then update public.manager set approvato = true, bloccato = false where id = p_manager;
  else delete from public.manager where id = p_manager; end if;
  perform public.lm_log(case when p_si then 'approva' else 'rifiuta' end, jsonb_build_object('manager', p_manager, 'nick', n));
end $$;

create or replace function public.lm_admin_codice(p_codice text) returns text
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  p_codice := upper(trim(p_codice));
  if p_codice !~ '^[A-Z0-9-]{4,20}$' then raise exception 'Il codice deve avere da 4 a 20 lettere, numeri o trattini'; end if;
  update public.inviti set attivo = false;
  insert into public.inviti (codice) values (p_codice) on conflict (codice) do update set attivo = true;
  perform public.lm_log('codice', jsonb_build_object('codice', p_codice));
  return p_codice;
end $$;
revoke all on function public.lm_admin_inviti(), public.lm_admin_approva(uuid, boolean), public.lm_admin_codice(text) from public, anon;
grant execute on function public.lm_admin_inviti(), public.lm_admin_approva(uuid, boolean), public.lm_admin_codice(text) to authenticated;

-- 10) il primo club: si sceglie tra tutti i club liberi dell'ultima serie caricata
create or replace function public.lm_club_iniziali() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager; cat public.categorie;
begin
  select * into m from public.manager where id = uid;
  if m.id is null then raise exception 'Crea prima il profilo'; end if;
  if not m.approvato then raise exception 'Aspetta che Luca approvi la tua richiesta'; end if;
  select * into cat from public.categorie where paese = m.paese order by livello desc limit 1;
  return coalesce((select jsonb_agg(x order by (x->>'stelle')::numeric desc, x->>'nome') from (
    select jsonb_build_object('id', k.id, 'nome', k.nome, 'citta', k.citta, 'colore1', k.colore1, 'colore2', k.colore2,
      'stemma_disegno', k.stemma_disegno, 'stemma_forma', k.stemma_forma, 'stadio', k.stadio_nome, 'posti', k.posti, 'tifosi', k.tifosi,
      'stelle', public.lm_stelle(round(public.lm_forza(k.id))::int), 'eta', (select round(avg(eta), 1) from public.giocatori where club_id = k.id),
      'budget', k.soldi, 'girone', (select numero from public.gironi where id = k.girone_id), 'categoria', cat.nome) x
    from public.club k join public.gironi g on g.id = k.girone_id
    where g.categoria_id = cat.id and k.manager_id is null) q), '[]'::jsonb);
end $$;

create or replace function public.lm_scegli_iniziale(p_club int) returns void
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); x jsonb;
begin
  if exists (select 1 from public.carriera where manager_id = uid) then raise exception 'Il primo club l''hai già scelto: ora cerca tra i club liberi'; end if;
  select e into x from jsonb_array_elements(public.lm_club_iniziali()) e where (e->>'id')::int = p_club;
  if x is null then raise exception 'Questo club non è più libero: ricarica'; end if;
  perform public.lm_prendi_club(uid, p_club, (x->>'budget')::bigint, 'Inizi la carriera in');
end $$;

select 'Mondo vero pronto: ' || (select count(*) from public.club) || ' club, ' || (select count(*) from public.giocatori) || ' giocatori. Codice d''invito: ' || (select codice from public.inviti where attivo limit 1) as esito;
