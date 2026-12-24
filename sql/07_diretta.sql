-- =====================================================================
-- League Manager: La Scalata · Passo 2c: la diretta da giocare
-- Durante la partita il manager può fare cambi, cambiare modulo e
-- tattica, urlare dalla panchina e chiedere 3 pause da 90 secondi.
-- Il server salva lo stato di ogni minuto (solo nelle partite con un
-- manager vero) e, a ogni comando, ricalcola il resto della partita.
-- Si può rieseguire.
-- =====================================================================

alter table public.partite add column if not exists fine timestamptz;
alter table public.partite add column if not exists pause jsonb not null default '[]';
alter table public.partite add column if not exists ritardo int not null default 0;
update public.partite set fine = inizio + interval '12 minutes' where fine is null;
create index if not exists partite_fine_ix on public.partite (stato, fine);

create table if not exists public.partite_stato (
  partita_id bigint not null references public.partite(id) on delete cascade,
  minuto int not null,
  s jsonb not null,
  primary key (partita_id, minuto)
);
alter table public.partite_stato enable row level security;
revoke all on public.partite_stato from anon, authenticated;

-- minuto di gioco in questo momento, tenendo conto delle pause (45.5 = intervallo, 91 = finita)
create or replace function public.lm_minuto_ora(p public.partite) returns numeric
language plpgsql stable as $$
declare s numeric := extract(epoch from now() - p.inizio); x jsonb; da timestamptz; sec int;
begin
  for x in select * from jsonb_array_elements(p.pause) loop
    da := (x->>'da')::timestamptz; sec := (x->>'sec')::int;
    if now() >= da then s := s - least(sec, extract(epoch from now() - da)); end if;
  end loop;
  if s < 0 then return -1; end if;
  if s < 300 then return floor(s * 45 / 300); end if;
  if s < 420 then return 45.5; end if;
  if s < 720 then return 45 + floor((s - 420) * 45 / 300); end if;
  return 91;
end $$;

-- ---------- Il motore: va avanti dal minuto "dal" fino al 90' ----------
create or replace function public.lm_avanza(p_partita bigint, st jsonb, dal int) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; side int; o int; i int; m int; bj int; best int;
  ids bigint[]; nat text[]; posto text[]; gen int[]; fi int[]; mo int[]; fuori boolean[]; pan1 bigint[]; pan2 bigint[];
  usati int[]; ment int[]; pass int[]; press int[]; vice jsonb[]; marc jsonb[]; urla jsonb[];
  cap bigint[]; rig bigint[]; pun bigint[]; ang bigint[]; club_ int[]; nomi text[]; moduli text[];
  gol int[]; tiri int[]; porta int[]; angoli int[]; falli int[]; ammo int[]; pos_h numeric; voti jsonb; gialli jsonb; dentro bigint[];
  F numeric[]; G numeric[]; poss numeric; att numeric; def numeric; gk numeric; r numeric; v numeric;
  sc bigint; asst bigint; nm text; nm_a text; tx text; ent bigint; tipo_gol text; t0 timestamptz; umano boolean; ug text;
begin
  select * into p from public.partite where id = p_partita;
  t0 := p.inizio + make_interval(secs => p.ritardo);
  umano := exists (select 1 from public.club c where c.id in (p.casa, p.trasferta) and c.manager_id is not null);
  -- stato
  ids := array(select jsonb_array_elements_text(st->'ids')::bigint);
  nat := array(select jsonb_array_elements_text(st->'nat'));
  posto := array(select jsonb_array_elements_text(st->'posto'));
  gen := array(select jsonb_array_elements_text(st->'gen')::int);
  fi := array(select jsonb_array_elements_text(st->'fi')::int);
  mo := array(select jsonb_array_elements_text(st->'mo')::int);
  fuori := array(select jsonb_array_elements_text(st->'fuori')::boolean);
  pan1 := array(select jsonb_array_elements_text(st->'pan1')::bigint);
  pan2 := array(select jsonb_array_elements_text(st->'pan2')::bigint);
  usati := array(select jsonb_array_elements_text(st->'usati')::int);
  ment := array(select jsonb_array_elements_text(st->'ment')::int);
  pass := array(select jsonb_array_elements_text(st->'pass')::int);
  press := array(select jsonb_array_elements_text(st->'press')::int);
  vice := array[st->'vice'->0, st->'vice'->1]; marc := array[st->'marc'->0, st->'marc'->1]; urla := array[st->'urla'->0, st->'urla'->1];
  cap := array[(st->'cap'->>0)::bigint, (st->'cap'->>1)::bigint]; rig := array[(st->'rig'->>0)::bigint, (st->'rig'->>1)::bigint];
  pun := array[(st->'pun'->>0)::bigint, (st->'pun'->>1)::bigint]; ang := array[(st->'ang'->>0)::bigint, (st->'ang'->>1)::bigint];
  club_ := array[p.casa, p.trasferta];
  nomi := array(select jsonb_array_elements_text(st->'nomi'));
  moduli := array(select jsonb_array_elements_text(st->'moduli'));
  gol := array(select jsonb_array_elements_text(st->'gol')::int); tiri := array(select jsonb_array_elements_text(st->'tiri')::int);
  porta := array(select jsonb_array_elements_text(st->'porta')::int); angoli := array(select jsonb_array_elements_text(st->'angoli')::int);
  falli := array(select jsonb_array_elements_text(st->'falli')::int); ammo := array(select jsonb_array_elements_text(st->'ammo')::int);
  pos_h := (st->>'pos_h')::numeric; voti := st->'voti'; gialli := st->'gialli';
  dentro := array(select jsonb_array_elements_text(st->'dentro')::bigint);

  for m in dal..90 loop
    -- istantanea dello stato all'inizio del minuto (solo partite con manager veri)
    if umano then
      insert into public.partite_stato (partita_id, minuto, s) values (p.id, m, jsonb_build_object(
        'ids', ids, 'nat', nat, 'posto', posto, 'gen', gen, 'fi', fi, 'mo', mo, 'fuori', fuori, 'pan1', pan1, 'pan2', pan2,
        'usati', usati, 'ment', ment, 'pass', pass, 'press', press, 'vice', to_jsonb(vice), 'marc', to_jsonb(marc), 'urla', to_jsonb(urla),
        'cap', cap, 'rig', rig, 'pun', pun, 'ang', ang, 'nomi', nomi, 'moduli', moduli, 'gol', gol, 'tiri', tiri, 'porta', porta,
        'angoli', angoli, 'falli', falli, 'ammo', ammo, 'pos_h', pos_h, 'voti', voti, 'gialli', gialli, 'dentro', dentro))
      on conflict (partita_id, minuto) do update set s = excluded.s;
    end if;

    -- ===== il vice: cambi e mentalità =====
    if m in (46, 60, 65, 80) then
      for side in 1..2 loop
        o := (side - 1) * 11;
        for i in 1..11 loop
          exit when usati[side] >= 5;
          ent := null;
          if m = 46 and (vice[side]->>'ammonito')::boolean and gialli ? ids[o + i]::text and not fuori[o + i] and posto[o + i] <> 'POR' then ent := -1; end if;
          if m = 65 and (vice[side]->>'fiato')::boolean and fi[o + i] < 50 and not fuori[o + i] then ent := -1; end if;
          if ent = -1 then
            best := null;
            for bj in 1..7 loop
              continue when (case when side = 1 then pan1[bj] else pan2[bj] end) = 0;
              if best is null or (public.lm_gruppo((select ruolo from public.giocatori where id = case when side = 1 then pan1[bj] else pan2[bj] end)) = public.lm_gruppo(posto[o + i])
                 and public.lm_gruppo((select ruolo from public.giocatori where id = case when side = 1 then pan1[best] else pan2[best] end)) <> public.lm_gruppo(posto[o + i])) then best := bj; end if;
            end loop;
            if best is not null then
              if side = 1 then ent := pan1[best]; pan1[best] := 0; else ent := pan2[best]; pan2[best] := 0; end if;
              usati[side] := usati[side] + 1;
              select left(nome, 1) || '. ' || cognome into nm from public.giocatori where id = ids[o + i];
              select left(nome, 1) || '. ' || cognome into nm_a from public.giocatori where id = ent;
              insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, assist_id, testo, visibile_dal)
                values (p.id, m, 'cambio', club_[side], ent, ids[o + i], '🔁 Entra ' || nm_a || ', esce ' || nm, t0 + make_interval(secs => public.lm_secondi(m)));
              ids[o + i] := ent; nat[o + i] := (select ruolo from public.giocatori where id = ent);
              gen[o + i] := (select g.gen from public.giocatori g where g.id = ent); fi[o + i] := (select fiato from public.giocatori where id = ent);
              mo[o + i] := (select morale from public.giocatori where id = ent);
              if not (voti ? ent::text) then voti := voti || jsonb_build_object(ent::text, 6.0 + (random() - 0.4) * 0.6); end if;
              if not (ent = any(dentro)) then dentro := dentro || ent; end if;
            end if;
          end if;
        end loop;
        if m = 60 and (vice[side]->>'sotto60')::boolean and gol[side] < gol[3 - side] and ment[side] < 2 then
          ment[side] := 2;
          insert into public.eventi (partita_id, minuto, tipo, club_id, testo, visibile_dal)
            values (p.id, m, 'tattica', club_[side], '📣 ' || nomi[side] || ' passa all''attacco', t0 + make_interval(secs => public.lm_secondi(m)));
        end if;
        if m = 80 and (vice[side]->>'sopra80')::boolean and gol[side] > gol[3 - side] and ment[side] > 0 then
          ment[side] := 0;
          insert into public.eventi (partita_id, minuto, tipo, club_id, testo, visibile_dal)
            values (p.id, m, 'tattica', club_[side], '🧱 ' || nomi[side] || ' si chiude in difesa', t0 + make_interval(secs => public.lm_secondi(m)));
        end if;
      end loop;
    end if;
    if m = 46 then
      insert into public.eventi (partita_id, minuto, tipo, testo, visibile_dal)
        values (p.id, 45, 'fischio', 'Fine del primo tempo: ' || gol[1] || '-' || gol[2], t0 + make_interval(secs => public.lm_secondi(45)));
    end if;

    -- ===== forze e possesso (tattica contro tattica, urla) =====
    F := public.lm_forza(gen[1:11], fi[1:11], mo[1:11], nat[1:11], posto[1:11], fuori[1:11], cap[1] = any(ids[1:11]));
    G := public.lm_forza(gen[12:22], fi[12:22], mo[12:22], nat[12:22], posto[12:22], fuori[12:22], cap[2] = any(ids[12:22]));
    F[2] := F[2] * 1.02; F[3] := F[3] * 1.02; F[4] := F[4] * 1.02;
    poss := (F[3] + F[4] * 0.3) / ((F[3] + F[4] * 0.3) + (G[3] + G[4] * 0.3))
      + case pass[1] when 0 then 0.03 when 2 then -0.03 else 0 end - case pass[2] when 0 then 0.03 when 2 then -0.03 else 0 end
      + case when press[1] = 2 and pass[2] <> 2 then 0.03 when press[1] = 0 then -0.02 else 0 end
      - case when press[2] = 2 and pass[1] <> 2 then 0.03 when press[2] = 0 then -0.02 else 0 end;
    for side in 1..2 loop
      if urla[side] is not null and (urla[side]->>'fino')::int >= m and urla[side]->>'t' = 'pressing' then
        poss := poss + case when side = 1 then 0.04 else -0.04 end; end if;
    end loop;
    poss := least(0.8, greatest(0.2, poss));
    side := case when random() < poss then 1 else 2 end;
    if side = 1 then pos_h := pos_h + 1; end if;
    o := (side - 1) * 11;
    ug := case when urla[side] is not null and (urla[side]->>'fino')::int >= m then urla[side]->>'t' end;

    -- ===== falli e cartellini =====
    r := 0.12; if press[side] = 2 then r := 0.15; end if;
    if ug = 'pressing' then r := r * 1.3; elsif ug = 'calma' then r := r * 0.6; end if;
    if random() < r then
      falli[side] := falli[side] + 1;
      if random() < 0.33 then
        i := 2 + floor(random() * 10)::int; sc := ids[o + i];
        if not fuori[o + i] and not (gialli ? sc::text and random() < 0.6) then
          select cognome into nm from public.giocatori where id = sc;
          if gialli ? sc::text or random() < 0.02 then
            fuori[o + i] := true;
            voti := jsonb_set(voti, array[sc::text], to_jsonb((voti->>sc::text)::numeric - 1.5));
            insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal)
              values (p.id, m, 'rosso', club_[side], sc, '🟥 Espulso ' || nm || '!', t0 + make_interval(secs => public.lm_secondi(m)));
          else
            gialli := gialli || jsonb_build_object(sc::text, 1); ammo[side] := ammo[side] + 1;
            voti := jsonb_set(voti, array[sc::text], to_jsonb((voti->>sc::text)::numeric - 0.3));
            insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal)
              values (p.id, m, 'giallo', club_[side], sc, '🟨 Ammonito ' || nm, t0 + make_interval(secs => public.lm_secondi(m)));
          end if;
        end if;
      end if;
      continue;
    end if;

    -- ===== azione pericolosa =====
    if random() > 0.40 then continue; end if;
    if side = 1 then att := F[4] * 0.7 + F[3] * 0.3; def := G[2] * 0.8 + G[3] * 0.2; gk := G[1];
    else att := G[4] * 0.7 + G[3] * 0.3; def := F[2] * 0.8 + F[3] * 0.2; gk := F[1]; end if;
    att := att * case ment[side] when 2 then 1.06 when 0 then 0.94 else 1 end
               * case ug when 'avanti' then 1.08 when 'chiudi' then 0.92 when 'calma' then 0.98 else 1 end;
    def := def * case ment[3 - side] when 0 then 1.06 when 2 then 0.95 else 1 end
               * case when urla[3 - side] is not null and (urla[3 - side]->>'fino')::int >= m then
                   case urla[3 - side]->>'t' when 'chiudi' then 1.08 when 'avanti' then 0.96 else 1 end else 1 end;
    if press[3 - side] = 2 and pass[side] = 0 then att := att * 0.95; end if;
    if random() > least(0.75, greatest(0.25, 0.48 + (att - def) / 50.0)) then continue; end if;
    tiri[side] := tiri[side] + 1;
    select u.gid into sc from unnest(ids[o + 1:o + 11], posto[o + 1:o + 11], fuori[o + 1:o + 11]) u(gid, ro, fu)
      where not u.fu and u.ro <> 'POR'
      order by random() * case public.lm_gruppo(u.ro) when 'ATT' then 5 when 'CEN' then 2.2 else 0.7 end
        * case when marc[3 - side] ? u.gid::text and (marc[3 - side]->>u.gid::text)::bigint = any(ids) then 0.55 else 1 end desc limit 1;
    select cognome into nm from public.giocatori where id = sc;
    r := random();
    if r < 0.45 then
      porta[side] := porta[side] + 1;
      if random() < least(0.6, greatest(0.15, 0.35 + (att - gk) / 70.0)) then
        gol[side] := gol[side] + 1; asst := null; nm_a := null; tipo_gol := null;
        r := random();
        if r < 0.08 and rig[side] = any(ids[o + 1:o + 11]) then sc := rig[side]; tipo_gol := ' su rigore';
        elsif r < 0.13 and pun[side] = any(ids[o + 1:o + 11]) then sc := pun[side]; tipo_gol := ' su punizione';
        end if;
        select cognome into nm from public.giocatori where id = sc;
        if tipo_gol is null and random() < 0.7 then
          if random() < 0.15 and ang[side] = any(ids[o + 1:o + 11]) and ang[side] <> sc then asst := ang[side]; tipo_gol := ' sul calcio d''angolo di ';
          else
            select u.gid into asst from unnest(ids[o + 1:o + 11], posto[o + 1:o + 11], fuori[o + 1:o + 11]) u(gid, ro, fu)
              where u.gid <> sc and not u.fu and u.ro <> 'POR'
              order by random() * case public.lm_gruppo(u.ro) when 'CEN' then 4 when 'ATT' then 2.5 else 1 end desc limit 1;
          end if;
          select cognome into nm_a from public.giocatori where id = asst;
          if asst is not null then voti := jsonb_set(voti, array[asst::text], to_jsonb(coalesce((voti->>asst::text)::numeric, 6) + 0.5)); end if;
        end if;
        voti := jsonb_set(voti, array[sc::text], to_jsonb(coalesce((voti->>sc::text)::numeric, 6) + 1.0));
        tx := (array['GOL! ','GOOOL! ','RETE! '])[1 + floor(random() * 3)::int] || nm ||
          case when nm_a is not null then coalesce(tipo_gol, (array[' su assist di ',' servito da ',' dopo il passaggio di '])[1 + floor(random() * 3)::int]) || nm_a
               else coalesce(tipo_gol, (array[' con un gran tiro',' di testa',' in mischia'])[1 + floor(random() * 3)::int]) end;
        insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, assist_id, testo, visibile_dal)
          values (p.id, m, 'gol', club_[side], sc, asst, tx, t0 + make_interval(secs => public.lm_secondi(m)));
      else
        tx := (array['Parata del portiere su tiro di ','Il portiere respinge la conclusione di ','Che parata! Fermato ','Tiro centrale di '])[1 + floor(random() * 4)::int] || nm;
        if random() < 0.5 then angoli[side] := angoli[side] + 1; end if;
        insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal)
          values (p.id, m, 'occasione', club_[side], sc, tx, t0 + make_interval(secs => public.lm_secondi(m)));
      end if;
    elsif r < 0.53 then
      insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal)
        values (p.id, m, 'occasione', club_[side], sc, '😱 Palo di ' || nm || '!', t0 + make_interval(secs => public.lm_secondi(m)));
    elsif random() < 0.35 then
      angoli[side] := angoli[side] + 1;
      insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal)
        values (p.id, m, 'occasione', club_[side], sc, (array['Tiro fuori di ','Conclusione alta di ','Ci prova ','Sfiora il palo '])[1 + floor(random() * 4)::int] || nm, t0 + make_interval(secs => public.lm_secondi(m)));
    end if;
  end loop;

  insert into public.eventi (partita_id, minuto, tipo, testo, visibile_dal)
    values (p.id, 90, 'fischio', 'Finisce ' || gol[1] || '-' || gol[2], t0 + make_interval(secs => public.lm_secondi(90)));
  -- voti finali di chi ha giocato
  for i in 1..array_length(dentro, 1) loop
    sc := dentro[i];
    side := case when exists (select 1 from public.giocatori where id = sc and club_id = p.casa) then 1 else 2 end;
    v := coalesce((voti->>sc::text)::numeric, 6) + case when gol[side] > gol[3 - side] then 0.3 when gol[side] < gol[3 - side] then -0.3 else 0 end
      + case when public.lm_gruppo((select ruolo from public.giocatori where id = sc)) in ('POR','DIF')
             then case when gol[3 - side] = 0 then 0.5 else -0.15 * gol[3 - side] end else 0 end;
    voti := jsonb_set(voti, array[sc::text], to_jsonb(round(least(10, greatest(4, v)) * 2) / 2));
  end loop;
  insert into public.risultati_segreti as rs values (p.id, gol[1], gol[2],
    jsonb_build_object('possesso', array[round(pos_h * 100 / 90), 100 - round(pos_h * 100 / 90)], 'tiri', tiri, 'in_porta', porta,
      'angoli', angoli, 'falli', falli, 'ammoniti', ammo, 'pressing', array[press[1], press[2]]), voti)
    on conflict (partita_id) do update set gol_casa = excluded.gol_casa, gol_trasferta = excluded.gol_trasferta,
      statistiche = excluded.statistiche, voti = excluded.voti;
end $$;

-- ---------- Inizio della partita: prepara lo stato e calcola tutto ----------
create or replace function public.lm_simula(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; sch jsonb[]; side int; i int; ids bigint[] := '{}'; posto text[] := '{}'; pan bigint[][];
  st jsonb; nat text[] := '{}'; gen int[] := '{}'; fi int[] := '{}'; mo int[] := '{}'; voti jsonb := '{}'; nomi text[];
begin
  select * into p from public.partite where id = p_partita for update;
  if p.stato <> 'programmata' then return; end if;
  sch := array[public.lm_schieramento(p.casa), public.lm_schieramento(p.trasferta)];
  select array_agg(c.nome order by c.id = p.trasferta) into nomi from public.club c where c.id in (p.casa, p.trasferta);
  pan := array[array[0,0,0,0,0,0,0]::bigint[], array[0,0,0,0,0,0,0]::bigint[]];
  for side in 1..2 loop
    insert into public.formazioni (partita_id, club_id, modulo, titolari, ruoli, panchina)
      select p.id, case side when 1 then p.casa else p.trasferta end, sch[side]->>'modulo',
        array(select jsonb_array_elements_text(sch[side]->'titolari')::bigint),
        array(select jsonb_array_elements_text(sch[side]->'ruoli')),
        array(select jsonb_array_elements_text(sch[side]->'panchina')::bigint)
      on conflict do nothing;
    for i in 1..11 loop
      ids := ids || ((sch[side]->'titolari'->>(i - 1))::bigint);
      posto := posto || (sch[side]->'ruoli'->>(i - 1));
    end loop;
    for i in 1..7 loop pan[side][i] := coalesce((sch[side]->'panchina'->>(i - 1))::bigint, 0); end loop;
  end loop;
  for i in 1..22 loop
    nat := nat || (select ruolo from public.giocatori where id = ids[i]);
    gen := gen || (select g.gen from public.giocatori g where g.id = ids[i]);
    fi := fi || (select fiato from public.giocatori where id = ids[i]);
    mo := mo || (select morale from public.giocatori where id = ids[i]);
    voti := voti || jsonb_build_object(ids[i]::text, 6.0 + (random() - 0.4) * 0.8);
  end loop;
  st := jsonb_build_object('ids', ids, 'nat', nat, 'posto', posto, 'gen', gen, 'fi', fi, 'mo', mo,
    'fuori', array[false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false],
    'pan1', pan[1:1][1:7], 'pan2', pan[2:2][1:7], 'usati', array[0,0],
    'ment', array[(sch[1]->>'mentalita')::int, (sch[2]->>'mentalita')::int],
    'pass', array[(sch[1]->>'passaggi')::int, (sch[2]->>'passaggi')::int],
    'press', array[(sch[1]->>'pressing')::int, (sch[2]->>'pressing')::int],
    'vice', jsonb_build_array(sch[1]->'vice', sch[2]->'vice'), 'marc', jsonb_build_array(sch[1]->'marcature', sch[2]->'marcature'),
    'urla', jsonb_build_array(null, null),
    'cap', jsonb_build_array(sch[1]->'capitano', sch[2]->'capitano'), 'rig', jsonb_build_array(sch[1]->'rigorista', sch[2]->'rigorista'),
    'pun', jsonb_build_array(sch[1]->'punizioni', sch[2]->'punizioni'), 'ang', jsonb_build_array(sch[1]->'angoli', sch[2]->'angoli'),
    'nomi', nomi, 'moduli', array[sch[1]->>'modulo', sch[2]->>'modulo'],
    'gol', array[0,0], 'tiri', array[0,0], 'porta', array[0,0], 'angoli', array[0,0], 'falli', array[0,0], 'ammo', array[0,0],
    'pos_h', 0, 'voti', voti, 'gialli', '{}'::jsonb, 'dentro', ids);
  -- jsonb_build_object trasforma gli array 2D in liste di liste: li appiattisco
  st := st || jsonb_build_object('pan1', st->'pan1'->0, 'pan2', st->'pan2'->0);
  insert into public.eventi (partita_id, minuto, tipo, testo, visibile_dal) values (p.id, 0, 'fischio', 'Fischio d''inizio!', p.inizio);
  perform public.lm_avanza(p.id, st, 1);
  update public.partite set stato = 'in_corso', fine = coalesce(fine, inizio + interval '12 minutes') where id = p.id;
end $$;

-- ---------- I comandi del manager durante la partita ----------
create or replace function public.lm_comando(p_partita bigint, p_tipo text, p_dati jsonb default '{}') returns text
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); p public.partite; mio int; side int; o int; mn numeric; k int; st jsonb; s_ jsonb;
  ids bigint[]; pan bigint[]; i int; j int; esce bigint; entra bigint; n_pause int; nm text; nm_a text; posto text[]; ru text[];
  testo text; adesso timestamptz := now();
begin
  select * into p from public.partite where id = p_partita for update;
  if p.id is null then raise exception 'Partita non trovata'; end if;
  select id into mio from public.club where manager_id = uid and id in (p.casa, p.trasferta);
  if mio is null then raise exception 'Non è una partita del tuo club'; end if;
  if p.stato <> 'in_corso' then raise exception 'La partita non è in corso'; end if;
  side := case when mio = p.casa then 1 else 2 end; o := (side - 1) * 11;
  mn := public.lm_minuto_ora(p);
  if mn < 0 or mn >= 89 then raise exception 'Troppo tardi: la partita sta finendo'; end if;

  -- la pausa: tutto quello che deve ancora succedere slitta di 90 secondi
  if p_tipo = 'pausa' then
    select count(*) into n_pause from jsonb_array_elements(p.pause) x where (x->>'club')::int = mio;
    if n_pause >= 3 then raise exception 'Hai già usato le 3 pause'; end if;
    if exists (select 1 from jsonb_array_elements(p.pause) x where adesso < (x->>'da')::timestamptz + make_interval(secs => (x->>'sec')::int)) then
      raise exception 'C''è già una pausa in corso'; end if;
    update public.eventi set visibile_dal = visibile_dal + interval '90 seconds' where partita_id = p.id and visibile_dal > adesso;
    update public.partite set pause = pause || jsonb_build_array(jsonb_build_object('da', adesso, 'sec', 90, 'club', mio)),
      ritardo = ritardo + 90, fine = fine + interval '90 seconds' where id = p.id;
    select nome into nm from public.club where id = mio;
    insert into public.eventi (partita_id, minuto, tipo, club_id, testo, visibile_dal)
      values (p.id, floor(mn)::int, 'pausa', mio, '⏸ Pausa chiesta da ' || nm || ' (90 secondi)', adesso);
    return 'Pausa di 90 secondi';
  end if;

  -- gli altri comandi valgono dal minuto successivo: riprendo lo stato e ricalcolo
  k := case when mn = 45.5 then 46 else floor(mn)::int + 1 end;
  select s into st from public.partite_stato where partita_id = p.id and minuto = k;
  if st is null then raise exception 'Stato della partita non disponibile'; end if;
  ids := array(select jsonb_array_elements_text(st->'ids')::bigint);
  posto := array(select jsonb_array_elements_text(st->'posto'));

  if p_tipo = 'cambio' then
    esce := (p_dati->>'esce')::bigint; entra := (p_dati->>'entra')::bigint;
    if (st->'usati'->>(side - 1))::int >= 5 then raise exception 'Hai finito i 5 cambi'; end if;
    i := array_position(ids[o + 1:o + 11], esce);
    if i is null then raise exception 'Questo giocatore non è in campo'; end if;
    if (st->'fuori'->>(o + i - 1))::boolean then raise exception 'Un espulso non si può sostituire'; end if;
    pan := array(select jsonb_array_elements_text(st->(case when side = 1 then 'pan1' else 'pan2' end))::bigint);
    j := array_position(pan, entra);
    if j is null then raise exception 'Questo giocatore non è in panchina'; end if;
    pan[j] := 0; ids[o + i] := entra;
    st := st || jsonb_build_object('ids', ids, case when side = 1 then 'pan1' else 'pan2' end, pan,
      'nat', (select jsonb_agg(case when n = o + i then to_jsonb((select ruolo from public.giocatori where id = entra)) else x end order by n) from jsonb_array_elements(st->'nat') with ordinality a(x, n)),
      'gen', (select jsonb_agg(case when n = o + i then to_jsonb((select gen from public.giocatori where id = entra)) else x end order by n) from jsonb_array_elements(st->'gen') with ordinality a(x, n)),
      'fi', (select jsonb_agg(case when n = o + i then to_jsonb((select fiato from public.giocatori where id = entra)) else x end order by n) from jsonb_array_elements(st->'fi') with ordinality a(x, n)),
      'mo', (select jsonb_agg(case when n = o + i then to_jsonb((select morale from public.giocatori where id = entra)) else x end order by n) from jsonb_array_elements(st->'mo') with ordinality a(x, n)),
      'usati', jsonb_set(st->'usati', array[(side - 1)::text], to_jsonb((st->'usati'->>(side - 1))::int + 1)),
      'voti', (st->'voti') || jsonb_build_object(entra::text, 6.0),
      'dentro', (st->'dentro') || to_jsonb(entra));
    select left(nome, 1) || '. ' || cognome into nm from public.giocatori where id = esce;
    select left(nome, 1) || '. ' || cognome into nm_a from public.giocatori where id = entra;
    delete from public.eventi where partita_id = p.id and minuto >= k and visibile_dal > adesso;
    insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, assist_id, testo, visibile_dal)
      values (p.id, k - 1, 'cambio', mio, entra, esce, '🔁 Entra ' || nm_a || ', esce ' || nm, adesso);
    testo := 'Cambio fatto';
  elsif p_tipo = 'modulo' then
    ru := public.lm_ruoli_modulo(p_dati->>'modulo');
    if ru is null then raise exception 'Modulo non valido'; end if;
    for i in 1..11 loop posto[o + i] := ru[i]; end loop;
    st := st || jsonb_build_object('posto', posto, 'moduli', jsonb_set(st->'moduli', array[(side - 1)::text], to_jsonb(p_dati->>'modulo')));
    delete from public.eventi where partita_id = p.id and minuto >= k and visibile_dal > adesso;
    insert into public.eventi (partita_id, minuto, tipo, club_id, testo, visibile_dal)
      values (p.id, k - 1, 'tattica', mio, '📐 ' || (st->'nomi'->>(side - 1)) || ' passa al ' || (p_dati->>'modulo'), adesso);
    testo := 'Modulo cambiato';
  elsif p_tipo = 'tattica' then
    if coalesce((p_dati->>'mentalita')::int, 1) not between 0 and 2 or coalesce((p_dati->>'passaggi')::int, 1) not between 0 and 2
       or coalesce((p_dati->>'pressing')::int, 1) not between 0 and 2 then raise exception 'Tattica non valida'; end if;
    st := st || jsonb_build_object(
      'ment', jsonb_set(st->'ment', array[(side - 1)::text], to_jsonb(coalesce((p_dati->>'mentalita')::int, (st->'ment'->>(side - 1))::int))),
      'pass', jsonb_set(st->'pass', array[(side - 1)::text], to_jsonb(coalesce((p_dati->>'passaggi')::int, (st->'pass'->>(side - 1))::int))),
      'press', jsonb_set(st->'press', array[(side - 1)::text], to_jsonb(coalesce((p_dati->>'pressing')::int, (st->'press'->>(side - 1))::int))));
    delete from public.eventi where partita_id = p.id and minuto >= k and visibile_dal > adesso;
    insert into public.eventi (partita_id, minuto, tipo, club_id, testo, visibile_dal)
      values (p.id, k - 1, 'tattica', mio, '🧠 ' || (st->'nomi'->>(side - 1)) || ' cambia tattica', adesso);
    testo := 'Tattica cambiata';
  elsif p_tipo = 'urla' then
    if p_dati->>'t' not in ('avanti','calma','pressing','chiudi') then raise exception 'Urlo non valido'; end if;
    if st->'urla'->(side - 1) is not null and jsonb_typeof(st->'urla'->(side - 1)) = 'object' and (st->'urla'->(side - 1)->>'fino')::int >= k then
      raise exception 'Aspetta che finisca l''effetto dell''urlo di prima'; end if;
    st := st || jsonb_build_object('urla', jsonb_set(st->'urla', array[(side - 1)::text], jsonb_build_object('t', p_dati->>'t', 'fino', k + 4)));
    delete from public.eventi where partita_id = p.id and minuto >= k and visibile_dal > adesso;
    insert into public.eventi (partita_id, minuto, tipo, club_id, testo, visibile_dal)
      values (p.id, k - 1, 'urlo', mio, case p_dati->>'t' when 'avanti' then '📣 Avanti tutti!' when 'calma' then '🧘 Calma, palla a terra' when 'pressing' then '🔥 Pressing!' else '🛡️ Chiudiamoci' end
        || ' (' || (st->'nomi'->>(side - 1)) || ')', adesso);
    testo := 'Urlo dato';
  else
    raise exception 'Comando sconosciuto';
  end if;

  delete from public.partite_stato where partita_id = p.id and minuto >= k;
  perform public.lm_avanza(p.id, st, k);
  -- gli eventi nuovi tengono conto del tempo già passato in pausa e della pausa in corso
  return testo;
end $$;

-- la sveglia chiude le partite alla fine vera (le pause allungano la partita)
create or replace function public.lm_tick() returns text
language plpgsql volatile security definer set search_path = public as $$
declare r record; a int := 0; c int := 0;
begin
  for r in select id from public.partite where stato = 'programmata' and inizio <= now() + interval '1 minute' order by inizio limit 1000 loop
    perform public.lm_simula(r.id); a := a + 1;
  end loop;
  for r in select id from public.partite where stato = 'in_corso' and coalesce(fine, inizio + interval '12 minutes') <= now() order by inizio limit 2000 loop
    perform public.lm_chiudi(r.id); c := c + 1;
  end loop;
  delete from public.partite_stato where partita_id in (select id from public.partite where stato = 'finita' and fine < now() - interval '1 hour');
  return a || ' calcolate, ' || c || ' chiuse';
end $$;

revoke all on function public.lm_avanza(bigint, jsonb, int) from public, anon, authenticated;
revoke all on function public.lm_simula(bigint) from public, anon, authenticated;
revoke all on function public.lm_tick() from public, anon, authenticated;
revoke all on function public.lm_comando(bigint, text, jsonb) from public, anon;
grant execute on function public.lm_comando(bigint, text, jsonb) to authenticated;
grant execute on function public.lm_minuto_ora(public.partite) to anon, authenticated;

select 'Diretta pronta' as esito;
