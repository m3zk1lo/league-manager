CREATE OR REPLACE FUNCTION public.lm_mercato_info()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare cid int := public.lm_mio_club(); me public.manager;
begin
  select * into me from public.manager where id = auth.uid();
  return jsonb_build_object('fase', public.lm_mercato_fase(), 'tester', public.lm_e_tester(),
    'date', jsonb_build_object('g1', public.lm_giornata_ora(1), 'g4', public.lm_giornata_ora(4), 'g12', public.lm_giornata_ora(12), 'g15', public.lm_giornata_ora(15)),
    'posti', public.lm_posti(cid), 'max_stelle', public.lm_max_stelle(cid), 'livello', public.lm_livello(cid),
    'subito_n', case when me.subito_giorno = (now() at time zone 'Europe/Rome')::date then me.subito_n else 0 end,
    'rate', coalesce((select jsonb_agg(jsonb_build_object('voce', voce, 'rata', rata, 'restanti', restanti)) from public.rate where da_club = cid), '[]'::jsonb),
    'trattative', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'tipo', t.tipo, 'stato', t.stato, 'subito', t.subito, 'rate_n', t.rate_n, 'rata', t.rata,
        'valore', t.valore_off, 'richiesta', t.richiesta, 'giri', t.giri, 'migliorata', t.migliorata, 'risposta_il', t.risposta_il, 'scade', t.scade,
        'stip_richiesto', t.stip_richiesto, 'tentativi', t.tentativi, 'nota', t.nota, 'creata', t.creata,
        'concorrenza', exists (select 1 from public.trattative o where o.giocatore_id = t.giocatore_id and o.id <> t.id and o.stato = 'attesa'),
        'g', jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta, 'gen', g.gen, 'stelle', g.stelle, 'valore', g.valore, 'stipendio', g.stipendio, 'nazione', g.nazione),
        'club', (select nome from public.club where id = t.venditore)) order by t.creata desc)
      from public.trattative t join public.giocatori g on g.id = t.giocatore_id
      where t.manager = auth.uid() and (t.stato in ('attesa','controfferta','accettata') or t.creata > now() - interval '7 days')), '[]'::jsonb));
end $function$

