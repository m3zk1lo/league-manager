-- 64 · Durante la partita: cambiare modulo e scambiare di posto i giocatori. Si può rieseguire.
do $patch$
declare d text; blocco text;
begin
  select pg_get_functiondef('public.lm_comando(bigint,text,jsonb)'::regprocedure) into d;
  if position('lm:posizioni' in d) > 0 then return; end if;
  if position($a$elsif p_tipo = 'tattica' then$a$ in d) = 0 or position('st->''inf''' in d) = 0 then
    raise exception 'lm_comando è diversa da quella attesa: non ho cambiato niente';
  end if;
  blocco := $b$elsif p_tipo = 'posizioni' then -- lm:posizioni
    pan := array(select jsonb_array_elements_text(p_dati->'ordine')::bigint);   -- gli 11 nel nuovo ordine
    if coalesce(array_length(pan, 1), 0) <> 11 or (select count(distinct x) from unnest(pan) x) <> 11
       or not (pan <@ ids[o + 1:o + 11]) then raise exception 'La formazione è cambiata: riprova'; end if;
    ru := public.lm_ruoli_modulo(p_dati->>'modulo');
    if ru is null then raise exception 'Modulo non valido'; end if;
    testo := case when st->'moduli'->>(side - 1) = p_dati->>'modulo' then ' cambia le posizioni' else ' passa al ' || (p_dati->>'modulo') end;
    for i in 1..11 loop posto[o + i] := ru[i]; end loop;
    -- chi cambia posto si porta dietro fiato, morale, espulsione e infortunio
    foreach nm in array array['ids','nat','gen','fi','mo','fuori'] loop
      st := jsonb_set(st, array[nm], (select jsonb_agg(case when n between o + 1 and o + 11
          then st->nm->(o + array_position(ids[o + 1:o + 11], pan[n - o]) - 1) else x end order by n)
        from jsonb_array_elements(st->nm) with ordinality a(x, n)));
    end loop;
    if st ? 'inf' then
      st := st || jsonb_build_object('inf', coalesce((select jsonb_object_agg(
          case when chi::int between o + 1 and o + 11 then (o + array_position(pan, ids[chi::int]))::text else chi end, v)
        from jsonb_each(st->'inf') e(chi, v)), '{}'::jsonb));
    end if;
    st := st || jsonb_build_object('posto', posto, 'moduli', jsonb_set(st->'moduli', array[(side - 1)::text], to_jsonb(p_dati->>'modulo')));
    delete from public.eventi where partita_id = p.id and minuto >= k and visibile_dal > adesso;
    insert into public.eventi (partita_id, minuto, tipo, club_id, testo, visibile_dal, dati)
      values (p.id, k - 1, 'tattica', mio, '📐 ' || (st->'nomi'->>(side - 1)) || testo, adesso, jsonb_build_object('ordine', pan));
    testo := 'Posizioni cambiate';
  $b$;
  d := replace(d, $a$elsif p_tipo = 'tattica' then$a$, blocco || $a$elsif p_tipo = 'tattica' then$a$);
  execute d;
end $patch$;
select 'Posizioni in partita pronte' as esito;
