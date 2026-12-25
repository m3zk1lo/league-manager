-- ============================================================
-- La Scalata · Passo 7: le abilità speciali in partita
-- Tiro da fuori, Regista, Muro, Velocista, Torre, Rigorista.
-- Valgono solo per chi è in campo; sotto il 40% di fiato valgono la metà.
-- ============================================================

-- livello di un'abilità per un giocatore (metà sotto il 40% di fiato)
create or replace function public.lm_ablv(ab jsonb, gid bigint, k text, f int) returns numeric
language sql immutable as $$
  select coalesce((ab->(gid::text)->>k)::numeric, 0) * case when coalesce(f, 100) < 40 then 0.5 else 1 end $$;

-- etichetta per l'evento: {abilita, abl}
create or replace function public.lm_abtag(ab jsonb, gid bigint, k text) returns jsonb
language sql immutable as $$
  select jsonb_build_object('abilita', k, 'abl', coalesce((ab->(gid::text)->>k)::int, 1)) $$;

-- in una squadra: [livello migliore, id del migliore, somma dei 2 migliori]
create or replace function public.lm_ab_top(ab jsonb, ids bigint[], fi int[], fu boolean[], k text) returns numeric[]
language plpgsql immutable as $$
declare r numeric[] := array[0, 0, 0]; i int; l numeric; s numeric[] := '{}'; t numeric;
begin
  for i in 1..coalesce(array_length(ids, 1), 0) loop
    continue when fu[i];
    l := public.lm_ablv(ab, ids[i], k, fi[i]);
    continue when l <= 0;
    if l > r[1] then r[1] := l; r[2] := ids[i]; end if;
    s := s || l;
  end loop;
  select coalesce(sum(x), 0) into t from (select x from unnest(s) x order by x desc limit 2) z;
  r[3] := t;
  return r;
end $$;

-- il motore della partita con le abilità
create or replace function public.lm_avanza(p_partita bigint, st jsonb, dal int) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; side int; o int; i int; m int; bj int; best int;
  ids bigint[]; nat text[]; posto text[]; gen int[]; fi int[]; mo int[]; fuori boolean[]; pan1 bigint[]; pan2 bigint[];
  usati int[]; ment int[]; pass int[]; press int[]; vice jsonb[]; marc jsonb[]; urla jsonb[];
  cap bigint[]; rig bigint[]; pun bigint[]; ang bigint[]; club_ int[]; nomi text[]; moduli text[];
  gol int[]; tiri int[]; porta int[]; angoli int[]; falli int[]; ammo int[]; pos_h numeric; voti jsonb; gialli jsonb; dentro bigint[];
  F numeric[]; G numeric[]; poss numeric; att numeric; def numeric; gk numeric; r numeric; v numeric;
  sc bigint; asst bigint; nm text; nm_a text; tx text; ent bigint; tipo_gol text; t0 timestamptz; umano boolean; ug text;
  esu text[]; come text; vd jsonb; cm int; vt int; kk int; ts timestamptz; es text; affi numeric[];
  ab jsonb; lv numeric; lv2 numeric; abk text; q numeric[]; reg numeric[] := array[0,0]; regid bigint[] := array[0,0];
  muro numeric[] := array[0,0]; murid bigint[] := array[0,0]; vel numeric[] := array[0,0]; velid bigint[] := array[0,0]; tor numeric[] := array[0,0]; torid bigint[] := array[0,0];
begin
  select * into p from public.partite where id = p_partita;
  t0 := p.inizio + make_interval(secs => p.ritardo);
  umano := exists (select 1 from public.club c where c.id in (p.casa, p.trasferta) and c.manager_id is not null);
  esu := array[coalesce((select c.esultanza from public.club c where c.id = p.casa and c.manager_id is not null), 'auto'),
               coalesce((select c.esultanza from public.club c where c.id = p.trasferta and c.manager_id is not null), 'auto')];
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
  -- abilità di tutti i giocatori dei due club
  ab := (select coalesce(jsonb_object_agg(g.id::text, g.abilita), '{}'::jsonb) from public.giocatori g
    where g.club_id in (p.casa, p.trasferta) and g.abilita <> '{}'::jsonb);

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
    -- affiatamento: da -4% (0) a +4% (100); 50 = normale
    if affi is null then
      affi := array[(select 0.96 + 0.0008 * affiatamento from public.club where id = p.casa), (select 0.96 + 0.0008 * affiatamento from public.club where id = p.trasferta)];
    end if;
    F := array(select x * affi[1] from unnest(F) with ordinality u(x, n) order by n);
    G := array(select x * affi[2] from unnest(G) with ordinality u(x, n) order by n);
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
    -- abilità in campo in questo minuto
    if ab <> '{}'::jsonb then
      for kk in 1..2 loop
        i := (kk - 1) * 11;
        q := public.lm_ab_top(ab, ids[i + 1:i + 11], fi[i + 1:i + 11], fuori[i + 1:i + 11], 'regista'); reg[kk] := q[1]; regid[kk] := q[2];
        q := public.lm_ab_top(ab, ids[i + 1:i + 11], fi[i + 1:i + 11], fuori[i + 1:i + 11], 'muro'); muro[kk] := q[3]; murid[kk] := q[2];
        q := public.lm_ab_top(ab, ids[i + 1:i + 11], fi[i + 1:i + 11], fuori[i + 1:i + 11], 'velocista'); vel[kk] := q[1]; velid[kk] := q[2];
        q := public.lm_ab_top(ab, ids[i + 1:i + 11], fi[i + 1:i + 11], fuori[i + 1:i + 11], 'torre'); tor[kk] := q[1]; torid[kk] := q[2];
      end loop;
    end if;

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
      -- punizione dal limite o rigore per chi ha subito il fallo
      vt := 3 - side; kk := (vt - 1) * 11; ts := t0 + make_interval(secs => public.lm_secondi(m));
      if random() < 0.08 then
        sc := case when pun[vt] = any(ids[kk + 1:kk + 11]) then pun[vt] else public.lm_pick_att(ids[kk + 1:kk + 11], posto[kk + 1:kk + 11], fuori[kk + 1:kk + 11]) end;
        select cognome into nm from public.giocatori where id = sc; tiri[vt] := tiri[vt] + 1;
        if random() < 0.13 then
          gol[vt] := gol[vt] + 1; porta[vt] := porta[vt] + 1;
          voti := jsonb_set(voti, array[sc::text], to_jsonb(coalesce((voti->>sc::text)::numeric, 6) + 1.0));
          insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
            values (p.id, m, 'gol', club_[vt], sc, 'GOL! ' || nm || ' su punizione: palla sopra la barriera!', ts,
              jsonb_build_object('come', 'punizione', 'esultanza', public.lm_esu(esu[vt]), 'var', jsonb_build_object('tipo', 'check')));
        else
          r := random(); if r < 0.4 then porta[vt] := porta[vt] + 1; end if;
          insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
            values (p.id, m, 'occasione', club_[vt], sc, case when r < 0.4 then 'Punizione di ' || nm || ': para il portiere!' when r < 0.7 then 'Punizione di ' || nm || ': colpisce la barriera' else 'Punizione di ' || nm || ': alta sopra la traversa' end, ts,
              jsonb_build_object('come', 'punizione', 'esito', case when r < 0.4 then 'parata' when r < 0.7 then 'barriera' else 'alto' end, 'parata', case when random() < 0.5 then 'angolo' else 'presa' end));
        end if;
      elsif random() < 0.027 then
        sc := case when rig[vt] = any(ids[kk + 1:kk + 11]) then rig[vt] else public.lm_pick_att(ids[kk + 1:kk + 11], posto[kk + 1:kk + 11], fuori[kk + 1:kk + 11]) end;
        lv := 0;
        if ab <> '{}'::jsonb then
          q := public.lm_ab_top(ab, ids[kk + 1:kk + 11], fi[kk + 1:kk + 11], fuori[kk + 1:kk + 11], 'rigorista');
          if q[1] > 0 then sc := q[2]::bigint; lv := q[1]; end if;
        end if;
        select cognome into nm from public.giocatori where id = sc;
        r := random(); vd := null;
        if r < 0.15 then
          insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
            values (p.id, m, 'var', club_[vt], sc, '❌ Rigore revocato dopo il VAR: il contatto non c''era', ts, jsonb_build_object('tipo', 'rigore', 'esito', 'revocato'));
        else
          if r < 0.3 then vd := jsonb_build_object('tipo', 'rigore', 'esito', 'confermato');
          elsif r < 0.42 then vd := jsonb_build_object('tipo', 'rigore_mancato', 'esito', 'concesso');
          elsif r < 0.5 then vd := jsonb_build_object('tipo', 'mano_area', 'esito', 'concesso');
          else vd := jsonb_build_object('tipo', 'check'); end if;
          tiri[vt] := tiri[vt] + 1; r := random();
          if r < (0.76 + case when lv > 0 then 0.01 + 0.04 * lv else 0 end) then
            gol[vt] := gol[vt] + 1; porta[vt] := porta[vt] + 1;
            voti := jsonb_set(voti, array[sc::text], to_jsonb(coalesce((voti->>sc::text)::numeric, 6) + 0.8));
            insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
              values (p.id, m, 'gol', club_[vt], sc, case when lv > 0 then '⚽ GOL! ' || nm || ' su rigore, il rigorista non sbaglia' else 'GOL! ' || nm || ' su rigore' end, ts,
                jsonb_build_object('come', 'rigore', 'esultanza', public.lm_esu(esu[vt]), 'var', vd) || case when lv > 0 then public.lm_abtag(ab, sc, 'rigorista') else '{}'::jsonb end);
          else
            if r < 0.93 then porta[vt] := porta[vt] + 1; end if;
            insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
              values (p.id, m, 'occasione', club_[vt], sc, case when r < 0.93 then 'Rigore parato! ' || nm || ' si fa ipnotizzare' else 'Rigore fuori! Sbaglia ' || nm end, ts,
                jsonb_build_object('come', 'rigore', 'esito', case when r < 0.93 then 'parata' else 'fuori' end, 'parata', case when random() < 0.5 then 'presa' else 'respinta' end, 'var', vd)
                  || case when lv > 0 then public.lm_abtag(ab, sc, 'rigorista') else '{}'::jsonb end);
          end if;
        end if;
      end if;
      continue;
    end if;

    -- ===== azione pericolosa =====
    if random() > 0.40 * (1 + 0.02 * reg[side]) then continue; end if;
    if side = 1 then att := F[4] * 0.7 + F[3] * 0.3; def := G[2] * 0.8 + G[3] * 0.2; gk := G[1];
    else att := G[4] * 0.7 + G[3] * 0.3; def := F[2] * 0.8 + F[3] * 0.2; gk := F[1]; end if;
    att := att * case ment[side] when 2 then 1.06 when 0 then 0.94 else 1 end
               * case ug when 'avanti' then 1.08 when 'chiudi' then 0.92 when 'calma' then 0.98 else 1 end;
    def := def * case ment[3 - side] when 0 then 1.06 when 2 then 0.95 else 1 end
               * case when urla[3 - side] is not null and (urla[3 - side]->>'fino')::int >= m then
                   case urla[3 - side]->>'t' when 'chiudi' then 1.08 when 'avanti' then 0.96 else 1 end else 1 end;
    if press[3 - side] = 2 and pass[side] = 0 then att := att * 0.95; end if;
    if random() > least(0.75, greatest(0.25, 0.48 + (att - def) / 50.0)) * (1 - 0.03 * muro[3 - side]) then
      ts := t0 + make_interval(secs => public.lm_secondi(m));
      -- velocista: contropiede di chi difendeva
      vt := 3 - side;
      if vel[vt] > 0 and random() < 0.01 + 0.03 * vel[vt] then
        sc := velid[vt]; select cognome into nm from public.giocatori where id = sc;
        tiri[vt] := tiri[vt] + 1; r := random();
        if r < 0.22 then
          gol[vt] := gol[vt] + 1; porta[vt] := porta[vt] + 1;
          voti := jsonb_set(voti, array[sc::text], to_jsonb(coalesce((voti->>sc::text)::numeric, 6) + 1.0));
          insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
            values (p.id, m, 'gol', club_[vt], sc, '⚡ Contropiede di ' || nm || '… GOL!', ts,
              jsonb_build_object('come', 'tiro', 'esultanza', public.lm_esu(esu[vt])) || public.lm_abtag(ab, sc, 'velocista'));
        elsif r < 0.55 then
          porta[vt] := porta[vt] + 1;
          insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
            values (p.id, m, 'occasione', club_[vt], sc, '⚡ Contropiede di ' || nm || ': para il portiere', ts,
              jsonb_build_object('esito', 'parata', 'parata', 'presa') || public.lm_abtag(ab, sc, 'velocista'));
        else
          insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
            values (p.id, m, 'abilita', club_[vt], sc, '⚡ Contropiede di ' || nm || ': tiro fuori', ts, public.lm_abtag(ab, sc, 'velocista'));
        end if;
        continue;
      end if;
      -- muro: a volte si vede
      if muro[vt] > 0 and random() < 0.12 then
        select cognome into nm from public.giocatori where id = murid[vt];
        insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
          values (p.id, m, 'abilita', club_[vt], murid[vt], '🧱 Muro di ' || nm || ': azione fermata', ts, public.lm_abtag(ab, murid[vt], 'muro'));
        continue;
      end if;
      if random() < 0.2 then
        sc := public.lm_pick_att(ids[o + 1:o + 11], posto[o + 1:o + 11], fuori[o + 1:o + 11]);
        select cognome into nm from public.giocatori where id = sc;
        insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
          values (p.id, m, 'fuorigioco', club_[side], sc, '🚩 Fuorigioco di ' || nm, t0 + make_interval(secs => public.lm_secondi(m)), '{}');
      end if;
      continue;
    end if;
    tiri[side] := tiri[side] + 1;
    select u.gid into sc from unnest(ids[o + 1:o + 11], posto[o + 1:o + 11], fuori[o + 1:o + 11]) u(gid, ro, fu)
      where not u.fu and u.ro <> 'POR'
      order by random() * case public.lm_gruppo(u.ro) when 'ATT' then 5 when 'CEN' then 2.2 else 0.7 end
        * (1 + 0.15 * public.lm_ablv(ab, u.gid, 'tiro_fuori', 100) + 0.15 * public.lm_ablv(ab, u.gid, 'torre', 100))
        * case when marc[3 - side] ? u.gid::text and (marc[3 - side]->>u.gid::text)::bigint = any(ids) then 0.55 else 1 end desc limit 1;
    select cognome into nm from public.giocatori where id = sc;
    i := array_position(ids, sc);
    lv := public.lm_ablv(ab, sc, 'tiro_fuori', fi[i]); lv2 := public.lm_ablv(ab, sc, 'torre', fi[i]);
    r := random();
    if r < 0.45 then
      porta[side] := porta[side] + 1;
      if (random() < least(0.58, greatest(0.14, 0.33 + (att - gk) / 70.0))
           * (1 + case when lv > 0 then 0.01 + 0.07 * lv else 0 end + case when lv2 > 0 then (0.02 + 0.08 * lv2) * 0.6 else 0 end)) then
        asst := null; nm_a := null; tipo_gol := null; come := 'tiro'; vd := null;
        if random() < 0.7 then
          if random() < 0.15 and ang[side] = any(ids[o + 1:o + 11]) and ang[side] <> sc then asst := ang[side]; tipo_gol := ' sul calcio d''angolo di '; come := 'angolo';
          else
            select u.gid into asst from unnest(ids[o + 1:o + 11], posto[o + 1:o + 11], fuori[o + 1:o + 11]) u(gid, ro, fu)
              where u.gid <> sc and not u.fu and u.ro <> 'POR'
              order by random() * case public.lm_gruppo(u.ro) when 'CEN' then 4 when 'ATT' then 2.5 else 1 end
                * (1 + 0.5 * public.lm_ablv(ab, u.gid, 'regista', 100)) desc limit 1;
          end if;
          select cognome into nm_a from public.giocatori where id = asst;
        else
          kk := 1 + floor(random() * 3)::int; come := (array['tiro','testa','mischia'])[kk];
        end if;
        -- abilità del gol
        abk := null;
        if lv2 > 0 and (lv = 0 or random() < 0.5) then
          if random() < 0.6 then abk := 'torre'; if come <> 'angolo' then come := 'testa'; end if; end if;
        elsif lv > 0 then
          if random() < 0.5 then abk := 'tiro_fuori'; come := 'tiro'; asst := null; nm_a := null; tipo_gol := null; end if;
        end if;
        if abk is null and asst is not null and asst = regid[side] and reg[side] > 0 then abk := 'regista'; end if;
        -- torre in difesa: respinge i colpi di testa
        if come in ('testa', 'angolo') and tor[3 - side] > 0 and random() < 0.05 * tor[3 - side] then
          select cognome into nm_a from public.giocatori where id = torid[3 - side];
          insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
            values (p.id, m, 'abilita', club_[3 - side], torid[3 - side], '🗼 ' || nm_a || ' respinge di testa il colpo di ' || nm, t0 + make_interval(secs => public.lm_secondi(m)),
              public.lm_abtag(ab, torid[3 - side], 'torre'));
          continue;
        end if;
        -- VAR sul gol: fuorigioco sul filo o tocco di mano
        r := random(); ts := t0 + make_interval(secs => public.lm_secondi(m));
        if r < 0.10 and come <> 'angolo' then
          cm := 3 + floor(random() * 70)::int;
          if random() < 0.5 then
            insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, assist_id, testo, visibile_dal, dati)
              values (p.id, m, 'var', club_[side], sc, asst, '❌ Gol di ' || nm || ' annullato dal VAR: fuorigioco di ' || cm || ' cm', ts,
                jsonb_build_object('tipo', 'fuorigioco', 'esito', 'annullato', 'cm', cm, 'esultanza', public.lm_esu(esu[side])));
            continue;
          end if;
          vd := jsonb_build_object('tipo', 'fuorigioco', 'esito', 'valido', 'cm', cm);
        elsif r < 0.13 then
          if random() < 0.5 then
            insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, assist_id, testo, visibile_dal, dati)
              values (p.id, m, 'var', club_[side], sc, asst, '❌ Gol di ' || nm || ' annullato dal VAR: tocco di mano', ts,
                jsonb_build_object('tipo', 'mano_gol', 'esito', 'annullato', 'esultanza', public.lm_esu(esu[side])));
            continue;
          end if;
          vd := jsonb_build_object('tipo', 'mano_gol', 'esito', 'valido');
        elsif r < 0.55 then vd := jsonb_build_object('tipo', 'check');
        end if;
        gol[side] := gol[side] + 1;
        if asst is not null then voti := jsonb_set(voti, array[asst::text], to_jsonb(coalesce((voti->>asst::text)::numeric, 6) + 0.5)); end if;
        voti := jsonb_set(voti, array[sc::text], to_jsonb(coalesce((voti->>sc::text)::numeric, 6) + 1.0));
        tx := (array['GOL! ','GOOOL! ','RETE! '])[1 + floor(random() * 3)::int] || nm ||
          case when nm_a is not null then coalesce(tipo_gol, (array[' su assist di ',' servito da ',' dopo il passaggio di '])[1 + floor(random() * 3)::int]) || nm_a
               else (array[' con un gran tiro',' di testa',' in mischia'])[kk] end;
        if abk = 'tiro_fuori' then tx := '💥 GOL! ' || nm || ' con un tiro da fuori area';
        elsif abk = 'torre' then tx := '🗼 GOL! ' || nm || ' di testa' || case when come = 'angolo' then ' sul calcio d''angolo di ' || nm_a when nm_a is not null then ' su cross di ' || nm_a else '' end;
        elsif abk = 'regista' then tx := '🎯 GOL! ' || nm || ' servito dal regista ' || nm_a;
        end if;
        insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, assist_id, testo, visibile_dal, dati)
          values (p.id, m, 'gol', club_[side], sc, asst, tx, ts, jsonb_build_object('come', come, 'esultanza', public.lm_esu(esu[side]), 'var', vd)
            || case when abk is not null then public.lm_abtag(ab, case when abk = 'regista' then asst else sc end, abk) else '{}'::jsonb end);
      else
        tx := (array['Parata del portiere su tiro di ','Il portiere respinge la conclusione di ','Che parata! Fermato ','Tiro centrale di '])[1 + floor(random() * 4)::int] || nm;
        r := random(); es := case when r < 0.45 then 'presa' when r < 0.8 then 'angolo' else 'respinta' end;
        if es = 'angolo' then angoli[side] := angoli[side] + 1; end if;
        insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
          values (p.id, m, 'occasione', club_[side], sc, tx || case es when 'angolo' then ': in calcio d''angolo' when 'respinta' then ': respinta' else '' end,
            t0 + make_interval(secs => public.lm_secondi(m)), jsonb_build_object('esito', 'parata', 'parata', es));
      end if;
    elsif r < 0.53 then
      insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
        values (p.id, m, 'occasione', club_[side], sc, '😱 Palo di ' || nm || '!', t0 + make_interval(secs => public.lm_secondi(m)), jsonb_build_object('esito', 'palo'));
    elsif random() < 0.35 then
      angoli[side] := angoli[side] + 1;
      kk := 1 + floor(random() * 4)::int;
      insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
        values (p.id, m, 'occasione', club_[side], sc, (array['Tiro fuori di ','Conclusione alta di ','Ci prova ','Sfiora il palo '])[kk] || nm, t0 + make_interval(secs => public.lm_secondi(m)),
          jsonb_build_object('esito', case kk when 2 then 'alto' else 'fuori' end));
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

-- rigori dopo la partita: il rigorista tira il primo, e lo segna più spesso
create or replace function public.lm_rigori(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; a int := 0; b int := 0; i int := 0; pa numeric; pb numeric; ga int; gb int; fin timestamptz; ra numeric; rb numeric;
begin
  select * into p from public.partite where id = p_partita;
  pa := 0.74 + (public.lm_forza(p.casa) - public.lm_forza(p.trasferta)) / 400.0;
  pb := 0.74 - (public.lm_forza(p.casa) - public.lm_forza(p.trasferta)) / 400.0;
  select coalesce(max((abilita->>'rigorista')::numeric * case when fiato < 40 then 0.5 else 1 end), 0) into ra from public.giocatori where club_id = p.casa and public.lm_disponibile(infortunio_fino);
  select coalesce(max((abilita->>'rigorista')::numeric * case when fiato < 40 then 0.5 else 1 end), 0) into rb from public.giocatori where club_id = p.trasferta and public.lm_disponibile(infortunio_fino);
  loop
    i := i + 1;
    ga := (random() < pa + case when i = 1 and ra > 0 then 0.01 + 0.04 * ra else 0 end)::int;
    gb := (random() < pb + case when i = 1 and rb > 0 then 0.01 + 0.04 * rb else 0 end)::int;
    a := a + ga; b := b + gb;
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

-- catalogo con quello che fanno davvero
create or replace function public.lm_abilita() returns jsonb language sql immutable as $$
  select '[{"id":"tiro_fuori","nome":"Tiro da fuori","icona":"💥","cosa":"segna di più quando tira da lontano (+8/15/22%)"},
    {"id":"regista","nome":"Regista","icona":"🎯","cosa":"più azioni per la squadra (+2/4/6%) e più assist"},
    {"id":"muro","nome":"Muro","icona":"🧱","cosa":"meno azioni avversarie (−3/6/9%, max 2 muri)"},
    {"id":"velocista","nome":"Velocista","icona":"⚡","cosa":"contropiede quando gli avversari perdono palla (4/7/10%)"},
    {"id":"torre","nome":"Torre","icona":"🗼","cosa":"più gol di testa (+10/18/26%), meno gol di testa subiti"},
    {"id":"rigorista","nome":"Rigorista","icona":"⚽","cosa":"tira i rigori e li segna di più (+5/9/13%)"}]'::jsonb $$;

revoke all on function public.lm_ablv(jsonb, bigint, text, int) from public, anon, authenticated;
revoke all on function public.lm_abtag(jsonb, bigint, text) from public, anon, authenticated;
revoke all on function public.lm_ab_top(jsonb, bigint[], int[], boolean[], text) from public, anon, authenticated;
revoke all on function public.lm_avanza(bigint, jsonb, int) from public, anon, authenticated;
revoke all on function public.lm_rigori(bigint) from public, anon, authenticated;

-- spostare i punti da un'abilità a un'altra: 10 Talenti (stile Pro Club)
create or replace function public.lm_sposta_abilita(p_giocatore bigint, p_da text, p_a text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); g public.giocatori; me public.manager; lda int; lta int; tot int; lv int; resto int; avanzo int := 0;
  cum int[] := array[0, 5, 15, 30];
begin
  if p_da = p_a then raise exception 'Scegli un''altra abilità'; end if;
  if not exists (select 1 from jsonb_array_elements(public.lm_abilita()) x where x->>'id' = p_a)
     or not exists (select 1 from jsonb_array_elements(public.lm_abilita()) x where x->>'id' = p_da) then raise exception 'Abilità sconosciuta'; end if;
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and cid in (p.casa, p.trasferta)) then
    raise exception 'Durante la partita non si cambiano le abilità'; end if;
  select * into g from public.giocatori where id = p_giocatore and club_id = cid for update;
  if g.id is null then raise exception 'Giocatore non trovato'; end if;
  lda := coalesce((g.abilita->>p_da)::int, 0); lta := coalesce((g.abilita->>p_a)::int, 0);
  tot := cum[lda + 1] + coalesce((g.abilita_punti->>p_da)::int, 0);
  if tot = 0 then raise exception 'In questa abilità non ci sono punti'; end if;
  select * into me from public.manager where id = auth.uid() for update;
  if me.talenti < 10 then raise exception 'Servono 10 Talenti'; end if;
  tot := tot + cum[lta + 1] + coalesce((g.abilita_punti->>p_a)::int, 0);
  lv := case when tot >= 30 then 3 when tot >= 15 then 2 when tot >= 5 then 1 else 0 end;
  resto := tot - cum[lv + 1];
  if lv = 3 then avanzo := resto; resto := 0; end if;
  update public.manager set talenti = talenti - 10 where id = me.id;
  update public.giocatori set
    abilita = case when lv > 0 then (abilita - p_da) || jsonb_build_object(p_a, lv) else (abilita - p_da - p_a) end,
    abilita_punti = case when resto > 0 then (abilita_punti - p_da) || jsonb_build_object(p_a, resto) else (abilita_punti - p_da - p_a) end,
    punti = punti + avanzo
  where id = g.id;
  return jsonb_build_object('livello', lv, 'punti', resto, 'avanzo', avanzo, 'talenti', me.talenti - 10);
end $$;
revoke all on function public.lm_sposta_abilita(bigint, text, text) from public, anon;
grant execute on function public.lm_sposta_abilita(bigint, text, text) to authenticated;

select 'Abilità in partita pronte' as esito;
