-- La Scalata: metà infortuni in partita e metà rossi (si può rifare)
do $patch$
declare d text;
begin
  select pg_get_functiondef('public.lm_avanza(bigint,jsonb,int)'::regprocedure) into d;
  if position('random() < 0.00125' in d) > 0 then return; end if;
  if position('random() < 0.0025' in d) = 0 or position('gialli ? sc::text and random() < 0.6' in d) = 0
     or position('or random() < 0.02 then' in d) = 0 then
    raise exception 'lm_avanza è diversa da quella attesa: non ho cambiato niente';
  end if;
  d := replace(d, 'random() < 0.0025', 'random() < 0.00125');                                  -- infortuni
  d := replace(d, 'gialli ? sc::text and random() < 0.6', 'gialli ? sc::text and random() < 0.8'); -- doppio giallo
  d := replace(d, 'or random() < 0.02 then', 'or random() < 0.01 then');                        -- rosso diretto
  execute d;
end $patch$;

select 'Infortuni e rossi dimezzati' as esito;
