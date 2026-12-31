-- classifiche vuote, stagione nuova dal 2 gennaio 2027 con calendario e coppe
insert into public.classifica (club_id, girone_id) select c.id, c.girone_id from public.club c join public.gironi g on g.id = c.girone_id on conflict do nothing;
insert into public.stagioni (numero, inizio, stato, nome) values (1, date '2027-01-02', 'attiva', 'Stagione 2026/27');
select public.lm_crea_calendario((select id from public.stagioni where numero = 1));
select public.lm_crea_coppe((select id from public.stagioni where numero = 1));
do $$ begin
  begin perform cron.unschedule('lm-fine-stagione'); exception when others then null; end;
  begin perform cron.unschedule('lm-prova'); exception when others then null; end;
  perform cron.schedule('lm-fine-stagione', '30 3 * * *', 'select public.lm_fine_stagione()');
end $$;
select 'Azzerato. Account: ' || (select count(*) from auth.users) || ' · giocatori: ' || (select count(*) from public.giocatori)
  || ' · partite: ' || (select count(*) from public.partite) || ' · prima partita: '
  || (select to_char(min(inizio) at time zone 'Europe/Rome', 'DD/MM HH24:MI') from public.partite) as esito;
