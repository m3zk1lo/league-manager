CREATE OR REPLACE FUNCTION public.lm_trg_carriera_piazz()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.club; maxl int; d int := 0; v_esito text; txt text := ''; omax int;
begin
  select * into c from public.club where id = new.club_id;
  if c.manager_id is null then return new; end if;
  select max(livello) into maxl from public.categorie where paese = new.paese;
  omax := coalesce((c.obiettivo->>'max')::int, 10);
  if new.posizione <= omax then d := d + 40; txt := 'Obiettivo raggiunto (+40). '; else txt := 'Obiettivo mancato. '; end if;
  if new.posizione <= 2 and new.livello > 1 then d := d + 120; txt := txt || 'Promozione (+120)! '; v_esito := 'promosso';
  elsif new.posizione >= 11 and new.livello < maxl then d := d - 100; txt := txt || 'Retrocessione (−100). '; v_esito := 'retrocesso';
  else v_esito := 'salvo'; end if;
  if new.posizione = 1 then v_esito := 'campione'; end if;
  update public.manager set reputazione = greatest(0, reputazione + d), cambi_n = 0, cambi_stagione = null where id = c.manager_id;
  update public.carriera set posizione = new.posizione, esito = v_esito
    where manager_id = c.manager_id and club_id = c.id and stagione_id = new.stagione_id;
  perform public.lm_posta(c.manager_id, '📅', 'La società', 'Stagione finita: ' || new.posizione || '° posto', txt, 'stagione');
  return new;
end $function$