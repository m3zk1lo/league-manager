-- ============================================================
-- Passo 11: STRUTTURE NUOVE (La Scalata manageriale)
-- 5 strutture a livelli 1-10: Settore giovanile, Stadio, Infermeria, Fisioterapisti, Centro allenamento.
-- Ogni livello si prende in due modi:
--   soldi del club: 400.000 € × livello² e livello²/2 giorni di lavori (minimo 2), un lavoro alla volta
--   Talenti: 5 × livello, pronto subito
-- Negozio e Parcheggio non si costruiscono più: il negozio segue lo Stadio, il parcheggio non limita.
-- ============================================================

-- i Fisioterapisti partono dal livello che aveva il vecchio Centro medico (il fiato veloce era suo)
update public.club set strutture = strutture || jsonb_build_object('fisio', coalesce((strutture->>'medico')::int, 1))
 where not (strutture ? 'fisio');
alter table public.club alter column strutture set default '{"giov":1,"stadio":1,"medico":1,"fisio":1,"allen":1}'::jsonb;

create or replace function public.lm_strutture_info() returns jsonb language sql immutable as $$
  select '{"giov":{"nome":"Settore giovanile","icona":"🌱","cosa":"Ogni lunedì arrivano i ragazzi: più livello, più ragazzi e più forti"},
    "stadio":{"nome":"Stadio","icona":"🏟️","cosa":"Più posti = più incassi e più tifo in casa"},
    "medico":{"nome":"Infermeria","icona":"🩺","cosa":"Gli infortuni durano meno"},
    "fisio":{"nome":"Fisioterapisti","icona":"💆","cosa":"Il fiato torna più in fretta"},
    "allen":{"nome":"Centro allenamento","icona":"⚽","cosa":"Gli allenamenti fanno crescere di più"},
    "elenco":["giov","stadio","medico","fisio","allen"],
    "base":400000, "talenti":5,
    "posti":[500,1000,2000,3500,5000,8000,12000,18000,25000,35000]}'::jsonb $$;

create or replace function public.lm_str_costo(l int) returns bigint language sql immutable as $$ select (400000::bigint * l * l) $$;
create or replace function public.lm_str_giorni(l int) returns int language sql immutable as $$ select greatest(2, round(l * l / 2.0)::int) $$;
create or replace function public.lm_str_talenti(l int) returns int language sql immutable as $$ select 5 * l $$;

-- manutenzione: solo le 5 strutture
create or replace function public.lm_upkeep(c public.club) returns int
language sql immutable as $$ select (select coalesce(sum(coalesce((c.strutture->>k)::int, 1) ^ 2 * 1500), 0)
  from unnest(array['giov','stadio','medico','fisio','allen']) k)::int $$;

-- incassi: il parcheggio non limita più, il negozio segue il livello dello Stadio
create or replace function public.lm_incasso(c public.club, p int, coppa boolean) returns jsonb
language plpgsql stable as $$
declare I jsonb := public.lm_strutture_info(); want int; seats int; n int; f numeric := case when coppa then 1.3 else 1 end;
begin
  want := round(c.tifosi * case when coppa then 1.25 else 1 end * greatest(0.15, least(1.35, 1.45 - p / (f * 10.0) * 0.55)));
  seats := (I->'posti'->>(public.lm_liv(c, 'stadio') - 1))::int;
  n := least(want, seats);
  return jsonb_build_object('vorrebbero', want, 'spettatori', n, 'posti', seats, 'parcheggio', seats,
    'biglietti', n * p, 'negozio', round(n * public.lm_liv(c, 'stadio') * 0.6));
end $$;

-- con i soldi: inizia i lavori (uno alla volta)
drop function if exists public.lm_migliora(text);
create or replace function public.lm_migliora(p_struttura text, p_modo text default 'soldi') returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; me public.manager; l int; costo bigint; t int; gg int; I jsonb := public.lm_strutture_info();
begin
  if p_struttura not in ('giov','stadio','medico','fisio','allen') then raise exception 'Struttura sconosciuta'; end if;
  if p_modo not in ('soldi', 'talenti') then raise exception 'Modo sconosciuto'; end if;
  select * into c from public.club where id = cid for update;
  if c.id is null then raise exception 'Non alleni nessun club'; end if;
  l := public.lm_liv(c, p_struttura) + 1;
  if l > 10 then raise exception 'Livello massimo'; end if;
  if c.lavoro = p_struttura then raise exception 'Su questa struttura ci sono già i lavori'; end if;
  if p_modo = 'talenti' then
    t := public.lm_str_talenti(l);
    select * into me from public.manager where id = auth.uid() for update;
    if me.talenti < t then raise exception 'Servono % Talenti', t; end if;
    update public.manager set talenti = talenti - t where id = me.id;
    update public.club set strutture = strutture || jsonb_build_object(p_struttura, l),
      posti = case when p_struttura = 'stadio' then (I->'posti'->>(l - 1))::int else posti end,
      centro_livello = case when p_struttura = 'allen' then l else centro_livello end
     where id = cid;
    return jsonb_build_object('struttura', p_struttura, 'livello', l, 'subito', true, 'talenti', me.talenti - t, 'costo', t);
  end if;
  if c.lavoro is not null then raise exception 'C''è già un lavoro in corso: con i soldi si fa un lavoro alla volta'; end if;
  if c.soldi < 0 then raise exception 'Sei in rosso: niente lavori finché non torni in positivo'; end if;
  costo := public.lm_str_costo(l); gg := public.lm_str_giorni(l);
  if c.soldi < costo then raise exception 'Non hai abbastanza soldi: servono %', public.lm_eur(costo); end if;
  perform public.lm_movimento(cid, 'Lavori: ' || (I->p_struttura->>'nome') || ' livello ' || l, -costo);
  update public.club set lavoro = p_struttura, lavoro_inizio = now(), lavoro_fine = now() + make_interval(days => gg) where id = cid;
  return jsonb_build_object('struttura', p_struttura, 'livello', l, 'subito', false, 'fine', now() + make_interval(days => gg), 'costo', costo);
end $$;

-- finire subito i lavori già pagati: Talenti in proporzione al tempo che manca (minimo 1)
create or replace function public.lm_finisci_subito() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; me public.manager; costo int; l int;
begin
  select * into c from public.club where id = cid for update;
  if c.lavoro is null then raise exception 'Nessun lavoro in corso'; end if;
  l := public.lm_liv(c, c.lavoro) + 1;
  costo := greatest(1, ceil(public.lm_str_talenti(l) * extract(epoch from (c.lavoro_fine - now()))
    / greatest(1, extract(epoch from (c.lavoro_fine - c.lavoro_inizio))))::int);
  select * into me from public.manager where id = auth.uid() for update;
  if me.talenti < costo then raise exception 'Servono % Talenti', costo; end if;
  update public.manager set talenti = talenti - costo where id = me.id;
  update public.club set lavoro_fine = now() where id = cid;
  perform public.lm_fine_lavori(cid);
  return jsonb_build_object('talenti', me.talenti - costo, 'costo', costo);
end $$;

-- il fiato torna da solo: 4% all'ora (8% a Riposo) + 0,5% per ogni livello dei Fisioterapisti
create or replace function public.lm_recupero() returns void
language sql volatile security definer set search_path = public as $$
  update public.giocatori g set fiato = least(100, g.fiato + round((case when g.intensita = 0 then 8 else 4 end) + 0.5 * (coalesce((k.strutture->>'fisio')::int, 1) - 1)))
    from public.club k where k.id = g.club_id and g.fiato < 100 $$;

-- ---------- settore giovanile: più ragazzi alla volta ----------
alter table public.giovani drop constraint if exists giovani_pkey;
alter table public.giovani add primary key (giocatore_id);
create index if not exists giovani_club on public.giovani (club_id);

-- quanti ragazzi e quanto possono diventare forti, per livello
-- 1-3 Base: 1 ragazzo normale (potenziale fino a ★★½)
-- 4-6 Medio: 1 ragazzo decente (★★★)
-- 7-9 Alto: 2 ragazzi buoni (fino a ★★★★)
-- 10 Altissimo: 3 ragazzi forti (fino a ★★★★★, mai oltre)
create or replace function public.lm_giov_fascia(lv int) returns jsonb language sql immutable as $$
  select case when lv >= 10 then '{"nome":"Altissimo","n":3,"pmin":74,"pmax":93}'
              when lv >= 7 then '{"nome":"Alto","n":2,"pmin":64,"pmax":79}'
              when lv >= 4 then '{"nome":"Medio","n":1,"pmin":58,"pmax":63}'
              else '{"nome":"Base","n":1,"pmin":0,"pmax":57}' end::jsonb $$;

create or replace function public.lm_nuovo_giovane(p_club int) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare c public.club; lv int; gmin int; gid bigint; e int; pot int; F jsonb; i int;
begin
  select * into c from public.club where id = p_club;
  delete from public.giocatori where id in (select giocatore_id from public.giovani where club_id = p_club) and club_id is null;
  delete from public.giovani where club_id = p_club;
  lv := coalesce((c.strutture->>'giov')::int, 1);
  F := public.lm_giov_fascia(lv);
  for i in 1 .. (F->>'n')::int loop
    gmin := round(23 + 2.6 * lv)::int;
    gid := public.lm_crea_giocatore(null, public.lm_naz_giocatore(c.paese, 7), public.lm_pick(array['POR','DC','DC','TD','TS','CDC','CC','CC','COC','ED','ES','AD','AS','ATT','ATT']), gmin, gmin + 7);
    e := public.lm_rnd(16, 18);
    select least(95, greatest((F->>'pmin')::int, g.gen + 6, least((F->>'pmax')::int, g.gen + public.lm_rnd(14, 22) + 2 * lv)))
      into pot from public.giocatori g where g.id = gid;
    if (F->>'pmin')::int > 0 then pot := greatest((select gen + 6 from public.giocatori where id = gid), public.lm_rnd((F->>'pmin')::int, (F->>'pmax')::int)); end if;
    pot := least((F->>'pmax')::int, pot);
    update public.giocatori set eta = e, potenziale = pot, valore = public.lm_valore(gen, e),
      stipendio = greatest(10, round(stipendio * 0.5 / 10) * 10), contratto_fino = public.lm_stagione_n() + 3, offerta_per = null
      where id = gid;
    insert into public.giovani (club_id, giocatore_id, scade) values (p_club, gid, now() + interval '7 days');
  end loop;
  return gid;
end $$;

drop function if exists public.lm_prendi_giovane();
drop function if exists public.lm_lascia_giovane();

create or replace function public.lm_prendi_giovane(p_giocatore bigint) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); y public.giovani;
begin
  select * into y from public.giovani where club_id = cid and giocatore_id = p_giocatore for update;
  if y.club_id is null or y.scade < now() then raise exception 'Nessun ragazzo da prendere'; end if;
  if public.lm_posti(cid) >= 25 then raise exception 'Rosa piena: hai già 25 giocatori'; end if;
  update public.giocatori set club_id = cid where id = y.giocatore_id;
  delete from public.giovani where giocatore_id = y.giocatore_id;
  return 'È in rosa!';
end $$;

create or replace function public.lm_lascia_giovane(p_giocatore bigint) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); y public.giovani;
begin
  select * into y from public.giovani where club_id = cid and giocatore_id = p_giocatore;
  if y.club_id is null then raise exception 'Nessun ragazzo'; end if;
  delete from public.giovani where giocatore_id = y.giocatore_id;
  delete from public.giocatori where id = y.giocatore_id and club_id is null;
  return 'Lasciato andare';
end $$;

revoke all on function public.lm_migliora(text, text), public.lm_prendi_giovane(bigint), public.lm_lascia_giovane(bigint) from public, anon;
grant execute on function public.lm_migliora(text, text), public.lm_prendi_giovane(bigint), public.lm_lascia_giovane(bigint), public.lm_finisci_subito() to authenticated;
revoke all on function public.lm_nuovo_giovane(int), public.lm_str_costo(int), public.lm_str_giorni(int), public.lm_str_talenti(int), public.lm_giov_fascia(int) from public, anon, authenticated;

select 'Strutture nuove pronte' as fatto;
