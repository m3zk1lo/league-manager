-- =====================================================================
-- League Manager: La Scalata · Passo 5c: le amichevoli
-- Regole (Pezzo 8): si sfida un amico, si gioca subito o a un orario
-- (che l'altro deve accettare); stanca la metà di una partita vera,
-- niente classifica, niente soldi, il morale non cambia; massimo 2
-- amichevoli al giorno per club. Si può rieseguire.
-- =====================================================================

alter table public.partite add column if not exists amichevole boolean not null default false;

create table if not exists public.sfide (
  id bigserial primary key,
  da int not null references public.club(id) on delete cascade,
  a int not null references public.club(id) on delete cascade,
  quando timestamptz not null,
  stato text not null default 'attesa' check (stato in ('attesa', 'accettata', 'rifiutata', 'scaduta')),
  partita_id bigint references public.partite(id) on delete set null,
  creata timestamptz not null default now()
);
create index if not exists sfide_da_ix on public.sfide (da, creata desc);
create index if not exists sfide_a_ix on public.sfide (a, creata desc);
alter table public.sfide enable row level security;
drop policy if exists leggi on public.sfide;
create policy leggi on public.sfide for select using (
  da = (select id from public.club where manager_id = auth.uid()) or a = (select id from public.club where manager_id = auth.uid()));
revoke all on public.sfide from anon, authenticated;
grant select on public.sfide to authenticated;

-- quante amichevoli ha nel giorno (ora italiana) di quel momento
create or replace function public.lm_amichevoli_giorno(p_club int, p_quando timestamptz) returns int
language sql stable as $$ select count(*)::int from public.partite where amichevole and p_club in (casa, trasferta)
  and (inizio at time zone 'Europe/Rome')::date = (p_quando at time zone 'Europe/Rome')::date $$;

-- è libero? niente partite 20 minuti prima o dopo
create or replace function public.lm_libero(p_club int, p_quando timestamptz) returns boolean
language sql stable as $$ select not exists (select 1 from public.partite where p_club in (casa, trasferta)
  and inizio between p_quando - interval '20 minutes' and p_quando + interval '20 minutes' and stato <> 'finita') $$;

create or replace function public.lm_crea_amichevole(p_casa int, p_trasf int, p_quando timestamptz) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare pid bigint; st int;
begin
  if public.lm_amichevoli_giorno(p_casa, p_quando) >= 2 then raise exception 'Hai già 2 amichevoli in quel giorno'; end if;
  if public.lm_amichevoli_giorno(p_trasf, p_quando) >= 2 then raise exception 'Il tuo amico ha già 2 amichevoli in quel giorno'; end if;
  if not public.lm_libero(p_casa, p_quando) then raise exception 'Hai già una partita vicino a quell''ora'; end if;
  if not public.lm_libero(p_trasf, p_quando) then raise exception 'Il tuo amico ha già una partita vicino a quell''ora'; end if;
  select id into st from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  insert into public.partite (stagione_id, girone_id, giornata, casa, trasferta, inizio, amichevole)
    values (st, null, null, p_casa, p_trasf, p_quando, true) returning id into pid;
  return pid;
end $$;

-- ---------- per il telefono ----------
create or replace function public.lm_sfida(p_altro int, p_quando timestamptz) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); k public.club; pid bigint; q timestamptz; sid bigint;
begin
  select * into k from public.club where id = p_altro;
  if k.manager_id is null then raise exception 'Puoi sfidare solo un altro manager'; end if;
  if p_altro = cid then raise exception 'Non puoi sfidare te stesso'; end if;
  if not public.lm_amici_di(auth.uid(), k.manager_id) then raise exception 'Puoi sfidare solo i tuoi amici'; end if;
  if p_quando is null then
    -- subito: si gioca tra un minuto, senza bisogno che l'altro accetti
    q := date_trunc('minute', now()) + interval '2 minutes';
    pid := public.lm_crea_amichevole(cid, p_altro, q);
    insert into public.sfide (da, a, quando, stato, partita_id) values (cid, p_altro, q, 'accettata', pid);
    return jsonb_build_object('partita', pid, 'quando', q);
  end if;
  q := date_trunc('minute', p_quando);
  if q < now() + interval '5 minutes' then raise exception 'Scegli un orario almeno tra 5 minuti'; end if;
  if q > now() + interval '2 days' then raise exception 'Al massimo entro 2 giorni'; end if;
  if (select count(*) from public.sfide where da = cid and stato = 'attesa') >= 5 then raise exception 'Hai già 5 sfide in attesa'; end if;
  if public.lm_amichevoli_giorno(cid, q) >= 2 then raise exception 'Hai già 2 amichevoli in quel giorno'; end if;
  insert into public.sfide (da, a, quando) values (cid, p_altro, q) returning id into sid;
  return jsonb_build_object('sfida', sid, 'quando', q);
end $$;

create or replace function public.lm_rispondi_sfida(p_sfida bigint, p_ok boolean) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); s public.sfide; pid bigint;
begin
  select * into s from public.sfide where id = p_sfida for update;
  if s.id is null or s.stato <> 'attesa' then raise exception 'Sfida non più valida'; end if;
  if s.a <> cid and not (s.da = cid and not p_ok) then raise exception 'Non è una sfida per te'; end if;
  if not p_ok then
    update public.sfide set stato = 'rifiutata' where id = s.id;
    return case when s.da = cid then 'Sfida ritirata' else 'Sfida rifiutata' end;
  end if;
  if s.quando < now() + interval '2 minutes' then update public.sfide set stato = 'scaduta' where id = s.id; raise exception 'L''orario è passato: la sfida è scaduta'; end if;
  pid := public.lm_crea_amichevole(s.da, s.a, s.quando);
  update public.sfide set stato = 'accettata', partita_id = pid where id = s.id;
  return 'Sfida accettata: si gioca alle ' || to_char(s.quando at time zone 'Europe/Rome', 'HH24:MI');
end $$;

-- ---------- la chiusura: le amichevoli non toccano classifica e morale, e stancano la metà ----------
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
    null;   -- amichevole: niente classifica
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

-- ---------- la sveglia: le amichevoli non danno soldi ----------
create or replace function public.lm_tick() returns text
language plpgsql volatile security definer set search_path = public as $$
declare r record; a int := 0; c int := 0; cc int := 0;
begin
  for r in select id from public.partite where stato = 'programmata' and inizio <= now() + interval '1 minute' order by inizio limit 1000 loop
    perform public.lm_simula(r.id); a := a + 1;
  end loop;
  for r in select id, coppa_id, amichevole from public.partite where stato = 'in_corso' and coalesce(fine, inizio + interval '12 minutes') <= now() order by inizio limit 2000 loop
    perform public.lm_chiudi(r.id); c := c + 1;
    if r.amichevole then null;
    elsif r.coppa_id is null then perform public.lm_incassi(r.id); else perform public.lm_coppa_incassi(r.id); cc := cc + 1; end if;
  end loop;
  if cc > 0 or exists (select 1 from public.coppe where stato = 'in_corso' and tipo = 'eu' and not exists (select 1 from public.coppa_posti p where p.coppa_id = coppe.id) limit 1) then
    perform public.lm_coppe_avanza();
  end if;
  for r in select id from public.club where lavoro is not null and lavoro_fine <= now() loop
    perform public.lm_fine_lavori(r.id);
  end loop;
  delete from public.partite_stato where partita_id in (select id from public.partite where stato = 'finita' and fine < now() - interval '1 hour');
  return a || ' calcolate, ' || c || ' chiuse';
end $$;


create or replace function public.lm_sfide_scadute() returns void
language sql volatile security definer set search_path = public as $$
  update public.sfide set stato = 'scaduta' where stato = 'attesa' and quando < now() $$;

-- chi può chiamare cosa
revoke all on function public.lm_amichevoli_giorno(int, timestamptz) from public, anon, authenticated;
revoke all on function public.lm_libero(int, timestamptz) from public, anon, authenticated;
revoke all on function public.lm_crea_amichevole(int, int, timestamptz) from public, anon, authenticated;
revoke all on function public.lm_chiudi(bigint) from public, anon, authenticated;
revoke all on function public.lm_tick() from public, anon, authenticated;
revoke all on function public.lm_sfide_scadute() from public, anon, authenticated;
revoke all on function public.lm_sfida(int, timestamptz) from public, anon;
revoke all on function public.lm_rispondi_sfida(bigint, boolean) from public, anon;
grant execute on function public.lm_sfida(int, timestamptz), public.lm_rispondi_sfida(bigint, boolean) to authenticated;

select cron.unschedule(jobid) from cron.job where jobname = 'lm-sfide';
select cron.schedule('lm-sfide', '*/10 * * * *', 'select public.lm_sfide_scadute()');

select 'Amichevoli pronte' as esito;
