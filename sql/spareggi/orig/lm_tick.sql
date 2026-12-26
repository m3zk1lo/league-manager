CREATE OR REPLACE FUNCTION public.lm_tick()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
end $function$

