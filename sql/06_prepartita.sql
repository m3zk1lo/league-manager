-- =====================================================================
-- League Manager: La Scalata · Passo 2b: il prepartita
-- Formazione (12 moduli), tattica, ruoli speciali, istruzioni al vice e
-- marcature. Le scelte le vede solo il manager del club; il server le
-- usa per calcolare la partita. Si può rieseguire.
-- =====================================================================

alter table public.manager add column if not exists marcature_sbloccate boolean not null default false;

create table if not exists public.prepartita (
  club_id int primary key references public.club(id) on delete cascade,
  modulo text not null,
  titolari bigint[] not null,
  panchina bigint[] not null default '{}',
  mentalita smallint not null default 1 check (mentalita between 0 and 2),
  passaggi smallint not null default 1 check (passaggi between 0 and 2),
  pressing smallint not null default 1 check (pressing between 0 and 2),
  capitano bigint, rigorista bigint, punizioni bigint, angoli bigint,
  vice jsonb not null default '{"sotto60":true,"sopra80":true,"fiato":true,"ammonito":true}',
  marcature jsonb not null default '{}',
  aggiornato timestamptz not null default now()
);
alter table public.prepartita enable row level security;
revoke all on public.prepartita from anon, authenticated;
grant select on public.prepartita to authenticated;
drop policy if exists mio on public.prepartita;
create policy mio on public.prepartita for select
  using (exists (select 1 from public.club c where c.id = club_id and c.manager_id = auth.uid()));

-- ruoli di ogni posizione per i 12 moduli
create or replace function public.lm_ruoli_modulo(m text) returns text[]
language sql immutable as $$
  select case m
    when '4-4-2'   then array['POR','TD','DC','DC','TS','ED','CC','CC','ES','ATT','ATT']
    when '4-3-3'   then array['POR','TD','DC','DC','TS','CC','CDC','CC','AD','ATT','AS']
    when '3-5-2'   then array['POR','DC','DC','DC','ED','CC','CDC','CC','ES','ATT','ATT']
    when '4-5-1'   then array['POR','TD','DC','DC','TS','ED','CC','CDC','CC','ES','ATT']
    when '4-2-3-1' then array['POR','TD','DC','DC','TS','CDC','CDC','AD','COC','AS','ATT']
    when '4-3-1-2' then array['POR','TD','DC','DC','TS','CC','CDC','CC','COC','ATT','ATT']
    when '4-1-4-1' then array['POR','TD','DC','DC','TS','CDC','ED','CC','CC','ES','ATT']
    when '4-4-1-1' then array['POR','TD','DC','DC','TS','ED','CC','CC','ES','COC','ATT']
    when '3-4-3'   then array['POR','DC','DC','DC','ED','CC','CC','ES','AD','ATT','AS']
    when '3-4-1-2' then array['POR','DC','DC','DC','ED','CC','CC','ES','COC','ATT','ATT']
    when '5-3-2'   then array['POR','TD','DC','DC','DC','TS','CC','CDC','CC','ATT','ATT']
    when '5-4-1'   then array['POR','TD','DC','DC','DC','TS','ED','CC','CC','ES','ATT']
  end $$;

-- quanto rende un giocatore in una posizione: nel suo ruolo 100%, stesso reparto 96%, fuori reparto 80%, portiere fuori porta 50%
create or replace function public.lm_resa(naturale text, posto text) returns numeric
language sql immutable as $$
  select case when naturale = posto then 1.0
              when public.lm_gruppo(naturale) = public.lm_gruppo(posto) then 0.96
              when naturale = 'POR' or posto = 'POR' then 0.5 else 0.8 end $$;

-- ---------- Salvare il prepartita (dal telefono) ----------
create or replace function public.lm_salva_prepartita(p_modulo text, p_titolari bigint[], p_panchina bigint[],
  p_mentalita int, p_passaggi int, p_pressing int, p_capitano bigint, p_rigorista bigint, p_punizioni bigint, p_angoli bigint,
  p_vice jsonb, p_marcature jsonb) returns text
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); cl public.club; m public.manager; k text; n int;
begin
  select * into cl from public.club where manager_id = uid;
  if cl.id is null then raise exception 'Non hai un club'; end if;
  select * into m from public.manager where id = uid;
  if public.lm_ruoli_modulo(p_modulo) is null then raise exception 'Modulo non valido'; end if;
  if coalesce(array_length(p_titolari, 1), 0) <> 11 then raise exception 'Servono 11 titolari'; end if;
  if (select count(distinct x) from unnest(p_titolari) x) <> 11 then raise exception 'Un giocatore è schierato due volte'; end if;
  if (select count(*) from public.giocatori where id = any(p_titolari) and club_id = cl.id) <> 11 then raise exception 'Un titolare non è della tua rosa'; end if;
  p_panchina := coalesce(p_panchina, '{}');
  if coalesce(array_length(p_panchina, 1), 0) > 7 then raise exception 'In panchina al massimo 7 giocatori'; end if;
  if exists (select 1 from unnest(p_panchina) x where x = any(p_titolari)) then raise exception 'Un panchinaro è anche titolare'; end if;
  if (select count(*) from public.giocatori where id = any(p_panchina) and club_id = cl.id) <> coalesce(array_length(p_panchina, 1), 0) then
    raise exception 'Un panchinaro non è della tua rosa'; end if;
  if p_mentalita not between 0 and 2 or p_passaggi not between 0 and 2 or p_pressing not between 0 and 2 then raise exception 'Tattica non valida'; end if;
  if (p_capitano is not null and not p_capitano = any(p_titolari)) or (p_rigorista is not null and not p_rigorista = any(p_titolari))
     or (p_punizioni is not null and not p_punizioni = any(p_titolari)) or (p_angoli is not null and not p_angoli = any(p_titolari)) then
    raise exception 'Capitano, rigorista e tiratori devono essere titolari'; end if;
  p_vice := jsonb_build_object('sotto60', coalesce((p_vice->>'sotto60')::boolean, true), 'sopra80', coalesce((p_vice->>'sopra80')::boolean, true),
    'fiato', coalesce((p_vice->>'fiato')::boolean, true), 'ammonito', coalesce((p_vice->>'ammonito')::boolean, true));
  p_marcature := coalesce(p_marcature, '{}');
  select count(*) into n from jsonb_object_keys(p_marcature);
  if n > 0 then
    if not m.marcature_sbloccate and m.livello < 5 then raise exception 'Le marcature non sono ancora sbloccate'; end if;
    if n > 3 then raise exception 'Al massimo 3 marcature'; end if;
    for k in select jsonb_object_keys(p_marcature) loop
      if not ((p_marcature->>k)::bigint = any(p_titolari)) then raise exception 'Chi marca deve essere titolare'; end if;
    end loop;
  end if;
  insert into public.prepartita as pp (club_id, modulo, titolari, panchina, mentalita, passaggi, pressing, capitano, rigorista, punizioni, angoli, vice, marcature, aggiornato)
    values (cl.id, p_modulo, p_titolari, p_panchina, p_mentalita, p_passaggi, p_pressing, p_capitano, p_rigorista, p_punizioni, p_angoli, p_vice, p_marcature, now())
  on conflict (club_id) do update set modulo = excluded.modulo, titolari = excluded.titolari, panchina = excluded.panchina,
    mentalita = excluded.mentalita, passaggi = excluded.passaggi, pressing = excluded.pressing, capitano = excluded.capitano,
    rigorista = excluded.rigorista, punizioni = excluded.punizioni, angoli = excluded.angoli, vice = excluded.vice,
    marcature = excluded.marcature, aggiornato = now();
  return 'Prepartita salvato';
end $$;

-- sblocco delle marcature: gratis dal livello 5, altrimenti 20 Talenti una volta sola
create or replace function public.lm_sblocca_marcature() returns int
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager;
begin
  select * into m from public.manager where id = uid for update;
  if m.id is null then raise exception 'Profilo non trovato'; end if;
  if m.marcature_sbloccate or m.livello >= 5 then
    update public.manager set marcature_sbloccate = true where id = uid; return m.talenti; end if;
  if m.talenti < 20 then raise exception 'Servono 20 Talenti'; end if;
  update public.manager set talenti = talenti - 20, marcature_sbloccate = true where id = uid returning talenti into m.talenti;
  return m.talenti;
end $$;

-- ---------- Chi scende in campo (prepartita salvato, oppure scelta automatica) ----------
create or replace function public.lm_schieramento(p_club int) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare pp public.prepartita; au record; ok boolean; pan bigint[]; extra bigint[];
begin
  select * into pp from public.prepartita where club_id = p_club;
  if pp.club_id is not null then
    select count(*) = 11 into ok from public.giocatori where id = any(pp.titolari) and club_id = p_club;
  end if;
  if pp.club_id is not null and ok then
    select coalesce(array_agg(x order by o), '{}') into pan from unnest(pp.panchina) with ordinality u(x, o)
      where exists (select 1 from public.giocatori g where g.id = u.x and g.club_id = p_club);
    select coalesce(array_agg(id order by gen desc), '{}') into extra from (select id, gen from public.giocatori
      where club_id = p_club and not (id = any(pp.titolari)) and not (id = any(pan)) order by gen desc limit greatest(0, 7 - coalesce(array_length(pan, 1), 0))) z;
    return jsonb_build_object('modulo', pp.modulo, 'titolari', to_jsonb(pp.titolari), 'ruoli', to_jsonb(public.lm_ruoli_modulo(pp.modulo)),
      'panchina', to_jsonb(pan || extra), 'mentalita', pp.mentalita, 'passaggi', pp.passaggi, 'pressing', pp.pressing,
      'capitano', pp.capitano, 'rigorista', pp.rigorista, 'punizioni', pp.punizioni, 'angoli', pp.angoli,
      'vice', pp.vice, 'marcature', pp.marcature);
  end if;
  select * into au from public.lm_formazione_auto(p_club);
  return jsonb_build_object('modulo', '4-4-2', 'titolari', to_jsonb(au.titolari), 'ruoli', to_jsonb(public.lm_ruoli_modulo('4-4-2')),
    'panchina', to_jsonb(au.panchina), 'mentalita', 1, 'passaggi', 1, 'pressing', 1,
    'capitano', au.titolari[1], 'rigorista', au.titolari[11], 'punizioni', au.titolari[8], 'angoli', au.titolari[6],
    'vice', '{"sotto60":true,"sopra80":true,"fiato":true,"ammonito":true}'::jsonb, 'marcature', '{}'::jsonb);
end $$;

-- il prepartita del mio club (salvato o suggerito), per il telefono
create or replace function public.lm_mio_prepartita() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cid int;
begin
  select id into cid from public.club where manager_id = auth.uid();
  if cid is null then raise exception 'Non hai un club'; end if;
  return public.lm_schieramento(cid) || jsonb_build_object('salvato', exists (select 1 from public.prepartita where club_id = cid));
end $$;

-- forza di una squadra per reparto: [porta, difesa, centrocampo, attacco]
create or replace function public.lm_forza(gen int[], fiato int[], morale int[], nat text[], posto text[], fuori boolean[], capitano_in boolean) returns numeric[]
language plpgsql immutable as $$
declare s numeric[] := array[0,0,0,0]; n numeric[] := array[0,0,0,0]; i int; k int; v numeric;
begin
  for i in 1..11 loop
    k := case public.lm_gruppo(posto[i]) when 'POR' then 1 when 'DIF' then 2 when 'CEN' then 3 else 4 end;
    n[k] := n[k] + 1;
    if not fuori[i] then
      v := gen[i] * public.lm_resa(nat[i], posto[i]) * (0.75 + 0.25 * fiato[i] / 100.0) * (0.97 + 0.015 * (morale[i] - 3));
      s[k] := s[k] + v;
    end if;
  end loop;
  for k in 1..4 loop s[k] := case when n[k] > 0 then s[k] / n[k] else 20 end * case when capitano_in then 1.01 else 1 end; end loop;
  return s;
end $$;

-- ---------- Il motore della partita (versione con prepartita e cambi del vice) ----------
create or replace function public.lm_simula(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; sch jsonb[]; side int; o int; i int; m int; j int;
  ids bigint[] := '{}'; nat text[] := '{}'; posto text[] := '{}'; gen int[] := '{}'; fi int[] := '{}'; mo int[] := '{}'; fuori boolean[] := '{}';
  pan bigint[][]; usati int[] := array[0,0]; ment int[]; pass int[]; press int[]; vice jsonb[]; marc jsonb[];
  cap bigint[]; rig bigint[]; pun bigint[]; ang bigint[]; club_ int[]; nomi text[];
  F numeric[]; G numeric[]; poss numeric; att numeric; def numeric; gk numeric; gol int[] := array[0,0];
  tiri int[] := array[0,0]; porta int[] := array[0,0]; angoli int[] := array[0,0]; falli int[] := array[0,0]; ammo int[] := array[0,0];
  pos_h numeric := 0; voti jsonb := '{}'; gialli jsonb := '{}'; sc bigint; asst bigint; nm text; nm_a text; tx text; r numeric; v numeric;
  ent bigint; bi int; bj int; best int; tipo_gol text; dentro bigint[] := '{}';
  t0 timestamptz;
begin
  select * into p from public.partite where id = p_partita for update;
  if p.stato <> 'programmata' then return; end if;
  t0 := p.inizio; club_ := array[p.casa, p.trasferta];
  sch := array[public.lm_schieramento(p.casa), public.lm_schieramento(p.trasferta)];
  select array_agg(c.nome order by array_position(club_, c.id)) into nomi from public.club c where c.id = any(club_);
  pan := array[array[0,0,0,0,0,0,0]::bigint[], array[0,0,0,0,0,0,0]::bigint[]];
  ment := array[0,0]; pass := array[0,0]; press := array[0,0]; vice := array['{}'::jsonb,'{}'::jsonb]; marc := vice;
  cap := array[null,null]::bigint[]; rig := cap; pun := cap; ang := cap;
  for side in 1..2 loop
    insert into public.formazioni (partita_id, club_id, modulo, titolari, ruoli, panchina)
      select p.id, club_[side], sch[side]->>'modulo',
        array(select jsonb_array_elements_text(sch[side]->'titolari')::bigint),
        array(select jsonb_array_elements_text(sch[side]->'ruoli')),
        array(select jsonb_array_elements_text(sch[side]->'panchina')::bigint)
      on conflict do nothing;
    for i in 1..11 loop
      ids := ids || ((sch[side]->'titolari'->>(i - 1))::bigint);
      posto := posto || (sch[side]->'ruoli'->>(i - 1));
      fuori := fuori || false;
    end loop;
    for i in 1..7 loop
      pan[side][i] := coalesce((sch[side]->'panchina'->>(i - 1))::bigint, 0);
    end loop;
    ment[side] := (sch[side]->>'mentalita')::int; pass[side] := (sch[side]->>'passaggi')::int; press[side] := (sch[side]->>'pressing')::int;
    vice[side] := sch[side]->'vice'; marc[side] := sch[side]->'marcature';
    cap[side] := (sch[side]->>'capitano')::bigint; rig[side] := (sch[side]->>'rigorista')::bigint;
    pun[side] := (sch[side]->>'punizioni')::bigint; ang[side] := (sch[side]->>'angoli')::bigint;
  end loop;
  -- dati dei 22 titolari
  for i in 1..22 loop
    nat := nat || (select ruolo from public.giocatori where id = ids[i]);
    gen := gen || (select g.gen from public.giocatori g where g.id = ids[i]);
    fi := fi || (select fiato from public.giocatori where id = ids[i]);
    mo := mo || (select morale from public.giocatori where id = ids[i]);
    voti := voti || jsonb_build_object(ids[i]::text, 6.0 + (random() - 0.4) * 0.8);
  end loop;
  dentro := ids;
  insert into public.eventi (partita_id, minuto, tipo, testo, visibile_dal) values (p.id, 0, 'fischio', 'Fischio d''inizio!', t0);

  for m in 1..90 loop
    -- ===== il vice: cambi e mentalità =====
    if m in (46, 60, 65, 80) then
      for side in 1..2 loop
        o := (side - 1) * 11;
        for i in 1..11 loop
          exit when usati[side] >= 5;
          ent := null;
          -- ammonito: cambio all'intervallo
          if m = 46 and (vice[side]->>'ammonito')::boolean and gialli ? ids[o + i]::text and not fuori[o + i] and posto[o + i] <> 'POR' then ent := -1; end if;
          -- stanco: cambio al 65'
          if m = 65 and (vice[side]->>'fiato')::boolean and fi[o + i] < 50 and not fuori[o + i] then ent := -1; end if;
          if ent = -1 then
            best := null;
            for bj in 1..7 loop
              continue when pan[side][bj] = 0;
              if best is null or (public.lm_gruppo((select ruolo from public.giocatori where id = pan[side][bj])) = public.lm_gruppo(posto[o + i])
                 and public.lm_gruppo((select ruolo from public.giocatori where id = pan[side][best])) <> public.lm_gruppo(posto[o + i])) then best := bj; end if;
            end loop;
            if best is not null then
              ent := pan[side][best]; pan[side][best] := 0; usati[side] := usati[side] + 1;
              select left(nome, 1) || '. ' || cognome into nm from public.giocatori where id = ids[o + i];
              select left(nome, 1) || '. ' || cognome into nm_a from public.giocatori where id = ent;
              insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, assist_id, testo, visibile_dal)
                values (p.id, m, 'cambio', club_[side], ent, ids[o + i], '🔁 Entra ' || nm_a || ', esce ' || nm, t0 + make_interval(secs => public.lm_secondi(m)));
              ids[o + i] := ent; nat[o + i] := (select ruolo from public.giocatori where id = ent);
              gen[o + i] := (select g.gen from public.giocatori g where g.id = ent); fi[o + i] := (select fiato from public.giocatori where id = ent);
              mo[o + i] := (select morale from public.giocatori where id = ent);
              voti := voti || jsonb_build_object(ent::text, 6.0 + (random() - 0.4) * 0.6); dentro := dentro || ent;
            end if;
          end if;
        end loop;
        -- sotto al 60': più attacco; sopra all'80': più difesa
        if m = 60 and (vice[side]->>'sotto60')::boolean and gol[side] < gol[3 - side] then
          ment[side] := 2;
          insert into public.eventi (partita_id, minuto, tipo, club_id, testo, visibile_dal)
            values (p.id, m, 'tattica', club_[side], '📣 ' || nomi[side] || ' passa all''attacco', t0 + make_interval(secs => public.lm_secondi(m)));
        end if;
        if m = 80 and (vice[side]->>'sopra80')::boolean and gol[side] > gol[3 - side] then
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

    -- ===== forze in campo e possesso (tattica contro tattica) =====
    F := public.lm_forza(gen[1:11], fi[1:11], mo[1:11], nat[1:11], posto[1:11], fuori[1:11], cap[1] = any(ids[1:11]));
    G := public.lm_forza(gen[12:22], fi[12:22], mo[12:22], nat[12:22], posto[12:22], fuori[12:22], cap[2] = any(ids[12:22]));
    F[2] := F[2] * 1.02; F[3] := F[3] * 1.02; F[4] := F[4] * 1.02;   -- fattore campo
    poss := (F[3] + F[4] * 0.3) / ((F[3] + F[4] * 0.3) + (G[3] + G[4] * 0.3))
      + case pass[1] when 0 then 0.03 when 2 then -0.03 else 0 end - case pass[2] when 0 then 0.03 when 2 then -0.03 else 0 end
      + case when press[1] = 2 and pass[2] <> 2 then 0.03 when press[1] = 0 then -0.02 else 0 end
      - case when press[2] = 2 and pass[1] <> 2 then 0.03 when press[2] = 0 then -0.02 else 0 end;
    poss := least(0.8, greatest(0.2, poss));
    side := case when random() < poss then 1 else 2 end;
    if side = 1 then pos_h := pos_h + 1; end if;
    o := (side - 1) * 11;

    -- ===== falli e cartellini =====
    r := 0.12; if press[side] = 2 then r := 0.15; end if;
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
    att := att * case ment[side] when 2 then 1.06 when 0 then 0.94 else 1 end;
    def := def * case ment[3 - side] when 0 then 1.06 when 2 then 0.95 else 1 end;
    if press[3 - side] = 2 and pass[side] = 0 then att := att * 0.95; end if;   -- il pressing alto soffoca il gioco corto
    if random() > least(0.75, greatest(0.25, 0.48 + (att - def) / 50.0)) then continue; end if;
    tiri[side] := tiri[side] + 1;
    -- chi tira: soprattutto gli attaccanti; chi è marcato tira meno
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
          voti := jsonb_set(voti, array[asst::text], to_jsonb((voti->>asst::text)::numeric + 0.5));
        end if;
        voti := jsonb_set(voti, array[sc::text], to_jsonb((voti->>sc::text)::numeric + 1.0));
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
    v := (voti->>sc::text)::numeric + case when gol[side] > gol[3 - side] then 0.3 when gol[side] < gol[3 - side] then -0.3 else 0 end
      + case when public.lm_gruppo((select ruolo from public.giocatori where id = sc)) in ('POR','DIF')
             then case when gol[3 - side] = 0 then 0.5 else -0.15 * gol[3 - side] end else 0 end;
    voti := jsonb_set(voti, array[sc::text], to_jsonb(round(least(10, greatest(4, v)) * 2) / 2));
  end loop;
  insert into public.risultati_segreti values (p.id, gol[1], gol[2],
    jsonb_build_object('possesso', array[round(pos_h * 100 / 90), 100 - round(pos_h * 100 / 90)], 'tiri', tiri, 'in_porta', porta,
      'angoli', angoli, 'falli', falli, 'ammoniti', ammo, 'pressing', array[press[1], press[2]]), voti)
    on conflict (partita_id) do nothing;
  update public.partite set stato = 'in_corso' where id = p.id;
end $$;

-- fine partita: come prima, più fatica extra con il pressing alto e i subentrati segnati nel tabellino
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
  update public.classifica set giocate = giocate + 1, vinte = vinte + (pc = 3)::int, pari = pari + (pc = 1)::int, perse = perse + (pc = 0)::int,
    gol_fatti = gol_fatti + rs.gol_casa, gol_subiti = gol_subiti + rs.gol_trasferta, punti = punti + pc where club_id = p.casa;
  update public.classifica set giocate = giocate + 1, vinte = vinte + (pt = 3)::int, pari = pari + (pt = 1)::int, perse = perse + (pt = 0)::int,
    gol_fatti = gol_fatti + rs.gol_trasferta, gol_subiti = gol_subiti + rs.gol_casa, punti = punti + pt where club_id = p.trasferta;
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

-- chi può chiamare cosa
revoke all on function public.lm_salva_prepartita(text, bigint[], bigint[], int, int, int, bigint, bigint, bigint, bigint, jsonb, jsonb) from public, anon;
revoke all on function public.lm_sblocca_marcature() from public, anon;
revoke all on function public.lm_mio_prepartita() from public, anon;
grant execute on function public.lm_salva_prepartita(text, bigint[], bigint[], int, int, int, bigint, bigint, bigint, bigint, jsonb, jsonb) to authenticated;
grant execute on function public.lm_sblocca_marcature() to authenticated;
grant execute on function public.lm_mio_prepartita() to authenticated;
revoke all on function public.lm_schieramento(int) from public, anon, authenticated;
revoke all on function public.lm_simula(bigint) from public, anon, authenticated;
revoke all on function public.lm_chiudi(bigint) from public, anon, authenticated;

select 'Prepartita pronto' as esito;
