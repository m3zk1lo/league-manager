-- =====================================================================
-- League Manager: La Scalata · Passo 5d: le associazioni
-- Regole (Pezzo 8): gruppi fino a 20 manager con un capo, chat dei
-- membri, classifica delle associazioni (punti dalle vittorie dei membri
-- in campionato e coppa: 3 a vittoria, 1 a pareggio) e torneo interno a
-- eliminazione giocato con amichevoli (alle 22:15, rigori se pari).
-- Al vincitore del torneo: 5 Talenti e il trofeo dell'associazione.
-- Si può rieseguire.
-- =====================================================================

create table if not exists public.associazioni (
  id serial primary key,
  nome text not null,
  colore1 text not null default '#1d4ed8',
  colore2 text not null default '#f5c518',
  descrizione text not null default '',
  aperta boolean not null default true,       -- aperta: si entra subito; chiusa: serve l'ok del capo
  capo uuid references public.manager(id) on delete set null,
  punti int not null default 0,
  creata timestamptz not null default now()
);
create unique index if not exists associazioni_nome_uq on public.associazioni (lower(nome));

create table if not exists public.membri (
  associazione_id int not null references public.associazioni(id) on delete cascade,
  manager_id uuid not null unique references public.manager(id) on delete cascade,
  entrato timestamptz not null default now(),
  punti int not null default 0,
  primary key (associazione_id, manager_id)
);
create table if not exists public.richieste_ass (
  associazione_id int not null references public.associazioni(id) on delete cascade,
  manager_id uuid not null references public.manager(id) on delete cascade,
  quando timestamptz not null default now(),
  primary key (associazione_id, manager_id)
);
create table if not exists public.tornei (
  id serial primary key,
  associazione_id int not null references public.associazioni(id) on delete cascade,
  stato text not null default 'in_corso' check (stato in ('in_corso', 'finito')),
  n_turni int not null,
  vincitore int references public.club(id) on delete set null,
  creato timestamptz not null default now()
);
create table if not exists public.torneo_posti (
  torneo_id int not null references public.tornei(id) on delete cascade,
  turno int not null,
  pos int not null,
  club_id int references public.club(id) on delete set null,
  primary key (torneo_id, turno, pos)
);
alter table public.partite add column if not exists torneo_id int references public.tornei(id) on delete cascade;
create index if not exists partite_torneo_ix on public.partite (torneo_id, turno);

do $$ declare t text; begin
  foreach t in array array['associazioni', 'membri', 'tornei', 'torneo_posti'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists leggi on public.%I', t);
    execute format('create policy leggi on public.%I for select using (true)', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to anon, authenticated', t);
  end loop;
end $$;
alter table public.richieste_ass enable row level security;
drop policy if exists leggi on public.richieste_ass;
create policy leggi on public.richieste_ass for select using (manager_id = auth.uid()
  or exists (select 1 from public.associazioni a where a.id = associazione_id and a.capo = auth.uid()));
revoke all on public.richieste_ass from anon, authenticated;
grant select on public.richieste_ass to authenticated;

-- la chat: ora anche il canale dell'associazione
drop policy if exists leggi on public.messaggi;
create policy leggi on public.messaggi for select using (not nascosto and (
  canale = 'g:' || (select c.girone_id from public.club c where c.manager_id = auth.uid())
  or canale = 'a:' || (select m.associazione_id from public.membri m where m.manager_id = auth.uid())));

-- le amichevoli del torneo non contano nel limite di 2 al giorno
create or replace function public.lm_amichevoli_giorno(p_club int, p_quando timestamptz) returns int
language sql stable as $$ select count(*)::int from public.partite where amichevole and torneo_id is null and p_club in (casa, trasferta)
  and (inizio at time zone 'Europe/Rome')::date = (p_quando at time zone 'Europe/Rome')::date $$;

-- ---------- aiuti ----------
create or replace function public.lm_mia_ass() returns int
language sql stable as $$ select associazione_id from public.membri where manager_id = auth.uid() $$;

create or replace function public.lm_nome_ok(t text) returns text
language plpgsql immutable as $$
begin
  t := btrim(regexp_replace(coalesce(t, ''), '\s+', ' ', 'g'));
  if length(t) < 3 or length(t) > 30 then raise exception 'Il nome va da 3 a 30 lettere'; end if;
  if public.lm_pulisci(t) <> t then raise exception 'Questo nome non va bene'; end if;
  return t;
end $$;

-- ---------- per il telefono ----------
create or replace function public.lm_crea_ass(p_nome text, p_c1 text, p_c2 text, p_aperta boolean, p_descr text) returns int
language plpgsql volatile security definer set search_path = public as $$
declare n text := public.lm_nome_ok(p_nome); aid int;
begin
  if public.lm_mio_club() is null then raise exception 'Prima crea il tuo club'; end if;
  if public.lm_mia_ass() is not null then raise exception 'Sei già in un''associazione'; end if;
  if p_c1 !~ '^#[0-9a-fA-F]{6}$' or p_c2 !~ '^#[0-9a-fA-F]{6}$' then raise exception 'Colore non valido'; end if;
  if exists (select 1 from public.associazioni where lower(nome) = lower(n)) then raise exception 'Esiste già un''associazione con questo nome'; end if;
  insert into public.associazioni (nome, colore1, colore2, aperta, descrizione, capo)
    values (n, lower(p_c1), lower(p_c2), coalesce(p_aperta, true), left(public.lm_pulisci(coalesce(p_descr, '')), 200), auth.uid()) returning id into aid;
  insert into public.membri (associazione_id, manager_id) values (aid, auth.uid());
  delete from public.richieste_ass where manager_id = auth.uid();
  return aid;
end $$;

create or replace function public.lm_entra_ass(p_ass int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare a public.associazioni;
begin
  if public.lm_mio_club() is null then raise exception 'Prima crea il tuo club'; end if;
  if public.lm_mia_ass() is not null then raise exception 'Sei già in un''associazione'; end if;
  select * into a from public.associazioni where id = p_ass for update;
  if a.id is null then raise exception 'Associazione non trovata'; end if;
  if (select count(*) from public.membri where associazione_id = a.id) >= 20 then raise exception 'L''associazione è piena (20 membri)'; end if;
  if not a.aperta then
    insert into public.richieste_ass (associazione_id, manager_id) values (a.id, auth.uid()) on conflict do nothing;
    return 'Richiesta inviata al capo';
  end if;
  insert into public.membri (associazione_id, manager_id) values (a.id, auth.uid());
  delete from public.richieste_ass where manager_id = auth.uid();
  return 'Benvenuto in ' || a.nome;
end $$;

create or replace function public.lm_rispondi_ass(p_manager uuid, p_ok boolean) returns text
language plpgsql volatile security definer set search_path = public as $$
declare aid int := public.lm_mia_ass(); a public.associazioni;
begin
  select * into a from public.associazioni where id = aid for update;
  if a.capo is distinct from auth.uid() then raise exception 'Solo il capo può farlo'; end if;
  if not exists (select 1 from public.richieste_ass where associazione_id = aid and manager_id = p_manager) then raise exception 'Richiesta non trovata'; end if;
  delete from public.richieste_ass where associazione_id = aid and manager_id = p_manager;
  if not p_ok then return 'Richiesta rifiutata'; end if;
  if exists (select 1 from public.membri where manager_id = p_manager) then return 'È già in un''altra associazione'; end if;
  if (select count(*) from public.membri where associazione_id = aid) >= 20 then raise exception 'L''associazione è piena (20 membri)'; end if;
  insert into public.membri (associazione_id, manager_id) values (aid, p_manager);
  delete from public.richieste_ass where manager_id = p_manager;
  return 'Nuovo membro';
end $$;

create or replace function public.lm_esci_ass() returns text
language plpgsql volatile security definer set search_path = public as $$
declare aid int := public.lm_mia_ass(); a public.associazioni; nuovo uuid;
begin
  if aid is null then raise exception 'Non sei in un''associazione'; end if;
  select * into a from public.associazioni where id = aid for update;
  delete from public.membri where manager_id = auth.uid();
  if not exists (select 1 from public.membri where associazione_id = aid) then
    delete from public.associazioni where id = aid;
    return 'Eri l''ultimo: l''associazione è stata chiusa';
  end if;
  if a.capo = auth.uid() then
    select manager_id into nuovo from public.membri where associazione_id = aid order by entrato limit 1;
    update public.associazioni set capo = nuovo where id = aid;
  end if;
  return 'Sei uscito dall''associazione';
end $$;

create or replace function public.lm_capo_ass(p_azione text, p_manager uuid) returns text
language plpgsql volatile security definer set search_path = public as $$
declare aid int := public.lm_mia_ass(); a public.associazioni;
begin
  select * into a from public.associazioni where id = aid for update;
  if a.capo is distinct from auth.uid() then raise exception 'Solo il capo può farlo'; end if;
  if p_manager = auth.uid() then raise exception 'Sei tu'; end if;
  if not exists (select 1 from public.membri where associazione_id = aid and manager_id = p_manager) then raise exception 'Non è un membro'; end if;
  if p_azione = 'espelli' then delete from public.membri where associazione_id = aid and manager_id = p_manager; return 'Membro espulso';
  elsif p_azione = 'capo' then update public.associazioni set capo = p_manager where id = aid; return 'Nuovo capo';
  end if;
  raise exception 'Azione non valida';
end $$;

create or replace function public.lm_modifica_ass(p_c1 text, p_c2 text, p_aperta boolean, p_descr text) returns text
language plpgsql volatile security definer set search_path = public as $$
declare aid int := public.lm_mia_ass();
begin
  if (select capo from public.associazioni where id = aid) is distinct from auth.uid() then raise exception 'Solo il capo può farlo'; end if;
  if p_c1 !~ '^#[0-9a-fA-F]{6}$' or p_c2 !~ '^#[0-9a-fA-F]{6}$' then raise exception 'Colore non valido'; end if;
  update public.associazioni set colore1 = lower(p_c1), colore2 = lower(p_c2), aperta = coalesce(p_aperta, aperta),
    descrizione = left(public.lm_pulisci(coalesce(p_descr, '')), 200) where id = aid;
  return 'Salvato';
end $$;

create or replace function public.lm_scrivi_ass(p_testo text) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare aid int := public.lm_mia_ass(); t text; mid bigint;
begin
  if aid is null then raise exception 'Non sei in un''associazione'; end if;
  t := public.lm_testo_ok(p_testo);
  if public.lm_troppi(auth.uid()) then raise exception 'Piano! Massimo 5 messaggi al minuto'; end if;
  insert into public.messaggi (canale, manager_id, club_id, testo) values ('a:' || aid, auth.uid(), public.lm_mio_club(), t) returning id into mid;
  return mid;
end $$;

-- ---------- punti: 3 a vittoria, 1 a pareggio, in campionato e coppa ----------
create or replace function public.lm_punti_ass(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; cid int; pt int; mid uuid; aid int;
begin
  select * into p from public.partite where id = p_partita;
  if p.amichevole then return; end if;
  foreach cid in array array[p.casa, p.trasferta] loop
    select manager_id into mid from public.club where id = cid;
    if mid is null then continue; end if;
    select associazione_id into aid from public.membri where manager_id = mid;
    if aid is null then continue; end if;
    pt := case when p.vince is not null then (p.vince = cid)::int * 3
      when p.gol_casa = p.gol_trasferta then 1
      when (cid = p.casa) = (p.gol_casa > p.gol_trasferta) then 3 else 0 end;
    if pt > 0 then
      update public.membri set punti = punti + pt where manager_id = mid;
      update public.associazioni set punti = punti + pt where id = aid;
    end if;
  end loop;
end $$;

-- ---------- il torneo interno ----------
create or replace function public.lm_ora_torneo(p_turno_da_oggi int) returns timestamptz
language sql stable as $$ select ((((now() at time zone 'Europe/Rome')::date + p_turno_da_oggi) + time '22:15') at time zone 'Europe/Rome') $$;

create or replace function public.lm_torneo_partite(p_torneo int, p_turno int) returns int
language plpgsql volatile security definer set search_path = public as $$
declare np int; k int; a int; b int; n int := 0; q timestamptz; st int;
begin
  select count(*) into np from public.torneo_posti where torneo_id = p_torneo and turno = p_turno;
  q := public.lm_ora_torneo(0);
  if q < now() + interval '10 minutes' then q := public.lm_ora_torneo(1); end if;
  select id into st from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  for k in 1..(np / 2) loop
    select club_id into a from public.torneo_posti where torneo_id = p_torneo and turno = p_turno and pos = 2 * k - 1;
    select club_id into b from public.torneo_posti where torneo_id = p_torneo and turno = p_turno and pos = 2 * k;
    if a is not null and b is not null then
      insert into public.partite (stagione_id, casa, trasferta, inizio, amichevole, torneo_id, turno, pos, neutro)
        values (st, a, b, q, true, p_torneo, p_turno, k, np = 2);
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;

create or replace function public.lm_avvia_torneo() returns text
language plpgsql volatile security definer set search_path = public as $$
declare aid int := public.lm_mia_ass(); L int[]; n int; r int; sz int; byes int; pr int[]; i int; j int; tid int;
begin
  if (select capo from public.associazioni where id = aid) is distinct from auth.uid() then raise exception 'Solo il capo può avviare il torneo'; end if;
  if exists (select 1 from public.tornei where associazione_id = aid and stato = 'in_corso') then raise exception 'C''è già un torneo in corso'; end if;
  select array_agg(c.id order by random()) into L from public.membri m join public.club c on c.manager_id = m.manager_id where m.associazione_id = aid;
  n := coalesce(array_length(L, 1), 0);
  if n < 4 then raise exception 'Servono almeno 4 membri'; end if;
  r := ceil(ln(n) / ln(2))::int; sz := 1 << r; byes := sz - n;
  insert into public.tornei (associazione_id, n_turni) values (aid, r) returning id into tid;
  pr := '{}';
  for i in 1..byes loop pr := pr || L[i] || 0; end loop;
  i := byes + 1;
  while i <= n loop pr := pr || L[i] || L[i + 1]; i := i + 2; end loop;
  j := 0;
  for i in select g from generate_series(1, sz / 2) g order by random() loop
    j := j + 1;
    insert into public.torneo_posti values (tid, 1, 2 * j - 1, nullif(pr[2 * i - 1], 0)), (tid, 1, 2 * j, nullif(pr[2 * i], 0));
  end loop;
  perform public.lm_torneo_partite(tid, 1);
  return 'Torneo avviato: ' || n || ' squadre, si gioca alle 22:15';
end $$;

create or replace function public.lm_tornei_avanza() returns int
language plpgsql volatile security definer set search_path = public as $$
declare t public.tornei; tu int; np int; k int; a int; b int; w int; n int := 0; mid uuid; nm text;
begin
  for t in select * from public.tornei where stato = 'in_corso' loop
    select max(turno) into tu from public.torneo_posti where torneo_id = t.id;
    if exists (select 1 from public.partite where torneo_id = t.id and turno = tu and (stato <> 'finita' or vince is null)) then continue; end if;
    select count(*) into np from public.torneo_posti where torneo_id = t.id and turno = tu;
    if np <= 2 then
      select vince into w from public.partite where torneo_id = t.id and turno = tu limit 1;
      update public.tornei set stato = 'finito', vincitore = w where id = t.id;
      if w is not null then
        select nome into nm from public.associazioni where id = t.associazione_id;
        insert into public.trofei (club_id, coppa, nome, colore) values (w, 'torneo', 'Torneo ' || nm, '#a78bfa');
        update public.manager set talenti = talenti + 5 where id = (select manager_id from public.club where id = w);
      end if;
      n := n + 1; continue;
    end if;
    for k in 1..(np / 2) loop
      select club_id into a from public.torneo_posti where torneo_id = t.id and turno = tu and pos = 2 * k - 1;
      select club_id into b from public.torneo_posti where torneo_id = t.id and turno = tu and pos = 2 * k;
      if a is null or b is null then w := coalesce(a, b);
      else select vince into w from public.partite where torneo_id = t.id and turno = tu and pos = k limit 1; end if;
      insert into public.torneo_posti values (t.id, tu + 1, k, w) on conflict do nothing;
    end loop;
    perform public.lm_torneo_partite(t.id, tu + 1); n := n + 1;
  end loop;
  return n;
end $$;

-- ---------- la chiusura: anche le partite del torneo (rigori se pari) ----------
create or replace function public.lm_chiudi(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; rs public.risultati_segreti; k text; pc int; pt int; tit bigint[];
begin
  select * into p from public.partite where id = p_partita for update;
  if p.stato <> 'in_corso' then return; end if;
  select * into rs from public.risultati_segreti where partita_id = p.id;
  update public.partite set stato = 'finita', gol_casa = rs.gol_casa, gol_trasferta = rs.gol_trasferta, statistiche = rs.statistiche - 'pressing' where id = p.id;
  pc := case when rs.gol_casa > rs.gol_trasferta then 3 when rs.gol_casa = rs.gol_trasferta then 1 else 0 end;
  pt := case when rs.gol_trasferta > rs.gol_casa then 3 when rs.gol_casa = rs.gol_trasferta then 1 else 0 end;
  if p.amichevole then
    -- torneo dell'associazione: se finisce pari, rigori subito
    if p.torneo_id is not null then
      if rs.gol_casa = rs.gol_trasferta then perform public.lm_rigori(p.id);
      else update public.partite set vince = case when rs.gol_casa > rs.gol_trasferta then p.casa else p.trasferta end where id = p.id; end if;
    end if;
  elsif p.coppa_id is null then
    update public.classifica set giocate = giocate + 1, vinte = vinte + (pc = 3)::int, pari = pari + (pc = 1)::int, perse = perse + (pc = 0)::int,
      gol_fatti = gol_fatti + rs.gol_casa, gol_subiti = gol_subiti + rs.gol_trasferta, punti = punti + pc where club_id = p.casa;
    update public.classifica set giocate = giocate + 1, vinte = vinte + (pt = 3)::int, pari = pari + (pt = 1)::int, perse = perse + (pt = 0)::int,
      gol_fatti = gol_fatti + rs.gol_trasferta, gol_subiti = gol_subiti + rs.gol_casa, punti = punti + pt where club_id = p.trasferta;
  elsif p.gruppo is not null then
    update public.coppa_gironi set giocate = giocate + 1, vinte = vinte + (pc = 3)::int, pari = pari + (pc = 1)::int, perse = perse + (pc = 0)::int,
      gol_fatti = gol_fatti + rs.gol_casa, gol_subiti = gol_subiti + rs.gol_trasferta, punti = punti + pc where coppa_id = p.coppa_id and club_id = p.casa;
    update public.coppa_gironi set giocate = giocate + 1, vinte = vinte + (pt = 3)::int, pari = pari + (pt = 1)::int, perse = perse + (pt = 0)::int,
      gol_fatti = gol_fatti + rs.gol_trasferta, gol_subiti = gol_subiti + rs.gol_casa, punti = punti + pt where coppa_id = p.coppa_id and club_id = p.trasferta;
  else
    if rs.gol_casa = rs.gol_trasferta then perform public.lm_rigori(p.id);
    else update public.partite set vince = case when rs.gol_casa > rs.gol_trasferta then p.casa else p.trasferta end where id = p.id; end if;
  end if;
  select array_agg(x) into tit from public.formazioni f, unnest(f.titolari) x where f.partita_id = p.id;
  insert into public.tabellino (partita_id, giocatore_id, club_id, voto, gol, assist, titolare)
    select p.id, g.id, g.club_id, (rs.voti->>g.id::text)::numeric,
      (select count(*) from public.eventi e where e.partita_id = p.id and e.tipo = 'gol' and e.giocatore_id = g.id),
      (select count(*) from public.eventi e where e.partita_id = p.id and e.tipo = 'gol' and e.assist_id = g.id),
      g.id = any(tit)
    from public.giocatori g where g.id in (select (jsonb_object_keys(rs.voti))::bigint)
    on conflict do nothing;
  update public.giocatori g set fiato = greatest(0, fiato - ((25 - least(10, greatest(0, (g.qualita[11] - 30) / 5)))
      + case when (g.club_id = p.casa and (rs.statistiche->'pressing'->>0)::int = 2) or (g.club_id = p.trasferta and (rs.statistiche->'pressing'->>1)::int = 2) then 5 else 0 end) / case when p.amichevole then 2 else 1 end)
    where g.id in (select (jsonb_object_keys(rs.voti))::bigint);
  if p.amichevole then return; end if;   -- amichevole: il morale non cambia
  update public.giocatori set morale = least(5, morale + 1) where club_id = case when pc = 3 then p.casa when pt = 3 then p.trasferta end;
  update public.giocatori set morale = greatest(1, morale - 1) where club_id = case when pc = 0 then p.casa when pt = 0 then p.trasferta end;
end $$;

-- ---------- la sveglia: punti delle associazioni e turni del torneo ----------
create or replace function public.lm_tick() returns text
language plpgsql volatile security definer set search_path = public as $$
declare r record; a int := 0; c int := 0; cc int := 0; tt int := 0;
begin
  for r in select id from public.partite where stato = 'programmata' and inizio <= now() + interval '1 minute' order by inizio limit 1000 loop
    perform public.lm_simula(r.id); a := a + 1;
  end loop;
  for r in select id, coppa_id, amichevole, torneo_id from public.partite where stato = 'in_corso' and coalesce(fine, inizio + interval '12 minutes') <= now() order by inizio limit 2000 loop
    perform public.lm_chiudi(r.id); c := c + 1;
    if r.amichevole then if r.torneo_id is not null then tt := tt + 1; end if;
    else perform public.lm_punti_ass(r.id); end if;
    if r.amichevole then null;
    elsif r.coppa_id is null then perform public.lm_incassi(r.id); else perform public.lm_coppa_incassi(r.id); cc := cc + 1; end if;
  end loop;
  if cc > 0 or exists (select 1 from public.coppe where stato = 'in_corso' and tipo = 'eu' and not exists (select 1 from public.coppa_posti p where p.coppa_id = coppe.id) limit 1) then
    perform public.lm_coppe_avanza();
  end if;
  if tt > 0 then perform public.lm_tornei_avanza(); end if;
  for r in select id from public.club where lavoro is not null and lavoro_fine <= now() loop
    perform public.lm_fine_lavori(r.id);
  end loop;
  delete from public.partite_stato where partita_id in (select id from public.partite where stato = 'finita' and fine < now() - interval '1 hour');
  return a || ' calcolate, ' || c || ' chiuse';
end $$;



-- chi può chiamare cosa
revoke all on function public.lm_punti_ass(bigint) from public, anon, authenticated;
revoke all on function public.lm_torneo_partite(int, int) from public, anon, authenticated;
revoke all on function public.lm_tornei_avanza() from public, anon, authenticated;
revoke all on function public.lm_chiudi(bigint) from public, anon, authenticated;
revoke all on function public.lm_tick() from public, anon, authenticated;
revoke all on function public.lm_amichevoli_giorno(int, timestamptz) from public, anon, authenticated;
do $$ declare f text; begin
  foreach f in array array['lm_crea_ass(text, text, text, boolean, text)', 'lm_entra_ass(int)', 'lm_rispondi_ass(uuid, boolean)', 'lm_esci_ass()',
    'lm_capo_ass(text, uuid)', 'lm_modifica_ass(text, text, boolean, text)', 'lm_scrivi_ass(text)', 'lm_avvia_torneo()'] loop
    execute 'revoke all on function public.' || f || ' from public, anon';
    execute 'grant execute on function public.' || f || ' to authenticated';
  end loop;
end $$;

select 'Associazioni pronte' as esito;
