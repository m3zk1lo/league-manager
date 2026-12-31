-- Prova gratuita, 10 € all'anno, salvataggio della carriera da solo sul server.
-- Parte SPENTO: finché l'admin non lo accende, è tutto gratis come prima.
-- Va eseguito dopo il 83. Si può rieseguire senza danni. Resta fuori dal motore offline.

create table if not exists public.abbonamenti (
  manager_id uuid primary key references public.manager(id) on delete cascade,
  prima_stagione int,            -- la stagione in cui si è iscritto (vuoto = c'era già)
  pagato_fino timestamptz,
  scaduto_dal timestamptz        -- quando è finito il diritto: da qui partono i 3 giorni
);
create table if not exists public.carriere_salvate (
  manager_id uuid primary key references public.manager(id) on delete cascade,
  stagione int not null,
  finita_il timestamptz,         -- senza pagare: quando è finita la stagione gratis (da qui 10 giorni)
  bytes int not null,
  salvata_il timestamptz not null default now()
);
alter table public.abbonamenti enable row level security;
alter table public.carriere_salvate enable row level security;
revoke all on public.abbonamenti, public.carriere_salvate from anon, authenticated;
grant select on public.abbonamenti, public.carriere_salvate to authenticated;
drop policy if exists il_mio on public.abbonamenti;
create policy il_mio on public.abbonamenti for select to authenticated using (manager_id = auth.uid() and public.lm_iscritto());
drop policy if exists la_mia on public.carriere_salvate;
create policy la_mia on public.carriere_salvate for select to authenticated using (manager_id = auth.uid() and public.lm_iscritto());

create or replace function public.lm_abbonamenti_on() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select (valore->>'on')::boolean from public.impostazioni where chiave = 'abbonamenti'), false) $$;

-- coperto = può giocare senza scadenze: interruttore spento, admin, pagato o ancora nella stagione gratis
create or replace function public.lm_coperto(p_mgr uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select not public.lm_abbonamenti_on()
    or coalesce((select admin from public.manager where id = p_mgr), false)
    or exists (select 1 from public.abbonamenti a where a.manager_id = p_mgr and a.pagato_fino > now())
    or public.lm_stagione_n() <= greatest(
         coalesce((select (valore->>'gratis_fino')::int from public.impostazioni where chiave = 'abbonamenti'), 1),
         coalesce((select prima_stagione from public.abbonamenti where manager_id = p_mgr), 0)) $$;

create or replace function public.lm_puo_online(p_mgr uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.lm_coperto(p_mgr)
    or coalesce((select scaduto_dal is null or now() < scaduto_dal + interval '3 days' from public.abbonamenti where manager_id = p_mgr), true) $$;

create or replace function public.lm_trg_nuovo_abbonamento() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.abbonamenti (manager_id, prima_stagione) values (new.id, public.lm_stagione_n()) on conflict do nothing;
  return new;
end $$;
drop trigger if exists nuovo_abbonamento on public.manager;
create trigger nuovo_abbonamento after insert on public.manager for each row execute function public.lm_trg_nuovo_abbonamento();
insert into public.abbonamenti (manager_id) select id from public.manager on conflict do nothing;

-- chi non può più giocare online non prende club e non si candida
create or replace function public.lm_trg_serve_abbonamento() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.manager_id is not null and not public.lm_puo_online(new.manager_id) then
    raise exception 'Per giocare online serve l''abbonamento (10 € all''anno)';
  end if;
  return new;
end $$;
drop trigger if exists serve_abbonamento on public.club;
create trigger serve_abbonamento before update of manager_id on public.club
  for each row when (new.manager_id is distinct from old.manager_id) execute function public.lm_trg_serve_abbonamento();
drop trigger if exists serve_abbonamento on public.candidature;
create trigger serve_abbonamento before insert on public.candidature for each row execute function public.lm_trg_serve_abbonamento();

-- il giro: segna le scadenze, toglie i club dopo 3 giorni, cancella le carriere dopo 10
create or replace function public.lm_abbonamenti_giro() returns void
language plpgsql volatile security definer set search_path = public as $$
declare r record;
begin
  update public.abbonamenti set scaduto_dal = null where scaduto_dal is not null and public.lm_coperto(manager_id);
  update public.abbonamenti set scaduto_dal = now() where scaduto_dal is null and not public.lm_coperto(manager_id);
  for r in select c.manager_id from public.club c where c.manager_id is not null and not public.lm_puo_online(c.manager_id) loop
    -- il club resta com'è (rosa, soldi, strutture) e passa al computer
    perform public.lm_lascia_club(r.manager_id, 'non rinnovato');
    perform public.lm_posta(r.manager_id, '⏳', 'La Scalata', 'La tua squadra è passata al computer',
      'Sono passati i 3 giorni senza abbonamento. Se paghi puoi riprendere un club libero.', 'club', null);
  end loop;
  update public.candidature set stato = 'scartata' where stato = 'attesa' and not public.lm_puo_online(manager_id);
  update public.carriere_salvate set finita_il = null where finita_il is not null and public.lm_coperto(manager_id);
  update public.carriere_salvate set finita_il = now() where finita_il is null and stagione >= 2 and not public.lm_coperto(manager_id);
  delete from public.carriere_salvate where finita_il < now() - interval '10 days' and not public.lm_coperto(manager_id);
end $$;

-- quello che il telefono deve sapere
create or replace function public.lm_mio_abbonamento() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); a public.abbonamenti; s public.carriere_salvate; ok boolean; old int;
begin
  if not public.lm_iscritto() then raise exception 'Serve un invito'; end if;
  select * into a from public.abbonamenti where manager_id = uid;
  select * into s from public.carriere_salvate where manager_id = uid;
  ok := public.lm_coperto(uid);
  select k.club_id into old from public.carriera k join public.club c on c.id = k.club_id and c.manager_id is null
    where k.manager_id = uid and k.esito = 'non rinnovato' order by k.id desc limit 1;
  return jsonb_build_object('attivo', public.lm_abbonamenti_on(), 'coperto', ok, 'pagato_fino', a.pagato_fino,
    'online', public.lm_puo_online(uid),
    'online_scade', case when not ok and a.scaduto_dal is not null then a.scaduto_dal + interval '3 days' end,
    'offline', case when s.manager_id is null then 'vuota' when not ok and s.finita_il is not null then 'bloccata' else 'si_gioca' end,
    'offline_cancella_il', case when not ok then s.finita_il + interval '10 days' end,
    'vecchio_club_libero', old,
    'come_pago', (select valore #>> '{}' from public.impostazioni where chiave = 'come_pago'));
end $$;

-- il telefono chiede il permesso e poi carica il file
create or replace function public.lm_carriera_salva(p_stagione int, p_bytes int) returns void
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); s public.carriere_salvate; ok boolean;
begin
  if not public.lm_iscritto() then raise exception 'Serve un invito'; end if;
  if p_stagione is null or p_stagione < 1 or p_bytes is null or p_bytes < 1 or p_bytes > 5000000 then raise exception 'Salvataggio non valido'; end if;
  select * into s from public.carriere_salvate where manager_id = uid for update;
  ok := public.lm_coperto(uid);
  if not ok and s.finita_il is not null then raise exception 'La stagione gratis è finita: paga per continuare o ricomincia da zero'; end if;
  insert into public.carriere_salvate (manager_id, stagione, finita_il, bytes)
    values (uid, p_stagione, case when not ok and p_stagione >= 2 then now() end, p_bytes)
    on conflict (manager_id) do update set stagione = excluded.stagione, finita_il = excluded.finita_il, bytes = excluded.bytes, salvata_il = now();
end $$;

create or replace function public.lm_carriera_ricomincia() returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  if not public.lm_iscritto() then raise exception 'Serve un invito'; end if;
  delete from public.carriere_salvate where manager_id = auth.uid();
end $$;

-- chi ha pagato tardi (o in tempo ma senza club) si riprende il vecchio, se è ancora libero
create or replace function public.lm_riprendi_club() returns int
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); old int;
begin
  if not public.lm_iscritto() then raise exception 'Serve un invito'; end if;
  old := (public.lm_mio_abbonamento()->>'vecchio_club_libero')::int;
  if old is null then raise exception 'Il tuo vecchio club non è più libero'; end if;
  perform public.lm_prendi_club(uid, old, 0, 'Bentornato!');
  return old;
end $$;

-- il file: uno per persona, nella sua cartella
insert into storage.buckets (id, name, public, file_size_limit) values ('salvataggi', 'salvataggi', false, 5000000) on conflict (id) do nothing;
create or replace function public.lm_file_carriera(p_nome text, p_scrivo boolean) returns boolean
language sql stable security definer set search_path = public as $$
  select p_nome = auth.uid()::text || '/carriera.gz' and public.lm_iscritto() and exists (
    select 1 from public.carriere_salvate s where s.manager_id = auth.uid()
      and case when p_scrivo then s.salvata_il > now() - interval '10 minutes'   -- serve il permesso appena chiesto
               else s.finita_il is null or public.lm_coperto(s.manager_id) end) $$;
drop policy if exists salvataggi_leggo on storage.objects;
create policy salvataggi_leggo on storage.objects for select to authenticated
  using (bucket_id = 'salvataggi' and (public.lm_file_carriera(name, false) or public.lm_file_carriera(name, true)));
drop policy if exists salvataggi_nuovo on storage.objects;
create policy salvataggi_nuovo on storage.objects for insert to authenticated
  with check (bucket_id = 'salvataggi' and public.lm_file_carriera(name, true));
drop policy if exists salvataggi_cambio on storage.objects;
create policy salvataggi_cambio on storage.objects for update to authenticated
  using (bucket_id = 'salvataggi' and public.lm_file_carriera(name, true))
  with check (bucket_id = 'salvataggi' and public.lm_file_carriera(name, true));

-- pannello admin
create or replace function public.lm_admin_abbonamenti(p_on boolean, p_gratis_fino int default null) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare v jsonb;
begin
  perform public.lm_solo_admin();
  v := jsonb_build_object('on', p_on, 'gratis_fino', coalesce(p_gratis_fino, public.lm_stagione_n()));
  insert into public.impostazioni values ('abbonamenti', v) on conflict (chiave) do update set valore = excluded.valore;
  perform public.lm_log('abbonamenti', v);
  perform public.lm_abbonamenti_giro();
  return v;
end $$;

-- il testo di «Come pago?»: lo scrive l'admin dal gioco, così i dati di pagamento non stanno nel codice
create or replace function public.lm_admin_come_pago(p_testo text) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  insert into public.impostazioni values ('come_pago', to_jsonb(left(trim(coalesce(p_testo, '')), 500))) on conflict (chiave) do update set valore = excluded.valore;
  perform public.lm_log('come_pago', '{}');
end $$;

create or replace function public.lm_admin_ha_pagato(p_mgr uuid, p_pagato boolean default true) returns timestamptz
language plpgsql volatile security definer set search_path = public as $$
declare fino timestamptz;
begin
  perform public.lm_solo_admin();
  -- un anno da oggi, o in coda all'anno già pagato; p_pagato = false corregge uno sbaglio
  update public.abbonamenti set pagato_fino = case when p_pagato then greatest(coalesce(pagato_fino, now()), now()) + interval '1 year' end
    where manager_id = p_mgr returning pagato_fino into fino;
  if not found then raise exception 'Manager non trovato'; end if;
  perform public.lm_log('ha_pagato', jsonb_build_object('manager', p_mgr, 'pagato', p_pagato, 'fino', fino));
  perform public.lm_abbonamenti_giro();
  return fino;
end $$;

create or replace function public.lm_admin_abbonati() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  return (select coalesce(jsonb_agg(jsonb_build_object('manager', m.id, 'nick', m.nick, 'club', c.nome, 'pagato_fino', a.pagato_fino,
      'coperto', public.lm_coperto(m.id), 'online', public.lm_puo_online(m.id), 'scaduto_dal', a.scaduto_dal) order by lower(m.nick)), '[]')
    from public.manager m join public.abbonamenti a on a.manager_id = m.id left join public.club c on c.manager_id = m.id);
end $$;

revoke all on function public.lm_abbonamenti_giro(), public.lm_trg_nuovo_abbonamento(), public.lm_trg_serve_abbonamento() from public, anon, authenticated;
revoke all on function public.lm_coperto(uuid), public.lm_puo_online(uuid) from public, anon, authenticated;
grant execute on function public.lm_abbonamenti_on(), public.lm_mio_abbonamento(), public.lm_carriera_salva(int, int), public.lm_carriera_ricomincia(),
  public.lm_riprendi_club(), public.lm_file_carriera(text, boolean), public.lm_admin_abbonamenti(boolean, int),
  public.lm_admin_ha_pagato(uuid, boolean), public.lm_admin_abbonati(), public.lm_admin_come_pago(text) to authenticated;

-- la stagione online nuova parte dopo i 3 giorni (solo quando gli abbonamenti sono accesi)
do $$
declare d text := pg_get_functiondef('public.lm_fine_stagione()'::regprocedure); vecchio text := '::date + 2, ''programmata''';
begin
  if position('lm_abbonamenti_on' in d) > 0 then return; end if;
  if position(vecchio in d) = 0 then raise exception 'lm_fine_stagione è diversa dal previsto'; end if;
  execute replace(d, vecchio, '::date + (case when public.lm_abbonamenti_on() then 4 else 2 end), ''programmata''');
end $$;

select cron.schedule('lm-abbonamenti', '*/5 * * * *', 'select public.lm_abbonamenti_giro()');
select 'Abbonamenti pronti (spenti)' as esito;
