-- =====================================================================
-- League Manager: La Scalata · Passo 2a: la sveglia del server
-- Ogni minuto il server calcola e chiude le partite; ogni ora il fiato
-- dei giocatori torna su del 4 per cento. Si può rieseguire.
-- =====================================================================
create extension if not exists pg_cron with schema pg_catalog;

select cron.unschedule(jobid) from cron.job where jobname in ('lm-tick', 'lm-recupero');
select cron.schedule('lm-tick', '* * * * *', 'select public.lm_tick()');
select cron.schedule('lm-recupero', '0 * * * *', 'select public.lm_recupero()');

select jobname as sveglia, schedule as quando from cron.job where jobname like 'lm-%' order by jobname;
