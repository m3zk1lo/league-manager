CREATE OR REPLACE FUNCTION public.lm_trg_partita()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare cid int; mid uuid; vinto boolean;
begin
  if new.stato = 'finita' and old.stato is distinct from 'finita' then
    foreach cid in array array[new.casa, new.trasferta] loop
      select manager_id into mid from public.club where id = cid;
      if mid is null then continue; end if;
      if new.amichevole then perform public.lm_pass_punti(mid, 'amichevole'); continue; end if;
      perform public.lm_pass_punti(mid, 'partita');
      vinto := (cid = new.casa and new.gol_casa > new.gol_trasferta) or (cid = new.trasferta and new.gol_trasferta > new.gol_casa);
      if vinto then perform public.lm_pass_punti(mid, 'vittoria'); end if;
      if vinto and new.coppa_id is null then perform public.lm_dai_carta(mid, 'bronzo', 'Vittoria in campionato'); end if;
    end loop;
  end if;
  -- turno di coppa passato (si sa quando c'è il vincitore, anche ai rigori)
  if new.vince is not null and old.vince is null and new.coppa_id is not null and new.gruppo is null then
    select manager_id into mid from public.club where id = new.vince;
    if mid is not null then
      if new.gol_casa = new.gol_trasferta then perform public.lm_pass_punti(mid, 'vittoria'); end if;   -- ai rigori conta come vinta
      if new.turno < (select n_turni from public.coppe where id = new.coppa_id) then
        perform public.lm_dai_carta(mid, 'argento', 'Turno di coppa passato');
      end if;
    end if;
  end if;
  return new;
end $function$