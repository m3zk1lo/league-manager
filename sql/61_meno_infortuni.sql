-- La Scalata: metà infortuni in partita (si può rifare)
do $patch$
declare d text;
begin
  select pg_get_functiondef('public.lm_avanza(bigint,jsonb,int)'::regprocedure) into d;
  if position('random() < 0.00125' in d) = 0 then
    if position('random() < 0.0025' in d) = 0 then
      raise exception 'lm_avanza è diversa da quella attesa: non ho cambiato niente';
    end if;
    execute replace(d, 'random() < 0.0025', 'random() < 0.00125');
  end if;
end $patch$;

select 'Infortuni dimezzati' as esito;
