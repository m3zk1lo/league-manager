-- In rosso: niente più vendite automatiche. Il mercato in entrata è bloccato
-- (le offerte erano già bloccate dal controllo sui soldi; qui anche gli svincolati).
-- Se si riesegue 44 o 59 va rieseguito 95.

create or replace function public.lm_rosso_giorno() returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  update public.club set rosso_dal = now() where soldi < 0 and rosso_dal is null and manager_id is not null;
  update public.club set rosso_dal = null where soldi >= 0 and rosso_dal is not null;
  update public.giocatori set morale = greatest(1, morale - 1) where club_id in (select id from public.club where rosso_dal is not null);
end $$;

create or replace function public.lm_firma_svincolato(p_giocatore bigint, p_anni int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; g public.giocatori; s public.svincolati; st int;
begin
  if p_anni not between 1 and 3 then raise exception 'Contratto da 1 a 3 stagioni'; end if;
  select * into c from public.club where id = cid for update;
  if c.id is null then raise exception 'Non alleni nessun club'; end if;
  if c.soldi < 0 then raise exception 'Sei in rosso: prima devi vendere. Non puoi prendere giocatori finché non torni sopra lo zero'; end if;
  select * into s from public.svincolati where giocatore_id = p_giocatore for update;
  if s.giocatore_id is null or s.fino < now() then raise exception 'Il giocatore non è più svincolato'; end if;
  if s.paese <> c.paese then raise exception 'Puoi firmare solo svincolati del tuo paese'; end if;
  select * into g from public.giocatori where id = p_giocatore;
  if public.lm_pieno(cid, g.eta) then raise exception 'Hai già 25 giocatori da 23 anni in su: vendine uno o prendi un Under 23'; end if;
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and cid in (p.casa, p.trasferta)) then raise exception 'Aspetta la fine della tua partita'; end if;
  st := round(public.lm_stipendio(g.gen) * 1.1 / 10) * 10;
  update public.giocatori set club_id = cid, stipendio = st, contratto_fino = public.lm_stagione_n() + p_anni - 1, fiato = 100 where id = g.id;
  delete from public.svincolati where giocatore_id = g.id;
  perform public.lm_posta(auth.uid(), '✍️', 'Segreteria', 'Firmato: ' || g.nome || ' ' || g.cognome,
    'Lo svincolato ' || g.nome || ' ' || g.cognome || ' (' || g.ruolo || ') è nella tua rosa. Stipendio ' || public.lm_eur((st * 38)::bigint) || ' a stagione, contratto per ' || p_anni || ' stagion' || case when p_anni = 1 then 'e' else 'i' end || '.', 'mercato');
  return 'Firmato!';
end $$;

select 'Rosso aggiornato' as risultato;
