-- TASTO «AVANTI» PER I TESTER: la stagione resta ferma e va avanti quando lo chiedono loro.
-- Si può rieseguire.
create table if not exists public.prova_tempo (
  id int primary key default 1 check (id = 1),
  attiva boolean not null default false,
  stato text not null default 'nessuna',   -- nessuna | avvio | attesa | in_corso
  k int, da uuid, nick text, scade timestamptz, pronti uuid[] not null default '{}',
  ultimo timestamptz,                       -- orario di calendario dell'ultimo turno giocato
  giorno date, fase_aperta boolean, giorni int not null default 0,
  diario jsonb not null default '[]'::jsonb, errore text
);
alter table public.prova_tempo enable row level security;
revoke all on public.prova_tempo from anon, authenticated;
insert into public.prova_tempo (id) values (1) on conflict (id) do nothing;

create or replace function public.lm_prova_scrivi(p text) returns void
language sql volatile security definer set search_path = public as $$
  update public.prova_tempo set diario = (select coalesce(jsonb_agg(x order by n), '[]'::jsonb)
     from (select x, n from jsonb_array_elements(jsonb_build_array(p) || diario) with ordinality t(x, n) where n <= 8) z) where id = 1 $$;

-- la stagione di prova: date lontane, così niente parte da solo
create or replace function public.lm_prova_stagione() returns void
language plpgsql volatile security definer set search_path = public as $$
declare s public.stagioni;
begin
  select * into s from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  if s.id is null then raise exception 'Nessuna stagione attiva'; end if;
  if not exists (select 1 from public.partite where stagione_id = s.id and not amichevole) then
    update public.stagioni set stato = 'programmata', inizio = current_date + 60 where id = s.id;
    perform public.lm_avvia_stagione(s.numero);
  else
    update public.partite set inizio = inizio + interval '60 days' where stagione_id = s.id and stato = 'programmata' and not amichevole and inizio < now() + interval '30 days';
    update public.stagioni set inizio = greatest(inizio, current_date + 60) where id = s.id;
  end if;
  begin perform cron.unschedule('lm-fine-stagione'); exception when others then null; end;
  update public.prova_tempo set attiva = true, ultimo = null, giorno = null, giorni = 0 where id = 1;
end $$;

-- ore di recupero e lavori di ogni giorno trascorso
create or replace function public.lm_prova_passa(p_slot timestamptz) returns void
language plpgsql volatile security definer set search_path = public as $$
declare t public.prova_tempo; d date := (p_slot at time zone 'Europe/Rome')::date; ore int; n int; i int; q text;
begin
  select * into t from public.prova_tempo where id = 1;
  ore := case when t.ultimo is null then 0 else least(24, greatest(0, round(extract(epoch from p_slot - t.ultimo) / 3600)))::int end;
  for i in 1..ore loop perform public.lm_recupero(); end loop;
  n := case when t.giorno is null then 0 else least(7, greatest(0, d - t.giorno)) end;
  for i in 1..n loop
    foreach q in array array[
      $q$update public.club set allenato_il = allenato_il - interval '1 day' where allenato_il is not null$q$,
      $q$update public.club set lavoro_inizio = lavoro_inizio - interval '1 day', lavoro_fine = lavoro_fine - interval '1 day' where lavoro is not null$q$,
      $q$update public.club set rosso_dal = rosso_dal - interval '1 day' where rosso_dal is not null$q$,
      $q$update public.giocatori set infortunio_fino = infortunio_fino - interval '1 day' where infortunio_fino is not null$q$,
      $q$update public.giovani set scade = scade - interval '1 day'$q$,
      $q$update public.offesi set fino = fino - interval '1 day'$q$,
      $q$update public.svincolati set fino = fino - interval '1 day'$q$,
      $q$update public.offerte_cpu set scade = scade - interval '1 day' where stato in ('attesa', 'controfferta')$q$,
      $q$update public.offerte_lavoro set scade = scade - interval '1 day'$q$,
      $q$update public.candidature set decide = decide - interval '1 day'$q$,
      $q$select public.lm_affiatamento_giorno()$q$,
      $q$select public.lm_rosso_giorno()$q$,
      $q$select public.lm_mercato_giorno()$q$,
      $q$select public.lm_offerte_cpu_giro(false) from generate_series(1, 6)$q$,
      $q$select public.lm_offerte_lavoro_giorno()$q$,
      $q$select public.lm_carriera_sveglia()$q$
    ] loop
      begin execute q; exception when others then update public.prova_tempo set errore = left(sqlerrm, 200) where id = 1; end;
    end loop;
    update public.prova_tempo set giorni = giorni + 1 where id = 1;
    if (select giorni % 7 from public.prova_tempo where id = 1) = 0 then
      begin perform public.lm_giovani_settimana(); exception when others then update public.prova_tempo set errore = left(sqlerrm, 200) where id = 1; end;
    end if;
  end loop;
  update public.prova_tempo set ultimo = p_slot, giorno = d where id = 1;
end $$;

-- gira ogni 10 secondi: esegue la richiesta dei tester
create or replace function public.lm_prova_tempo_giro() returns void
language plpgsql volatile security definer set search_path = public as $$
declare t public.prova_tempo; s public.stagioni; slot timestamptz; t0 timestamptz := clock_timestamp(); fatto boolean := false; etichetta text; n int;
begin
  if not pg_try_advisory_xact_lock(hashtext('lm_prova_tempo')) then return; end if;
  select * into t from public.prova_tempo where id = 1 for update;
  if t.stato = 'avvio' then
    begin
      perform public.lm_prova_stagione();
      update public.prova_tempo set stato = 'nessuna', errore = null where id = 1;
      perform public.lm_prova_scrivi('🚀 Stagione di prova pronta.');
    exception when others then
      update public.prova_tempo set stato = 'nessuna', errore = left(sqlerrm, 200) where id = 1;
    end;
    return;
  end if;
  if not t.attiva then return; end if;
  if t.stato = 'attesa' then
    if t.scade > now() then return; end if;
    update public.prova_tempo set stato = 'in_corso', fase_aperta = (public.lm_mercato_fase()->>'aperto')::boolean,
      scade = null, pronti = '{}', errore = null where id = 1 returning * into t;
  end if;
  if t.stato <> 'in_corso' then return; end if;

  select * into s from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  -- in t.scade tengo la fine del giorno da saltare
  loop
    select min(inizio) into slot from public.partite where stagione_id = s.id and stato = 'programmata' and not amichevole;
    if slot is null then
      if exists (select 1 from public.partite where stagione_id = s.id and stato = 'in_corso' and not amichevole) then
        perform public.lm_tick();
        if exists (select 1 from public.partite where stagione_id = s.id and stato = 'in_corso' and not amichevole) then return; end if;
        continue;
      end if;
      begin
        perform public.lm_decidi_ritiri();
        perform public.lm_fine_stagione();
        if exists (select 1 from public.stagioni where stato = 'attiva' and id <> s.id) then
          perform public.lm_prova_stagione();
          perform public.lm_prova_scrivi('🏁 Stagione finita: ne è pronta una nuova.');
        else
          perform public.lm_prova_scrivi('🏁 Non ci sono altre partite.');
        end if;
      exception when others then update public.prova_tempo set errore = left(sqlerrm, 200) where id = 1;
      end;
      fatto := true; exit;
    end if;
    if t.k = 2 then
      if t.scade is null then
        t.scade := (((slot at time zone 'Europe/Rome')::date + 1)::timestamp) at time zone 'Europe/Rome';
        update public.prova_tempo set scade = t.scade where id = 1;
      elsif slot >= t.scade then fatto := true; exit;
      end if;
    end if;
    perform public.lm_prova_passa(slot);
    select string_agg(distinct coalesce('giornata ' || giornata, 'turno di coppa'), ', '), count(*) into etichetta, n
      from public.partite where stagione_id = s.id and stato = 'programmata' and not amichevole and inizio < slot + interval '30 minutes';
    update public.partite set inizio = case when t.k = 1 then now() + interval '20 seconds' else now() - interval '30 minutes' end
     where stagione_id = s.id and stato = 'programmata' and not amichevole and inizio < slot + interval '30 minutes';
    perform public.lm_tick();
    -- gli spareggi nascono a ridosso di adesso: li rimetto lontano, così aspettano il tasto
    update public.partite set inizio = inizio + interval '90 days'
     where stagione_id = s.id and stato = 'programmata' and sfida_id is not null and inizio < now() + interval '7 days';
    perform public.lm_prova_scrivi((case when t.k = 1 then '⚽ Si gioca: ' else '✅ Giocata: ' end) || left(etichetta, 60) || ' (' || n || ' partite)');
    if t.k = 1 then fatto := true; exit; end if;
    if t.k = 3 and (public.lm_mercato_fase()->>'aperto')::boolean is distinct from t.fase_aperta then
      perform public.lm_prova_scrivi(case when (public.lm_mercato_fase()->>'aperto')::boolean then '🟢 Il mercato è aperto' else '🔴 Il mercato è chiuso' end);
      fatto := true; exit;
    end if;
    exit when clock_timestamp() - t0 > interval '25 seconds';   -- il resto al giro dopo
  end loop;
  if fatto then update public.prova_tempo set stato = 'nessuna', scade = null, k = null where id = 1; end if;
end $$;

-- ---------- quello che può fare un tester ----------
create or replace function public.lm_avanti_info() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare t public.prova_tempo; sid int; p record;
begin
  if not public.lm_e_tester() then return null; end if;
  select * into t from public.prova_tempo where id = 1;
  select id into sid from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  select giornata, inizio into p from public.partite where stagione_id = sid and stato = 'programmata' and not amichevole order by inizio, giornata nulls last limit 1;
  return jsonb_build_object('attiva', t.attiva, 'stato', t.stato, 'k', t.k, 'nick', t.nick, 'mio', t.da = auth.uid(),
    'secondi', case when t.stato = 'attesa' then greatest(0, ceil(extract(epoch from t.scade - now())))::int end,
    'pronto', auth.uid() = any (t.pronti), 'admin', coalesce((select admin from public.manager where id = auth.uid()), false),
    'giornata', p.giornata, 'prossima', p.inizio is not null,
    'in_corso', exists (select 1 from public.partite where stagione_id = sid and stato = 'in_corso' and not amichevole),
    'mercato', public.lm_mercato_fase(), 'diario', t.diario, 'errore', t.errore);
end $$;

create or replace function public.lm_avanti_avvia() returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  if not coalesce((select admin from public.manager where id = auth.uid()), false) then raise exception 'Solo l''admin'; end if;
  update public.prova_tempo set stato = 'avvio', errore = null where id = 1 and stato = 'nessuna';
end $$;

-- gli altri tester collegati (ultimi 2 minuti)
create or replace function public.lm_avanti_altri(p_uid uuid) returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(id), '{}') from public.manager where (tester or admin) and id <> p_uid and visto_ora > now() - interval '2 minutes' $$;

create or replace function public.lm_avanti_chiedi(p_k int) returns void
language plpgsql volatile security definer set search_path = public as $$
declare t public.prova_tempo;
begin
  if not public.lm_e_tester() then raise exception 'Solo per chi fa i test'; end if;
  if p_k not in (1, 2, 3) then raise exception 'Richiesta non valida'; end if;
  select * into t from public.prova_tempo where id = 1 for update;
  if not t.attiva then raise exception 'La stagione di prova non è ancora partita'; end if;
  if t.stato <> 'nessuna' then raise exception 'Il tempo sta già andando avanti (o c''è già una richiesta)'; end if;
  if exists (select 1 from public.partite where stato = 'in_corso' and not amichevole) then raise exception 'C''è una partita in corso: aspetta la fine'; end if;
  update public.prova_tempo set stato = 'attesa', k = p_k, da = auth.uid(), pronti = '{}', errore = null,
    nick = (select nick from public.manager where id = auth.uid()),
    scade = now() + case when cardinality(public.lm_avanti_altri(auth.uid())) = 0 then interval '0' else interval '30 seconds' end
   where id = 1;
end $$;

create or replace function public.lm_avanti_rispondi(p_vai boolean) returns void
language plpgsql volatile security definer set search_path = public as $$
declare t public.prova_tempo;
begin
  if not public.lm_e_tester() then raise exception 'Solo per chi fa i test'; end if;
  select * into t from public.prova_tempo where id = 1 for update;
  if t.stato <> 'attesa' then return; end if;
  if not p_vai then
    perform public.lm_prova_scrivi('✋ ' || (select nick from public.manager where id = auth.uid()) || ' ha detto «aspetta»');
    update public.prova_tempo set stato = 'nessuna', k = null, scade = null, pronti = '{}' where id = 1;
  elsif auth.uid() <> t.da then
    update public.prova_tempo set pronti = array_append(array_remove(pronti, auth.uid()), auth.uid()) where id = 1 returning * into t;
    if public.lm_avanti_altri(t.da) <@ t.pronti then update public.prova_tempo set scade = now() where id = 1; end if;
  end if;
end $$;

revoke all on function public.lm_prova_scrivi(text), public.lm_prova_stagione(), public.lm_prova_passa(timestamptz), public.lm_prova_tempo_giro(), public.lm_avanti_altri(uuid) from public, anon, authenticated;
revoke all on function public.lm_avanti_info(), public.lm_avanti_avvia(), public.lm_avanti_chiedi(int), public.lm_avanti_rispondi(boolean) from public, anon;
grant execute on function public.lm_avanti_info(), public.lm_avanti_avvia(), public.lm_avanti_chiedi(int), public.lm_avanti_rispondi(boolean) to authenticated;
select cron.schedule('lm-prova-tempo', '10 seconds', 'select public.lm_prova_tempo_giro()');
select 'Tasto Avanti pronto' as fatto;
