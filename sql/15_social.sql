-- =====================================================================
-- League Manager: La Scalata · Passo 5b: il social
-- Regole (Pezzo 8): chat del girone con Segnala, filtro delle parolacce,
-- massimo 5 messaggi al minuto e Silenzia; messaggi privati aperti a
-- tutti, con l'opzione «solo amici» e Blocca; amici con richiesta.
-- Amichevoli e associazioni arrivano nei passi dopo.
-- Si può rieseguire.
-- =====================================================================

alter table public.manager add column if not exists solo_amici boolean not null default false;
alter table public.manager add column if not exists visto_ora timestamptz;

create table if not exists public.messaggi (
  id bigserial primary key,
  canale text not null,                 -- 'g:<girone>' (più avanti 'a:<associazione>')
  manager_id uuid not null references public.manager(id) on delete cascade,
  club_id int references public.club(id) on delete set null,
  testo text not null,
  quando timestamptz not null default now(),
  nascosto boolean not null default false
);
create index if not exists messaggi_canale_ix on public.messaggi (canale, id desc);
create index if not exists messaggi_autore_ix on public.messaggi (manager_id, quando desc);

create table if not exists public.privati (
  id bigserial primary key,
  da uuid not null references public.manager(id) on delete cascade,
  a uuid not null references public.manager(id) on delete cascade,
  testo text not null,
  quando timestamptz not null default now(),
  letto boolean not null default false
);
create index if not exists privati_a_ix on public.privati (a, id desc);
create index if not exists privati_da_ix on public.privati (da, id desc);

create table if not exists public.amici (
  da uuid not null references public.manager(id) on delete cascade,   -- chi ha chiesto
  a uuid not null references public.manager(id) on delete cascade,
  stato text not null default 'richiesta' check (stato in ('richiesta', 'amici')),
  quando timestamptz not null default now(),
  primary key (da, a)
);
create index if not exists amici_a_ix on public.amici (a);

create table if not exists public.blocchi (
  chi uuid not null references public.manager(id) on delete cascade,
  bloccato uuid not null references public.manager(id) on delete cascade,
  primary key (chi, bloccato)
);
create table if not exists public.silenziati (
  chi uuid not null references public.manager(id) on delete cascade,
  silenziato uuid not null references public.manager(id) on delete cascade,
  primary key (chi, silenziato)
);
create table if not exists public.segnalazioni (
  id bigserial primary key,
  da uuid not null references public.manager(id) on delete cascade,
  contro uuid not null references public.manager(id) on delete cascade,
  messaggio_id bigint,
  privato_id bigint,
  testo text,
  quando timestamptz not null default now(),
  vista boolean not null default false
);

alter table public.messaggi enable row level security;
alter table public.privati enable row level security;
alter table public.amici enable row level security;
alter table public.blocchi enable row level security;
alter table public.silenziati enable row level security;
alter table public.segnalazioni enable row level security;
drop policy if exists leggi on public.messaggi;
create policy leggi on public.messaggi for select using (
  not nascosto and canale = 'g:' || (select c.girone_id from public.club c where c.manager_id = auth.uid()));
drop policy if exists leggi on public.privati;
create policy leggi on public.privati for select using (da = auth.uid() or a = auth.uid());
drop policy if exists leggi on public.amici;
create policy leggi on public.amici for select using (da = auth.uid() or a = auth.uid());
drop policy if exists leggi on public.blocchi;
create policy leggi on public.blocchi for select using (chi = auth.uid());
drop policy if exists leggi on public.silenziati;
create policy leggi on public.silenziati for select using (chi = auth.uid());
drop policy if exists leggi on public.segnalazioni;
create policy leggi on public.segnalazioni for select using (exists (select 1 from public.manager m where m.id = auth.uid() and m.admin));
revoke all on public.messaggi, public.privati, public.amici, public.blocchi, public.silenziati, public.segnalazioni from anon, authenticated;
grant select on public.messaggi, public.privati, public.amici, public.blocchi, public.silenziati, public.segnalazioni to authenticated;

-- ---------- aiuti ----------
create or replace function public.lm_pulisci(t text) returns text
language sql immutable as $$
  select regexp_replace(t,
    '\m(cazz|merd|stronz|vaffancul|fancul|coglion|bastard|idiot|puttan|troi|minchi|porc[oa] ?d|dio ?(cane|porco|bestia)|madonn[ae] ?(puttan|troi)|fuck|shit|bitch|asshole|cunt|scheiss|arschloch|hijo ?de ?puta|puta|mierda|cabr[oó]n|connard|salope|encul|negr|froci|ricchion)\w*',
    '***', 'gi') $$;

create or replace function public.lm_amici_di(p uuid, q uuid) returns boolean
language sql stable as $$ select exists (select 1 from public.amici where stato = 'amici' and ((da = p and a = q) or (da = q and a = p))) $$;

create or replace function public.lm_troppi(p uuid) returns boolean
language sql stable as $$ select (select count(*) from public.messaggi where manager_id = p and quando > now() - interval '1 minute')
  + (select count(*) from public.privati where da = p and quando > now() - interval '1 minute') >= 5 $$;

create or replace function public.lm_testo_ok(t text) returns text
language plpgsql immutable as $$
begin
  t := btrim(coalesce(t, ''));
  if t = '' then raise exception 'Scrivi qualcosa'; end if;
  if length(t) > 300 then raise exception 'Massimo 300 lettere'; end if;
  return public.lm_pulisci(t);
end $$;

-- ---------- per il telefono ----------
create or replace function public.lm_ping() returns void
language sql volatile security definer set search_path = public as $$ update public.manager set visto_ora = now() where id = auth.uid() $$;

create or replace function public.lm_scrivi_girone(p_testo text) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare c public.club; t text; mid bigint;
begin
  select * into c from public.club where manager_id = auth.uid();
  if c.id is null then raise exception 'Prima crea il tuo club'; end if;
  t := public.lm_testo_ok(p_testo);
  if public.lm_troppi(auth.uid()) then raise exception 'Piano! Massimo 5 messaggi al minuto'; end if;
  insert into public.messaggi (canale, manager_id, club_id, testo) values ('g:' || c.girone_id, auth.uid(), c.id, t) returning id into mid;
  return mid;
end $$;

create or replace function public.lm_scrivi_privato(p_a uuid, p_testo text) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare t text; dest public.manager; pid bigint;
begin
  select * into dest from public.manager where id = p_a;
  if dest.id is null then raise exception 'Manager non trovato'; end if;
  if dest.id = auth.uid() then raise exception 'Non puoi scrivere a te stesso'; end if;
  if exists (select 1 from public.blocchi where chi = auth.uid() and bloccato = p_a) then raise exception 'Hai bloccato questo manager'; end if;
  if exists (select 1 from public.blocchi where chi = p_a and bloccato = auth.uid()) then raise exception 'Questo manager non riceve i tuoi messaggi'; end if;
  if dest.solo_amici and not public.lm_amici_di(auth.uid(), p_a) then raise exception 'Questo manager riceve messaggi solo dagli amici'; end if;
  t := public.lm_testo_ok(p_testo);
  if public.lm_troppi(auth.uid()) then raise exception 'Piano! Massimo 5 messaggi al minuto'; end if;
  insert into public.privati (da, a, testo) values (auth.uid(), p_a, t) returning id into pid;
  return pid;
end $$;

create or replace function public.lm_letti(p_da uuid) returns void
language sql volatile security definer set search_path = public as $$ update public.privati set letto = true where a = auth.uid() and da = p_da and not letto $$;

create or replace function public.lm_chiedi_amicizia(p_a uuid) returns text
language plpgsql volatile security definer set search_path = public as $$
begin
  if p_a = auth.uid() then raise exception 'Sei tu'; end if;
  if not exists (select 1 from public.manager where id = p_a) then raise exception 'Manager non trovato'; end if;
  if exists (select 1 from public.blocchi where (chi = p_a and bloccato = auth.uid()) or (chi = auth.uid() and bloccato = p_a)) then raise exception 'Non è possibile'; end if;
  if public.lm_amici_di(auth.uid(), p_a) then return 'Siete già amici'; end if;
  -- se l'altro aveva già chiesto, si diventa amici subito
  if exists (select 1 from public.amici where da = p_a and a = auth.uid()) then
    update public.amici set stato = 'amici', quando = now() where da = p_a and a = auth.uid();
    return 'Ora siete amici';
  end if;
  if (select count(*) from public.amici where da = auth.uid() and stato = 'richiesta' and quando > now() - interval '1 day') >= 20 then
    raise exception 'Troppe richieste oggi';
  end if;
  insert into public.amici (da, a) values (auth.uid(), p_a) on conflict do nothing;
  return 'Richiesta inviata';
end $$;

create or replace function public.lm_rispondi_amicizia(p_da uuid, p_ok boolean) returns text
language plpgsql volatile security definer set search_path = public as $$
begin
  if p_ok then
    update public.amici set stato = 'amici', quando = now() where da = p_da and a = auth.uid() and stato = 'richiesta';
    if not found then raise exception 'Richiesta non trovata'; end if;
    return 'Ora siete amici';
  end if;
  delete from public.amici where da = p_da and a = auth.uid() and stato = 'richiesta';
  return 'Richiesta rifiutata';
end $$;

create or replace function public.lm_togli_amico(p_altro uuid) returns text
language sql volatile security definer set search_path = public as $$
  delete from public.amici where (da = auth.uid() and a = p_altro) or (da = p_altro and a = auth.uid()); select 'Non siete più amici'::text $$;

create or replace function public.lm_blocca(p_altro uuid, p_si boolean) returns text
language plpgsql volatile security definer set search_path = public as $$
begin
  if p_altro = auth.uid() then raise exception 'Sei tu'; end if;
  if p_si then
    insert into public.blocchi values (auth.uid(), p_altro) on conflict do nothing;
    delete from public.amici where (da = auth.uid() and a = p_altro) or (da = p_altro and a = auth.uid());
    return 'Bloccato: non può più scriverti';
  end if;
  delete from public.blocchi where chi = auth.uid() and bloccato = p_altro;
  return 'Sbloccato';
end $$;

create or replace function public.lm_silenzia(p_altro uuid, p_si boolean) returns text
language plpgsql volatile security definer set search_path = public as $$
begin
  if p_si then insert into public.silenziati values (auth.uid(), p_altro) on conflict do nothing; return 'Non leggerai più i suoi messaggi nella chat';
  else delete from public.silenziati where chi = auth.uid() and silenziato = p_altro; return 'Di nuovo visibile'; end if;
end $$;

create or replace function public.lm_solo_amici(p_si boolean) returns void
language sql volatile security definer set search_path = public as $$ update public.manager set solo_amici = p_si where id = auth.uid() $$;

create or replace function public.lm_segnala(p_contro uuid, p_messaggio bigint, p_privato bigint, p_testo text) returns text
language plpgsql volatile security definer set search_path = public as $$
declare t text;
begin
  if p_contro = auth.uid() then raise exception 'Sei tu'; end if;
  if (select count(*) from public.segnalazioni where da = auth.uid() and quando > now() - interval '1 hour') >= 10 then raise exception 'Troppe segnalazioni: riprova più tardi'; end if;
  t := coalesce((select testo from public.messaggi where id = p_messaggio), (select testo from public.privati where id = p_privato and (a = auth.uid() or da = auth.uid())), left(p_testo, 300));
  insert into public.segnalazioni (da, contro, messaggio_id, privato_id, testo) values (auth.uid(), p_contro, p_messaggio, p_privato, t);
  return 'Segnalato all''admin';
end $$;

-- admin: guarda le segnalazioni, nasconde un messaggio
create or replace function public.lm_admin_segnalazioni() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not exists (select 1 from public.manager where id = auth.uid() and admin) then raise exception 'Solo per l''admin'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'da', d.nick, 'contro', c.nick, 'contro_id', s.contro, 'testo', s.testo,
      'messaggio_id', s.messaggio_id, 'quando', s.quando) order by s.id desc), '[]')
    from public.segnalazioni s join public.manager d on d.id = s.da join public.manager c on c.id = s.contro where not s.vista);
end $$;

create or replace function public.lm_admin_decidi_segnalazione(p_id bigint, p_nascondi boolean) returns text
language plpgsql volatile security definer set search_path = public as $$
declare s public.segnalazioni;
begin
  if not exists (select 1 from public.manager where id = auth.uid() and admin) then raise exception 'Solo per l''admin'; end if;
  select * into s from public.segnalazioni where id = p_id;
  if p_nascondi and s.messaggio_id is not null then update public.messaggi set nascosto = true where id = s.messaggio_id; end if;
  update public.segnalazioni set vista = true where id = p_id or (p_nascondi and messaggio_id = s.messaggio_id);
  return case when p_nascondi then 'Messaggio nascosto' else 'Segnalazione chiusa' end;
end $$;

-- la chat non tiene i messaggi del girone più vecchi di 30 giorni
create or replace function public.lm_pulizia_chat() returns void
language sql volatile security definer set search_path = public as $$
  delete from public.messaggi where quando < now() - interval '30 days' $$;

-- chi può chiamare cosa
revoke all on function public.lm_amici_di(uuid, uuid) from public, anon, authenticated;
revoke all on function public.lm_troppi(uuid) from public, anon, authenticated;
revoke all on function public.lm_pulizia_chat() from public, anon, authenticated;
do $$ declare f text; begin
  foreach f in array array['lm_ping()', 'lm_scrivi_girone(text)', 'lm_scrivi_privato(uuid, text)', 'lm_letti(uuid)', 'lm_chiedi_amicizia(uuid)',
    'lm_rispondi_amicizia(uuid, boolean)', 'lm_togli_amico(uuid)', 'lm_blocca(uuid, boolean)', 'lm_silenzia(uuid, boolean)', 'lm_solo_amici(boolean)',
    'lm_segnala(uuid, bigint, bigint, text)', 'lm_admin_segnalazioni()', 'lm_admin_decidi_segnalazione(bigint, boolean)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon';
    execute 'grant execute on function public.' || f || ' to authenticated';
  end loop;
end $$;

select cron.unschedule(jobid) from cron.job where jobname = 'lm-pulizia-chat';
select cron.schedule('lm-pulizia-chat', '20 3 * * *', 'select public.lm_pulizia_chat()');

select 'Social pronto' as esito;
