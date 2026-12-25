-- ============================================================
-- La Scalata · Passo 8: pannello admin e prova con i tester
-- Impostazioni del gioco, tester, account bloccati, feedback, avvisi,
-- regali, partite di prova, registro admin.
-- ============================================================

alter table public.manager add column if not exists tester boolean not null default false;
alter table public.manager add column if not exists bloccato boolean not null default false;
alter table public.partite add column if not exists prova boolean not null default false;

-- ---------- impostazioni del gioco ----------
create table if not exists public.impostazioni (
  chiave text primary key,
  valore jsonb not null
);
alter table public.impostazioni enable row level security;
drop policy if exists "impostazioni lette" on public.impostazioni;
create policy "impostazioni lette" on public.impostazioni for select using (true);
grant select on public.impostazioni to anon, authenticated;
insert into public.impostazioni (chiave, valore) values
  ('iscrizioni', 'true'), ('solo_tester', 'false'), ('aste', 'true'), ('chat', 'true'), ('pagamenti', 'true'),
  ('manutenzione', '{"on": false, "testo": "Lavori in corso: torniamo tra poco!"}'), ('prova_ripeti', '"no"')
on conflict (chiave) do nothing;

create or replace function public.lm_imp(k text) returns jsonb
language sql stable security definer set search_path = public as $$ select valore from public.impostazioni where chiave = k $$;
create or replace function public.lm_on(k text) returns boolean
language sql stable security definer set search_path = public as $$ select coalesce((select valore = 'true'::jsonb from public.impostazioni where chiave = k), true) $$;

create or replace function public.lm_e_admin() returns boolean
language sql stable security definer set search_path = public as $$ select coalesce((select admin from public.manager where id = auth.uid()), false) $$;
create or replace function public.lm_solo_admin() returns void
language plpgsql stable security definer set search_path = public as $$
begin if not public.lm_e_admin() then raise exception 'Solo l''admin'; end if; end $$;

-- ---------- registro admin ----------
create table if not exists public.admin_log (
  id bigserial primary key,
  admin uuid,
  azione text not null,
  dettagli jsonb not null default '{}',
  creato timestamptz not null default now()
);
alter table public.admin_log enable row level security;
revoke all on public.admin_log from anon, authenticated;
create or replace function public.lm_log(p_azione text, p_dettagli jsonb) returns void
language sql volatile security definer set search_path = public as $$
  insert into public.admin_log (admin, azione, dettagli) values (auth.uid(), p_azione, coalesce(p_dettagli, '{}')) $$;

-- ---------- i blocchi valgono sul server (non solo sul telefono) ----------
create or replace function public.lm_trg_regole() returns trigger
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then return new; end if;  -- lavori del server
  if coalesce((select bloccato from public.manager where id = uid), false) then raise exception 'Il tuo account è bloccato'; end if;
  if public.lm_e_admin() then return new; end if;
  if (public.lm_imp('manutenzione')->>'on')::boolean then raise exception 'Il gioco è in manutenzione'; end if;
  if tg_table_name in ('messaggi', 'privati') and not public.lm_on('chat') then raise exception 'La chat è chiusa per ora'; end if;
  if tg_table_name in ('rilanci', 'aste') and not public.lm_on('aste') then raise exception 'Le aste sono chiuse per ora'; end if;
  return new;
end $$;
drop trigger if exists lm_regole on public.messaggi;
create trigger lm_regole before insert on public.messaggi for each row execute function public.lm_trg_regole();
drop trigger if exists lm_regole on public.privati;
create trigger lm_regole before insert on public.privati for each row execute function public.lm_trg_regole();
drop trigger if exists lm_regole on public.rilanci;
create trigger lm_regole before insert on public.rilanci for each row execute function public.lm_trg_regole();
drop trigger if exists lm_regole on public.aste;
create trigger lm_regole before insert on public.aste for each row execute function public.lm_trg_regole();

create or replace function public.lm_trg_iscrizioni() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not public.lm_on('iscrizioni') then raise exception 'Le iscrizioni sono chiuse per ora'; end if;
  return new;
end $$;
drop trigger if exists lm_iscrizioni on public.manager;
create trigger lm_iscrizioni before insert on public.manager for each row execute function public.lm_trg_iscrizioni();

-- pagamenti: controllo in più prima di aprire Stripe
create or replace function public.lm_prepara_acquisto(p_prodotto text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare x jsonb := public.lm_prodotti()->p_prodotto; primo boolean; st int := public.lm_stagione_n();
begin
  if auth.uid() is null then raise exception 'Accedi di nuovo'; end if;
  if not public.lm_on('pagamenti') and not public.lm_e_admin() then raise exception 'I pagamenti sono chiusi per ora'; end if;
  if coalesce((select bloccato from public.manager where id = auth.uid()), false) then raise exception 'Il tuo account è bloccato'; end if;
  if x is null then raise exception 'Prodotto sconosciuto'; end if;
  if not exists (select 1 from public.club where manager_id = auth.uid()) then raise exception 'Prima crea il tuo club'; end if;
  if p_prodotto = 'pass' then
    if exists (select 1 from public.pass where manager_id = auth.uid() and stagione = st and premium) then raise exception 'Hai già il Pass di questa stagione'; end if;
    return x || jsonb_build_object('descr', 'Percorso Pass della Stagione ' || st || ': Talenti, ricariche, maglia e stemma');
  end if;
  primo := not exists (select 1 from public.acquisti a where a.manager_id = auth.uid() and a.prodotto <> 'pass');
  return x || jsonb_build_object('descr', case when primo then 'Primo acquisto: Talenti doppi (' || ((x->>'talenti')::int * 2) || ')' else 'Talenti per La Scalata' end);
end $$;

-- le partite di prova non contano nelle 2 amichevoli al giorno
create or replace function public.lm_amichevoli_giorno(p_club int, p_quando timestamptz) returns int
language sql stable as $$ select count(*)::int from public.partite where amichevole and not prova and torneo_id is null and p_club in (casa, trasferta)
  and (inizio at time zone 'Europe/Rome')::date = (p_quando at time zone 'Europe/Rome')::date $$;

-- ---------- feedback dei tester ----------
create table if not exists public.feedback (
  id bigserial primary key,
  manager_id uuid not null references public.manager(id) on delete cascade,
  tipo text not null check (tipo in ('bug', 'idea', 'like')),
  testo text not null,
  pagina text,
  telefono text,
  foto text,
  stato text not null default 'nuovo' check (stato in ('nuovo', 'letto', 'fatto')),
  risposta text,
  creato timestamptz not null default now()
);
alter table public.feedback enable row level security;
drop policy if exists "feedback miei" on public.feedback;
create policy "feedback miei" on public.feedback for select to authenticated using (manager_id = auth.uid());
grant select on public.feedback to authenticated;

create or replace function public.lm_feedback(p_tipo text, p_testo text, p_pagina text, p_telefono text, p_foto text) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare fid bigint;
begin
  if auth.uid() is null then raise exception 'Accedi di nuovo'; end if;
  if length(trim(coalesce(p_testo, ''))) < 3 then raise exception 'Scrivi qualcosa'; end if;
  if (select count(*) from public.feedback where manager_id = auth.uid() and creato > now() - interval '1 hour') >= 20 then
    raise exception 'Troppi messaggi in un''ora: riprova più tardi'; end if;
  if p_foto is not null and p_foto not like '%/club/' || (select id::text from public.club where manager_id = auth.uid()) || '/%' then p_foto := null; end if;
  insert into public.feedback (manager_id, tipo, testo, pagina, telefono, foto)
    values (auth.uid(), p_tipo, left(trim(p_testo), 2000), left(p_pagina, 60), left(p_telefono, 200), p_foto) returning id into fid;
  return fid;
end $$;

-- ---------- avvisi ----------
create table if not exists public.avvisi (
  id bigserial primary key,
  testo text not null,
  a text not null default 'tutti',   -- tutti | tester | codice paese
  attivo boolean not null default true,
  fino timestamptz,
  creato timestamptz not null default now()
);
create table if not exists public.avvisi_chiusi (
  avviso_id bigint references public.avvisi(id) on delete cascade,
  manager_id uuid references public.manager(id) on delete cascade,
  primary key (avviso_id, manager_id)
);
alter table public.avvisi enable row level security;
alter table public.avvisi_chiusi enable row level security;
revoke all on public.avvisi, public.avvisi_chiusi from anon, authenticated;

create or replace function public.lm_chiudi_avviso(p_id bigint) returns void
language sql volatile security definer set search_path = public as $$
  insert into public.avvisi_chiusi values (p_id, auth.uid()) on conflict do nothing $$;

-- ---------- quello che serve al telefono all'avvio ----------
create or replace function public.lm_stato_gioco() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'imp', (select jsonb_object_agg(chiave, valore) from public.impostazioni),
    'tester', coalesce((select tester from public.manager where id = auth.uid()), false),
    'admin', public.lm_e_admin(),
    'bloccato', coalesce((select bloccato from public.manager where id = auth.uid()), false),
    'avvisi', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'testo', a.testo) order by a.id desc), '[]') from public.avvisi a
      where a.attivo and (a.fino is null or a.fino > now())
        and (a.a = 'tutti' or (a.a = 'tester' and coalesce((select tester from public.manager where id = auth.uid()), false))
             or a.a = (select paese from public.manager where id = auth.uid()))
        and not exists (select 1 from public.avvisi_chiusi c where c.avviso_id = a.id and c.manager_id = auth.uid())))
$$;

-- ---------- ADMIN ----------
create or replace function public.lm_admin_panoramica() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  return jsonb_build_object(
    'manager', (select count(*) from public.manager),
    'online', (select count(*) from public.manager where visto_ora > now() - interval '5 minutes'),
    'tester', (select count(*) from public.manager where tester),
    'bloccati', (select count(*) from public.manager where bloccato),
    'nuovi_oggi', (select count(*) from public.manager where creato_il >= (date_trunc('day', now() at time zone 'Europe/Rome') at time zone 'Europe/Rome')),
    'partite_oggi', (select count(*) from public.partite where (inizio at time zone 'Europe/Rome')::date = (now() at time zone 'Europe/Rome')::date),
    'in_corso', (select count(*) from public.partite where stato = 'in_corso'),
    'ultima_chiusa', (select max(inizio) from public.partite where stato = 'finita' and inizio > now() - interval '2 days'),
    'feedback_nuovi', (select count(*) from public.feedback where stato = 'nuovo'),
    'segnalazioni', (select count(*) from public.segnalazioni s where not s.vista),
    'immagini', (select count(*) from public.club where stemma_img_attesa is not null or maglia_img_attesa is not null),
    'incasso_mese', (select coalesce(sum(cent), 0) from public.acquisti where creato >= date_trunc('month', now())),
    'incasso_oggi', (select coalesce(sum(cent), 0) from public.acquisti where creato >= (date_trunc('day', now() at time zone 'Europe/Rome') at time zone 'Europe/Rome')),
    'stagione', (select jsonb_build_object('numero', numero, 'inizio', inizio, 'stato', stato) from public.stagioni where stato = 'attiva' order by numero desc limit 1),
    'prima_partita', (select min(p.inizio) from public.partite p join public.stagioni s on s.id = p.stagione_id where s.stato = 'attiva' and not p.amichevole),
    'ultima_partita', (select max(p.inizio) from public.partite p join public.stagioni s on s.id = p.stagione_id where s.stato = 'attiva' and not p.amichevole));
end $$;

create or replace function public.lm_admin_manager(p_cerca text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  return (select coalesce(jsonb_agg(z order by z.visto desc nulls last), '[]') from (
    select m.id, m.nick, m.paese, m.talenti, m.tester, m.bloccato, m.admin, m.visto_ora as visto, m.creato_il,
      c.id as club_id, c.nome as club, c.soldi, cat.nome as categoria
    from public.manager m left join public.club c on c.manager_id = m.id
      left join public.gironi g on g.id = c.girone_id left join public.categorie cat on cat.id = g.categoria_id
    where coalesce(p_cerca, '') = '' or m.nick ilike '%' || p_cerca || '%' or c.nome ilike '%' || p_cerca || '%'
    order by m.visto_ora desc nulls last limit 50) z);
end $$;

create or replace function public.lm_admin_azione(p_manager uuid, p_azione text, p_valore numeric, p_motivo text) returns text
language plpgsql volatile security definer set search_path = public as $$
declare m public.manager; cid int; n int;
begin
  perform public.lm_solo_admin();
  select * into m from public.manager where id = p_manager for update;
  if m.id is null then raise exception 'Manager non trovato'; end if;
  select id into cid from public.club where manager_id = m.id;
  if p_azione = 'talenti' then
    if m.talenti + p_valore < 0 then raise exception 'Non può andare sotto zero'; end if;
    update public.manager set talenti = talenti + p_valore::int where id = m.id;
  elsif p_azione = 'soldi' then
    if cid is null then raise exception 'Non ha un club'; end if;
    perform public.lm_movimento(cid, coalesce(nullif(p_motivo, ''), 'Admin'), p_valore::bigint);
  elsif p_azione = 'tester' then update public.manager set tester = p_valore > 0 where id = m.id;
  elsif p_azione = 'blocca' then
    if m.admin then raise exception 'Non puoi bloccare un admin'; end if;
    update public.manager set bloccato = p_valore > 0 where id = m.id;
  elsif p_azione = 'ricarica' then
    if cid is null then raise exception 'Non ha un club'; end if;
    update public.giocatori set fiato = 100, morale = 5 where club_id = cid;
  elsif p_azione = 'cancella' then
    if m.admin then raise exception 'Non puoi cancellare un admin'; end if;
    if exists (select 1 from public.partite p where p.stato = 'in_corso' and cid in (p.casa, p.trasferta)) then raise exception 'Ha una partita in corso: riprova dopo'; end if;
    update public.club set manager_id = null where id = cid;      -- il club torna al computer
    delete from public.manager where id = m.id;
  else raise exception 'Azione sconosciuta';
  end if;
  perform public.lm_log(p_azione, jsonb_build_object('manager', m.nick, 'valore', p_valore, 'motivo', p_motivo));
  return 'Fatto';
end $$;

create or replace function public.lm_admin_feedback(p_stato text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  return (select coalesce(jsonb_agg(z order by z.creato desc), '[]') from (
    select f.*, m.nick, c.id as club_id from public.feedback f join public.manager m on m.id = f.manager_id left join public.club c on c.manager_id = m.id
    where p_stato is null or f.stato = p_stato or (p_stato = 'aperti' and f.stato <> 'fatto') order by f.creato desc limit 100) z);
end $$;

create or replace function public.lm_admin_feedback_stato(p_id bigint, p_stato text, p_risposta text) returns void
language plpgsql volatile security definer set search_path = public as $$
declare f public.feedback;
begin
  perform public.lm_solo_admin();
  select * into f from public.feedback where id = p_id;
  if f.id is null then raise exception 'Feedback non trovato'; end if;
  update public.feedback set stato = coalesce(p_stato, stato), risposta = coalesce(nullif(p_risposta, ''), risposta) where id = p_id;
  if coalesce(p_risposta, '') <> '' then
    insert into public.privati (da, a, testo) values (auth.uid(), f.manager_id, left('💡 Risposta al tuo feedback: ' || p_risposta, 300));
  elsif p_stato = 'fatto' and f.stato <> 'fatto' then
    insert into public.privati (da, a, testo) values (auth.uid(), f.manager_id, left('✅ Fatto! Grazie per il suggerimento: «' || f.testo, 296) || '»');
  end if;
end $$;

create or replace function public.lm_admin_imposta(p_chiave text, p_valore jsonb) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  if p_chiave not in ('iscrizioni', 'solo_tester', 'aste', 'chat', 'pagamenti', 'manutenzione', 'prova_ripeti') then raise exception 'Impostazione sconosciuta'; end if;
  insert into public.impostazioni values (p_chiave, p_valore) on conflict (chiave) do update set valore = excluded.valore;
  perform public.lm_log('imposta', jsonb_build_object(p_chiave, p_valore));
end $$;

create or replace function public.lm_admin_avviso(p_testo text, p_a text, p_ore int) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  if length(trim(coalesce(p_testo, ''))) < 2 then raise exception 'Scrivi il testo dell''avviso'; end if;
  insert into public.avvisi (testo, a, fino) values (left(trim(p_testo), 300), coalesce(nullif(p_a, ''), 'tutti'),
    case when coalesce(p_ore, 0) > 0 then now() + make_interval(hours => p_ore) end);
  perform public.lm_log('avviso', jsonb_build_object('testo', p_testo, 'a', p_a));
end $$;

create or replace function public.lm_admin_avvisi() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  return (select coalesce(jsonb_agg(a order by a.id desc), '[]') from (select * from public.avvisi order by id desc limit 20) a);
end $$;

create or replace function public.lm_admin_spegni_avviso(p_id bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
begin perform public.lm_solo_admin(); update public.avvisi set attivo = false where id = p_id; end $$;

create or replace function public.lm_admin_regalo(p_tipo text, p_valore int, p_a text) returns int
language plpgsql volatile security definer set search_path = public as $$
declare n int := 0; r record;
begin
  perform public.lm_solo_admin();
  for r in select m.id from public.manager m where not m.bloccato and (p_a = 'tutti' or (p_a = 'tester' and m.tester) or m.paese = p_a) loop
    if p_tipo = 't' then update public.manager set talenti = talenti + least(100, greatest(1, p_valore)) where id = r.id;
    elsif p_tipo in ('bronzo', 'argento', 'oro') then perform public.lm_dai_carta(r.id, p_tipo, 'Regalo della Scalata');
    elsif p_tipo = 'fiato' then perform public.lm_applica_premio(r.id, '{"k":"fiato"}');
    else raise exception 'Regalo sconosciuto'; end if;
    n := n + 1;
  end loop;
  perform public.lm_log('regalo', jsonb_build_object('tipo', p_tipo, 'valore', p_valore, 'a', p_a, 'quanti', n));
  return n;
end $$;

-- sposta l'inizio della stagione attiva (solo se non è ancora iniziata)
create or replace function public.lm_admin_sposta_stagione(p_inizio date) returns text
language plpgsql volatile security definer set search_path = public as $$
declare s public.stagioni; d int;
begin
  perform public.lm_solo_admin();
  select * into s from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  if exists (select 1 from public.partite where stagione_id = s.id and not amichevole and stato <> 'programmata') then
    raise exception 'La stagione è già iniziata: non si può spostare'; end if;
  if p_inizio < (now() at time zone 'Europe/Rome')::date + 1 then raise exception 'Scegli un giorno da domani in poi'; end if;
  d := p_inizio - s.inizio;
  update public.partite set inizio = inizio + make_interval(days => d) where stagione_id = s.id and not amichevole and stato = 'programmata';
  update public.stagioni set inizio = p_inizio where id = s.id;
  perform public.lm_log('sposta_stagione', jsonb_build_object('da', s.inizio, 'a', p_inizio));
  return 'Stagione ' || s.numero || ' spostata di ' || d || ' giorni';
end $$;

-- partite di prova: ogni tester (con club) contro un club del computer del suo girone
create or replace function public.lm_partite_prova(p_quando timestamptz) returns int
language plpgsql volatile security definer set search_path = public as $$
declare r record; avv int; st int; n int := 0;
begin
  select id into st from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  for r in select c.id, c.girone_id from public.club c join public.manager m on m.id = c.manager_id where m.tester and not m.bloccato loop
    continue when not public.lm_libero(r.id, p_quando);
    select id into avv from public.club where girone_id = r.girone_id and manager_id is null order by random() limit 1;
    continue when avv is null or not public.lm_libero(avv, p_quando);
    insert into public.partite (stagione_id, girone_id, giornata, casa, trasferta, inizio, amichevole, prova)
      values (st, null, null, r.id, avv, p_quando, true, true);
    n := n + 1;
  end loop;
  return n;
end $$;

create or replace function public.lm_admin_partite_prova() returns int
language plpgsql volatile security definer set search_path = public as $$
declare n int;
begin
  perform public.lm_solo_admin();
  n := public.lm_partite_prova(date_trunc('minute', now()) + interval '2 minutes');
  perform public.lm_log('partite_prova', jsonb_build_object('quante', n));
  return n;
end $$;

-- ripetizione automatica (cron ogni minuto): 'ora' = ogni ora a :00, 'sera' = ogni giorno alle 21:00 ora italiana
create or replace function public.lm_prova_auto() returns void
language plpgsql volatile security definer set search_path = public as $$
declare r text := public.lm_imp('prova_ripeti') #>> '{}'; t timestamp := (now() at time zone 'Europe/Rome');
begin
  if r = 'ora' and extract(minute from t) = 58 then
    perform public.lm_partite_prova(date_trunc('hour', now()) + interval '1 hour');
  elsif r = 'sera' and extract(hour from t) = 20 and extract(minute from t) = 58 then
    perform public.lm_partite_prova(date_trunc('hour', now()) + interval '1 hour');
  end if;
end $$;

create or replace function public.lm_admin_log() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  return (select coalesce(jsonb_agg(z order by z.id desc), '[]') from (
    select l.id, l.azione, l.dettagli, l.creato, m.nick from public.admin_log l left join public.manager m on m.id = l.admin order by l.id desc limit 50) z);
end $$;

-- ---------- permessi ----------
do $$ declare f text; begin
  foreach f in array array['lm_stato_gioco()', 'lm_feedback(text, text, text, text, text)', 'lm_chiudi_avviso(bigint)', 'lm_prepara_acquisto(text)',
    'lm_admin_panoramica()', 'lm_admin_manager(text)', 'lm_admin_azione(uuid, text, numeric, text)', 'lm_admin_feedback(text)',
    'lm_admin_feedback_stato(bigint, text, text)', 'lm_admin_imposta(text, jsonb)', 'lm_admin_avviso(text, text, int)', 'lm_admin_avvisi()',
    'lm_admin_spegni_avviso(bigint)', 'lm_admin_regalo(text, int, text)', 'lm_admin_sposta_stagione(date)', 'lm_admin_partite_prova()', 'lm_admin_log()'] loop
    execute 'revoke all on function public.' || f || ' from public, anon';
    execute 'grant execute on function public.' || f || ' to authenticated';
  end loop;
  foreach f in array array['lm_partite_prova(timestamptz)', 'lm_prova_auto()', 'lm_log(text, jsonb)', 'lm_amichevoli_giorno(int, timestamptz)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon, authenticated';
  end loop;
end $$;

select cron.unschedule(jobid) from cron.job where jobname = 'lm-prova';
select cron.schedule('lm-prova', '* * * * *', 'select public.lm_prova_auto()');

-- Luca è tester anche lui, così vede il tasto Feedback
update public.manager set tester = true where admin;

select 'Pannello admin pronto' as esito;
