-- 80: giocatori incedibili (massimo 5 per squadra). Si può rieseguire.
alter table public.giocatori add column if not exists incedibile boolean not null default false;

create or replace function public.lm_incedibile(p_giocatore bigint, p_si boolean) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); g public.giocatori; x record; gn text; vn text;
begin
  if cid is null then raise exception 'Non alleni nessun club'; end if;
  select nome into vn from public.club where id = cid for update;
  select * into g from public.giocatori where id = p_giocatore for update;
  if g.id is null or g.club_id is distinct from cid then raise exception 'Non è un tuo giocatore'; end if;
  gn := g.nome || ' ' || g.cognome;
  if not coalesce(p_si, false) then
    update public.giocatori set incedibile = false where id = g.id;
    return gn || ' è di nuovo trattabile';
  end if;
  if g.prestito_da is not null then raise exception 'È in prestito: non è tuo'; end if;
  if not g.incedibile and (select count(*) from public.giocatori where club_id = cid and incedibile) >= 5 then
    raise exception 'Hai già 5 incedibili: sbloccane uno prima'; end if;
  update public.giocatori set incedibile = true, lista_prezzo = null, lista_dal = null where id = g.id;
  update public.offerte_cpu set stato = 'rifiutata', nota = 'È incedibile' where giocatore_id = g.id and stato in ('attesa','controfferta');
  for x in update public.offerte_mgr set stato = 'rifiutata', chiusa_il = now(), nota = 'È incedibile'
            where giocatore_id = g.id and stato in ('attesa','chiesto') returning id, manager loop
    perform public.lm_posta(x.manager, '🔒', vn, gn || ' è incedibile', 'Il suo club non lo cede: offerta chiusa. I tuoi soldi non sono stati toccati.', 'offm', x.id);
  end loop;
  return gn || ' è incedibile';
end $$;
revoke all on function public.lm_incedibile(bigint, boolean) from public, anon;
grant execute on function public.lm_incedibile(bigint, boolean) to authenticated;

-- chi cambia squadra non è più incedibile; un incedibile non va in lista
create or replace function public.lm_trg_incedibile() returns trigger language plpgsql as $$
begin
  if new.club_id is distinct from old.club_id then new.incedibile := false;
  elsif new.incedibile and new.lista_prezzo is not null and new.lista_prezzo is distinct from old.lista_prezzo then
    raise exception 'È incedibile: sbloccalo prima';
  end if;
  return new;
end $$;
drop trigger if exists lm_incedibile_g on public.giocatori;
create trigger lm_incedibile_g before update on public.giocatori for each row execute function public.lm_trg_incedibile();

-- se il club cambia allenatore si riparte senza blocchi
create or replace function public.lm_trg_incedibile_club() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.manager_id is distinct from old.manager_id then update public.giocatori set incedibile = false where club_id = new.id and incedibile; end if;
  return new;
end $$;
drop trigger if exists lm_incedibile_c on public.club;
create trigger lm_incedibile_c after update on public.club for each row execute function public.lm_trg_incedibile_club();

-- nessuna offerta (né richiamo) per un incedibile
create or replace function public.lm_trg_incedibile_off() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.giocatori where id = new.giocatore_id and incedibile) then raise exception 'È incedibile: non si può trattare'; end if;
  return new;
end $$;
drop trigger if exists lm_incedibile_cpu on public.offerte_cpu;
create trigger lm_incedibile_cpu before insert or update of richiamata_il on public.offerte_cpu for each row execute function public.lm_trg_incedibile_off();
drop trigger if exists lm_incedibile_mgr on public.offerte_mgr;
create trigger lm_incedibile_mgr before insert or update of richiamata_il on public.offerte_mgr for each row execute function public.lm_trg_incedibile_off();

-- il computer salta gli incedibili senza dare errore
do $p$
declare d text;
begin
  select pg_get_functiondef('public.lm_offerta_cpu_crea(bigint,boolean)'::regprocedure) into d;
  d := replace(d, chr(13), '');
  if position('g.incedibile' in d) > 0 then return; end if;
  if position('or g.ritiro then return null; end if;' in d) = 0 then raise exception 'lm_offerta_cpu_crea diversa dal previsto'; end if;
  d := replace(d, 'or g.ritiro then return null; end if;', 'or g.ritiro or g.incedibile then return null; end if;');
  execute d;
end $p$;
select 'Incedibili pronti' as esito;
