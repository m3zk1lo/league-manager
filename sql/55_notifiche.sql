-- 55 · Notifiche sul telefono (anche a gioco chiuso): ogni nuovo messaggio in Posta avvisa il manager.
create extension if not exists pg_net;

create table if not exists public.push_chiavi (
  id int primary key default 1 check (id = 1),
  pubblica text, privata text,
  segreto text not null default replace(gen_random_uuid()::text, '-', '')
);
insert into public.push_chiavi (id) values (1) on conflict (id) do nothing;

create table if not exists public.push_iscrizioni (
  endpoint text primary key,
  manager_id uuid not null references public.manager(id) on delete cascade,
  p256dh text not null,
  auth text not null,
  creata timestamptz not null default now()
);

-- chiavi e iscrizioni non si leggono dai telefoni
alter table public.push_chiavi enable row level security;
alter table public.push_iscrizioni enable row level security;
revoke all on public.push_chiavi, public.push_iscrizioni from anon, authenticated;
grant select, update on public.push_chiavi to service_role;
grant select, delete on public.push_iscrizioni to service_role;
grant select on public.posta to service_role;

create or replace function public.lm_push_iscrivi(p_endpoint text, p_p256dh text, p_auth text) returns void
language plpgsql volatile security definer set search_path = public as $$
declare prima uuid;
begin
  if auth.uid() is null or not exists (select 1 from manager where id = auth.uid()) then raise exception 'Devi entrare'; end if;
  -- solo i servizi di notifica veri dei telefoni
  if length(p_endpoint) > 1000 or p_endpoint !~ '^https://([a-z0-9-]+\.)*(fcm\.googleapis\.com|push\.services\.mozilla\.com|push\.apple\.com|notify\.windows\.com)/' then
    raise exception 'Questo telefono non è adatto alle notifiche';
  end if;
  select manager_id into prima from push_iscrizioni where endpoint = p_endpoint;
  insert into push_iscrizioni (endpoint, manager_id, p256dh, auth) values (p_endpoint, auth.uid(), p_p256dh, p_auth)
  on conflict (endpoint) do update set manager_id = auth.uid(), p256dh = excluded.p256dh, auth = excluded.auth;
  if prima is distinct from auth.uid() then
    insert into posta (manager_id, icona, mittente, titolo, testo)
    values (auth.uid(), '🔔', 'La Scalata', 'Notifiche attivate', 'Da ora ti avviso anche a gioco chiuso.');
  end if;
end $$;
revoke all on function public.lm_push_iscrivi(text, text, text) from public, anon;
grant execute on function public.lm_push_iscrivi(text, text, text) to authenticated;

create or replace function public.lm_push_avvisa() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from push_iscrizioni where manager_id = new.manager_id) then
    begin
      perform net.http_post(
        url := 'https://kqltgtdnuklvvlacqbka.supabase.co/functions/v1/Notifiche',
        headers := jsonb_build_object('Content-Type', 'application/json', 'x-lm-segreto', (select segreto from push_chiavi where id = 1)),
        body := jsonb_build_object('posta', new.id));
    exception when others then null; -- la Posta arriva anche se la notifica non parte
    end;
  end if;
  return new;
end $$;
drop trigger if exists lm_push_posta on public.posta;
create trigger lm_push_posta after insert on public.posta for each row execute function public.lm_push_avvisa();
