-- Passo 15 · Mercato parte 2: i club del computer fanno offerte per i giocatori dei manager + lista trasferimenti
-- Tutto visibile a tutti (offerte con le cifre e giocatori in lista), come le trattative.

alter table public.giocatori add column if not exists lista_prezzo bigint;      -- null = non in lista
alter table public.giocatori add column if not exists lista_dal timestamptz;

create table if not exists public.offerte_cpu (
  id bigserial primary key,
  giocatore_id bigint not null references public.giocatori(id) on delete cascade,
  club int not null references public.club(id) on delete cascade,          -- chi compra (computer)
  venditore int not null references public.club(id) on delete cascade,     -- club del manager
  manager uuid not null references public.manager(id) on delete cascade,
  importo bigint not null,
  stato text not null default 'attesa',   -- attesa|controfferta|fatta|rifiutata|ritirata|scaduta
  richiesta bigint, giri int not null default 0,
  scade timestamptz not null, nota text, creata timestamptz not null default now()
);
create index if not exists offerte_cpu_g on public.offerte_cpu (giocatore_id, stato);
create index if not exists offerte_cpu_m on public.offerte_cpu (manager, creata desc);
alter table public.offerte_cpu enable row level security;
drop policy if exists "offerte cpu mie" on public.offerte_cpu;
create policy "offerte cpu mie" on public.offerte_cpu for select using (manager = auth.uid());
grant select on public.offerte_cpu to authenticated;


-- un club del computer che può permettersi il giocatore (stesso paese, categoria vicina, posto in rosa)
create or replace function public.lm_compratore_cpu(g public.giocatori, p_importo bigint) returns int
language sql volatile security definer set search_path = public as $$
  select c.id from public.club c
   where c.manager_id is null and c.paese = (select paese from public.club where id = g.club_id)
     and abs(public.lm_livello(c.id) - public.lm_livello(g.club_id)) <= 1
     and c.soldi >= p_importo and public.lm_posti(c.id) < 25 and c.id <> g.club_id
   order by random() limit 1 $$;

-- crea un'offerta per un giocatore (85-110% del valore; se è in lista vicino al prezzo chiesto)
create or replace function public.lm_offerta_cpu_crea(p_gid bigint, p_tester boolean) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare g public.giocatori; v public.club; imp bigint; cid int; oid bigint; gn text;
begin
  select * into g from public.giocatori where id = p_gid;
  select * into v from public.club where id = g.club_id;
  if v.manager_id is null or g.prestito_da is not null or g.ritiro then return null; end if;
  if exists (select 1 from public.offerte_cpu where giocatore_id = g.id and stato in ('attesa','controfferta')) then return null; end if;
  imp := round(g.valore * (0.85 + random() * 0.25));
  if g.lista_prezzo is not null and imp > g.lista_prezzo then imp := g.lista_prezzo; end if;
  imp := greatest(10000, round(imp / 10000.0) * 10000);
  cid := public.lm_compratore_cpu(g, imp);
  if cid is null then return null; end if;
  insert into public.offerte_cpu (giocatore_id, club, venditore, manager, importo, scade)
  values (g.id, cid, v.id, v.manager_id, imp, now() + case when p_tester then interval '2 hours' else interval '24 hours' end) returning id into oid;
  gn := g.nome || ' ' || g.cognome;
  perform public.lm_posta(v.manager_id, '💼', (select nome from public.club where id = cid), 'Offerta per ' || gn,
    'Offrono ' || public.lm_eur(imp) || ' per ' || gn || '. Hai 24 ore per rispondere: accetta, chiedi di più o rifiuta. Mercato → Vendi.', 'mercato', oid);
  return oid;
end $$;


-- giro delle offerte: ogni ora per tutti, ogni minuto per i tester (solo giocatori in lista)
create or replace function public.lm_offerte_cpu_giro(p_solo_tester boolean) returns int
language plpgsql volatile security definer set search_path = public as $$
declare r record; n int := 0; aperto boolean := (public.lm_mercato_fase()->>'aperto')::boolean; pr float;
begin
  for r in
    select g.id, g.lista_prezzo, g.valore, coalesce(m.tester or m.admin, false) as t
      from public.giocatori g join public.club c on c.id = g.club_id join public.manager m on m.id = c.manager_id
     where g.prestito_da is null and not coalesce(g.ritiro, false)
       and not exists (select 1 from public.offerte_cpu o where o.giocatore_id = g.id and o.stato in ('attesa','controfferta'))
       and (not p_solo_tester or (coalesce(m.tester or m.admin, false) and g.lista_prezzo is not null))
  loop
    if p_solo_tester then
      -- tester: un'offerta circa ogni 10 minuti per i giocatori in lista, anche a mercato chiuso
      if random() < 0.1 and public.lm_offerta_cpu_crea(r.id, true) is not null then n := n + 1; end if;
      continue;
    end if;
    if not aperto and not r.t then continue; end if;
    if r.lista_prezzo is not null then
      pr := 0.12 * least(1.5, greatest(0.15, r.valore::float / r.lista_prezzo));   -- prezzo alto = meno offerte
    else
      pr := 0.002;                                                                 -- non in lista: ogni tanto
    end if;
    if random() < pr and public.lm_offerta_cpu_crea(r.id, r.t) is not null then n := n + 1; end if;
  end loop;
  -- scadute
  update public.offerte_cpu set stato = 'scaduta' where stato in ('attesa','controfferta') and scade < now();
  return n;
end $$;

-- vendita: soldi al manager (tassa 10%), giocatore al club del computer
create or replace function public.lm_offerta_cpu_esegui(p_id bigint, p_importo bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare o public.offerte_cpu; g public.giocatori; gn text; cn text; netto bigint;
begin
  select * into o from public.offerte_cpu where id = p_id for update;
  select * into g from public.giocatori where id = o.giocatore_id for update;
  if g.club_id <> o.venditore then raise exception 'Il giocatore non è più tuo'; end if;
  if (select count(*) from public.giocatori where club_id = o.venditore) <= 16 then raise exception 'Non puoi scendere sotto 16 giocatori'; end if;
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and o.venditore in (p.casa, p.trasferta)) then raise exception 'Aspetta la fine della tua partita'; end if;
  if (select soldi from public.club where id = o.club) < p_importo or public.lm_posti(o.club) >= 25 then
    update public.offerte_cpu set stato = 'ritirata', nota = 'Il club non può più permetterselo' where id = o.id;
    raise exception 'Il club non può più permetterselo: offerta ritirata';
  end if;
  gn := g.nome || ' ' || g.cognome; select nome into cn from public.club where id = o.club;
  netto := round(p_importo * 0.9);
  perform public.lm_movimento(o.club, 'Acquisto: ' || gn, -p_importo);
  perform public.lm_movimento(o.venditore, 'Cessione: ' || gn || ' (tassa 10%)', netto);
  update public.giocatori set club_id = o.club, lista_prezzo = null, lista_dal = null where id = g.id;
  update public.offerte_cpu set stato = 'fatta', importo = p_importo where id = o.id;
  update public.offerte_cpu set stato = 'ritirata', nota = 'Il giocatore è stato venduto' where giocatore_id = g.id and id <> o.id and stato in ('attesa','controfferta');
  perform public.lm_posta(o.manager, '🤝', 'Segreteria', 'Venduto: ' || gn,
    gn || ' è passato al ' || cn || ' per ' || public.lm_eur(p_importo) || '. Ti arrivano ' || public.lm_eur(netto) || ' (tassa 10%).', 'mercato', o.id);
end $$;

-- ---------- per il telefono ----------
create or replace function public.lm_lista(p_giocatore bigint, p_prezzo bigint) returns text
language plpgsql volatile security definer set search_path = public as $$
declare g public.giocatori; cid int := public.lm_mio_club();
begin
  select * into g from public.giocatori where id = p_giocatore and club_id = cid for update;
  if g.id is null then raise exception 'Giocatore non tuo'; end if;
  if p_prezzo is null then
    update public.giocatori set lista_prezzo = null, lista_dal = null where id = g.id;
    return 'Tolto dalla lista trasferimenti';
  end if;
  if g.prestito_da is not null then raise exception 'È in prestito: non puoi venderlo'; end if;
  if p_prezzo < g.valore * 0.5 or p_prezzo > g.valore * 3 then raise exception 'Il prezzo va da % a %', public.lm_eur((g.valore * 0.5)::bigint), public.lm_eur((g.valore * 3)::bigint); end if;
  update public.giocatori set lista_prezzo = round(p_prezzo / 10000.0) * 10000, lista_dal = coalesce(lista_dal, now()) where id = g.id;
  return 'In lista a ' || public.lm_eur(round(p_prezzo / 10000.0)::bigint * 10000);
end $$;

-- risposta del manager: accetta | rifiuta | chiedi (importo) | accetta_contro
create or replace function public.lm_rispondi_cpu(p_id bigint, p_azione text, p_importo bigint default null) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare o public.offerte_cpu; lim bigint; cn text;
begin
  select * into o from public.offerte_cpu where id = p_id and manager = auth.uid() for update;
  if o.id is null or o.stato not in ('attesa','controfferta') or o.scade < now() then raise exception 'Offerta non più valida'; end if;
  select nome into cn from public.club where id = o.club;
  if p_azione = 'rifiuta' then
    update public.offerte_cpu set stato = 'rifiutata' where id = o.id;
    return jsonb_build_object('esito', 'rifiutata', 'testo', 'Offerta rifiutata');
  elsif p_azione = 'accetta' then
    perform public.lm_offerta_cpu_esegui(o.id, case when o.stato = 'controfferta' then o.richiesta else o.importo end);
    return jsonb_build_object('esito', 'fatta', 'testo', 'Affare fatto!');
  elsif p_azione = 'chiedi' then
    if p_importo is null or p_importo <= coalesce(o.richiesta, o.importo) then raise exception 'Chiedi più di %', public.lm_eur(coalesce(o.richiesta, o.importo)); end if;
    if o.stato = 'controfferta' then raise exception 'Il club ti ha già detto il suo massimo: accetta o rifiuta'; end if;
    lim := floor(o.importo * 1.15 / 10000) * 10000;
    if p_importo <= lim then   -- fino a +15% il club accetta
      perform public.lm_offerta_cpu_esegui(o.id, round(p_importo / 10000.0)::bigint * 10000);
      return jsonb_build_object('esito', 'fatta', 'testo', cn || ' accetta: affare fatto a ' || public.lm_eur(round(p_importo / 10000.0)::bigint * 10000));
    elsif p_importo <= o.importo * 1.4 and random() < 0.6 then
      update public.offerte_cpu set stato = 'controfferta', richiesta = lim, giri = giri + 1 where id = o.id;
      return jsonb_build_object('esito', 'controfferta', 'testo', cn || ' arriva al massimo a ' || public.lm_eur(lim));
    else
      update public.offerte_cpu set stato = 'ritirata', nota = 'Hai chiesto troppo', giri = giri + 1 where id = o.id;
      return jsonb_build_object('esito', 'ritirata', 'testo', cn || ' trova la richiesta troppo alta e si ritira');
    end if;
  end if;
  raise exception 'Azione sconosciuta';
end $$;

create or replace function public.lm_vendite_info() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cid int := public.lm_mio_club();
begin
  return jsonb_build_object(
    'rosa', (select count(*) from public.giocatori where club_id = cid),
    'lista', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta, 'gen', g.gen, 'stelle', g.stelle,
        'valore', g.valore, 'prezzo', g.lista_prezzo, 'prestito', g.prestito_da is not null) order by g.lista_prezzo is null, g.gen desc)
      from public.giocatori g where g.club_id = cid), '[]'::jsonb),
    'offerte', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'stato', o.stato, 'importo', o.importo, 'richiesta', o.richiesta, 'giri', o.giri,
        'scade', o.scade, 'nota', o.nota, 'creata', o.creata, 'club', c.nome, 'livello', public.lm_livello(c.id),
        'g', jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'gen', g.gen, 'stelle', g.stelle, 'valore', g.valore, 'prezzo', g.lista_prezzo)) order by o.creata desc)
      from public.offerte_cpu o join public.giocatori g on g.id = o.giocatore_id join public.club c on c.id = o.club
      where o.manager = auth.uid() and (o.stato in ('attesa','controfferta') or o.creata > now() - interval '7 days')), '[]'::jsonb));
end $$;

-- visibili a tutti: offerte dei club del computer ai manager (con le cifre) e giocatori in lista
create or replace function public.lm_vendite_pubbliche() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.club;
begin
  select * into c from public.club where id = public.lm_mio_club();
  return jsonb_build_object(
    'offerte', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'stato', o.stato, 'importo', o.importo, 'richiesta', o.richiesta, 'scade', o.scade,
        'compra', k.nome, 'vende', v.nome, 'nick', m.nick, 'mio', o.manager = auth.uid(),
        'g', jsonb_build_object('nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta, 'gen', g.gen, 'stelle', g.stelle, 'valore', g.valore)) order by o.scade)
      from public.offerte_cpu o join public.giocatori g on g.id = o.giocatore_id join public.club k on k.id = o.club
        join public.club v on v.id = o.venditore join public.manager m on m.id = o.manager
      where o.stato in ('attesa','controfferta') and v.paese = c.paese), '[]'::jsonb),
    'lista', coalesce((select jsonb_agg(jsonb_build_object('nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta, 'gen', g.gen, 'stelle', g.stelle,
        'valore', g.valore, 'prezzo', g.lista_prezzo, 'club', v.nome, 'nick', m.nick, 'mio', v.id = c.id, 'livello', public.lm_livello(v.id)) order by g.lista_dal desc)
      from public.giocatori g join public.club v on v.id = g.club_id join public.manager m on m.id = v.manager_id
      where g.lista_prezzo is not null and v.paese = c.paese), '[]'::jsonb));
end $$;

revoke all on function public.lm_lista(bigint, bigint), public.lm_rispondi_cpu(bigint, text, bigint), public.lm_vendite_info(), public.lm_vendite_pubbliche() from public, anon;
grant execute on function public.lm_lista(bigint, bigint), public.lm_rispondi_cpu(bigint, text, bigint), public.lm_vendite_info(), public.lm_vendite_pubbliche() to authenticated;
revoke all on function public.lm_compratore_cpu(public.giocatori, bigint), public.lm_offerta_cpu_crea(bigint, boolean), public.lm_offerte_cpu_giro(boolean),
  public.lm_offerta_cpu_esegui(bigint, bigint) from public, anon, authenticated;

select cron.unschedule(jobid) from cron.job where jobname in ('lm-offerte-cpu', 'lm-offerte-cpu-tester');
select cron.schedule('lm-offerte-cpu', '7 * * * *', 'select public.lm_offerte_cpu_giro(false)');
select cron.schedule('lm-offerte-cpu-tester', '* * * * *', 'select public.lm_offerte_cpu_giro(true)');

select 'Vendite pronte' as fatto;
