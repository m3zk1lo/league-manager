-- 67 · Un punto = +1 anche fino a 21 anni. Si può rieseguire.
do $patch$
declare d text;
begin
  select pg_get_functiondef('public.lm_metti_punto(bigint,int)'::regprocedure) into d;
  if position('inc := 1;' in d) > 0 then return; end if;
  if position('inc := case when g.eta <= 21 then 2 else 1 end;' in d) = 0 then
    raise exception 'lm_metti_punto è diversa da quella attesa: non ho cambiato niente';
  end if;
  execute replace(d, 'inc := case when g.eta <= 21 then 2 else 1 end;', 'inc := 1;');
end $patch$;
select 'Un punto vale +1' as esito;
