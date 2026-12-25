-- =====================================================================
-- League Manager: La Scalata · Si parte con la Stagione 1
-- 1) toglie la prova veloce del fiato (cron 'lm-prova-fiato')
-- 2) chiude la Stagione di prova e cancella le sue partite
--    (con eventi, formazioni, tabellini: niente conta per la Stagione 1)
-- 3) azzera le classifiche, il fiato (100) e il morale (3) di tutti
-- 4) attiva la Stagione 1 (dal 4 gennaio 2027) e crea il calendario vero:
--    26 giornate, una al giorno, orari a fasce (lm_orario)
-- La formazione e la tattica salvate nel prepartita restano.
-- Si ferma senza toccare niente se una partita è ancora in corso.
-- =====================================================================

-- 1) niente più fiato veloce della prova
select cron.unschedule(jobid) from cron.job where jobname = 'lm-prova-fiato';
drop function if exists public.lm_recupero_prova();

-- 2-4) la funzione che fa il cambio di stagione (solo dal server, mai dai telefoni)
create or replace function public.lm_avvia_stagione(p_numero int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare nuova public.stagioni; vecchia public.stagioni; tolte int := 0; esito text;
begin
  select * into nuova from public.stagioni where numero = p_numero;
  if nuova.id is null then raise exception 'La stagione % non esiste', p_numero; end if;
  if nuova.stato = 'attiva' then return nuova.nome || ' è già attiva: non faccio niente.'; end if;
  if exists (select 1 from public.partite where stato = 'in_corso') then
    raise exception 'C''è ancora una partita in corso: riprova tra qualche minuto';
  end if;

  for vecchia in select * from public.stagioni where stato = 'attiva' and id <> nuova.id loop
    delete from public.partite where stagione_id = vecchia.id;
    get diagnostics tolte = row_count;
    update public.stagioni set stato = 'finita' where id = vecchia.id;
  end loop;

  update public.classifica set giocate = 0, vinte = 0, pari = 0, perse = 0, gol_fatti = 0, gol_subiti = 0, punti = 0;
  update public.giocatori set fiato = 100, morale = 3 where club_id is not null;

  delete from public.partite where stagione_id = nuova.id;   -- se c'era un calendario vecchio, si rifà
  update public.stagioni set stato = 'attiva' where id = nuova.id;
  esito := public.lm_crea_calendario(nuova.id);
  return 'Fatto: tolte ' || tolte || ' partite della prova, classifiche azzerate. ' || esito;
end $$;
revoke all on function public.lm_avvia_stagione(int) from public, anon, authenticated;

select public.lm_avvia_stagione(1) as esito;

select s.nome as stagione, s.stato, to_char(min(p.inizio) at time zone 'Europe/Rome', 'DD/MM/YYYY HH24:MI') as prima_partita,
       to_char(max(p.inizio) at time zone 'Europe/Rome', 'DD/MM/YYYY HH24:MI') as ultima_partita, count(p.id) as partite
  from public.stagioni s left join public.partite p on p.stagione_id = s.id
 where s.numero = 1 group by s.nome, s.stato;
