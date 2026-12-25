-- =====================================================================
-- League Manager: La Scalata · Passo 6a: Pass della stagione e carte premio
-- (dal Pezzo 9 approvato). Niente pagamenti veri qui: il percorso Pass a
-- pagamento e i pacchetti di Talenti arrivano con Stripe.
--  · Pass: 30 gradini, 400 punti a gradino. Punti: accesso del giorno 100,
--    partita giocata 100 (+100 se vinta), allenamento 20 (max 100 al giorno),
--    rilancio all'asta 10 (max 50 al giorno), amichevole 30 (max 60 al giorno).
--    Percorso gratis: 3 Talenti ogni 3 gradini (10 al 25°), ricarica del fiato
--    al 10° e al 20°.
--  · Carte premio (solo giocando, mai in vendita, probabilità pubbliche):
--    Bronzo = vittoria in campionato, Argento = turno di coppa passato,
--    Oro = promozione, trofeo o 1° posto. Si sceglie 1 carta su 3 coperte;
--    il server le decide prima e le mostra solo dopo la scelta.
-- Si può rieseguire.
-- =====================================================================

-- ---------- Pass ----------
create table if not exists public.pass (
  manager_id uuid not null references public.manager(id) on delete cascade,
  stagione int not null,
  punti int not null default 0,
  presi_gratis int[] not null default '{}',
  presi_pass int[] not null default '{}',
  premium boolean not null default false,
  primary key (manager_id, stagione)
);
create table if not exists public.pass_giorno (
  manager_id uuid not null references public.manager(id) on delete cascade,
  giorno date not null,
  fonte text not null,
  punti int not null default 0,
  primary key (manager_id, giorno, fonte)
);
alter table public.pass enable row level security;
alter table public.pass_giorno enable row level security;
drop policy if exists leggi on public.pass;
create policy leggi on public.pass for select using (manager_id = auth.uid());
drop policy if exists leggi on public.pass_giorno;
create policy leggi on public.pass_giorno for select using (manager_id = auth.uid());
revoke all on public.pass, public.pass_giorno from anon, authenticated;
grant select on public.pass, public.pass_giorno to authenticated;

create or replace function public.lm_pass_premi() returns jsonb language sql immutable as $$
  select '{"punti_gradino":400,"gradini":30,
    "gratis":{"3":["t",3],"6":["t",3],"9":["t",3],"10":["fiato",1],"12":["t",3],"15":["t",3],"18":["t",3],"20":["fiato",1],"21":["t",3],"24":["t",3],"25":["t",10],"27":["t",3],"30":["t",3]},
    "fonti":{"accesso":[100,100],"partita":[100,1000],"vittoria":[100,1000],"allenamento":[20,100],"asta":[10,50],"amichevole":[30,60]}}'::jsonb $$;

-- dà punti Pass rispettando il tetto giornaliero della fonte
create or replace function public.lm_pass_punti(p_manager uuid, p_fonte text) returns void
language plpgsql volatile security definer set search_path = public as $$
declare f jsonb := public.lm_pass_premi()->'fonti'->p_fonte; oggi date := (now() at time zone 'Europe/Rome')::date; gia int; d int;
begin
  if p_manager is null or f is null then return; end if;
  select punti into gia from public.pass_giorno where manager_id = p_manager and giorno = oggi and fonte = p_fonte;
  d := least((f->>0)::int, (f->>1)::int - coalesce(gia, 0));
  if d <= 0 then return; end if;
  insert into public.pass_giorno (manager_id, giorno, fonte, punti) values (p_manager, oggi, p_fonte, d)
    on conflict (manager_id, giorno, fonte) do update set punti = pass_giorno.punti + d;
  insert into public.pass (manager_id, stagione, punti) values (p_manager, public.lm_stagione_n(), d)
    on conflict (manager_id, stagione) do update set punti = pass.punti + d;
  delete from public.pass_giorno where giorno < oggi - 3;
end $$;

-- ---------- carte premio ----------
create table if not exists public.carte (
  id bigserial primary key,
  manager_id uuid not null references public.manager(id) on delete cascade,
  tipo text not null check (tipo in ('bronzo', 'argento', 'oro')),
  motivo text not null,
  opzioni jsonb not null,           -- le 3 carte: NON leggibili prima della scelta
  scelta int,
  creata timestamptz not null default now()
);
create index if not exists carte_manager_ix on public.carte (manager_id, id desc);
alter table public.carte enable row level security;
revoke all on public.carte from anon, authenticated;   -- si legge solo con le funzioni qui sotto

create or replace function public.lm_carte_info() returns jsonb language sql immutable as $$
  select '{"bronzo":{"nome":"Bronzo","quando":"Vittoria in campionato","pool":[["soldi",35,50000,150000],["t",20,1,2],["fiato",15],["morale",10],["cura",10],["pt",10,1,1]]},
    "argento":{"nome":"Argento","quando":"Turno di coppa passato","pool":[["soldi",32,200000,500000],["t",22,3,6],["fiato",12],["morale",10],["cura",10],["pt",11,2,3],["maglia",3]]},
    "oro":{"nome":"Oro","quando":"Promozione, trofeo o 1° posto","pool":[["soldi",28,800000,2000000],["t",27,10,25],["fiato",10],["morale",8],["cura",7],["pt",12,5,5],["maglia",8]]}}'::jsonb $$;

create or replace function public.lm_tira_carta(p_tipo text) returns jsonb
language plpgsql volatile as $$
declare P jsonb := public.lm_carte_info()->p_tipo->'pool'; tot int; r numeric; x jsonb;
begin
  select sum((e->>1)::int) into tot from jsonb_array_elements(P) e;
  r := random() * tot;
  for x in select e from jsonb_array_elements(P) e loop
    r := r - (x->>1)::int;
    if r < 0 then
      if x->>2 is null then return jsonb_build_object('k', x->>0); end if;
      if x->>0 = 'soldi' then return jsonb_build_object('k', 'soldi', 'v', round(((x->>2)::int + random() * ((x->>3)::int - (x->>2)::int)) / 10000) * 10000); end if;
      return jsonb_build_object('k', x->>0, 'v', public.lm_rnd((x->>2)::int, (x->>3)::int));
    end if;
  end loop;
  return jsonb_build_object('k', 'fiato');
end $$;

create or replace function public.lm_dai_carta(p_manager uuid, p_tipo text, p_motivo text) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  if p_manager is null then return; end if;
  insert into public.carte (manager_id, tipo, motivo, opzioni)
    values (p_manager, p_tipo, p_motivo, jsonb_build_array(public.lm_tira_carta(p_tipo), public.lm_tira_carta(p_tipo), public.lm_tira_carta(p_tipo)));
end $$;

-- le mie carte: quelle da aprire senza contenuto, quelle aperte con tutto
create or replace function public.lm_mie_carte() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(case when scelta is null then jsonb_build_object('id', id, 'tipo', tipo, 'motivo', motivo, 'creata', creata)
    else jsonb_build_object('id', id, 'tipo', tipo, 'motivo', motivo, 'creata', creata, 'scelta', scelta, 'opzioni', opzioni) end order by scelta is not null, id desc), '[]')
  from (select * from public.carte where manager_id = auth.uid() order by id desc limit 40) z $$;

-- un premio sulla squadra o sul manager
create or replace function public.lm_applica_premio(p_manager uuid, x jsonb) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int; g record; k text := x->>'k'; v int := (x->>'v')::int; dis text; i int;
begin
  select id into cid from public.club where manager_id = p_manager;
  if k = 'soldi' then perform public.lm_movimento(cid, 'Carta premio', v); return 'Soldi: ' || public.lm_eur(v);
  elsif k = 't' then update public.manager set talenti = talenti + v where id = p_manager; return v || ' Talenti';
  elsif k = 'fiato' then update public.giocatori set fiato = 100 where club_id = cid; return 'Fiato al 100% a tutta la squadra';
  elsif k = 'morale' then update public.giocatori set morale = 5 where club_id = cid; return 'Morale al massimo a tutta la squadra';
  elsif k = 'cura' then update public.giocatori set infortunio_fino = null where club_id = cid and infortunio_fino is not null; return 'Tutti gli infortunati guariti';
  elsif k = 'pt' then
    for i in 1..v loop
      select id, nome, cognome into g from public.giocatori where club_id = cid order by random() limit 1;
      update public.giocatori set punti = punti + 1 where id = g.id;
    end loop;
    return '+' || v || ' punti allenamento (in Squadra → Individuale)';
  elsif k = 'maglia' then
    select x2->>'id' into dis from jsonb_array_elements(public.lm_negozio()->'maglia') x2
      where (x2->>'prezzo')::int > 0 and not exists (select 1 from public.club_oggetti o where o.club_id = cid and o.oggetto = 'maglia:' || (x2->>'id')) order by random() limit 1;
    if dis is null then update public.manager set talenti = talenti + 10 where id = p_manager; return 'Hai già tutte le maglie: 10 Talenti';
    end if;
    insert into public.club_oggetti (club_id, oggetto) values (cid, 'maglia:' || dis) on conflict do nothing;
    return 'Disegno di maglia «' || (select x2->>'nome' from jsonb_array_elements(public.lm_negozio()->'maglia') x2 where x2->>'id' = dis) || '» (in Il mio club → Maglie)';
  end if;
  return '';
end $$;

create or replace function public.lm_scegli_carta(p_carta bigint, p_scelta int) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.carte; testo text;
begin
  select * into c from public.carte where id = p_carta and manager_id = auth.uid() for update;
  if c.id is null then raise exception 'Carta non trovata'; end if;
  if c.scelta is not null then raise exception 'Carta già scelta'; end if;
  if p_scelta not in (0, 1, 2) then raise exception 'Scelta non valida'; end if;
  testo := public.lm_applica_premio(auth.uid(), c.opzioni->p_scelta);
  update public.carte set scelta = p_scelta where id = c.id;
  return jsonb_build_object('opzioni', c.opzioni, 'scelta', p_scelta, 'testo', testo);
end $$;

-- ---------- Pass: stato e premi ----------
create or replace function public.lm_mio_pass() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare st int := public.lm_stagione_n(); p public.pass; cfg jsonb := public.lm_pass_premi(); oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  insert into public.pass (manager_id, stagione) values (auth.uid(), st) on conflict do nothing;
  select * into p from public.pass where manager_id = auth.uid() and stagione = st;
  return jsonb_build_object('stagione', st, 'punti', p.punti, 'gradino', least((cfg->>'gradini')::int, p.punti / (cfg->>'punti_gradino')::int),
    'punti_gradino', cfg->'punti_gradino', 'gratis', cfg->'gratis', 'presi_gratis', to_jsonb(p.presi_gratis), 'premium', p.premium,
    'fonti', cfg->'fonti', 'oggi', (select coalesce(jsonb_object_agg(fonte, punti), '{}') from public.pass_giorno where manager_id = auth.uid() and giorno = oggi),
    'fine', (select (s.inizio + 25) from public.stagioni s where s.numero = st));
end $$;

create or replace function public.lm_ritira_pass(p_gradino int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare st int := public.lm_stagione_n(); p public.pass; cfg jsonb := public.lm_pass_premi(); x jsonb; testo text; oggi date := (now() at time zone 'Europe/Rome')::date; me public.manager; n int;
begin
  select * into p from public.pass where manager_id = auth.uid() and stagione = st for update;
  if p.manager_id is null then raise exception 'Pass non trovato'; end if;
  x := cfg->'gratis'->(p_gradino::text);
  if x is null then raise exception 'Nessun premio a questo gradino'; end if;
  if p.punti / (cfg->>'punti_gradino')::int < p_gradino then raise exception 'Arriva al gradino % per sbloccarlo', p_gradino; end if;
  if p_gradino = any(p.presi_gratis) then raise exception 'Già ritirato'; end if;
  if x->>0 = 'fiato' then
    -- la ricarica conta nel tetto di 3 al giorno
    select * into me from public.manager where id = auth.uid() for update;
    n := case when me.ricariche_giorno = oggi then me.ricariche_n else 0 end;
    if n >= 3 then raise exception 'Oggi hai già fatto 3 ricariche: ritiralo domani'; end if;
    update public.manager set ricariche_giorno = oggi, ricariche_n = n + 1 where id = me.id;
    testo := public.lm_applica_premio(auth.uid(), jsonb_build_object('k', 'fiato'));
  else
    testo := public.lm_applica_premio(auth.uid(), jsonb_build_object('k', x->>0, 'v', (x->>1)::int));
  end if;
  update public.pass set presi_gratis = presi_gratis || p_gradino where manager_id = p.manager_id and stagione = st;
  return testo;
end $$;

-- ---------- i punti e le carte arrivano da soli (trigger) ----------
create or replace function public.lm_trg_accesso() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.premio_giorno is distinct from old.premio_giorno then perform public.lm_pass_punti(new.id, 'accesso'); end if;
  return new;
end $$;
drop trigger if exists lm_pass_accesso on public.manager;
create trigger lm_pass_accesso after update of premio_giorno on public.manager for each row execute function public.lm_trg_accesso();

create or replace function public.lm_trg_allenamento() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.manager_id is not null and new.allenato_il is distinct from old.allenato_il then perform public.lm_pass_punti(new.manager_id, 'allenamento'); end if;
  return new;
end $$;
drop trigger if exists lm_pass_allenamento on public.club;
create trigger lm_pass_allenamento after update of allenato_il on public.club for each row execute function public.lm_trg_allenamento();

create or replace function public.lm_trg_rilancio() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.lm_pass_punti((select manager_id from public.club where id = new.club_id), 'asta');
  return new;
end $$;
drop trigger if exists lm_pass_rilancio on public.rilanci;
create trigger lm_pass_rilancio after insert on public.rilanci for each row execute function public.lm_trg_rilancio();

-- partita finita: punti Pass, Bronzo per la vittoria in campionato
create or replace function public.lm_trg_partita() returns trigger
language plpgsql security definer set search_path = public as $$
declare cid int; mid uuid; vinto boolean;
begin
  if new.stato = 'finita' and old.stato is distinct from 'finita' then
    foreach cid in array array[new.casa, new.trasferta] loop
      select manager_id into mid from public.club where id = cid;
      if mid is null then continue; end if;
      if new.amichevole then perform public.lm_pass_punti(mid, 'amichevole'); continue; end if;
      perform public.lm_pass_punti(mid, 'partita');
      vinto := (cid = new.casa and new.gol_casa > new.gol_trasferta) or (cid = new.trasferta and new.gol_trasferta > new.gol_casa);
      if vinto then perform public.lm_pass_punti(mid, 'vittoria'); end if;
      if vinto and new.coppa_id is null then perform public.lm_dai_carta(mid, 'bronzo', 'Vittoria in campionato'); end if;
    end loop;
  end if;
  -- turno di coppa passato (si sa quando c'è il vincitore, anche ai rigori)
  if new.vince is not null and old.vince is null and new.coppa_id is not null and new.gruppo is null then
    select manager_id into mid from public.club where id = new.vince;
    if mid is not null then
      if new.gol_casa = new.gol_trasferta then perform public.lm_pass_punti(mid, 'vittoria'); end if;   -- ai rigori conta come vinta
      if new.turno < (select n_turni from public.coppe where id = new.coppa_id) then
        perform public.lm_dai_carta(mid, 'argento', 'Turno di coppa passato');
      end if;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists lm_premi_partita on public.partite;
create trigger lm_premi_partita after update of stato, vince on public.partite for each row execute function public.lm_trg_partita();

-- trofeo (coppa, campionato, torneo dell'associazione) e promozione: Oro
create or replace function public.lm_trg_trofeo() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.lm_dai_carta((select manager_id from public.club where id = new.club_id), 'oro', 'Trofeo: ' || new.nome);
  return new;
end $$;
drop trigger if exists lm_premi_trofeo on public.trofei;
create trigger lm_premi_trofeo after insert on public.trofei for each row execute function public.lm_trg_trofeo();

create or replace function public.lm_trg_promozione() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.posizione = 2 and new.livello > 1 then
    perform public.lm_dai_carta((select manager_id from public.club where id = new.club_id), 'oro', 'Promozione');
  end if;
  return new;
end $$;
drop trigger if exists lm_premi_promozione on public.piazzamenti;
create trigger lm_premi_promozione after insert on public.piazzamenti for each row execute function public.lm_trg_promozione();

-- chi può chiamare cosa
revoke all on function public.lm_pass_punti(uuid, text) from public, anon, authenticated;
revoke all on function public.lm_tira_carta(text) from public, anon, authenticated;
revoke all on function public.lm_dai_carta(uuid, text, text) from public, anon, authenticated;
revoke all on function public.lm_applica_premio(uuid, jsonb) from public, anon, authenticated;
do $$ declare f text; begin
  foreach f in array array['lm_mie_carte()', 'lm_scegli_carta(bigint, int)', 'lm_mio_pass()', 'lm_ritira_pass(int)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon';
    execute 'grant execute on function public.' || f || ' to authenticated';
  end loop;
end $$;
grant execute on function public.lm_carte_info(), public.lm_pass_premi() to anon, authenticated;

-- un regalo di benvenuto: una carta Bronzo a ogni manager
do $$ declare m record; begin
  if not exists (select 1 from public.carte) then
    for m in select id from public.manager loop perform public.lm_dai_carta(m.id, 'bronzo', 'Benvenuto nella Scalata'); end loop;
  end if;
end $$;

select 'Pass e carte premio pronti' as esito;
