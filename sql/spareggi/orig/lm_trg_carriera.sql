CREATE OR REPLACE FUNCTION public.lm_trg_carriera()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare cid int; mid uuid; f int; s int; es text; c public.club; o jsonb; pos int; ult int; nf int;
begin
  if not (new.stato = 'finita' and old.stato is distinct from 'finita') or coalesce(new.amichevole, false) then return new; end if;
  foreach cid in array array[new.casa, new.trasferta] loop
    select * into c from public.club where id = cid;
    mid := c.manager_id;
    if mid is null then continue; end if;
    f := case when cid = new.casa then new.gol_casa else new.gol_trasferta end;
    s := case when cid = new.casa then new.gol_trasferta else new.gol_casa end;
    es := case when f > s then 'V' when f < s then 'P' else 'N' end;
    if new.coppa_id is not null and new.vince is not null and f = s then es := case when new.vince = cid then 'V' else 'P' end; end if;
    update public.manager set reputazione = greatest(0, reputazione + case es when 'V' then 6 when 'N' then 2 else -3 end),
      vinte = vinte + (es = 'V')::int, pari = pari + (es = 'N')::int, perse = perse + (es = 'P')::int where id = mid;
    if new.coppa_id is not null then continue; end if;      -- la fiducia si muove solo in campionato
    o := public.lm_obiettivo(cid);
    select * into c from public.club where id = cid;
    pos := (public.lm_cat_info(cid)->>'posizione')::int;
    nf := c.fiducia + case es when 'V' then 5 when 'N' then 1 else -6 end;
    if coalesce(new.giornata, 0) > 4 then
      if pos > (o->>'max')::int then nf := nf - least(4, pos - (o->>'max')::int); else nf := nf + 1; end if;
    end if;
    nf := greatest(0, least(100, nf));
    ult := c.ultimatum;
    update public.club set fiducia = nf where id = cid;
    if nf < 10 then perform public.lm_esonera(mid); continue; end if;
    if ult > 0 then
      ult := ult - 1;
      update public.club set ultimatum = ult where id = cid;
      if ult = 0 then
        if nf < 25 then perform public.lm_esonera(mid); continue;
        else perform public.lm_posta(mid, '🏛️', 'La società', 'Ultimatum superato', 'La squadra ha reagito: la società ti dà ancora fiducia.', 'fiducia'); end if;
      end if;
    elsif nf < 25 then
      update public.club set ultimatum = 3 where id = cid;
      perform public.lm_posta(mid, '⚠️', 'La società', 'ULTIMATUM: 3 partite per rimediare',
        'La fiducia è scesa al ' || nf || '%. Se dopo 3 partite di campionato è ancora sotto il 25% sarai esonerato.', 'ultimatum');
    end if;
  end loop;
  return new;
end $function$