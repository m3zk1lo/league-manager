-- =====================================================================
-- League Manager: La Scalata · Passo 5a: le coppe
-- Regole (Pezzo 7): coppe nazionali a partita secca con rigori subito
-- se finisce pari, in casa la squadra della categoria più bassa;
-- coppe europee con gironi da 4 (andata e ritorno, passano le prime 2),
-- poi quarti, semifinali e finale secchi; tutte le finali in campo neutro.
-- Premi: soldi a ogni vittoria e a ogni turno passato, alla vincitrice
-- soldi, Talenti e il trofeo nella bacheca. Tutte le coppe alle 21:30.
-- Le coppe non pagano stipendi, sponsor e TV: quelli restano al campionato.
-- Si può rieseguire.
-- =====================================================================

-- ---------- le partite di coppa stanno nella stessa tabella ----------
alter table public.partite alter column girone_id drop not null;
alter table public.partite alter column giornata drop not null;
alter table public.partite add column if not exists coppa_id int;
alter table public.partite add column if not exists turno int;
alter table public.partite add column if not exists gruppo text;
alter table public.partite add column if not exists pos int;
alter table public.partite add column if not exists neutro boolean not null default false;
alter table public.partite add column if not exists rig_casa int;
alter table public.partite add column if not exists rig_trasferta int;
alter table public.partite add column if not exists vince int;

create table if not exists public.coppe (
  id serial primary key,
  stagione_id int not null references public.stagioni(id) on delete cascade,
  codice text not null,                -- ccE cnE ccoE scE ct cc st
  nome text not null,
  tipo text not null check (tipo in ('ko', 'eu', 'sup')),
  paese text,                          -- null = europea
  colore text not null,
  chi text not null,                   -- chi la gioca
  n_turni int not null default 0,      -- turni a eliminazione
  giorni int[] not null default '{}',  -- giorni della stagione dei turni a eliminazione
  giorni_gironi int[] not null default '{}',
  premio_talenti int not null default 0,
  peso int not null default 1,         -- moltiplica i premi in soldi
  stato text not null default 'in_corso' check (stato in ('in_corso', 'finita')),
  vincitore int references public.club(id) on delete set null,
  unique (stagione_id, codice, paese)
);
alter table public.partite drop constraint if exists partite_coppa_fk;
alter table public.partite add constraint partite_coppa_fk foreign key (coppa_id) references public.coppe(id) on delete cascade;
create index if not exists partite_coppa_ix on public.partite (coppa_id, turno);

-- chi sta in ogni posto del tabellone (posto vuoto = passa l'altro)
create table if not exists public.coppa_posti (
  coppa_id int not null references public.coppe(id) on delete cascade,
  turno int not null,
  pos int not null,
  club_id int references public.club(id) on delete set null,
  primary key (coppa_id, turno, pos)
);

create table if not exists public.coppa_gironi (
  coppa_id int not null references public.coppe(id) on delete cascade,
  club_id int not null references public.club(id) on delete cascade,
  gruppo text not null,
  giocate int not null default 0, vinte int not null default 0, pari int not null default 0, perse int not null default 0,
  gol_fatti int not null default 0, gol_subiti int not null default 0, punti int not null default 0,
  primary key (coppa_id, club_id)
);

create table if not exists public.trofei (
  id bigserial primary key,
  club_id int not null references public.club(id) on delete cascade,
  coppa text not null,
  nome text not null,
  colore text not null,
  stagione_id int references public.stagioni(id) on delete set null,
  vinto_il timestamptz not null default now()
);
create index if not exists trofei_club_ix on public.trofei (club_id);

-- piazzamenti di fine stagione (li scriverà la fine stagione; servono per le coppe dell'anno dopo)
create table if not exists public.piazzamenti (
  stagione_id int not null references public.stagioni(id) on delete cascade,
  club_id int not null references public.club(id) on delete cascade,
  paese text not null,
  livello int not null,
  posizione int not null,
  primary key (stagione_id, club_id)
);

do $$ declare t text; begin
  foreach t in array array['coppe', 'coppa_posti', 'coppa_gironi', 'trofei', 'piazzamenti'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists leggi on public.%I', t);
    execute format('create policy leggi on public.%I for select using (true)', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to anon, authenticated', t);
  end loop;
end $$;

-- ---------- aiuti ----------
create or replace function public.lm_forza(p_club int) returns numeric
language sql stable as $$ select coalesce(avg(gen), 0) from (select gen from public.giocatori where club_id = p_club order by gen desc limit 16) z $$;

create or replace function public.lm_ora_coppa(p_stagione int, p_giorno int) returns timestamptz
language sql stable as $$ select ((s.inizio + (p_giorno - 1)) + time '21:30') at time zone 'Europe/Rome' from public.stagioni s where s.id = p_stagione $$;

create or replace function public.lm_nome_turno(p_posti int) returns text
language sql immutable as $$ select case p_posti when 2 then 'Finale' when 4 then 'Semifinali' when 8 then 'Quarti'
  when 16 then 'Ottavi' when 32 then 'Sedicesimi' when 64 then 'Trentaduesimi' when 128 then 'Sessantaquattresimi'
  else 'Turno a ' || p_posti || ' posti' end $$;

-- crea una partita di coppa: in casa la categoria più bassa (livello più alto), a pari categoria a sorte
create or replace function public.lm_partita_coppa(p_coppa int, p_turno int, p_pos int, a int, b int, p_quando timestamptz, p_neutro boolean, p_gruppo text default null)
returns bigint language plpgsql volatile security definer set search_path = public as $$
declare c public.coppe; la int; lb int; casa_ int; trasf int; pid bigint;
begin
  select * into c from public.coppe where id = p_coppa;
  if p_gruppo is not null then casa_ := a; trasf := b;
  else
    la := public.lm_livello_club(a); lb := public.lm_livello_club(b);
    if lb > la or (lb = la and random() < 0.5) then casa_ := b; trasf := a; else casa_ := a; trasf := b; end if;
  end if;
  insert into public.partite (stagione_id, girone_id, giornata, casa, trasferta, inizio, coppa_id, turno, gruppo, pos, neutro)
    values (c.stagione_id, null, null, casa_, trasf, greatest(p_quando, now() + interval '5 minutes'), p_coppa, p_turno, p_gruppo, p_pos, p_neutro)
    returning id into pid;
  return pid;
end $$;

-- crea i posti e le partite di un turno a eliminazione
create or replace function public.lm_turno_partite(p_coppa int, p_turno int) returns int
language plpgsql volatile security definer set search_path = public as $$
declare c public.coppe; np int; k int; a int; b int; n int := 0; finale boolean;
begin
  select * into c from public.coppe where id = p_coppa;
  select count(*) into np from public.coppa_posti where coppa_id = p_coppa and turno = p_turno;
  finale := np = 2;
  for k in 1..(np / 2) loop
    select club_id into a from public.coppa_posti where coppa_id = p_coppa and turno = p_turno and pos = 2 * k - 1;
    select club_id into b from public.coppa_posti where coppa_id = p_coppa and turno = p_turno and pos = 2 * k;
    if a is not null and b is not null then
      perform public.lm_partita_coppa(p_coppa, p_turno, k, a, b, public.lm_ora_coppa(c.stagione_id, c.giorni[p_turno]), finale);
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;

-- un tabellone a eliminazione con le squadre date (le più forti saltano il primo turno se servono posti vuoti)
create or replace function public.lm_tabellone(p_coppa int, p_club int[]) returns void
language plpgsql volatile security definer set search_path = public as $$
declare n int := coalesce(array_length(p_club, 1), 0); r int; sz int; byes int; ord int[]; forti int[]; resto int[]; coppie int[][]; i int; j int; pr int[];
begin
  if n < 2 then return; end if;
  r := ceil(ln(n) / ln(2))::int; sz := 1 << r; byes := sz - n;
  select array_agg(x order by public.lm_livello_club(x), public.lm_forza(x) desc) into ord from unnest(p_club) x;
  forti := ord[1:byes];
  select array_agg(x order by random()) into resto from unnest(ord[byes + 1:n]) x;
  -- coppie: prima (forte, vuoto), poi le altre a due a due; poi mescolate
  pr := '{}';
  for i in 1..byes loop pr := pr || forti[i] || 0; end loop;
  i := 1;
  while i <= coalesce(array_length(resto, 1), 0) loop pr := pr || resto[i] || resto[i + 1]; i := i + 2; end loop;
  j := 0;
  for i in select g from generate_series(1, sz / 2) g order by random() loop
    j := j + 1;
    insert into public.coppa_posti values (p_coppa, 1, 2 * j - 1, nullif(pr[2 * i - 1], 0)), (p_coppa, 1, 2 * j, nullif(pr[2 * i], 0))
      on conflict do nothing;
  end loop;
  update public.coppe set n_turni = r where id = p_coppa;
  perform public.lm_turno_partite(p_coppa, 1);
end $$;

-- i gironi europei: 16 squadre in 4 gironi da 4, andata e ritorno
create or replace function public.lm_gironi_eu(p_coppa int, p_club int[]) returns void
language plpgsql volatile security definer set search_path = public as $$
declare c public.coppe; ord int[]; g text; gi int; k int; t int[]; giro int[][] := array[[1,2,3,4],[1,3,2,4],[1,4,2,3]]; d int; casa_ int; tr int;
begin
  select * into c from public.coppe where id = p_coppa;
  select array_agg(x order by public.lm_forza(x) desc) into ord from unnest(p_club) x;
  -- quattro fasce di forza, una squadra per fascia in ogni girone
  for k in 0..3 loop
    gi := 0;
    for t in select array_agg(x order by random()) from unnest(ord[k * 4 + 1:k * 4 + 4]) x loop
      foreach casa_ in array t loop
        gi := gi + 1;
        insert into public.coppa_gironi (coppa_id, club_id, gruppo) values (p_coppa, casa_, chr(64 + gi)) on conflict do nothing;
      end loop;
    end loop;
  end loop;
  for gi in 1..4 loop
    g := chr(64 + gi);
    select array_agg(club_id order by club_id) into t from public.coppa_gironi where coppa_id = p_coppa and gruppo = g;
    if coalesce(array_length(t, 1), 0) < 4 then continue; end if;
    for d in 1..6 loop
      for k in 0..1 loop
        casa_ := t[giro[((d - 1) % 3) + 1][k * 2 + 1]]; tr := t[giro[((d - 1) % 3) + 1][k * 2 + 2]];
        if d > 3 then casa_ := t[giro[((d - 1) % 3) + 1][k * 2 + 2]]; tr := t[giro[((d - 1) % 3) + 1][k * 2 + 1]]; end if;
        perform public.lm_partita_coppa(p_coppa, 0, d, casa_, tr, public.lm_ora_coppa(c.stagione_id, c.giorni_gironi[d]), false, g);
      end loop;
    end loop;
  end loop;
  update public.coppe set n_turni = 3 where id = p_coppa;
end $$;

-- ---------- crea tutte le coppe di una stagione ----------
create or replace function public.lm_crea_coppe(p_stagione int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare pa text; cid int; L int[]; prev int; pool jsonb := '{}'; usati int[] := '{}'; eu text; quanti int; k int; x int; giro int; ln_ int;
  kg int[] := array[2,4,6,8,10,12,14,16,18,20,22]; nomeP text; out_ text := '';
begin
  if exists (select 1 from public.coppe where stagione_id = p_stagione) then return 'Le coppe di questa stagione esistono già'; end if;
  select id into prev from public.stagioni where numero = (select numero - 1 from public.stagioni where id = p_stagione);
  for pa in select distinct paese from public.categorie loop
    -- Coppa Tricolore: le prime tre categorie
    insert into public.coppe (stagione_id, codice, nome, tipo, paese, colore, chi, premio_talenti, peso)
      values (p_stagione, 'ct', 'Coppa Tricolore', 'ko', pa, '#00c46a', 'le prime tre categorie', 15, 1) returning id into cid;
    select array_agg(c.id) into L from public.club c join public.gironi g on g.id = c.girone_id join public.categorie ca on ca.id = g.categoria_id where ca.paese = pa and ca.livello <= 3;
    update public.coppe set giorni = kg[12 - ceil(ln(array_length(L, 1)) / ln(2))::int:11] where id = cid;
    perform public.lm_tabellone(cid, L);
    -- Coppa del Campanile: dalla quarta categoria in giù
    insert into public.coppe (stagione_id, codice, nome, tipo, paese, colore, chi, premio_talenti, peso)
      values (p_stagione, 'cc', 'Coppa del Campanile', 'ko', pa, '#ff8a65', 'dalla quarta categoria in giù', 8, 1) returning id into cid;
    select array_agg(c.id) into L from public.club c join public.gironi g on g.id = c.girone_id join public.categorie ca on ca.id = g.categoria_id where ca.paese = pa and ca.livello >= 4;
    update public.coppe set giorni = kg[12 - ceil(ln(array_length(L, 1)) / ln(2))::int:11] where id = cid;
    perform public.lm_tabellone(cid, L);
    -- classifica della prima categoria: quella della stagione prima, se c'è, altrimenti per forza
    pool := pool || jsonb_build_object(pa, (select jsonb_agg(z.id order by z.o1, z.o2 desc) from (
      select c.id, coalesce(pz.posizione, 99) o1, public.lm_forza(c.id) o2 from public.club c join public.gironi g on g.id = c.girone_id
        join public.categorie ca on ca.id = g.categoria_id left join public.piazzamenti pz on pz.club_id = c.id and pz.stagione_id = prev
        where ca.paese = pa and ca.livello = 1) z));
    -- Supercoppa Tricolore: campione e vincitrice della Coppa Tricolore della stagione prima
    if prev is not null and exists (select 1 from public.coppe where stagione_id = prev and codice = 'ct' and paese = pa and vincitore is not null) then
      insert into public.coppe (stagione_id, codice, nome, tipo, paese, colore, chi, premio_talenti, peso, n_turni, giorni)
        values (p_stagione, 'st', 'Supercoppa Tricolore', 'sup', pa, '#e879f9', 'campione e vincitrice della Coppa Tricolore', 8, 2, 1, array[1]) returning id into cid;
      x := (pool->pa->>0)::int;
      k := (select vincitore from public.coppe where stagione_id = prev and codice = 'ct' and paese = pa);
      if k = x then k := (pool->pa->>1)::int; end if;
      insert into public.coppa_posti values (cid, 1, 1, x), (cid, 1, 2, k);
      perform public.lm_turno_partite(cid, 1);
    end if;
  end loop;
  -- coppe europee: Campioni (le prime), Nazioni (vincitrici delle coppe e le seguenti), Continente (le seguenti); 16 squadre ciascuna
  foreach eu in array array['ccE', 'cnE', 'ccoE'] loop
    insert into public.coppe (stagione_id, codice, nome, tipo, paese, colore, chi, premio_talenti, peso, giorni, giorni_gironi)
      values (p_stagione, eu, case eu when 'ccE' then 'Coppa dei Campioni d''Europa' when 'cnE' then 'Coppa delle Nazioni' else 'Coppa del Continente' end,
        'eu', null, case eu when 'ccE' then '#f5c518' when 'cnE' then '#c0c7d1' else '#cd7f32' end,
        case eu when 'ccE' then 'le prime delle prime categorie' when 'cnE' then 'vincitrici delle coppe e le seguenti' else 'le seguenti delle prime categorie' end,
        case eu when 'ccE' then 25 when 'cnE' then 15 else 10 end, 3, array[15,19,23], array[3,5,7,9,11,13]) returning id into cid;
    L := '{}';
    if eu = 'cnE' and prev is not null then
      select coalesce(array_agg(vincitore), '{}') into L from public.coppe where stagione_id = prev and codice = 'ct' and vincitore is not null and not (vincitore = any(usati));
      usati := usati || L;
    end if;
    giro := 0;
    while coalesce(array_length(L, 1), 0) < 16 and giro < 14 loop
      giro := giro + 1;
      for pa in select distinct paese from public.categorie order by paese loop
        exit when coalesce(array_length(L, 1), 0) >= 16;
        for k in 0..13 loop
          x := (pool->pa->>k)::int;
          if x is not null and not (x = any(usati)) then L := L || x; usati := usati || x; exit; end if;
        end loop;
      end loop;
    end loop;
    perform public.lm_gironi_eu(cid, L);
  end loop;
  -- Supercoppa Continentale: vincitrici della Coppa dei Campioni e della Coppa delle Nazioni della stagione prima
  if prev is not null and (select count(*) from public.coppe where stagione_id = prev and codice in ('ccE', 'cnE') and vincitore is not null) = 2 then
    insert into public.coppe (stagione_id, codice, nome, tipo, paese, colore, chi, premio_talenti, peso, n_turni, giorni)
      values (p_stagione, 'scE', 'Supercoppa Continentale', 'sup', null, '#7dd3fc', 'vincitrici della Coppa dei Campioni e della Coppa delle Nazioni', 10, 2, 1, array[1]) returning id into cid;
    insert into public.coppa_posti select cid, 1, row_number() over (order by codice), vincitore from public.coppe where stagione_id = prev and codice in ('ccE', 'cnE');
    perform public.lm_turno_partite(cid, 1);
  end if;
  return (select count(*) from public.coppe where stagione_id = p_stagione) || ' coppe, ' ||
    (select count(*) from public.partite where coppa_id in (select id from public.coppe where stagione_id = p_stagione)) || ' partite create';
end $$;

-- ---------- rigori ----------
create or replace function public.lm_rigori(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; a int := 0; b int := 0; i int := 0; pa numeric; pb numeric; ga int; gb int; fin timestamptz;
begin
  select * into p from public.partite where id = p_partita;
  pa := 0.74 + (public.lm_forza(p.casa) - public.lm_forza(p.trasferta)) / 400.0;
  pb := 0.74 - (public.lm_forza(p.casa) - public.lm_forza(p.trasferta)) / 400.0;
  loop
    i := i + 1;
    ga := (random() < pa)::int; gb := (random() < pb)::int; a := a + ga; b := b + gb;
    exit when i >= 5 and a <> b;
    exit when i < 5 and (a > b + (5 - i) or b > a + (5 - i));
    exit when i > 30;
  end loop;
  if a = b then a := a + 1; end if;
  update public.partite set rig_casa = a, rig_trasferta = b, vince = case when a > b then p.casa else p.trasferta end where id = p.id;
  fin := coalesce(p.fine, now());
  insert into public.eventi (partita_id, minuto, tipo, club_id, testo, visibile_dal)
    values (p.id, 90, 'rigori', case when a > b then p.casa else p.trasferta end,
      'Rigori: ' || a || '-' || b || '. Passa ' || (select nome from public.club where id = case when a > b then p.casa else p.trasferta end), least(now(), fin));
end $$;

-- ---------- la chiusura di una partita: le coppe non toccano la classifica del campionato ----------
create or replace function public.lm_chiudi(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; rs public.risultati_segreti; k text; pc int; pt int; tit bigint[];
begin
  select * into p from public.partite where id = p_partita for update;
  if p.stato <> 'in_corso' then return; end if;
  select * into rs from public.risultati_segreti where partita_id = p.id;
  update public.partite set stato = 'finita', gol_casa = rs.gol_casa, gol_trasferta = rs.gol_trasferta, statistiche = rs.statistiche - 'pressing' where id = p.id;
  pc := case when rs.gol_casa > rs.gol_trasferta then 3 when rs.gol_casa = rs.gol_trasferta then 1 else 0 end;
  pt := case when rs.gol_trasferta > rs.gol_casa then 3 when rs.gol_casa = rs.gol_trasferta then 1 else 0 end;
  if p.coppa_id is null then
    update public.classifica set giocate = giocate + 1, vinte = vinte + (pc = 3)::int, pari = pari + (pc = 1)::int, perse = perse + (pc = 0)::int,
      gol_fatti = gol_fatti + rs.gol_casa, gol_subiti = gol_subiti + rs.gol_trasferta, punti = punti + pc where club_id = p.casa;
    update public.classifica set giocate = giocate + 1, vinte = vinte + (pt = 3)::int, pari = pari + (pt = 1)::int, perse = perse + (pt = 0)::int,
      gol_fatti = gol_fatti + rs.gol_trasferta, gol_subiti = gol_subiti + rs.gol_casa, punti = punti + pt where club_id = p.trasferta;
  elsif p.gruppo is not null then
    update public.coppa_gironi set giocate = giocate + 1, vinte = vinte + (pc = 3)::int, pari = pari + (pc = 1)::int, perse = perse + (pc = 0)::int,
      gol_fatti = gol_fatti + rs.gol_casa, gol_subiti = gol_subiti + rs.gol_trasferta, punti = punti + pc where coppa_id = p.coppa_id and club_id = p.casa;
    update public.coppa_gironi set giocate = giocate + 1, vinte = vinte + (pt = 3)::int, pari = pari + (pt = 1)::int, perse = perse + (pt = 0)::int,
      gol_fatti = gol_fatti + rs.gol_trasferta, gol_subiti = gol_subiti + rs.gol_casa, punti = punti + pt where coppa_id = p.coppa_id and club_id = p.trasferta;
  else
    if rs.gol_casa = rs.gol_trasferta then perform public.lm_rigori(p.id);
    else update public.partite set vince = case when rs.gol_casa > rs.gol_trasferta then p.casa else p.trasferta end where id = p.id; end if;
  end if;
  select array_agg(x) into tit from public.formazioni f, unnest(f.titolari) x where f.partita_id = p.id;
  insert into public.tabellino (partita_id, giocatore_id, club_id, voto, gol, assist, titolare)
    select p.id, g.id, g.club_id, (rs.voti->>g.id::text)::numeric,
      (select count(*) from public.eventi e where e.partita_id = p.id and e.tipo = 'gol' and e.giocatore_id = g.id),
      (select count(*) from public.eventi e where e.partita_id = p.id and e.tipo = 'gol' and e.assist_id = g.id),
      g.id = any(tit)
    from public.giocatori g where g.id in (select (jsonb_object_keys(rs.voti))::bigint)
    on conflict do nothing;
  update public.giocatori g set fiato = greatest(0, fiato - (25 - least(10, greatest(0, (g.qualita[11] - 30) / 5)))
      - case when (g.club_id = p.casa and (rs.statistiche->'pressing'->>0)::int = 2) or (g.club_id = p.trasferta and (rs.statistiche->'pressing'->>1)::int = 2) then 5 else 0 end)
    where g.id in (select (jsonb_object_keys(rs.voti))::bigint);
  update public.giocatori set morale = least(5, morale + 1) where club_id = case when pc = 3 then p.casa when pt = 3 then p.trasferta end;
  update public.giocatori set morale = greatest(1, morale - 1) where club_id = case when pc = 0 then p.casa when pt = 0 then p.trasferta end;
end $$;

-- ---------- i soldi di una partita di coppa ----------
create or replace function public.lm_coppa_incassi(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; c public.coppe; cid int; k public.club; inc jsonb; finale boolean; vinto boolean; me public.manager;
begin
  select * into p from public.partite where id = p_partita;
  select * into c from public.coppe where id = p.coppa_id;
  finale := p.gruppo is null and p.turno = c.n_turni;
  foreach cid in array array[p.casa, p.trasferta] loop
    select * into k from public.club where id = cid for update;
    if k.manager_id is null then continue; end if;
    if cid = p.casa and not p.neutro then
      inc := public.lm_incasso(k, k.prezzo_coppe, true);
      perform public.lm_movimento(cid, 'Biglietti ' || c.nome || ' (' || (inc->>'spettatori') || ' spettatori)', (inc->>'biglietti')::bigint, p.id);
      if (inc->>'negozio')::int > 0 then perform public.lm_movimento(cid, 'Negozio', (inc->>'negozio')::bigint, p.id); end if;
    end if;
    vinto := (p.gruppo is not null and ((cid = p.casa and p.gol_casa > p.gol_trasferta) or (cid = p.trasferta and p.gol_trasferta > p.gol_casa)))
      or (p.gruppo is null and p.vince = cid);
    if vinto then perform public.lm_movimento(cid, c.nome || ': vittoria', 5000 * c.peso, p.id); end if;
    if p.gruppo is null then
      if finale and vinto then
        perform public.lm_movimento(cid, c.nome || ': coppa vinta!', 100000 * c.peso, p.id);
        update public.manager set talenti = talenti + c.premio_talenti where id = k.manager_id;
      elsif finale then
        perform public.lm_movimento(cid, c.nome || ': finale', 40000 * c.peso, p.id);
      elsif vinto then
        perform public.lm_movimento(cid, c.nome || ': turno passato', 15000 * c.peso, p.id);
      end if;
    end if;
  end loop;
end $$;

-- ---------- avanzamento delle coppe ----------
create or replace function public.lm_coppe_avanza() returns int
language plpgsql volatile security definer set search_path = public as $$
declare c public.coppe; t int; np int; k int; a int; b int; w int; n int := 0; g text; ord int[]; Q int[];
begin
  for c in select * from public.coppe where stato = 'in_corso' loop
    -- europee: finiti i gironi, si fanno i quarti (1A-2B, 1C-2D, 1B-2A, 1D-2C)
    if c.tipo = 'eu' and not exists (select 1 from public.coppa_posti where coppa_id = c.id) then
      if exists (select 1 from public.partite where coppa_id = c.id and gruppo is not null and stato <> 'finita') then continue; end if;
      if not exists (select 1 from public.partite where coppa_id = c.id and gruppo is not null) then continue; end if;
      Q := '{}';
      foreach g in array array['A','B','C','D'] loop
        select array_agg(club_id order by punti desc, gol_fatti - gol_subiti desc, gol_fatti desc, random()) into ord
          from public.coppa_gironi where coppa_id = c.id and gruppo = g;
        Q := Q || ord[1] || ord[2];
      end loop;
      insert into public.coppa_posti values (c.id, 1, 1, Q[1]), (c.id, 1, 2, Q[4]), (c.id, 1, 3, Q[5]), (c.id, 1, 4, Q[8]),
        (c.id, 1, 5, Q[3]), (c.id, 1, 6, Q[2]), (c.id, 1, 7, Q[7]), (c.id, 1, 8, Q[6]);
      perform public.lm_turno_partite(c.id, 1); n := n + 1;
      continue;
    end if;
    select max(turno) into t from public.coppa_posti where coppa_id = c.id;
    if t is null then continue; end if;
    if exists (select 1 from public.partite where coppa_id = c.id and turno = t and gruppo is null and (stato <> 'finita' or vince is null)) then continue; end if;
    select count(*) into np from public.coppa_posti where coppa_id = c.id and turno = t;
    if np <= 2 then
      select vince into w from public.partite where coppa_id = c.id and turno = t and gruppo is null limit 1;
      if w is null then select club_id into w from public.coppa_posti where coppa_id = c.id and turno = t and club_id is not null limit 1; end if;
      update public.coppe set stato = 'finita', vincitore = w where id = c.id;
      if w is not null then insert into public.trofei (club_id, coppa, nome, colore, stagione_id) values (w, c.codice, c.nome, c.colore, c.stagione_id); end if;
      n := n + 1; continue;
    end if;
    for k in 1..(np / 2) loop
      select club_id into a from public.coppa_posti where coppa_id = c.id and turno = t and pos = 2 * k - 1;
      select club_id into b from public.coppa_posti where coppa_id = c.id and turno = t and pos = 2 * k;
      if a is null or b is null then w := coalesce(a, b);
      else select vince into w from public.partite where coppa_id = c.id and turno = t and pos = k and gruppo is null limit 1; end if;
      insert into public.coppa_posti values (c.id, t + 1, k, w) on conflict do nothing;
    end loop;
    perform public.lm_turno_partite(c.id, t + 1); n := n + 1;
  end loop;
  return n;
end $$;

-- ---------- la sveglia: ora chiude anche le partite di coppa ----------
create or replace function public.lm_tick() returns text
language plpgsql volatile security definer set search_path = public as $$
declare r record; a int := 0; c int := 0; cc int := 0;
begin
  for r in select id from public.partite where stato = 'programmata' and inizio <= now() + interval '1 minute' order by inizio limit 1000 loop
    perform public.lm_simula(r.id); a := a + 1;
  end loop;
  for r in select id, coppa_id from public.partite where stato = 'in_corso' and coalesce(fine, inizio + interval '12 minutes') <= now() order by inizio limit 2000 loop
    perform public.lm_chiudi(r.id); c := c + 1;
    if r.coppa_id is null then perform public.lm_incassi(r.id); else perform public.lm_coppa_incassi(r.id); cc := cc + 1; end if;
  end loop;
  if cc > 0 or exists (select 1 from public.coppe where stato = 'in_corso' and tipo = 'eu' and not exists (select 1 from public.coppa_posti p where p.coppa_id = coppe.id) limit 1) then
    perform public.lm_coppe_avanza();
  end if;
  for r in select id from public.club where lavoro is not null and lavoro_fine <= now() loop
    perform public.lm_fine_lavori(r.id);
  end loop;
  delete from public.partite_stato where partita_id in (select id from public.partite where stato = 'finita' and fine < now() - interval '1 hour');
  return a || ' calcolate, ' || c || ' chiuse';
end $$;

-- chi può chiamare cosa: tutto interno al server
revoke all on function public.lm_forza(int) from public, anon, authenticated;
revoke all on function public.lm_partita_coppa(int, int, int, int, int, timestamptz, boolean, text) from public, anon, authenticated;
revoke all on function public.lm_turno_partite(int, int) from public, anon, authenticated;
revoke all on function public.lm_tabellone(int, int[]) from public, anon, authenticated;
revoke all on function public.lm_gironi_eu(int, int[]) from public, anon, authenticated;
revoke all on function public.lm_crea_coppe(int) from public, anon, authenticated;
revoke all on function public.lm_rigori(bigint) from public, anon, authenticated;
revoke all on function public.lm_chiudi(bigint) from public, anon, authenticated;
revoke all on function public.lm_coppa_incassi(bigint) from public, anon, authenticated;
revoke all on function public.lm_coppe_avanza() from public, anon, authenticated;
revoke all on function public.lm_tick() from public, anon, authenticated;

-- le coppe della Stagione 1
select public.lm_crea_coppe((select id from public.stagioni where numero = 1)) as esito;
