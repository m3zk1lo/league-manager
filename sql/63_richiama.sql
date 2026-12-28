-- 63 · Richiama: ripresentare un giocatore quando l'offerta è scaduta (computer e manager). Si può rieseguire.
alter table public.offerte_cpu add column if not exists richiamata_il timestamptz;
alter table public.offerte_mgr add column if not exists richiamata_il timestamptz;

create or replace function public.lm_richiama_cpu(p_id bigint) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare o public.offerte_cpu; g public.giocatori; cn text; imp bigint; caso float := random(); no text;
begin
  select * into o from public.offerte_cpu where id = p_id and manager = auth.uid() for update;
  if o.id is null then raise exception 'Offerta non trovata'; end if;
  if not (o.stato = 'scaduta' or (o.stato in ('attesa','controfferta') and o.scade < now())) then raise exception 'Questa offerta non è scaduta'; end if;
  if o.richiamata_il is not null then raise exception 'Li hai già richiamati'; end if;
  if o.scade < now() - interval '3 days' then raise exception 'Sono passati più di 3 giorni'; end if;
  if not (public.lm_mercato_fase()->>'aperto')::boolean and not public.lm_e_tester() then raise exception 'Il mercato è chiuso'; end if;
  select * into g from public.giocatori where id = o.giocatore_id;
  if g.club_id is distinct from o.venditore or g.prestito_da is not null or g.ritiro then raise exception 'Il giocatore non si può più vendere'; end if;
  if exists (select 1 from public.offerte_cpu where giocatore_id = g.id and id <> o.id and stato in ('attesa','controfferta') and scade > now()) then
    raise exception 'Hai già un''offerta aperta per lui'; end if;
  select nome into cn from public.club where id = o.club;
  update public.offerte_cpu set stato = 'scaduta', richiamata_il = now() where id = o.id;
  imp := o.importo;
  if caso < 0.25 then imp := greatest(10000, floor(o.importo * 0.92 / 10000) * 10000); end if;
  if public.lm_posti(o.club) >= 25 then no := 'La rosa è al completo, non possiamo più.';
  elsif (select soldi from public.club where id = o.club) < imp then no := 'Non abbiamo più i soldi.';
  elsif caso > 0.8 then no := 'Abbiamo cambiato obiettivo, non ci interessa più.';
  end if;
  if no is not null then
    update public.offerte_cpu set nota = cn || ': «' || no || '»' where id = o.id;
    return jsonb_build_object('esito', 'no', 'testo', cn || ': «' || no || '»');
  end if;
  insert into public.offerte_cpu (giocatore_id, club, venditore, manager, importo, scade, richiamata_il)
    values (o.giocatore_id, o.club, o.venditore, o.manager, imp, now() + interval '24 hours', now());
  return jsonb_build_object('esito', 'si', 'testo', cn || case when imp < o.importo then ' ora offre ' else ' conferma ' end || public.lm_eur(imp) || '. Hai 24 ore.');
end $$;

create or replace function public.lm_richiama_mgr(p_id bigint) returns text
language plpgsql volatile security definer set search_path = public as $$
declare o public.offerte_mgr; g public.giocatori; gn text; nick text; vn text;
begin
  perform public.lm_offm_scadute();
  select * into o from public.offerte_mgr where id = p_id and venditore_mgr = auth.uid() for update;
  if o.id is null then raise exception 'Offerta non trovata'; end if;
  if o.stato <> 'scaduta' then raise exception 'Questa offerta non è scaduta'; end if;
  if o.chiusa_il < now() - interval '3 days' then raise exception 'Sono passati più di 3 giorni'; end if;
  if exists (select 1 from public.offerte_mgr where giocatore_id = o.giocatore_id and compratore = o.compratore and richiamata_il > now() - interval '7 days') then
    raise exception 'Lo hai già richiamato'; end if;
  select * into g from public.giocatori where id = o.giocatore_id;
  if g.club_id is distinct from o.venditore or g.prestito_da is not null then raise exception 'Il giocatore non si può più trattare'; end if;
  if exists (select 1 from public.offerte_mgr where giocatore_id = o.giocatore_id and compratore = o.compratore and stato in ('attesa','chiesto')) then
    raise exception 'Ha già un''offerta aperta per lui'; end if;
  if (select manager_id from public.club where id = o.compratore) is distinct from o.manager then raise exception 'Non allena più quel club'; end if;
  update public.offerte_mgr set richiamata_il = now() where id = o.id;
  gn := g.nome || ' ' || g.cognome;
  select m.nick into nick from public.manager m where m.id = auth.uid();
  select nome into vn from public.club where id = o.venditore;
  perform public.lm_posta(o.manager, '📞', nick || ' · ' || vn, 'Ti ripropone ' || gn,
    'La tua offerta era scaduta. Se ti interessa ancora, rifalla in Mercato → Le mie.', 'offm', o.id);
  return 'Richiamato: gli ho mandato la notifica';
end $$;

revoke all on function public.lm_richiama_cpu(bigint), public.lm_richiama_mgr(bigint) from public, anon;
grant execute on function public.lm_richiama_cpu(bigint), public.lm_richiama_mgr(bigint) to authenticated;
select 'Richiama pronto' as esito;
