-- =====================================================================
-- La Scalata tra amici · Passo 19: PLAYOFF, PLAYOUT E SPAREGGI (regole vere)
-- Serie A: 18ª-20ª giù; spareggio secco in campo neutro se 17ª e 18ª
--   (o 1ª e 2ª) finiscono a pari punti.
-- Serie B: 1ª e 2ª su; playoff 3ª-8ª (se la 3ª ha 14 punti sulla 4ª sale
--   lei); 18ª-20ª giù; playout 16ª-17ª (con più di 4 punti scende la 17ª).
-- Serie C: la prima di ogni girone su + playoff dalla 2ª alla 10ª fino alla
--   Final Four. Dall'ultima serie caricata non scende nessuno.
-- Partono il giorno dopo l'ultima giornata, un turno al giorno alle 18:00.
-- Si può rifare. File generato da sql/spareggi/mk35.py.
-- =====================================================================

-- 1) tabelle
create table if not exists public.sp_sfide (
  id serial primary key,
  stagione_id int not null references public.stagioni(id) on delete cascade,
  categoria_id int not null references public.categorie(id) on delete cascade,
  girone_id int references public.gironi(id) on delete set null,
  comp text not null check (comp in ('playoff', 'playout', 'spareggio')),
  fase int not null,
  chiave text not null,
  nome text not null,
  ord int not null default 1,
  a int not null references public.club(id) on delete cascade,
  b int references public.club(id) on delete cascade,
  formato text not null default 'secca' check (formato in ('secca', 'ar')),
  pari text not null default 'a' check (pari in ('a', 'supp_a', 'supp_rig')),
  neutro boolean not null default false,
  vince int, perde int, nota text,
  creato_il timestamptz not null default now());
create index if not exists sp_sfide_ix on public.sp_sfide (stagione_id, categoria_id, fase);
alter table public.sp_sfide enable row level security;
drop policy if exists leggi on public.sp_sfide;
create policy leggi on public.sp_sfide for select using (true);
grant select on public.sp_sfide to anon, authenticated;

create table if not exists public.sp_cat (
  stagione_id int not null references public.stagioni(id) on delete cascade,
  categoria_id int not null references public.categorie(id) on delete cascade,
  fase int not null default 0,
  finito boolean not null default false,
  primary key (stagione_id, categoria_id));
alter table public.sp_cat enable row level security;
drop policy if exists leggi on public.sp_cat;
create policy leggi on public.sp_cat for select using (true);
grant select on public.sp_cat to anon, authenticated;

alter table public.partite add column if not exists sfida_id int references public.sp_sfide(id) on delete cascade;
create index if not exists partite_sfida_ix on public.partite (sfida_id);
alter table public.piazzamenti add column if not exists esito text;

-- 2) classifica di un girone, con lo stesso ordine dei piazzamenti
create or replace function public.lm_sp_tab(p_girone int)
returns table (pos int, club_id int, punti int, dr int, gf int)
language sql stable security definer set search_path = public as $$
  select (row_number() over (order by c.punti desc, c.gol_fatti - c.gol_subiti desc, c.gol_fatti desc, c.vinte desc, c.club_id))::int,
    c.club_id, c.punti, c.gol_fatti - c.gol_subiti, c.gol_fatti
  from public.classifica c where c.girone_id = p_girone order by 1 $$;

-- posizione, punti e girone di un club (per dire chi è «meglio piazzato» anche tra gironi diversi)
create or replace function public.lm_sp_rank(p_club int) returns numeric
language sql stable security definer set search_path = public as $$
  select c.punti * 10000 + (c.gol_fatti - c.gol_subiti) * 10 + least(9, c.gol_fatti / 10)::numeric from public.classifica c where c.club_id = p_club $$;

-- 3) quando si gioca il prossimo turno: il giorno dopo l'ultima partita della categoria, alle 18:00
create or replace function public.lm_sp_quando(p_stagione int, p_cat int) returns timestamptz
language sql stable security definer set search_path = public as $$
  select greatest(
    (((max(p.inizio) at time zone 'Europe/Rome')::date + 1) + time '18:00') at time zone 'Europe/Rome',
    now() + interval '10 minutes')
  from public.partite p
  where p.stagione_id = p_stagione and not p.amichevole
    and (p.girone_id in (select id from public.gironi where categoria_id = p_cat)
      or p.sfida_id in (select id from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat)) $$;

-- 4) crea una sfida e le sue partite (secca o andata e ritorno)
create or replace function public.lm_sp_crea(p_stagione int, p_cat int, p_girone int, p_comp text, p_fase int, p_chiave text, p_nome text, p_ord int,
  p_a int, p_b int, p_formato text, p_pari text, p_neutro boolean, p_quando timestamptz) returns int
language plpgsql volatile security definer set search_path = public as $$
declare sid int;
begin
  insert into public.sp_sfide (stagione_id, categoria_id, girone_id, comp, fase, chiave, nome, ord, a, b, formato, pari, neutro, vince)
    values (p_stagione, p_cat, p_girone, p_comp, p_fase, p_chiave, p_nome, p_ord, p_a, p_b, p_formato, p_pari, p_neutro,
      case when p_b is null then p_a end)
    returning id into sid;
  if p_b is null then
    update public.sp_sfide set nota = 'Passa il turno senza giocare' where id = sid;
    return sid;
  end if;
  if p_formato = 'secca' then
    insert into public.partite (stagione_id, casa, trasferta, inizio, neutro, sfida_id, turno)
      values (p_stagione, p_a, p_b, p_quando, p_neutro, sid, 1);
  else
    -- andata in casa della peggio piazzata, ritorno in casa della meglio piazzata (o della testa di serie)
    insert into public.partite (stagione_id, casa, trasferta, inizio, neutro, sfida_id, turno)
      values (p_stagione, p_b, p_a, p_quando, false, sid, 1),
             (p_stagione, p_a, p_b, p_quando + interval '1 day', false, sid, 2);
  end if;
  return sid;
end $$;

-- 5) supplementari: c'è un gol nel 35% dei casi, segna di più la squadra più forte
create or replace function public.lm_sp_supp(p_casa int, p_fuori int) returns int
language plpgsql volatile security definer set search_path = public as $$
declare pa numeric;
begin
  if random() >= 0.35 then return null; end if;
  pa := least(0.8, greatest(0.2, 0.5 + (public.lm_forza(p_casa) - public.lm_forza(p_fuori)) / 60.0));
  return case when random() < pa then p_casa else p_fuori end;
end $$;

-- 6) chi passa una sfida (si chiama quando le sue partite sono finite)
create or replace function public.lm_sp_risolvi(p_sfida int) returns void
language plpgsql volatile security definer set search_path = public as $$
declare s public.sp_sfide; ga int := 0; gb int := 0; ult public.partite; w int; v_nota text; r record; mid uuid;
begin
  select * into s from public.sp_sfide where id = p_sfida for update;
  if s.vince is not null or s.b is null then return; end if;
  if exists (select 1 from public.partite where sfida_id = s.id and stato <> 'finita') then return; end if;
  for r in select * from public.partite where sfida_id = s.id loop
    ga := ga + case when r.casa = s.a then r.gol_casa else r.gol_trasferta end;
    gb := gb + case when r.casa = s.a then r.gol_trasferta else r.gol_casa end;
  end loop;
  select * into ult from public.partite where sfida_id = s.id order by turno desc limit 1;
  if ga > gb then w := s.a;
  elsif gb > ga then w := s.b;
  else
    if s.pari in ('supp_a', 'supp_rig') then
      w := public.lm_sp_supp(ult.casa, ult.trasferta);
      if w is not null then v_nota := 'Decide un gol nei supplementari: passa ' || (select nome from public.club where id = w); end if;
    end if;
    if w is null and s.pari = 'supp_rig' then
      perform public.lm_rigori(ult.id);
      select vince into w from public.partite where id = ult.id;
      v_nota := 'Supplementari senza gol, poi i rigori: passa ' || (select nome from public.club where id = w);
    end if;
    if w is null then
      w := s.a;
      v_nota := case when s.pari = 'supp_a' then 'Supplementari senza gol: passa la meglio piazzata, '
                   else 'Parità: passa la meglio piazzata, ' end || (select nome from public.club where id = w);
    end if;
  end if;
  update public.sp_sfide set vince = w, perde = case when w = s.a then s.b else s.a end,
    nota = coalesce(v_nota, case when s.formato = 'ar' then 'Totale ' || greatest(ga, gb) || '-' || least(ga, gb) || ': passa ' else 'Passa ' end
      || (select nome from public.club where id = w)) where id = s.id;
  if ult.vince is null then update public.partite set vince = w where id = ult.id; end if;
  -- premio a chi passa (solo club dei manager; la finale e la promozione si pagano a fine stagione)
  select manager_id into mid from public.club where id = w;
  if mid is not null and s.comp = 'playoff' then
    perform public.lm_movimento(w, s.nome || ': turno passato', 300000, ult.id);
  end if;
end $$;

-- 7) incassi di una partita di spareggio: biglietti in casa e premio vittoria (niente stipendi né sponsor)
create or replace function public.lm_sp_incassi(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; cid int; k public.club; inc jsonb; s public.sp_sfide;
begin
  select * into p from public.partite where id = p_partita;
  select * into s from public.sp_sfide where id = p.sfida_id;
  foreach cid in array array[p.casa, p.trasferta] loop
    select * into k from public.club where id = cid for update;
    if k.manager_id is null then continue; end if;
    if cid = p.casa and not p.neutro then
      inc := public.lm_incasso(k, k.prezzo_coppe, true);
      perform public.lm_movimento(cid, 'Biglietti ' || s.nome || ' (' || (inc->>'spettatori') || ' spettatori)', (inc->>'biglietti')::bigint, p.id);
      if (inc->>'negozio')::int > 0 then perform public.lm_movimento(cid, 'Negozio', (inc->>'negozio')::bigint, p.id); end if;
    end if;
    if (cid = p.casa and p.gol_casa > p.gol_trasferta) or (cid = p.trasferta and p.gol_trasferta > p.gol_casa) then
      perform public.lm_movimento(cid, s.nome || ': vittoria', 100000, p.id);
    end if;
  end loop;
end $$;

-- 8) crea il turno p_fase di una categoria (se non c'è niente da giocare, la categoria è finita)
create or replace function public.lm_sp_fase(p_stagione int, p_cat int, p_fase int) returns int
language plpgsql volatile security definer set search_path = public as $$
declare k public.categorie; q timestamptz; n int := 0; g record; gid int; maxl int;
  P int[]; PT int[]; ids int[]; w int[]; mq int; teste int[]; altri int[]; i int; wa int; wb int; s1 public.sp_sfide; s2 public.sp_sfide;
  pre text;
begin
  select * into k from public.categorie where id = p_cat;
  select max(livello) into maxl from public.categorie where paese = k.paese;
  q := public.lm_sp_quando(p_stagione, p_cat);
  update public.sp_cat set fase = p_fase where stagione_id = p_stagione and categoria_id = p_cat;
  if k.paese <> 'it' then update public.sp_cat set finito = true where stagione_id = p_stagione and categoria_id = p_cat; return 0; end if;

  if k.livello = 1 then
    -- SERIE A: spareggi solo a pari punti (salvezza 17ª-18ª, titolo 1ª-2ª), gara secca in campo neutro
    if p_fase = 1 then
      select id into gid from public.gironi where categoria_id = p_cat limit 1;
      select array_agg(club_id order by pos), array_agg(punti order by pos) into P, PT from public.lm_sp_tab(gid);
      if array_length(P, 1) >= 18 and PT[17] = PT[18] then
        perform public.lm_sp_crea(p_stagione, p_cat, gid, 'spareggio', 1, 'salvezza', 'Spareggio salvezza ' || k.nome, 1, P[17], P[18], 'secca', 'supp_rig', true, q); n := n + 1;
      end if;
      if array_length(P, 1) >= 2 and PT[1] = PT[2] then
        perform public.lm_sp_crea(p_stagione, p_cat, gid, 'spareggio', 1, 'titolo', 'Spareggio per il titolo ' || k.nome, 2, P[1], P[2], 'secca', 'supp_rig', true, q); n := n + 1;
      end if;
    end if;

  elsif k.livello = 2 then
    -- SERIE B
    select id into gid from public.gironi where categoria_id = p_cat limit 1;
    select array_agg(club_id order by pos), array_agg(punti order by pos) into P, PT from public.lm_sp_tab(gid);
    pre := 'Playoff ' || k.nome || ' · ';
    if p_fase = 1 then
      if array_length(P, 1) >= 8 and PT[3] - PT[4] < 14 then
        perform public.lm_sp_crea(p_stagione, p_cat, gid, 'playoff', 1, 'prel58', pre || 'turno preliminare', 1, P[5], P[8], 'secca', 'supp_a', false, q);
        perform public.lm_sp_crea(p_stagione, p_cat, gid, 'playoff', 1, 'prel67', pre || 'turno preliminare', 2, P[6], P[7], 'secca', 'supp_a', false, q);
        n := n + 2;
      end if;
      if k.livello < maxl and array_length(P, 1) >= 17 and PT[16] - PT[17] <= 4 then
        perform public.lm_sp_crea(p_stagione, p_cat, gid, 'playout', 1, 'playout', 'Playout ' || k.nome, 3, P[16], P[17], 'ar', 'a', false, q);
        n := n + 1;
      end if;
    elsif p_fase = 2 then
      select * into s1 from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat and chiave = 'prel67';
      select * into s2 from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat and chiave = 'prel58';
      if s1.id is not null then
        perform public.lm_sp_crea(p_stagione, p_cat, gid, 'playoff', 2, 'semi1', pre || 'semifinale', 1, P[3], s1.vince, 'ar', 'a', false, q);
        perform public.lm_sp_crea(p_stagione, p_cat, gid, 'playoff', 2, 'semi2', pre || 'semifinale', 2, P[4], s2.vince, 'ar', 'a', false, q);
        n := n + 2;
      end if;
    elsif p_fase = 3 then
      select * into s1 from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat and chiave = 'semi1';
      select * into s2 from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat and chiave = 'semi2';
      if s1.id is not null then
        wa := s1.vince; wb := s2.vince;
        if array_position(P, wa) > array_position(P, wb) then i := wa; wa := wb; wb := i; end if;
        perform public.lm_sp_crea(p_stagione, p_cat, gid, 'playoff', 3, 'fin', pre || 'finale', 1, wa, wb, 'ar',
          case when PT[array_position(P, wa)] = PT[array_position(P, wb)] then 'supp_rig' else 'a' end, false, q);
        n := n + 1;
      end if;
    end if;

  else
    -- SERIE C (e serie più basse con più gironi): la prima sale, playoff dalla 2ª alla 10ª
    pre := 'Playoff ' || k.nome || ' · ';
    -- la «Coppa Italia di C» non c'è: il suo posto va alla migliore quarta dei gironi
    select t4.club_id into mq from public.gironi gg, lateral (select * from public.lm_sp_tab(gg.id) where pos = 4) t4
      where gg.categoria_id = p_cat order by t4.punti desc, t4.dr desc, t4.gf desc, t4.club_id limit 1;
    if p_fase = 1 then
      for g in select id, numero from public.gironi where categoria_id = p_cat order by numero loop
        select array_agg(club_id order by pos) into P from public.lm_sp_tab(g.id);
        if array_length(P, 1) < 10 then continue; end if;
        perform public.lm_sp_crea(p_stagione, p_cat, g.id, 'playoff', 1, 'g1_' || g.numero || '_1', pre || 'fase a gironi, 1° turno', g.numero * 10 + 1, P[5], P[10], 'secca', 'a', false, q);
        perform public.lm_sp_crea(p_stagione, p_cat, g.id, 'playoff', 1, 'g1_' || g.numero || '_2', pre || 'fase a gironi, 1° turno', g.numero * 10 + 2, P[6], P[9], 'secca', 'a', false, q);
        perform public.lm_sp_crea(p_stagione, p_cat, g.id, 'playoff', 1, 'g1_' || g.numero || '_3', pre || 'fase a gironi, 1° turno', g.numero * 10 + 3, P[7], P[8], 'secca', 'a', false, q);
        n := n + 3;
      end loop;
    elsif p_fase = 2 then
      for g in select id, numero from public.gironi where categoria_id = p_cat order by numero loop
        select array_agg(club_id order by pos) into P from public.lm_sp_tab(g.id);
        select array_agg(s.vince order by array_position(P, s.vince)) into w from public.sp_sfide s
          where s.stagione_id = p_stagione and s.categoria_id = p_cat and s.fase = 1 and s.girone_id = g.id;
        if w is null then continue; end if;
        if P[4] = mq then
          perform public.lm_sp_crea(p_stagione, p_cat, g.id, 'playoff', 2, 'g2_' || g.numero || '_1', pre || 'fase a gironi, 2° turno', g.numero * 10 + 1, w[1], null, 'secca', 'a', false, q);
          perform public.lm_sp_crea(p_stagione, p_cat, g.id, 'playoff', 2, 'g2_' || g.numero || '_2', pre || 'fase a gironi, 2° turno', g.numero * 10 + 2, w[2], w[3], 'secca', 'a', false, q);
        else
          perform public.lm_sp_crea(p_stagione, p_cat, g.id, 'playoff', 2, 'g2_' || g.numero || '_1', pre || 'fase a gironi, 2° turno', g.numero * 10 + 1, P[4], w[3], 'secca', 'a', false, q);
          perform public.lm_sp_crea(p_stagione, p_cat, g.id, 'playoff', 2, 'g2_' || g.numero || '_2', pre || 'fase a gironi, 2° turno', g.numero * 10 + 2, w[1], w[2], 'secca', 'a', false, q);
        end if;
        n := n + 2;
      end loop;
    elsif p_fase in (3, 4) then
      -- fase nazionale: teste di serie (3ª o 2ª di ogni girone, + Coppa Italia al 1° turno, + la migliore delle qualificate)
      select array_agg(vince order by public.lm_sp_rank(vince) desc, vince) into ids from public.sp_sfide
        where stagione_id = p_stagione and categoria_id = p_cat and fase = p_fase - 1;
      if ids is null then
        update public.sp_cat set finito = true where stagione_id = p_stagione and categoria_id = p_cat; return 0;
      end if;
      select array_agg(tt.club_id order by gg.numero) into teste from public.gironi gg, lateral (select * from public.lm_sp_tab(gg.id) where pos = case when p_fase = 3 then 3 else 2 end) tt
        where gg.categoria_id = p_cat;
      if p_fase = 3 and mq is not null then teste := teste || mq; end if;
      teste := teste || ids[1];
      select array_agg(x2 order by random()) into altri from unnest(ids[2:]) x2;
      for i in 1..least(array_length(teste, 1), coalesce(array_length(altri, 1), 0)) loop
        perform public.lm_sp_crea(p_stagione, p_cat, null, 'playoff', p_fase, 'n' || (p_fase - 2) || '_' || i,
          pre || 'fase nazionale, ' || (p_fase - 2) || '° turno', i, teste[i], altri[i], 'ar', 'a', false, q);
        n := n + 1;
      end loop;
    elsif p_fase = 5 then
      select array_agg(vince order by random()) into ids from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat and fase = 4;
      if array_length(ids, 1) = 4 then
        for i in 1..2 loop
          if public.lm_sp_rank(ids[2 * i - 1]) >= public.lm_sp_rank(ids[2 * i]) then
            perform public.lm_sp_crea(p_stagione, p_cat, null, 'playoff', 5, 'semi' || i, pre || 'Final Four, semifinale', i, ids[2 * i - 1], ids[2 * i], 'ar', 'a', false, q);
          else
            perform public.lm_sp_crea(p_stagione, p_cat, null, 'playoff', 5, 'semi' || i, pre || 'Final Four, semifinale', i, ids[2 * i], ids[2 * i - 1], 'ar', 'a', false, q);
          end if;
          n := n + 1;
        end loop;
      end if;
    elsif p_fase = 6 then
      select array_agg(vince order by public.lm_sp_rank(vince) desc, vince) into ids from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat and fase = 5;
      if array_length(ids, 1) = 2 then
        perform public.lm_sp_crea(p_stagione, p_cat, null, 'playoff', 6, 'fin', pre || 'Final Four, finale', 1, ids[1], ids[2], 'ar', 'supp_rig', false, q);
        n := n + 1;
      end if;
    end if;
    -- (le retrocessioni dalla Serie C in D non ci sono: nel gioco la Serie D non c'è)
  end if;

  if n = 0 then update public.sp_cat set finito = true where stagione_id = p_stagione and categoria_id = p_cat; end if;
  return n;
end $$;

-- 9) il motore: parte quando il campionato di una categoria è finito e va avanti turno dopo turno
create or replace function public.lm_spareggi_avanza() returns text
language plpgsql volatile security definer set search_path = public as $$
declare st public.stagioni; k record; sc public.sp_cat; s record; esito text := '';
begin
  select * into st from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  if st.id is null then return 'nessuna stagione'; end if;
  for k in select * from public.categorie order by paese, livello loop
    select * into sc from public.sp_cat where stagione_id = st.id and categoria_id = k.id;
    if sc.stagione_id is null then
      if not exists (select 1 from public.partite p join public.gironi g on g.id = p.girone_id where p.stagione_id = st.id and g.categoria_id = k.id) then continue; end if;
      if exists (select 1 from public.partite p join public.gironi g on g.id = p.girone_id where p.stagione_id = st.id and g.categoria_id = k.id and p.stato <> 'finita') then continue; end if;
      insert into public.sp_cat (stagione_id, categoria_id) values (st.id, k.id) on conflict do nothing;
      esito := esito || k.nome || ': ' || public.lm_sp_fase(st.id, k.id, 1) || ' sfide. ';
    elsif not sc.finito then
      for s in select id from public.sp_sfide where stagione_id = st.id and categoria_id = k.id and fase = sc.fase and vince is null loop
        perform public.lm_sp_risolvi(s.id);
      end loop;
      if not exists (select 1 from public.sp_sfide where stagione_id = st.id and categoria_id = k.id and fase = sc.fase and vince is null) then
        esito := esito || k.nome || ' turno ' || (sc.fase + 1) || ': ' || public.lm_sp_fase(st.id, k.id, sc.fase + 1) || ' sfide. ';
      end if;
    end if;
  end loop;
  return coalesce(nullif(esito, ''), 'niente da fare');
end $$;

-- 10) obiettivi della società per gironi da 20 (e con playoff e playout veri)
create or replace function public.lm_obiettivo_calc(p_club integer) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r int; liv int; n int; ult boolean;
begin
  select k.pos, k.n into r, n from (
    select c.id, rank() over (order by public.lm_forza(c.id) desc) pos, count(*) over () n
    from public.club c where c.girone_id = (select girone_id from public.club where id = p_club)) k where k.id = p_club;
  select ca.livello, ca.livello >= (select max(livello) from public.categorie where paese = ca.paese) into liv, ult
    from public.club c join public.gironi g on g.id = c.girone_id join public.categorie ca on ca.id = g.categoria_id where c.id = p_club;
  return case
    when r <= (case when liv = 3 then 1 else 2 end) then jsonb_build_object('max', case when liv = 3 then 1 else 2 end,
      'testo', case when liv = 1 then 'Primi 2 posti' when liv = 3 then 'Promozione (primo posto)' else 'Promozione (primi 2)' end)
    when liv = 2 and r <= 8 then jsonb_build_object('max', 8, 'testo', 'Playoff (primi 8)')
    when liv = 3 and r <= 10 then jsonb_build_object('max', 10, 'testo', 'Playoff (primi 10)')
    when liv = 1 and r <= round(n * 0.3) then jsonb_build_object('max', round(n * 0.3)::int, 'testo', 'Zona coppe (primi ' || round(n * 0.3) || ')')
    when r <= round(n * 0.6) then jsonb_build_object('max', round(n * 0.6)::int, 'testo', 'Metà classifica (primi ' || round(n * 0.6) || ')')
    when ult then jsonb_build_object('max', n - 3, 'testo', 'Salvezza tranquilla (primi ' || (n - 3) || ')')
    when liv = 2 then jsonb_build_object('max', n - 5, 'testo', 'Salvezza senza playout (primi ' || (n - 5) || ')')
    else jsonb_build_object('max', n - 3, 'testo', 'Salvezza (primi ' || (n - 3) || ')') end;
end $$;

-- 11) premi della promozione e carriera: contano i verdetti veri (esito), non più «i primi 2»
create or replace function public.lm_trg_promozione() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.esito = 'su' then
    perform public.lm_dai_carta((select manager_id from public.club where id = new.club_id), 'oro', 'Promozione');
  end if;
  return new;
end $$;

-- 12) il verdetto di un club a fine stagione: 'su', 'giu' o niente
create or replace function public.lm_sp_esito(p_stagione int, p_club int, p_cat int, p_paese text, p_liv int, p_pos int, p_n int, p_ultima boolean) returns text
language plpgsql stable security definer set search_path = public as $$
declare fin int; po int; haspo boolean; haspl boolean;
begin
  select vince into fin from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat and comp = 'playoff' and chiave = 'fin';
  select perde into po from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat and comp = 'playout';
  haspo := exists (select 1 from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat and comp = 'playout');
  haspl := exists (select 1 from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat and comp = 'playoff');
  if p_paese = 'it' then
    if p_liv = 1 then
      return case when not p_ultima and p_pos > p_n - 3 then 'giu' end;
    elsif p_liv = 2 then
      if p_pos <= 2 or p_club = fin or (not haspl and p_pos = 3) then return 'su'; end if;
      if not p_ultima and (p_pos > p_n - 3 or p_club = po or (not haspo and p_pos = p_n - 3)) then return 'giu'; end if;
      return null;
    else
      if p_pos = 1 or p_club = fin then return 'su'; end if;
      return case when not p_ultima and p_pos = p_n then 'giu' end;
    end if;
  end if;
  if p_pos <= 2 and p_liv > 1 then return 'su'; end if;
  return case when not p_ultima and p_pos > p_n - 3 then 'giu' end;
end $$;

-- 13) carriera a fine stagione: promozione e retrocessione dai verdetti veri
create or replace function public.lm_trg_carriera_piazz() returns trigger
language plpgsql security definer set search_path = public as $$
declare c public.club; d int := 0; v_esito text; txt text := ''; omax int;
begin
  select * into c from public.club where id = new.club_id;
  if c.manager_id is null then return new; end if;
  omax := coalesce((c.obiettivo->>'max')::int, 10);
  if new.posizione <= omax then d := d + 40; txt := 'Obiettivo raggiunto (+40). '; else txt := 'Obiettivo mancato. '; end if;
  if new.esito = 'su' then d := d + 120; txt := txt || 'Promozione (+120)! '; v_esito := 'promosso';
  elsif new.esito = 'giu' then d := d - 100; txt := txt || 'Retrocessione (−100). '; v_esito := 'retrocesso';
  else v_esito := 'salvo'; end if;
  if new.posizione = 1 then v_esito := 'campione'; end if;
  update public.manager set reputazione = greatest(0, reputazione + d), cambi_n = 0, cambi_stagione = null where id = c.manager_id;
  update public.carriera set posizione = new.posizione, esito = v_esito
    where manager_id = c.manager_id and club_id = c.id and stagione_id = new.stagione_id;
  perform public.lm_posta(c.manager_id, '📅', 'La società', 'Stagione finita: ' || new.posizione || '° posto', txt, 'stagione');
  return new;
end $$;

-- 14) tabellone degli spareggi per il telefono
create or replace function public.lm_spareggi(p_cat int) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'stato', (select to_jsonb(sc) from public.sp_cat sc join public.stagioni st on st.id = sc.stagione_id and st.stato = 'attiva' where sc.categoria_id = p_cat),
    'sfide', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'comp', s.comp, 'fase', s.fase, 'nome', s.nome, 'ord', s.ord, 'chiave', s.chiave,
        'a', s.a, 'b', s.b, 'formato', s.formato, 'neutro', s.neutro, 'vince', s.vince, 'nota', s.nota,
        'partite', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'casa', p.casa, 'trasferta', p.trasferta, 'inizio', p.inizio, 'stato', p.stato,
            'gol_casa', p.gol_casa, 'gol_trasferta', p.gol_trasferta, 'rig_casa', p.rig_casa, 'rig_trasferta', p.rig_trasferta, 'turno', p.turno) order by p.turno), '[]')
          from public.partite p where p.sfida_id = s.id)) order by s.fase, s.ord)
      from public.sp_sfide s join public.stagioni st on st.id = s.stagione_id and st.stato = 'attiva' where s.categoria_id = p_cat), '[]')) $$;
grant execute on function public.lm_spareggi(int) to anon, authenticated;
