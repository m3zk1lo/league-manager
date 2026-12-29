-- Prestito con riscatto anche con i club del computer e numeri di maglia senza doppioni.

-- ---------- numeri di maglia ----------
create or replace function public.lm_numero_libero(p_club int, p_escluso bigint) returns int
language sql stable security definer set search_path = public as $$
  select n from generate_series(1, 99) n
   where not exists (select 1 from public.giocatori where club_id = p_club and numero = n and id is distinct from p_escluso)
   order by (n < 11), n limit 1 $$;

create or replace function public.lm_trg_numero() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.club_id is null or (tg_op = 'UPDATE' and new.club_id is not distinct from old.club_id) then return new; end if;
  if new.numero is null or exists (select 1 from public.giocatori where club_id = new.club_id and numero = new.numero and id is distinct from new.id) then
    new.numero := coalesce(public.lm_numero_libero(new.club_id, new.id), new.numero);
  end if;
  return new;
end $$;
drop trigger if exists lm_numero on public.giocatori;
create trigger lm_numero before insert or update of club_id on public.giocatori for each row execute function public.lm_trg_numero();

-- sistema i doppioni di oggi: resta il numero al più forte
do $do$
declare r record;
begin
  for r in select id, club_id from (select id, club_id, numero, row_number() over (partition by club_id, numero order by gen desc, id) as k
             from public.giocatori where club_id is not null) x where k > 1 or numero is null loop
    update public.giocatori set numero = coalesce(public.lm_numero_libero(r.club_id, r.id), numero) where id = r.id;
  end loop;
end $do$;

create or replace function public.lm_numero(p_giocatore bigint, p_numero int, p_scambia boolean default false) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); g public.giocatori; altro public.giocatori;
begin
  select * into g from public.giocatori where id = p_giocatore and club_id = cid for update;
  if g.id is null then raise exception 'Non è un tuo giocatore'; end if;
  if p_numero is null or p_numero not between 1 and 99 then raise exception 'Il numero va da 1 a 99'; end if;
  select * into altro from public.giocatori where club_id = cid and numero = p_numero and id <> g.id limit 1;
  if altro.id is not null then
    if not coalesce(p_scambia, false) then raise exception 'Il % è già di %', p_numero, altro.cognome; end if;
    update public.giocatori set numero = g.numero where id = altro.id;
  end if;
  update public.giocatori set numero = p_numero where id = g.id;
  return g.cognome || ': numero ' || p_numero;
end $$;

-- ---------- presenze salvate (le partite vecchie si cancellano a fine stagione) ----------
alter table public.trattative add column if not exists formula text;
alter table public.trattative add column if not exists riscatto bigint not null default 0;
alter table public.trattative add column if not exists controris bigint not null default 0;
alter table public.trattative add column if not exists partite int not null default 0;
alter table public.trattative add column if not exists presenze int not null default 0;
alter table public.trattative add column if not exists riscatta boolean not null default false;
alter table public.trattative add column if not exists finita boolean not null default false;

do $do$
begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'offerte_mgr' and column_name = 'presenze') then
    alter table public.offerte_mgr add column presenze int not null default 0;
    update public.offerte_mgr o set presenze = (select count(*) from public.tabellino t join public.partite p on p.id = t.partita_id
      where t.giocatore_id = o.giocatore_id and t.club_id = o.compratore and p.inizio >= o.chiusa_il and not coalesce(p.amichevole, false))
     where o.stato = 'fatta' and not o.finita;
  end if;
end $do$;

create or replace function public.lm_trg_presenze() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.partite where id = new.partita_id and coalesce(amichevole, false)) then return new; end if;
  update public.offerte_mgr set presenze = presenze + 1
   where stato = 'fatta' and not finita and giocatore_id = new.giocatore_id and compratore = new.club_id;
  update public.trattative set presenze = presenze + 1
   where stato = 'fatta' and not finita and formula is not null and giocatore_id = new.giocatore_id and compratore = new.club_id;
  return new;
end $$;
drop trigger if exists lm_presenze on public.tabellino;
create trigger lm_presenze after insert on public.tabellino for each row execute function public.lm_trg_presenze();

-- in prestito il contratto non scade prima del rientro
create or replace function public.lm_trg_prestito() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.prestito_da is not null then new.contratto_fino := greatest(new.contratto_fino, new.prestito_stagione + 1); end if;
  return new;
end $$;
drop trigger if exists lm_prestito on public.giocatori;
create trigger lm_prestito before update of prestito_da on public.giocatori for each row execute function public.lm_trg_prestito();

-- ---------- offerta di prestito con riscatto a un club del computer ----------
create or replace function public.lm_ris_minimo(p_valore bigint, p_formula text) returns bigint
language sql immutable as $$
  select (ceil(p_valore * case p_formula when 'diritto' then 1.2 when 'cond' then 1.1 else 1 end / 1000) * 1000)::bigint $$;

create or replace function public.lm_offerta_riscatto(p_giocatore bigint, p_subito bigint, p_formula text, p_riscatto bigint, p_controris bigint default 0, p_partite int default 0) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); g public.giocatori; t public.trattative; r jsonb; minimo bigint;
begin
  if p_formula is null or p_formula not in ('diritto','obbligo','cond','contro') then raise exception 'Tipo di riscatto sconosciuto'; end if;
  select * into g from public.giocatori where id = p_giocatore;
  if g.id is null then raise exception 'Giocatore non trovato'; end if;
  p_subito := coalesce(p_subito, 0); p_riscatto := coalesce(p_riscatto, 0);
  p_controris := case when p_formula = 'contro' then coalesce(p_controris, 0) else 0 end;
  p_partite := case when p_formula = 'cond' then coalesce(p_partite, 0) else 0 end;
  minimo := public.lm_ris_minimo(g.valore, p_formula);
  if p_riscatto < minimo then raise exception 'Per il riscatto vogliono almeno %', public.lm_eur(minimo); end if;
  if p_riscatto > 2000000000 or p_controris > 2000000000 then raise exception 'Cifre non valide'; end if;
  if p_formula = 'contro' and p_controris <= p_riscatto then raise exception 'Il controriscatto deve essere più alto del riscatto'; end if;
  if p_formula = 'cond' and p_partite not between 1 and 38 then raise exception 'Scrivi il numero di partite'; end if;
  select * into t from public.trattative where giocatore_id = g.id and compratore = cid and stato = 'attesa';
  if t.id is not null then
    if t.formula is distinct from p_formula then raise exception 'Hai un''offerta di altro tipo: ritirala prima'; end if;
    if p_riscatto < t.riscatto then raise exception 'Puoi solo alzare'; end if;
    if p_subito = t.subito then
      update public.trattative set riscatto = p_riscatto, controris = p_controris, partite = p_partite, migliorata = true where id = t.id;
      return jsonb_build_object('id', t.id, 'scade', t.risposta_il);
    end if;
  end if;
  r := public.lm_offerta(p_giocatore, 'prestito', p_subito, 0, 0, 0, 2, null);
  update public.trattative set formula = p_formula, riscatto = p_riscatto, controris = p_controris, partite = p_partite where id = (r->>'id')::bigint;
  return r;
end $$;

create or replace function public.lm_ris_decidi(p_id bigint, p_si boolean) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  update public.trattative set riscatta = coalesce(p_si, false)
   where id = p_id and manager = auth.uid() and compratore = public.lm_mio_club() and stato = 'fatta' and not finita and formula in ('diritto','contro');
  if not found then raise exception 'Non si può più decidere'; end if;
end $$;

create or replace function public.lm_riscatti() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'formula', t.formula, 'riscatto', t.riscatto, 'controris', t.controris, 'partite', t.partite,
      'presenze', t.presenze, 'riscatta', t.riscatta, 'cognome', g.cognome, 'nome', g.nome, 'ruolo', g.ruolo,
      'club', (select nome from public.club where id = t.venditore)) order by t.id), '[]'::jsonb)
    from public.trattative t join public.giocatori g on g.id = t.giocatore_id
   where t.manager = auth.uid() and t.compratore = public.lm_mio_club() and t.stato = 'fatta' and not t.finita and t.formula is not null
     and g.prestito_da = t.venditore $$;

-- a stagione finita: si decide il riscatto (prima che i prestiti rientrino)
create or replace function public.lm_ris_giorno() returns void
language plpgsql volatile security definer set search_path = public as $$
declare t public.trattative; g public.giocatori; gn text; vn text; compra boolean; forza int; st int := public.lm_stagione_n();
begin
  for t in select * from public.trattative where stato = 'fatta' and formula is not null and not finita loop
    select * into g from public.giocatori where id = t.giocatore_id;
    if g.prestito_da is distinct from t.venditore then update public.trattative set finita = true where id = t.id; continue; end if;
    if g.prestito_stagione >= st then continue; end if;
    update public.trattative set finita = true where id = t.id;
    if (select manager_id from public.club where id = t.compratore) is distinct from t.manager then continue; end if;
    gn := g.nome || ' ' || g.cognome;
    select nome into vn from public.club where id = t.venditore;
    compra := t.formula = 'obbligo' or (t.formula = 'cond' and t.presenze >= t.partite) or (t.formula in ('diritto','contro') and t.riscatta);
    if compra and t.formula in ('diritto','contro') and (select soldi from public.club where id = t.compratore) < t.riscatto then
      compra := false;
      perform public.lm_posta(t.manager, '❌', vn, 'Riscatto non riuscito: ' || gn, 'Non avevi i soldi: il giocatore torna al suo club.', 'mercato', t.id);
    end if;
    if not compra then continue; end if;   -- torna al suo club con il rientro dei prestiti
    perform public.lm_movimento(t.compratore, 'Riscatto: ' || gn, -t.riscatto);
    perform public.lm_movimento(t.venditore, 'Riscatto: ' || gn, t.riscatto);
    update public.giocatori set club_id = t.compratore, prestito_da = null, prestito_stagione = null, contratto_fino = greatest(contratto_fino, st + 1) where id = g.id;
    perform public.lm_posta(t.manager, '🤝', vn, 'Riscattato: ' || gn, gn || ' è tuo: ' || public.lm_eur(t.riscatto) || '.', 'mercato', t.id);
    -- controriscatto: il computer lo riprende se gli serve e ha i soldi
    if t.formula = 'contro' then
      select gen into forza from public.giocatori where club_id = t.venditore order by gen desc offset 10 limit 1;
      if g.gen >= coalesce(forza, 0) and t.controris <= g.valore * 2 and (select soldi from public.club where id = t.venditore) >= t.controris then
        perform public.lm_movimento(t.venditore, 'Controriscatto: ' || gn, -t.controris);
        perform public.lm_movimento(t.compratore, 'Controriscatto: ' || gn, t.controris);
        update public.giocatori set club_id = t.venditore where id = g.id;
        perform public.lm_posta(t.manager, '↩️', vn, 'Ricomprato: ' || gn, 'Il ' || vn || ' ha pagato il controriscatto di ' || public.lm_eur(t.controris) || '.', 'mercato', t.id);
      end if;
    end if;
  end loop;
end $$;

do $do$
declare f text; n text;
begin
  -- il riscatto si decide insieme agli altri conti del giorno
  select pg_get_functiondef(oid) into f from pg_proc where proname = 'lm_mercato_giorno' and pronamespace = 'public'::regnamespace;
  if position('lm_ris_giorno' in f) = 0 then
    n := replace(f, 'perform public.lm_offm_giorno();', 'perform public.lm_offm_giorno(); perform public.lm_ris_giorno();');
    if n = f then raise exception 'Mercato del giorno: modifica non riuscita'; end if;
    execute n;
  end if;
  -- l'obbligo a condizione tra manager conta le presenze salvate
  select pg_get_functiondef(oid) into f from pg_proc where proname = 'lm_offm_giorno' and pronamespace = 'public'::regnamespace;
  if position('o.presenze' in f) = 0 then
    n := regexp_replace(f, 'select count\(\*\) into n from public\.tabellino[^;]*;', 'n := o.presenze;');
    if n = f then raise exception 'Presenze: modifica non riuscita'; end if;
    execute n;
  end if;
  -- il riscatto lo vedono tutti
  for f in select pg_get_functiondef(oid) from pg_proc where proname in ('lm_mercato_info','lm_trattative_pubbliche') and pronamespace = 'public'::regnamespace loop
    if position('''formula''' in f) > 0 then continue; end if;
    n := replace(f, '''stip'', t.stip_off', '''stip'', t.stip_off, ''formula'', t.formula, ''riscatto'', t.riscatto, ''controris'', t.controris, ''partite'', t.partite');
    if n = f then raise exception 'Offerte: modifica non riuscita'; end if;
    execute n;
  end loop;
end $do$;

revoke all on function public.lm_numero_libero(int, bigint), public.lm_trg_numero(), public.lm_trg_presenze(), public.lm_trg_prestito(),
  public.lm_ris_minimo(bigint, text), public.lm_ris_giorno() from public, anon, authenticated;
revoke all on function public.lm_numero(bigint, int, boolean), public.lm_offerta_riscatto(bigint, bigint, text, bigint, bigint, int),
  public.lm_ris_decidi(bigint, boolean), public.lm_riscatti() from public, anon;
grant execute on function public.lm_numero(bigint, int, boolean), public.lm_offerta_riscatto(bigint, bigint, text, bigint, bigint, int),
  public.lm_ris_decidi(bigint, boolean), public.lm_riscatti() to authenticated;

select 'Riscatto col computer e numeri di maglia pronti' as fatto;
