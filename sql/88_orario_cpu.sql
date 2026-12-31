-- =====================================================================
-- La Scalata tra amici · ORARIO A SCELTA contro la CPU (solo online)
-- Contro il computer il manager può giocare subito o scegliere l'ora: stesso giorno, fino alle 23:30,
-- partite in ordine con almeno 30 minuti di distacco (anche per la squadra del computer).
-- Contro un manager vero l'orario resta fisso. Va eseguito dopo il passo 86. Si può rifare.
-- =====================================================================

alter table public.partite add column if not exists inizio_base timestamptz;   -- l'orario normale, se la partita è stata spostata

-- se il gioco sposta tutte le partite (inizio stagione, avanti nel tempo), si sposta anche l'orario normale
create or replace function public.lm_trg_orario_base() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.inizio is distinct from old.inizio and old.inizio_base is not null
     and coalesce(current_setting('lm.orario', true), '') <> '1' then
    new.inizio_base := old.inizio_base + (new.inizio - old.inizio);
  end if;
  return new;
end $$;
drop trigger if exists orario_base on public.partite;
create trigger orario_base before update of inizio on public.partite for each row execute function public.lm_trg_orario_base();

create or replace function public.lm_orario_partita(p_partita bigint) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare p public.partite; mio int; altro int; base timestamptz; giorno date; prima timestamptz; dopo timestamptz;
  lo timestamptz; hi timestamptz; chiusura timestamptz; adesso boolean;
begin
  if not public.lm_iscritto() then raise exception 'Serve un invito'; end if;
  select id into mio from public.club where manager_id = auth.uid();
  select * into p from public.partite where id = p_partita;
  if mio is null or p.id is null or (p.casa <> mio and p.trasferta <> mio) or p.stato <> 'programmata'
     or p.amichevole or p.torneo_id is not null then return null; end if;
  altro := case when p.casa = mio then p.trasferta else p.casa end;
  if exists (select 1 from public.club where id = altro and manager_id is not null) then
    return jsonb_build_object('puo', false, 'motivo', 'Giochi contro un manager vero: l''orario è fisso.'); end if;
  if exists (select 1 from public.manager where id = auth.uid() and bloccato) then return null; end if;
  if p.inizio <= now() + interval '90 seconds' then
    return jsonb_build_object('puo', false, 'motivo', 'La partita sta per cominciare.'); end if;
  base := coalesce(p.inizio_base, p.inizio);
  giorno := (base at time zone 'Europe/Rome')::date;
  chiusura := (giorno + time '23:30') at time zone 'Europe/Rome';
  -- le altre partite ufficiali delle due squadre, nell'ordine del calendario
  select max(x.inizio) filter (where (coalesce(x.inizio_base, x.inizio), x.id) < (base, p.id)),
         min(x.inizio) filter (where (coalesce(x.inizio_base, x.inizio), x.id) > (base, p.id))
    into prima, dopo from public.partite x
   where x.id <> p.id and not x.amichevole and x.torneo_id is null and (x.casa in (mio, altro) or x.trasferta in (mio, altro));
  lo := greatest((giorno + time '08:00') at time zone 'Europe/Rome', now() + interval '2 minutes', prima + interval '30 minutes');
  hi := least(chiusura, dopo - interval '30 minutes');
  adesso := (now() at time zone 'Europe/Rome')::date = giorno
     and now() + interval '1 minute' <= hi
     and (prima is null or prima + interval '30 minutes' <= now())
     and not exists (select 1 from public.partite x where x.stato = 'in_corso' and (x.casa in (mio, altro) or x.trasferta in (mio, altro)));
  return jsonb_build_object('puo', true, 'normale', base, 'inizio', p.inizio, 'da', lo, 'a', hi, 'adesso', adesso,
    'prima', prima, 'torna', p.inizio <> base and base between now() + interval '2 minutes' and hi and (prima is null or base >= prima + interval '30 minutes'));
end $$;

-- p_modo: 'adesso' = gioca subito · 'ora' = all'orario p_quando · 'normale' = torna all'orario del calendario
create or replace function public.lm_scegli_orario(p_partita bigint, p_modo text, p_quando timestamptz default null) returns text
language plpgsql volatile security definer set search_path = public as $$
declare i jsonb; nuovo timestamptz;
begin
  perform pg_advisory_xact_lock(8800);   -- due manager non spostano insieme la stessa squadra del computer
  perform 1 from public.partite where id = p_partita for update;
  i := public.lm_orario_partita(p_partita);
  if i is null then raise exception 'Questa partita non si può spostare'; end if;
  if not (i->>'puo')::boolean then raise exception '%', i->>'motivo'; end if;
  if p_modo = 'adesso' then
    if not (i->>'adesso')::boolean then raise exception 'Ora non puoi: controlla gli orari liberi'; end if;
    nuovo := now() + interval '1 minute';
  elsif p_modo = 'normale' then
    if not (i->>'torna')::boolean then raise exception 'L''orario normale non è più libero'; end if;
    nuovo := (i->>'normale')::timestamptz;
  else
    if p_quando is null or p_quando < (i->>'da')::timestamptz or p_quando > (i->>'a')::timestamptz then
      raise exception 'Questo orario non è libero'; end if;
    nuovo := p_quando;
  end if;
  perform set_config('lm.orario', '1', true);
  update public.partite set inizio_base = coalesce(inizio_base, inizio), inizio = nuovo where id = p_partita;
  perform set_config('lm.orario', '', true);
  return case when p_modo = 'adesso' then 'La partita comincia tra un minuto'
    else 'Si gioca alle ' || to_char(nuovo at time zone 'Europe/Rome', 'HH24:MI') end;
end $$;

revoke all on function public.lm_orario_partita(bigint) from public, anon;
revoke all on function public.lm_scegli_orario(bigint, text, timestamptz) from public, anon;
revoke all on function public.lm_trg_orario_base() from public, anon, authenticated;
grant execute on function public.lm_orario_partita(bigint) to authenticated;
grant execute on function public.lm_scegli_orario(bigint, text, timestamptz) to authenticated;

-- mercato: le fasi seguono il calendario normale, anche se qualcuno gioca prima
create or replace function public.lm_giornata_ora(n int) returns timestamptz
language sql stable security definer set search_path = public as $$
  select min(coalesce(p.inizio_base, p.inizio)) from public.partite p join public.stagioni s on s.id = p.stagione_id and s.stato = 'attiva'
   where p.giornata = n and p.coppa_id is null and p.torneo_id is null and not p.amichevole $$;

do $$
declare f text;
begin
  select pg_get_functiondef('public.lm_mercato_fase()'::regprocedure) into f;
  if position('coalesce(p.inizio_base, p.inizio) <= now()' in f) = 0 then
    if position('p.inizio <= now()' in f) = 0 then raise exception 'lm_mercato_fase non è quella attesa'; end if;
    execute replace(f, 'p.inizio <= now()', 'coalesce(p.inizio_base, p.inizio) <= now()');
  end if;
end $$;
