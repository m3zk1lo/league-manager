-- =====================================================================
-- League Manager: La Scalata · Stagione di prova veloce
-- Le 26 giornate della prova partono tra 5 minuti: una giornata ogni
-- 20 minuti, le categorie a 2 minuti l'una dall'altra.
-- Si può rieseguire solo finché nessuna partita della prova è iniziata.
-- =====================================================================
do $$
declare sid int := (select id from public.stagioni where numero = 0);
  t0 timestamptz := date_trunc('minute', now()) + interval '5 minutes';
begin
  if exists (select 1 from public.partite where stagione_id = sid and stato <> 'programmata') then
    raise exception 'La prova è già iniziata: non sposto le partite';
  end if;
  update public.partite p set inizio = t0 + (p.giornata - 1) * interval '20 minutes' + (c.livello - 1) * interval '2 minutes'
    from public.gironi g join public.categorie c on c.id = g.categoria_id
    where g.id = p.girone_id and p.stagione_id = sid;
end $$;

-- la sveglia ora può calcolare più partite insieme
create or replace function public.lm_tick() returns text
language plpgsql volatile security definer set search_path = public as $$
declare r record; a int := 0; c int := 0;
begin
  for r in select id from public.partite where stato = 'programmata' and inizio <= now() + interval '1 minute' order by inizio limit 1000 loop
    perform public.lm_simula(r.id); a := a + 1;
  end loop;
  for r in select id from public.partite where stato = 'in_corso' and inizio + interval '12 minutes' <= now() order by inizio limit 2000 loop
    perform public.lm_chiudi(r.id); c := c + 1;
  end loop;
  return a || ' calcolate, ' || c || ' chiuse';
end $$;
revoke all on function public.lm_tick() from public, anon, authenticated;

-- durante la prova veloce il fiato torna più in fretta (+20 ogni 20 minuti), come se passasse un giorno
create or replace function public.lm_recupero_prova() returns void
language sql volatile security definer set search_path = public as $$
  update public.giocatori set fiato = least(100, fiato + 20) where fiato < 100 and club_id is not null $$;
revoke all on function public.lm_recupero_prova() from public, anon, authenticated;
select cron.unschedule(jobid) from cron.job where jobname = 'lm-prova-fiato';
select cron.schedule('lm-prova-fiato', '5,25,45 * * * *', 'select public.lm_recupero_prova()');

select 'Prima giornata alle ' || to_char(min(inizio) at time zone 'Europe/Rome', 'HH24:MI') ||
       ', ultima alle ' || to_char(max(inizio) at time zone 'Europe/Rome', 'HH24:MI') || ' (ora italiana)' as esito
  from public.partite where stagione_id = (select id from public.stagioni where numero = 0);
