CREATE OR REPLACE FUNCTION public.lm_chiudi(p_partita bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
end $function$

