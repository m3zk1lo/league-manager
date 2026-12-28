-- Offerte dei club del computer: 24 ore per tutti (anche per chi fa i test)
do $$
declare d text; vecchio text := $q$case when p_tester then interval '2 hours' else interval '24 hours' end$q$;
begin
  select pg_get_functiondef('public.lm_offerta_cpu_crea(bigint,boolean)'::regprocedure) into d;
  if position(vecchio in d) > 0 then execute replace(d, vecchio, $q$interval '24 hours'$q$);
  elsif position($q$interval '24 hours'$q$ in d) = 0 then raise exception 'Funzione diversa dal previsto: non ho cambiato niente';
  end if;
end $$;
select 'Offerte di 24 ore' as esito;
