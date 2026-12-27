-- ogni esercizio allena solo il suo reparto (chi studia un ruolo nuovo va anche con quello)
do $$
declare d text; vecchio text := 'intensita > 0 and public.lm_disponibile(infortunio_fino) for update';
begin
  d := pg_get_functiondef('public.lm_allena(text)'::regprocedure);
  if position('allenamento per reparto' in d) > 0 then return; end if;
  if position(vecchio in d) = 0 then raise exception 'lm_allena diversa dal previsto'; end if;
  d := replace(d, vecchio, 'intensita > 0 and public.lm_disponibile(infortunio_fino)
    /* allenamento per reparto */
    and (p_esercizio = ''fis'' or array[ruolo::text, ruolo_nuovo::text] && case p_esercizio
      when ''att'' then array[''ATT'',''AS'',''AD'',''COC'']
      when ''dif'' then array[''POR'',''DC'',''TD'',''TS'',''CDC'']
      else array[''CDC'',''CC'',''COC'',''ED'',''ES''] end) for update');
  d := replace(d, 'Nessuno si allena: sono tutti a riposo o infortunati', 'Nessuno si allena: in questo reparto sono tutti a riposo o infortunati');
  execute d;
end $$;

select 'Allenamento per reparto pronto' as risultato;
