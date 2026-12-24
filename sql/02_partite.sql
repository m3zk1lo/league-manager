-- =====================================================================
-- League Manager: La Scalata · Passo 2a: calendario e partite
-- Il server crea il calendario, calcola ogni partita all'orario giusto
-- e aggiorna le classifiche. Gli eventi di una partita diventano
-- visibili ai telefoni solo quando arriva il loro minuto.
-- Si può rieseguire: non cancella dati già creati.
-- =====================================================================

-- ---------- Stagioni: prova dal 25/12, Stagione 1 dal 4/1 ----------
alter table public.stagioni add column if not exists nome text;
update public.stagioni set inizio = date '2027-01-04', stato = 'programmata', nome = 'Stagione 1'
  where numero = 1 and stato = 'attiva' and not exists (select 1 from public.stagioni where numero = 0);
insert into public.stagioni (numero, inizio, stato, nome) values (0, date '2026-12-25', 'attiva', 'Stagione di prova')
  on conflict (numero) do nothing;

-- ---------- Tabelle ----------
create table if not exists public.partite (
  id bigserial primary key,
  stagione_id int not null references public.stagioni(id) on delete cascade,
  girone_id int not null references public.gironi(id),
  giornata int not null,
  casa int not null references public.club(id),
  trasferta int not null references public.club(id),
  inizio timestamptz not null,
  stato text not null default 'programmata' check (stato in ('programmata','in_corso','finita')),
  gol_casa int,
  gol_trasferta int,
  statistiche jsonb
);
create index if not exists partite_inizio_ix on public.partite (inizio);
create index if not exists partite_girone_ix on public.partite (girone_id, giornata);
create index if not exists partite_casa_ix on public.partite (casa);
create index if not exists partite_trasf_ix on public.partite (trasferta);
create index if not exists partite_stato_ix on public.partite (stato, inizio);

create table if not exists public.formazioni (
  partita_id bigint not null references public.partite(id) on delete cascade,
  club_id int not null references public.club(id),
  modulo text not null,
  titolari bigint[] not null,
  ruoli text[] not null,
  panchina bigint[] not null,
  primary key (partita_id, club_id)
);

create table if not exists public.eventi (
  id bigserial primary key,
  partita_id bigint not null references public.partite(id) on delete cascade,
  minuto int not null,
  tipo text not null,          -- fischio, gol, occasione, giallo, rosso
  club_id int,
  giocatore_id bigint,
  assist_id bigint,
  testo text not null,
  visibile_dal timestamptz not null
);
create index if not exists eventi_partita_ix on public.eventi (partita_id, minuto);

-- risultato calcolato in anticipo: nessuno lo può leggere finché la partita non finisce
create table if not exists public.risultati_segreti (
  partita_id bigint primary key references public.partite(id) on delete cascade,
  gol_casa int not null,
  gol_trasferta int not null,
  statistiche jsonb not null,
  voti jsonb not null
);

create table if not exists public.tabellino (
  partita_id bigint not null references public.partite(id) on delete cascade,
  giocatore_id bigint not null,
  club_id int not null,
  voto numeric(3,1) not null,
  gol int not null default 0,
  assist int not null default 0,
  titolare boolean not null default true,
  primary key (partita_id, giocatore_id)
);

-- ---------- Sicurezza ----------
do $$
declare t text;
begin
  foreach t in array array['partite','formazioni','eventi','risultati_segreti','tabellino'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke insert, update, delete, truncate on public.%I from anon, authenticated', t);
  end loop;
  revoke all on public.risultati_segreti from anon, authenticated;
  grant select on public.partite, public.formazioni, public.eventi, public.tabellino to anon, authenticated;
end $$;
drop policy if exists leggi on public.partite;    create policy leggi on public.partite for select using (true);
drop policy if exists leggi on public.tabellino;  create policy leggi on public.tabellino for select using (true);
-- le formazioni si vedono dal fischio d'inizio
drop policy if exists leggi on public.formazioni; create policy leggi on public.formazioni for select
  using (exists (select 1 from public.partite p where p.id = partita_id and p.inizio <= now()));
-- ogni evento si vede solo quando arriva il suo minuto
drop policy if exists leggi on public.eventi;     create policy leggi on public.eventi for select using (visibile_dal <= now());

-- ---------- Orari (ora italiana) ----------
-- Fasce: mattina 10:00, pomeriggio 15:00, sera 19:00; le categorie partono ogni 15 minuti.
-- La prima serie di ogni paese gioca da sola: 12:30, 17:30, 21:00. Ogni girone cambia fascia ogni giorno.
create or replace function public.lm_orario(p_livello int, p_girone int, p_giornata int, p_giorno date) returns timestamptz
language plpgsql stable as $$
declare f int := (p_girone + p_giornata) % 3; base time;
begin
  if p_livello = 1 then
    base := (array[time '12:30', time '17:30', time '21:00'])[f + 1];
  else
    base := (array[time '10:00', time '15:00', time '19:00'])[f + 1] + make_interval(mins => (p_livello - 2) * 15);
  end if;
  return (p_giorno + base) at time zone 'Europe/Rome';
end $$;

-- minuto di gioco -> secondi veri dal fischio d'inizio (2 tempi da 5 minuti, 2 minuti di intervallo)
create or replace function public.lm_secondi(m int) returns int
language sql immutable as $$ select case when m <= 45 then round(m * 300 / 45.0)::int else 420 + round((m - 45) * 300 / 45.0)::int end $$;

-- ---------- Calendario: andata e ritorno, 26 giornate per girone da 14 ----------
create or replace function public.lm_crea_calendario(p_stagione int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare st public.stagioni; g record; t int[]; n int; r int; i int; a int; b int; rot int[]; n_part int := 0;
begin
  select * into st from public.stagioni where id = p_stagione;
  if st.id is null then raise exception 'Stagione non trovata'; end if;
  if exists (select 1 from public.partite where stagione_id = p_stagione) then
    return 'Il calendario di ' || st.nome || ' esiste già: non faccio niente.';
  end if;
  for g in select gi.id, c.livello from public.gironi gi join public.categorie c on c.id = gi.categoria_id loop
    select array_agg(id order by random()) into t from public.club where girone_id = g.id;
    n := array_length(t, 1);
    if n is null or n < 2 or n % 2 = 1 then continue; end if;
    rot := t;
    for r in 1..(n - 1) loop
      for i in 1..(n / 2) loop
        a := rot[i]; b := rot[n + 1 - i];
        -- metodo di Berger: casa e trasferta si alternano giornata dopo giornata
        if (i = 1 and r % 2 = 0) or (i > 1 and i % 2 = 0) then a := rot[n + 1 - i]; b := rot[i]; end if;
        insert into public.partite (stagione_id, girone_id, giornata, casa, trasferta, inizio)
          values (p_stagione, g.id, r, a, b, public.lm_orario(g.livello, g.id, r, st.inizio + (r - 1))),
                 (p_stagione, g.id, r + n - 1, b, a, public.lm_orario(g.livello, g.id, r + n - 1, st.inizio + (r + n - 2)));
        n_part := n_part + 2;
      end loop;
      rot := array[rot[1]] || rot[n:n] || rot[2:n - 1];   -- metodo del cerchio
    end loop;
  end loop;
  return 'Calendario di ' || st.nome || ': ' || n_part || ' partite.';
end $$;

-- ---------- Formazione automatica (4-4-2 con i migliori per reparto) ----------
create or replace function public.lm_formazione_auto(p_club int, out titolari bigint[], out ruoli text[], out panchina bigint[])
language plpgsql stable as $$
declare need int[] := array[1,4,4,2]; grp text[] := array['POR','DIF','CEN','ATT']; k int; rec record;
begin
  titolari := '{}'; ruoli := '{}';
  for k in 1..4 loop
    for rec in select id, ruolo from public.giocatori where club_id = p_club and public.lm_gruppo(ruolo) = grp[k]
               order by gen * (0.75 + 0.25 * fiato / 100.0) desc limit need[k] loop
      titolari := titolari || rec.id; ruoli := ruoli || rec.ruolo;
    end loop;
  end loop;
  -- se manca qualcuno in un reparto, completa con i migliori rimasti
  for rec in select id, ruolo from public.giocatori where club_id = p_club and not (id = any(titolari))
             order by gen desc limit greatest(0, 11 - coalesce(array_length(titolari, 1), 0)) loop
    titolari := titolari || rec.id; ruoli := ruoli || rec.ruolo;
  end loop;
  select coalesce(array_agg(id order by gen desc), '{}') into panchina from (
    select id, gen from public.giocatori where club_id = p_club and not (id = any(titolari)) order by gen desc limit 7) x;
end $$;

-- ---------- Il motore della partita ----------
create or replace function public.lm_simula(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; fc record; ft record;
  hid bigint[]; hro text[]; hgen int[]; hfi int[]; aid bigint[]; aro text[]; agen int[]; afi int[];
  s numeric[]; -- forza: [porta, difesa, centrocampo, attacco] casa 1..4, trasferta 5..8
  m int; side int; att numeric; def numeric; gk numeric; poss numeric; gh int := 0; ga int := 0;
  sc bigint; asst bigint; ncog text; ncog_a text; nm_club text; ids bigint[]; ros text[]; gens int[]; club_ int;
  st jsonb; tiri int[] := array[0,0]; porta int[] := array[0,0]; angoli int[] := array[0,0]; falli int[] := array[0,0]; ammo int[] := array[0,0];
  pos_h numeric := 0; voti jsonb := '{}'; gialli jsonb := '{}'; espulsi bigint[] := '{}'; v numeric; i int; r numeric; tx text;
  nomeC text; nomeT text;
begin
  select * into p from public.partite where id = p_partita for update;
  if p.stato <> 'programmata' then return; end if;
  select * into fc from public.lm_formazione_auto(p.casa);
  select * into ft from public.lm_formazione_auto(p.trasferta);
  insert into public.formazioni values (p.id, p.casa, '4-4-2', fc.titolari, fc.ruoli, fc.panchina) on conflict do nothing;
  insert into public.formazioni values (p.id, p.trasferta, '4-4-2', ft.titolari, ft.ruoli, ft.panchina) on conflict do nothing;
  hid := fc.titolari; hro := fc.ruoli; aid := ft.titolari; aro := ft.ruoli;
  select array_agg(gen order by o), array_agg(fiato order by o) into hgen, hfi from unnest(hid) with ordinality u(gid, o) join public.giocatori g on g.id = u.gid;
  select array_agg(gen order by o), array_agg(fiato order by o) into agen, afi from unnest(aid) with ordinality u(gid, o) join public.giocatori g on g.id = u.gid;
  select c.nome into nomeC from public.club c where c.id = p.casa;
  select c.nome into nomeT from public.club c where c.id = p.trasferta;
  -- forza per reparto (il fiato pesa fino al 25%), +2% in casa
  s := array[0,0,0,0,0,0,0,0];
  for i in 1..11 loop
      s[case public.lm_gruppo(hro[i]) when 'POR' then 1 when 'DIF' then 2 when 'CEN' then 3 else 4 end] :=
        s[case public.lm_gruppo(hro[i]) when 'POR' then 1 when 'DIF' then 2 when 'CEN' then 3 else 4 end] + hgen[i] * (0.75 + 0.25 * hfi[i] / 100.0) * 1.02;
      s[case public.lm_gruppo(aro[i]) when 'POR' then 5 when 'DIF' then 6 when 'CEN' then 7 else 8 end] :=
        s[case public.lm_gruppo(aro[i]) when 'POR' then 5 when 'DIF' then 6 when 'CEN' then 7 else 8 end] + agen[i] * (0.75 + 0.25 * afi[i] / 100.0);
  end loop;
  s := array[s[1], s[2] / 4, s[3] / 4, s[4] / 2, s[5], s[6] / 4, s[7] / 4, s[8] / 2];
  poss := (s[3] + s[4] * 0.3) / ((s[3] + s[4] * 0.3) + (s[7] + s[8] * 0.3));
  for i in 1..11 loop
    voti := voti || jsonb_build_object(hid[i]::text, 6.0 + (random() - 0.4) * 0.8, aid[i]::text, 6.0 + (random() - 0.4) * 0.8);
  end loop;
  insert into public.eventi (partita_id, minuto, tipo, testo, visibile_dal)
    values (p.id, 0, 'fischio', 'Fischio d''inizio!', p.inizio);
  for m in 1..90 loop
    if m = 46 then
      insert into public.eventi (partita_id, minuto, tipo, testo, visibile_dal)
        values (p.id, 45, 'fischio', 'Fine del primo tempo: ' || gh || '-' || ga, p.inizio + make_interval(secs => public.lm_secondi(45)));
    end if;
    side := case when random() < poss then 1 else 2 end;
    if side = 1 then pos_h := pos_h + 1; end if;
    -- falli e cartellini
    if random() < 0.12 then
      falli[side] := falli[side] + 1;
      if random() < 0.33 then
        ids := case when side = 1 then hid else aid end; ros := case when side = 1 then hro else aro end;
        i := 2 + floor(random() * 10)::int; sc := ids[i];
        if not (sc = any(espulsi)) and not (gialli ? sc::text and random() < 0.6) then
          club_ := case when side = 1 then p.casa else p.trasferta end;
          select cognome into ncog from public.giocatori where id = sc;
          if gialli ? sc::text or random() < 0.02 then
            espulsi := espulsi || sc;
            voti := jsonb_set(voti, array[sc::text], to_jsonb((voti->>sc::text)::numeric - 1.5));
            insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal)
              values (p.id, m, 'rosso', club_, sc, '🟥 Espulso ' || ncog || '!', p.inizio + make_interval(secs => public.lm_secondi(m)));
            if side = 1 then s[2] := s[2] * 0.9; s[3] := s[3] * 0.92; else s[6] := s[6] * 0.9; s[7] := s[7] * 0.92; end if;
            poss := (s[3] + s[4] * 0.3) / ((s[3] + s[4] * 0.3) + (s[7] + s[8] * 0.3));
          else
            gialli := gialli || jsonb_build_object(sc::text, 1);
            ammo[side] := ammo[side] + 1;
            voti := jsonb_set(voti, array[sc::text], to_jsonb((voti->>sc::text)::numeric - 0.3));
            insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal)
              values (p.id, m, 'giallo', club_, sc, '🟨 Ammonito ' || ncog, p.inizio + make_interval(secs => public.lm_secondi(m)));
          end if;
        end if;
      end if;
      continue;
    end if;
    -- azione pericolosa
    if random() > 0.40 then continue; end if;
    if side = 1 then att := s[4] * 0.7 + s[3] * 0.3; def := s[6] * 0.8 + s[7] * 0.2; gk := s[5]; ids := hid; ros := hro; gens := hgen; club_ := p.casa; nm_club := nomeC;
    else att := s[8] * 0.7 + s[7] * 0.3; def := s[2] * 0.8 + s[3] * 0.2; gk := s[1]; ids := aid; ros := aro; gens := agen; club_ := p.trasferta; nm_club := nomeT; end if;
    if random() > least(0.75, greatest(0.25, 0.48 + (att - def) / 50.0)) then continue; end if;  -- la difesa chiude
    tiri[side] := tiri[side] + 1;
    -- chi tira: soprattutto gli attaccanti
    select u.gid into sc from unnest(ids, ros) with ordinality u(gid, ro, o)
      where not (u.gid = any(espulsi)) and u.ro <> 'POR'
      order by random() * case public.lm_gruppo(u.ro) when 'ATT' then 5 when 'CEN' then 2.2 else 0.7 end desc limit 1;
    select cognome into ncog from public.giocatori where id = sc;
    r := random();
    if r < 0.45 then  -- tiro nello specchio
      porta[side] := porta[side] + 1;
      if random() < least(0.6, greatest(0.15, 0.35 + (att - gk) / 70.0)) then
        if side = 1 then gh := gh + 1; else ga := ga + 1; end if;
        asst := null; ncog_a := null;
        if random() < 0.7 then
          select u.gid into asst from unnest(ids, ros) u(gid, ro)
            where u.gid <> sc and not (u.gid = any(espulsi)) and u.ro <> 'POR'
            order by random() * case public.lm_gruppo(u.ro) when 'CEN' then 4 when 'ATT' then 2.5 else 1 end desc limit 1;
          select cognome into ncog_a from public.giocatori where id = asst;
          voti := jsonb_set(voti, array[asst::text], to_jsonb((voti->>asst::text)::numeric + 0.5));
        end if;
        voti := jsonb_set(voti, array[sc::text], to_jsonb((voti->>sc::text)::numeric + 1.0));
        tx := (array['GOL! ','GOOOL! ','RETE! '])[1 + floor(random() * 3)::int] || ncog ||
              case when ncog_a is not null then (array[' su assist di ',' servito da ',' dopo il passaggio di '])[1 + floor(random() * 3)::int] || ncog_a else
              (array[' con un gran tiro',' di testa',' in mischia',' su rigore'])[1 + floor(random() * 4)::int] end;
        insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, assist_id, testo, visibile_dal)
          values (p.id, m, 'gol', club_, sc, asst, tx, p.inizio + make_interval(secs => public.lm_secondi(m)));
      else
        tx := (array['Parata del portiere su tiro di ','Il portiere respinge la conclusione di ','Che parata! Fermato ','Tiro centrale di '])[1 + floor(random() * 4)::int] || ncog;
        if random() < 0.5 then angoli[side] := angoli[side] + 1; end if;
        insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal)
          values (p.id, m, 'occasione', club_, sc, tx, p.inizio + make_interval(secs => public.lm_secondi(m)));
      end if;
    elsif r < 0.53 then
      insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal)
        values (p.id, m, 'occasione', club_, sc, '😱 Palo di ' || ncog || '!', p.inizio + make_interval(secs => public.lm_secondi(m)));
    elsif random() < 0.35 then
      angoli[side] := angoli[side] + 1;
      insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal)
        values (p.id, m, 'occasione', club_, sc, (array['Tiro fuori di ','Conclusione alta di ','Ci prova ','Sfiora il palo '])[1 + floor(random() * 4)::int] || ncog, p.inizio + make_interval(secs => public.lm_secondi(m)));
    end if;
  end loop;
  insert into public.eventi (partita_id, minuto, tipo, testo, visibile_dal)
    values (p.id, 90, 'fischio', 'Finisce ' || gh || '-' || ga, p.inizio + make_interval(secs => public.lm_secondi(90)));
  -- voti finali: risultato, porta inviolata, gol subiti
  for i in 1..11 loop
    v := (voti->>hid[i]::text)::numeric + case when gh > ga then 0.3 when gh < ga then -0.3 else 0 end
         + case when public.lm_gruppo(hro[i]) in ('POR','DIF') then case when ga = 0 then 0.5 else -0.15 * ga end else 0 end;
    voti := jsonb_set(voti, array[hid[i]::text], to_jsonb(round(least(10, greatest(4, v)) * 2) / 2));
    v := (voti->>aid[i]::text)::numeric + case when ga > gh then 0.3 when ga < gh then -0.3 else 0 end
         + case when public.lm_gruppo(aro[i]) in ('POR','DIF') then case when gh = 0 then 0.5 else -0.15 * gh end else 0 end;
    voti := jsonb_set(voti, array[aid[i]::text], to_jsonb(round(least(10, greatest(4, v)) * 2) / 2));
  end loop;
  st := jsonb_build_object('possesso', array[round(pos_h * 100 / 90), 100 - round(pos_h * 100 / 90)],
    'tiri', tiri, 'in_porta', porta, 'angoli', angoli, 'falli', falli, 'ammoniti', ammo);
  insert into public.risultati_segreti values (p.id, gh, ga, st, voti) on conflict (partita_id) do nothing;
  update public.partite set stato = 'in_corso' where id = p.id;
end $$;

-- ---------- Fine partita: risultato, classifica, voti, fiato, morale ----------
create or replace function public.lm_chiudi(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; rs public.risultati_segreti; f record; k text; pc int; pt int; gid bigint;
begin
  select * into p from public.partite where id = p_partita for update;
  if p.stato <> 'in_corso' then return; end if;
  select * into rs from public.risultati_segreti where partita_id = p.id;
  update public.partite set stato = 'finita', gol_casa = rs.gol_casa, gol_trasferta = rs.gol_trasferta, statistiche = rs.statistiche where id = p.id;
  pc := case when rs.gol_casa > rs.gol_trasferta then 3 when rs.gol_casa = rs.gol_trasferta then 1 else 0 end;
  pt := case when rs.gol_trasferta > rs.gol_casa then 3 when rs.gol_casa = rs.gol_trasferta then 1 else 0 end;
  update public.classifica set giocate = giocate + 1, vinte = vinte + (pc = 3)::int, pari = pari + (pc = 1)::int, perse = perse + (pc = 0)::int,
    gol_fatti = gol_fatti + rs.gol_casa, gol_subiti = gol_subiti + rs.gol_trasferta, punti = punti + pc where club_id = p.casa;
  update public.classifica set giocate = giocate + 1, vinte = vinte + (pt = 3)::int, pari = pari + (pt = 1)::int, perse = perse + (pt = 0)::int,
    gol_fatti = gol_fatti + rs.gol_trasferta, gol_subiti = gol_subiti + rs.gol_casa, punti = punti + pt where club_id = p.trasferta;
  for k in select jsonb_object_keys(rs.voti) loop
    gid := k::bigint;
    insert into public.tabellino (partita_id, giocatore_id, club_id, voto, gol, assist)
      select p.id, g.id, g.club_id, (rs.voti->>k)::numeric,
        (select count(*) from public.eventi e where e.partita_id = p.id and e.tipo = 'gol' and e.giocatore_id = g.id),
        (select count(*) from public.eventi e where e.partita_id = p.id and e.tipo = 'gol' and e.assist_id = g.id)
      from public.giocatori g where g.id = gid
      on conflict do nothing;
  end loop;
  -- chi ha giocato perde fiato (dal 15 al 25 per cento secondo la qualità Forma)
  update public.giocatori g set fiato = greatest(0, fiato - (25 - least(10, greatest(0, (g.qualita[11] - 30) / 5))))
    where g.id in (select (jsonb_object_keys(rs.voti))::bigint);
  -- morale: sale con la vittoria, scende con la sconfitta (da 1 a 5)
  update public.giocatori set morale = least(5, morale + 1) where club_id = case when pc = 3 then p.casa when pt = 3 then p.trasferta end;
  update public.giocatori set morale = greatest(1, morale - 1) where club_id = case when pc = 0 then p.casa when pt = 0 then p.trasferta end;
end $$;

-- ---------- La sveglia: ogni minuto ----------
create or replace function public.lm_tick() returns text
language plpgsql volatile security definer set search_path = public as $$
declare r record; a int := 0; c int := 0;
begin
  -- calcola le partite un minuto prima del fischio (gli eventi restano nascosti fino al loro minuto)
  for r in select id from public.partite where stato = 'programmata' and inizio <= now() + interval '1 minute' order by inizio limit 400 loop
    perform public.lm_simula(r.id); a := a + 1;
  end loop;
  -- chiude quelle finite (12 minuti veri dopo il fischio)
  for r in select id from public.partite where stato = 'in_corso' and inizio + interval '12 minutes' <= now() order by inizio limit 800 loop
    perform public.lm_chiudi(r.id); c := c + 1;
  end loop;
  return a || ' calcolate, ' || c || ' chiuse';
end $$;

-- il fiato torna da solo: 4 per cento ogni ora
create or replace function public.lm_recupero() returns void
language sql volatile security definer set search_path = public as $$
  update public.giocatori set fiato = least(100, fiato + 4) where fiato < 100 and club_id is not null $$;

-- chi può chiamare cosa: nessuna di queste dal telefono
revoke all on function public.lm_crea_calendario(int) from public, anon, authenticated;
revoke all on function public.lm_simula(bigint) from public, anon, authenticated;
revoke all on function public.lm_chiudi(bigint) from public, anon, authenticated;
revoke all on function public.lm_tick() from public, anon, authenticated;
revoke all on function public.lm_recupero() from public, anon, authenticated;
revoke all on function public.lm_formazione_auto(int) from public, anon, authenticated;

-- calendario della stagione di prova
select public.lm_crea_calendario((select id from public.stagioni where numero = 0)) as esito;
