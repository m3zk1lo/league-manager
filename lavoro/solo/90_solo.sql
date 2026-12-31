-- funzioni che esistono solo nella carriera da solo (non vanno su Supabase)
create or replace function public.solo_reset() returns void language plpgsql as $$
begin
  update public.giocatori set club_id = coalesce(prestito_da, club_id) where prestito_da is not null;
  update public.giocatori set prestito_da = null, prestito_stagione = null, fiato = 100, morale = 3, infortunio_fino = null, lista_prezzo = null, lista_dal = null, incedibile = false;
  update public.club set manager_id = null, arrivato_il = null, lavoro = null, lavoro_inizio = null, lavoro_fine = null, rosso_dal = null,
    sponsor = null, sponsor_stagione = null, tv = null, tv_stagione = null, ultimatum = 0, fiducia = 60, obiettivo = null,
    stemma_img = null, stemma_usa_img = false, maglia_img = null, maglia_usa_img = false, strutture = default, punti_nuovi = default;
  update public.club c set soldi = greatest(1500000, coalesce((select (sum(valore) * 0.12)::bigint from public.giocatori g where g.club_id = c.id), 0));
  delete from public.classifica;
  insert into public.classifica (club_id, girone_id) select id, girone_id from public.club where girone_id is not null;
  insert into public.stagioni (numero, inizio, stato) values (1, current_date + 60, 'attiva');
end $$;

create or replace function public.solo_scegli(p_club int) returns void language plpgsql as $$
declare u uuid := auth.uid();
begin
  update public.manager set patentino = 3 where id = u;
  perform public.lm_prendi_club(u, p_club, (select soldi from public.club where id = p_club), 'Carriera da solo.');
  perform public.lm_prova_stagione();
end $$;

-- le partite di campionato degli altri gironi: risultato veloce, senza cronaca
create or replace function public.solo_veloce(p_fino timestamptz, p_girone int) returns int language plpgsql as $$
declare p record; fc float; ft float; gc int; gt int; n int := 0;
begin
  create temp table if not exists solo_forza (club_id int primary key, f float) on commit drop;
  insert into solo_forza select club_id, avg(gen) from (select club_id, gen, row_number() over (partition by club_id order by gen desc) r from public.giocatori where club_id is not null) x
    where r <= 14 group by club_id on conflict do nothing;
  for p in select * from public.partite where stato = 'programmata' and not amichevole and inizio < p_fino and (girone_id is distinct from p_girone or coppa_id is not null or sfida_id is not null)
      and not exists (select 1 from public.club m where m.manager_id = auth.uid() and m.id in (casa, trasferta)) loop
    select f into fc from solo_forza where club_id = p.casa; select f into ft from solo_forza where club_id = p.trasferta;
    gc := public.solo_gol(1.45 * exp((coalesce(fc, 60) - coalesce(ft, 60)) / 14));
    gt := public.solo_gol(1.1 * exp((coalesce(ft, 60) - coalesce(fc, 60)) / 14));
    if p.coppa_id is null and p.sfida_id is null then
    update public.classifica set giocate = giocate + 1, vinte = vinte + (gc > gt)::int, pari = pari + (gc = gt)::int, perse = perse + (gc < gt)::int,
      gol_fatti = gol_fatti + gc, gol_subiti = gol_subiti + gt, punti = punti + case when gc > gt then 3 when gc = gt then 1 else 0 end where club_id = p.casa;
    update public.classifica set giocate = giocate + 1, vinte = vinte + (gt > gc)::int, pari = pari + (gc = gt)::int, perse = perse + (gt < gc)::int,
      gol_fatti = gol_fatti + gt, gol_subiti = gol_subiti + gc, punti = punti + case when gt > gc then 3 when gc = gt then 1 else 0 end where club_id = p.trasferta;
    end if;
    update public.partite set stato = 'finita', gol_casa = gc, gol_trasferta = gt, inizio = now() - interval '30 minutes' where id = p.id;
    n := n + 1;
  end loop;
  return n;
end $$;
create or replace function public.solo_gol(l float) returns int language plpgsql volatile as $$
declare k int := 0; p float := 1; lim float := exp(-least(l, 4));
begin loop p := p * random(); exit when p <= lim or k >= 8; k := k + 1; end loop; return k; end $$;

-- va avanti di un orario; se c'è la mia partita la fa partire dal vivo
create or replace function public.solo_avanti() returns jsonb language plpgsql as $$
declare u uuid := auth.uid(); mio int; gir int; s public.stagioni; slot timestamptz; m bigint;
begin
  select id, girone_id into mio, gir from public.club where manager_id = u;
  select id into m from public.partite where stato = 'in_corso' and mio in (casa, trasferta) limit 1;
  if m is not null then return jsonb_build_object('partita', m); end if;
  select * into s from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  select min(inizio) into slot from public.partite where stagione_id = s.id and stato = 'programmata' and not amichevole;
  if slot is null then
    if exists (select 1 from public.partite where stato = 'in_corso') then perform public.lm_tick(); return jsonb_build_object('avanti', true); end if;
    perform public.lm_decidi_ritiri();
    perform public.lm_fine_stagione();
    if exists (select 1 from public.stagioni where stato = 'attiva' and id <> s.id) then perform public.lm_prova_stagione(); end if;
    return jsonb_build_object('fine_stagione', true);
  end if;
  perform public.lm_prova_passa(slot);
  if public.solo_veloce(slot + interval '30 minutes', gir) > 0 then
    perform public.lm_spareggi_avanza(); perform public.lm_coppe_avanza();
  end if;
  select id into m from public.partite where stagione_id = s.id and stato = 'programmata' and not amichevole and mio in (casa, trasferta)
     and inizio < slot + interval '30 minutes' order by inizio limit 1;
  update public.partite set inizio = case when id = m then now() + interval '3 seconds' else now() - interval '30 minutes' end
   where stagione_id = s.id and stato = 'programmata' and not amichevole and inizio < slot + interval '30 minutes';
  perform public.lm_tick();
  update public.partite set inizio = inizio + interval '90 days'
   where stagione_id = s.id and stato = 'programmata' and sfida_id is not null and id is distinct from m and inizio < now() + interval '7 days';
  return jsonb_build_object('partita', m, 'avanti', m is null);
end $$;

-- quello che online fanno le sveglie del server
create or replace function public.solo_giro() returns void language plpgsql as $$
begin
  perform public.lm_tick();
  update public.trattative set risposta_il = now() where stato = 'attesa' and manager = auth.uid() and risposta_il > now();
  begin perform public.lm_mercato_sveglia(); exception when others then null; end;
  begin perform public.lm_guarda_sveglia(); exception when others then null; end;
  begin perform public.lm_carriera_sveglia(); exception when others then null; end;
end $$;
