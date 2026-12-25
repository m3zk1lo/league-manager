-- =====================================================================
-- League Manager: La Scalata · Passo 3a: l'allenamento
-- 4 esercizi di squadra (affiatamento + barra progresso), intensità
-- Riposo / Normale / Forte per ogni giocatore, rischio infortuni sotto il
-- 60% di fiato, punti da mettere in una qualità (+1) o in un'abilità
-- (5/10/15 punti per i livelli 1/2/3), ricarica del fiato a Talenti
-- (massimo 3 al giorno). Il fiato torna da solo: 4% all'ora, 8% a Riposo.
-- L'affiatamento conta in partita (da -4% a +4%). Gli infortunati non
-- giocano. Tutto lo decide il server. Si può rieseguire.
-- =====================================================================

alter table public.giocatori add column if not exists progresso smallint not null default 0;
alter table public.giocatori add column if not exists punti smallint not null default 0;
alter table public.giocatori add column if not exists intensita smallint not null default 1;   -- 0 riposo, 1 normale, 2 forte
alter table public.giocatori add column if not exists infortunio_fino timestamptz;
alter table public.giocatori add column if not exists abilita_punti jsonb not null default '{}'::jsonb;
alter table public.club add column if not exists affiatamento smallint not null default 50;
alter table public.club add column if not exists centro_livello smallint not null default 1;   -- il centro allenamento (strutture: Passo 3b)
alter table public.club add column if not exists allenato_il timestamptz;
alter table public.manager add column if not exists ricariche_giorno date;
alter table public.manager add column if not exists ricariche_n smallint not null default 0;

-- le abilità speciali
create or replace function public.lm_abilita() returns jsonb language sql immutable as $$
  select '[{"id":"tiro_fuori","nome":"Tiro da fuori","icona":"💥","cosa":"più gol da lontano"},
    {"id":"regista","nome":"Regista","icona":"🎯","cosa":"passaggi decisivi"},
    {"id":"muro","nome":"Muro","icona":"🧱","cosa":"più contrasti vinti"},
    {"id":"velocista","nome":"Velocista","icona":"⚡","cosa":"scatti in contropiede"},
    {"id":"torre","nome":"Torre","icona":"🗼","cosa":"vince i palloni alti in area"},
    {"id":"rigorista","nome":"Rigorista","icona":"🥅","cosa":"più rigori segnati"}]'::jsonb $$;

create or replace function public.lm_disponibile(fino timestamptz) returns boolean
language sql stable as $$ select fino is null or fino <= now() $$;

-- il mio club (controllo comune)
create or replace function public.lm_mio_club() returns int
language plpgsql stable security definer set search_path = public as $$
declare cid int;
begin
  select id into cid from public.club where manager_id = auth.uid();
  if cid is null then raise exception 'Non hai un club'; end if;
  return cid;
end $$;

-- tutto quello che serve alla pagina Allenamento
create or replace function public.lm_mio_allenamento() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; me public.manager;
begin
  select * into c from public.club where id = cid;
  select * into me from public.manager where id = auth.uid();
  return jsonb_build_object('affiatamento', c.affiatamento, 'centro', c.centro_livello, 'allenato_il', c.allenato_il,
    'ricariche', 3 - case when me.ricariche_giorno = (now() at time zone 'Europe/Rome')::date then me.ricariche_n else 0 end,
    'talenti', me.talenti, 'abilita', public.lm_abilita(),
    'giocatori', (select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta,
        'gen', g.gen, 'stelle', g.stelle, 'qualita', g.qualita, 'fiato', g.fiato, 'progresso', g.progresso, 'punti', g.punti,
        'intensita', g.intensita, 'infortunio_fino', g.infortunio_fino, 'abilita', g.abilita, 'abilita_punti', g.abilita_punti)
        order by public.lm_gruppo(g.ruolo) = 'ATT', public.lm_gruppo(g.ruolo) = 'CEN', public.lm_gruppo(g.ruolo) = 'DIF', g.gen desc), '[]')
      from public.giocatori g where g.club_id = cid));
end $$;

-- un allenamento di squadra
create or replace function public.lm_allena(p_esercizio text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; g record; costo int; mul numeric; rischio numeric; giov numeric;
  guad int; nuovi int := 0; tot_punti int := 0; inf text[] := '{}'; aff int; quanti int := 0;
begin
  if p_esercizio not in ('att', 'dif', 'pos', 'fis') then raise exception 'Esercizio sconosciuto'; end if;
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and cid in (p.casa, p.trasferta)) then
    raise exception 'Durante la partita non ci si allena';
  end if;
  select * into c from public.club where id = cid for update;
  for g in select * from public.giocatori where club_id = cid and intensita > 0 and public.lm_disponibile(infortunio_fino) for update loop
    quanti := quanti + 1;
    costo := case g.intensita when 2 then 14 else 8 end;
    mul := case g.intensita when 2 then 1.7 else 1 end;
    rischio := case when g.fiato < 60 then case g.intensita when 2 then 0.12 else 0.06 end else 0 end;
    if random() < rischio then
      update public.giocatori set fiato = greatest(0, fiato - costo), infortunio_fino = now() + make_interval(days => 1 + floor(random() * 3)::int) where id = g.id;
      inf := inf || g.cognome;
      continue;
    end if;
    giov := case when g.eta <= 21 then 1.4 when g.eta <= 26 then 1.1 when g.eta <= 30 then 0.8 else 0.55 end;
    guad := round((10 + c.centro_livello * 2) * mul * giov * case when p_esercizio = 'pos' then 0.8 else 1 end);
    nuovi := (g.progresso + guad) / 100;
    tot_punti := tot_punti + nuovi;
    update public.giocatori set fiato = greatest(0, fiato - costo), progresso = (progresso + guad) % 100, punti = punti + nuovi where id = g.id;
  end loop;
  if quanti = 0 then raise exception 'Nessuno si allena: sono tutti a riposo o infortunati'; end if;
  aff := case when p_esercizio = 'pos' then 4 else 2 end;
  update public.club set affiatamento = least(100, affiatamento + aff), allenato_il = now() where id = cid;
  return jsonb_build_object('affiatamento', least(100, c.affiatamento + aff), 'piu', aff, 'punti', tot_punti, 'infortunati', to_jsonb(inf), 'allenati', quanti);
end $$;

-- intensità di un giocatore (o di tutti con p_giocatore null)
create or replace function public.lm_intensita(p_giocatore bigint, p_int int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); n int;
begin
  if p_int not in (0, 1, 2) then raise exception 'Intensità non valida'; end if;
  update public.giocatori set intensita = p_int where club_id = cid and (p_giocatore is null or id = p_giocatore);
  get diagnostics n = row_count;
  if n = 0 then raise exception 'Giocatore non trovato'; end if;
  return (array['Riposo','Normale','Forte'])[p_int + 1];
end $$;

-- mette un punto in una qualità (1-15): +1 subito
create or replace function public.lm_metti_punto(p_giocatore bigint, p_qualita int) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); g public.giocatori; q smallint[]; ng int;
begin
  select * into g from public.giocatori where id = p_giocatore and club_id = cid for update;
  if g.id is null then raise exception 'Giocatore non trovato'; end if;
  if g.punti < 1 then raise exception 'Nessun punto da mettere: allenati per riempire la barra'; end if;
  if p_qualita < 1 or p_qualita > 15 then raise exception 'Qualità non valida'; end if;
  q := g.qualita;
  if q[p_qualita] >= 99 then raise exception 'Questa qualità è già al massimo'; end if;
  q[p_qualita] := q[p_qualita] + 1;
  ng := public.lm_gen(g.ruolo, q);
  update public.giocatori set qualita = q, punti = punti - 1, gen = ng, stelle = public.lm_stelle(ng), valore = public.lm_valore(ng, eta) where id = g.id;
  return jsonb_build_object('qualita', q[p_qualita], 'gen_prima', g.gen, 'gen', ng, 'stelle_prima', g.stelle, 'stelle', public.lm_stelle(ng));
end $$;

-- mette un punto in un'abilità: 5 punti per il livello 1, 10 per il 2, 15 per il 3
create or replace function public.lm_metti_abilita(p_giocatore bigint, p_abilita text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); g public.giocatori; lv int; cur int; need int;
begin
  if not exists (select 1 from jsonb_array_elements(public.lm_abilita()) x where x->>'id' = p_abilita) then raise exception 'Abilità sconosciuta'; end if;
  select * into g from public.giocatori where id = p_giocatore and club_id = cid for update;
  if g.id is null then raise exception 'Giocatore non trovato'; end if;
  if g.punti < 1 then raise exception 'Nessun punto da mettere'; end if;
  lv := coalesce((g.abilita->>p_abilita)::int, 0);
  if lv >= 3 then raise exception 'Abilità già al massimo'; end if;
  cur := coalesce((g.abilita_punti->>p_abilita)::int, 0) + 1;
  need := 5 * (lv + 1);
  if cur >= need then
    update public.giocatori set punti = punti - 1, abilita = abilita || jsonb_build_object(p_abilita, lv + 1),
      abilita_punti = abilita_punti - p_abilita where id = g.id;
    return jsonb_build_object('livello', lv + 1, 'nuovo', true);
  end if;
  update public.giocatori set punti = punti - 1, abilita_punti = abilita_punti || jsonb_build_object(p_abilita, cur) where id = g.id;
  return jsonb_build_object('livello', lv, 'punti', cur, 'servono', need, 'nuovo', false);
end $$;

-- ricarica del fiato per tutta la squadra: 5 Talenti, massimo 3 al giorno
create or replace function public.lm_ricarica_fiato() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); me public.manager; oggi date := (now() at time zone 'Europe/Rome')::date; n int;
begin
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and cid in (p.casa, p.trasferta)) then
    raise exception 'Durante la partita non si può ricaricare';
  end if;
  select * into me from public.manager where id = auth.uid() for update;
  n := case when me.ricariche_giorno = oggi then me.ricariche_n else 0 end;
  if n >= 3 then raise exception 'Hai finito le 3 ricariche di oggi'; end if;
  if me.talenti < 5 then raise exception 'Servono 5 Talenti'; end if;
  update public.manager set talenti = talenti - 5, ricariche_giorno = oggi, ricariche_n = n + 1 where id = me.id;
  update public.giocatori set fiato = 100 where club_id = cid;
  return jsonb_build_object('talenti', me.talenti - 5, 'ricariche', 3 - (n + 1));
end $$;

-- il fiato torna da solo: 4% all'ora, 8% per chi è a Riposo
create or replace function public.lm_recupero() returns void
language sql volatile security definer set search_path = public as $$
  update public.giocatori set fiato = least(100, fiato + case when intensita = 0 then 8 else 4 end)
   where fiato < 100 and club_id is not null $$;

-- l'affiatamento cala di 2 al giorno se il club non si allena (solo i club con un manager, minimo 20)
create or replace function public.lm_affiatamento_giorno() returns void
language sql volatile security definer set search_path = public as $$
  update public.club set affiatamento = greatest(20, affiatamento - 2)
   where manager_id is not null and (allenato_il is null or allenato_il < now() - interval '24 hours') $$;

-- formazione automatica: senza infortunati
create or replace function public.lm_formazione_auto(p_club int, out titolari bigint[], out ruoli text[], out panchina bigint[])
language plpgsql stable as $$
declare need int[] := array[1,4,4,2]; grp text[] := array['POR','DIF','CEN','ATT']; k int; rec record;
begin
  titolari := '{}'; ruoli := '{}';
  for k in 1..4 loop
    for rec in select id, ruolo from public.giocatori where club_id = p_club and public.lm_gruppo(ruolo) = grp[k] and public.lm_disponibile(infortunio_fino)
               order by gen * (0.75 + 0.25 * fiato / 100.0) desc limit need[k] loop
      titolari := titolari || rec.id; ruoli := ruoli || rec.ruolo;
    end loop;
  end loop;
  for rec in select id, ruolo from public.giocatori where club_id = p_club and not (id = any(titolari)) and public.lm_disponibile(infortunio_fino)
             order by gen desc limit greatest(0, 11 - coalesce(array_length(titolari, 1), 0)) loop
    titolari := titolari || rec.id; ruoli := ruoli || rec.ruolo;
  end loop;
  select coalesce(array_agg(id order by gen desc), '{}') into panchina from (
    select id, gen from public.giocatori where club_id = p_club and not (id = any(titolari)) and public.lm_disponibile(infortunio_fino) order by gen desc limit 7) x;
end $$;
revoke all on function public.lm_formazione_auto(int) from public, anon, authenticated;

-- formazione salvata: un titolare infortunato viene sostituito dal migliore disponibile dello stesso reparto
create or replace function public.lm_schieramento(p_club int) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare pp public.prepartita; au record; ok boolean; pan bigint[]; extra bigint[]; tit bigint[]; i int; ru text[]; sost bigint;
begin
  select * into pp from public.prepartita where club_id = p_club;
  if pp.club_id is not null then
    select count(*) = 11 into ok from public.giocatori where id = any(pp.titolari) and club_id = p_club;
  end if;
  if pp.club_id is not null and ok then
    tit := pp.titolari; ru := public.lm_ruoli_modulo(pp.modulo);
    for i in 1..11 loop
      if not exists (select 1 from public.giocatori g where g.id = tit[i] and public.lm_disponibile(g.infortunio_fino)) then
        select g.id into sost from public.giocatori g where g.club_id = p_club and not (g.id = any(tit)) and public.lm_disponibile(g.infortunio_fino)
          order by public.lm_gruppo(g.ruolo) = public.lm_gruppo(ru[i]) desc, g.gen desc limit 1;
        if sost is not null then tit[i] := sost; end if;
      end if;
    end loop;
    select coalesce(array_agg(x order by o), '{}') into pan from unnest(pp.panchina) with ordinality u(x, o)
      where exists (select 1 from public.giocatori g where g.id = u.x and g.club_id = p_club and public.lm_disponibile(g.infortunio_fino)) and not (u.x = any(tit));
    select coalesce(array_agg(id order by gen desc), '{}') into extra from (select id, gen from public.giocatori
      where club_id = p_club and not (id = any(tit)) and not (id = any(pan)) and public.lm_disponibile(infortunio_fino)
      order by gen desc limit greatest(0, 7 - coalesce(array_length(pan, 1), 0))) z;
    return jsonb_build_object('modulo', pp.modulo, 'titolari', to_jsonb(tit), 'ruoli', to_jsonb(ru),
      'panchina', to_jsonb(pan || extra), 'mentalita', pp.mentalita, 'passaggi', pp.passaggi, 'pressing', pp.pressing,
      'capitano', case when pp.capitano = any(tit) then pp.capitano else tit[2] end,
      'rigorista', case when pp.rigorista = any(tit) then pp.rigorista else tit[11] end,
      'punizioni', case when pp.punizioni = any(tit) then pp.punizioni else tit[8] end,
      'angoli', case when pp.angoli = any(tit) then pp.angoli else tit[6] end,
      'vice', pp.vice, 'marcature', pp.marcature);
  end if;
  select * into au from public.lm_formazione_auto(p_club);
  return jsonb_build_object('modulo', '4-4-2', 'titolari', to_jsonb(au.titolari), 'ruoli', to_jsonb(public.lm_ruoli_modulo('4-4-2')),
    'panchina', to_jsonb(au.panchina), 'mentalita', 1, 'passaggi', 1, 'pressing', 1,
    'capitano', au.titolari[1], 'rigorista', au.titolari[11], 'punizioni', au.titolari[8], 'angoli', au.titolari[6],
    'vice', '{"sotto60":true,"sopra80":true,"fiato":true,"ammonito":true}'::jsonb, 'marcature', '{}'::jsonb);
end $$;
revoke all on function public.lm_schieramento(int) from public, anon, authenticated;

-- il motore della partita: ora conta anche l'affiatamento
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
          if r < 0.76 then
            gol[vt] := gol[vt] + 1; porta[vt] := porta[vt] + 1;
            voti := jsonb_set(voti, array[sc::text], to_jsonb(coalesce((voti->>sc::text)::numeric, 6) + 0.8));
            insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
              values (p.id, m, 'gol', club_[vt], sc, 'GOL! ' || nm || ' su rigore', ts, jsonb_build_object('come', 'rigore', 'esultanza', public.lm_esu(esu[vt]), 'var', vd));
          else
            if r < 0.93 then porta[vt] := porta[vt] + 1; end if;
            insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
              values (p.id, m, 'occasione', club_[vt], sc, case when r < 0.93 then 'Rigore parato! ' || nm || ' si fa ipnotizzare' else 'Rigore fuori! Sbaglia ' || nm end, ts,
                jsonb_build_object('come', 'rigore', 'esito', case when r < 0.93 then 'parata' else 'fuori' end, 'parata', case when random() < 0.5 then 'presa' else 'respinta' end, 'var', vd));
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
    if random() > least(0.75, greatest(0.25, 0.48 + (att - def) / 50.0)) then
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
        * case when marc[3 - side] ? u.gid::text and (marc[3 - side]->>u.gid::text)::bigint = any(ids) then 0.55 else 1 end desc limit 1;
    select cognome into nm from public.giocatori where id = sc;
    r := random();
    if r < 0.45 then
      porta[side] := porta[side] + 1;
      if random() < least(0.58, greatest(0.14, 0.33 + (att - gk) / 70.0)) then
        asst := null; nm_a := null; tipo_gol := null; come := 'tiro'; vd := null;
        if random() < 0.7 then
          if random() < 0.15 and ang[side] = any(ids[o + 1:o + 11]) and ang[side] <> sc then asst := ang[side]; tipo_gol := ' sul calcio d''angolo di '; come := 'angolo';
          else
            select u.gid into asst from unnest(ids[o + 1:o + 11], posto[o + 1:o + 11], fuori[o + 1:o + 11]) u(gid, ro, fu)
              where u.gid <> sc and not u.fu and u.ro <> 'POR'
              order by random() * case public.lm_gruppo(u.ro) when 'CEN' then 4 when 'ATT' then 2.5 else 1 end desc limit 1;
          end if;
          select cognome into nm_a from public.giocatori where id = asst;
        else
          kk := 1 + floor(random() * 3)::int; come := (array['tiro','testa','mischia'])[kk];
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
        insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, assist_id, testo, visibile_dal, dati)
          values (p.id, m, 'gol', club_[side], sc, asst, tx, ts, jsonb_build_object('come', come, 'esultanza', public.lm_esu(esu[side]), 'var', vd));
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

revoke all on function public.lm_avanza(bigint, jsonb, int) from public, anon, authenticated;

revoke all on function public.lm_allena(text) from public, anon;
revoke all on function public.lm_intensita(bigint, int) from public, anon;
revoke all on function public.lm_metti_punto(bigint, int) from public, anon;
revoke all on function public.lm_metti_abilita(bigint, text) from public, anon;
revoke all on function public.lm_ricarica_fiato() from public, anon;
revoke all on function public.lm_mio_allenamento() from public, anon;
revoke all on function public.lm_mio_club() from public, anon, authenticated;
revoke all on function public.lm_recupero() from public, anon, authenticated;
revoke all on function public.lm_affiatamento_giorno() from public, anon, authenticated;
grant execute on function public.lm_allena(text), public.lm_intensita(bigint, int), public.lm_metti_punto(bigint, int),
  public.lm_metti_abilita(bigint, text), public.lm_ricarica_fiato(), public.lm_mio_allenamento() to authenticated;

-- la sveglia dell'affiatamento: ogni notte alle 4 (ora del server)
select cron.unschedule(jobid) from cron.job where jobname = 'lm-affiatamento';
select cron.schedule('lm-affiatamento', '0 3 * * *', 'select public.lm_affiatamento_giorno()');

select 'Allenamento pronto' as esito;
