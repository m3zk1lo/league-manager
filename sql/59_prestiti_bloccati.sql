-- 59: un giocatore in prestito non entra in nessuna trattativa. Si può rieseguire.
create or replace function public.lm_offerte_rinnovo(p_gioc bigint) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare g public.giocatori;
begin
  select * into g from public.giocatori where id = p_gioc and club_id = public.lm_mio_club();
  if g.id is null then raise exception 'Giocatore non trovato'; end if;
  if g.prestito_da is not null then raise exception 'È in prestito: il contratto è del suo club'; end if;
  return jsonb_build_object('max', public.lm_max_anni(g.eta), 'ritiro', g.ritiro, 'stagione', public.lm_stagione_n(),
    'richieste', (select jsonb_agg(public.lm_richiesta(g, a) order by a) from generate_series(1, 4) a));
end $$;

create or replace function public.lm_rinnova(p_gioc bigint, p_anni int) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare g public.giocatori; req int;
begin
  select * into g from public.giocatori where id = p_gioc and club_id = public.lm_mio_club() for update;
  if g.id is null then raise exception 'Giocatore non trovato'; end if;
  if g.prestito_da is not null then raise exception 'È in prestito: il contratto è del suo club'; end if;
  if g.ritiro then raise exception 'Si ritira a fine stagione: non si può rinnovare'; end if;
  if p_anni < 1 or p_anni > public.lm_max_anni(g.eta) then raise exception 'A % anni firma al massimo per % stagioni', g.eta, public.lm_max_anni(g.eta); end if;
  if g.contratto_fino + p_anni > public.lm_stagione_n() + 5 then raise exception 'Il contratto può arrivare al massimo a 5 stagioni da oggi'; end if;
  req := public.lm_richiesta(g, p_anni);
  update public.giocatori set stipendio = req, contratto_fino = contratto_fino + p_anni where id = g.id;
  return jsonb_build_object('stipendio', req, 'fino', g.contratto_fino + p_anni);
end $$;

-- la vendita forzata (club in rosso) non tocca chi è in prestito
create or replace function public.lm_rosso_giorno() returns void
language plpgsql volatile security definer set search_path = public as $$
declare c record; g public.giocatori; prezzo bigint;
begin
  update public.club set rosso_dal = now() where soldi < 0 and rosso_dal is null and manager_id is not null;
  update public.club set rosso_dal = null where soldi >= 0 and rosso_dal is not null;
  update public.giocatori set morale = greatest(1, morale - 1) where club_id in (select id from public.club where rosso_dal is not null);
  for c in select id from public.club where rosso_dal <= now() - interval '7 days' and soldi < 0 loop
    select * into g from public.giocatori where club_id = c.id and prestito_da is null order by stipendio desc limit 1;
    if g.id is null or (select count(*) from public.giocatori where club_id = c.id) <= 16 then continue; end if;
    prezzo := g.valore / 2;
    update public.giocatori set club_id = null where id = g.id;
    perform public.lm_movimento(c.id, 'Vendita forzata: ' || g.cognome, prezzo);
  end loop;
end $$;

-- le vecchie aste non si usano più: nessuno le può chiamare
revoke execute on function public.lm_vendi_subito(bigint), public.lm_metti_asta(bigint, int, int) from public, anon, authenticated;

select 'Prestiti bloccati' as risultato;
