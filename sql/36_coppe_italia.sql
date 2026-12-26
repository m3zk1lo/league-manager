-- =====================================================================
-- La Scalata tra amici · Passo 20: COPPA ITALIA e COPPA ITALIA SERIE C
-- Va eseguito DOPO il Passo 19 (playoff e playout): usa lo stesso motore.
-- Coppa Italia: 44 squadre (20 A, 20 B, 4 C). Coppa Italia Serie C: 60 squadre.
-- Le coppe nascono con la stagione nuova (lm_crea_coppe, chiamata da lm_avvia_stagione).
-- Si può rifare. File generato da sql/spareggi/mk36.py.
-- =====================================================================

-- 1) il motore degli spareggi ora gestisce anche le coppe
alter table public.sp_sfide alter column categoria_id drop not null;
alter table public.sp_sfide add column if not exists coppa_id int references public.coppe(id) on delete cascade;
create index if not exists sp_sfide_coppa_ix on public.sp_sfide (coppa_id, fase);
alter table public.sp_sfide drop constraint if exists sp_sfide_comp_check;
alter table public.sp_sfide add constraint sp_sfide_comp_check check (comp in ('playoff', 'playout', 'spareggio', 'coppa'));
alter table public.sp_sfide drop constraint if exists sp_sfide_pari_check;
alter table public.sp_sfide add constraint sp_sfide_pari_check check (pari in ('a', 'supp_a', 'supp_rig', 'rig'));
alter table public.coppe drop constraint if exists coppe_tipo_check;
alter table public.coppe add constraint coppe_tipo_check check (tipo in ('ko', 'eu', 'sup', 'it'));
alter table public.coppe add column if not exists fase int not null default 0;

-- chi gioca la coppa, in che ordine (rk 1 = più in alto) e da che turno entra
create table if not exists public.coppa_iscritte (
  coppa_id int not null references public.coppe(id) on delete cascade,
  club_id int not null references public.club(id) on delete cascade,
  rk int not null,
  entra int not null,
  primary key (coppa_id, club_id));
alter table public.coppa_iscritte enable row level security;
drop policy if exists leggi on public.coppa_iscritte;
create policy leggi on public.coppa_iscritte for select using (true);
grant select on public.coppa_iscritte to anon, authenticated;

-- 2) come è fatta ogni coppa: nomi dei turni, gara secca o andata e ritorno, pareggio, giorno della stagione
create or replace function public.lm_cup_def(p_codice text) returns jsonb
language sql immutable as $$
  select case p_codice
    when 'ci' then '{"nomi":["Turno preliminare","Trentaduesimi","Sedicesimi","Ottavi di finale","Quarti di finale","Semifinali","Finale"],
      "formato":["secca","secca","secca","secca","secca","ar","secca"], "pari":["rig","rig","rig","rig","rig","rig","supp_rig"],
      "neutro":[false,false,false,false,false,false,true], "giorni":[2,5,9,14,20,26,36]}'::jsonb
    when 'cic' then '{"nomi":["Primo turno","Secondo turno","Ottavi di finale","Quarti di finale","Semifinali","Finale"],
      "formato":["secca","secca","secca","secca","ar","ar"], "pari":["rig","rig","rig","rig","rig","supp_rig"],
      "neutro":[false,false,false,false,false,false], "giorni":[3,8,13,19,24,30]}'::jsonb
  end $$;

-- 3) crea le coppe di una stagione (sostituisce le coppe vecchie inventate)
create or replace function public.lm_crea_coppe(p_stagione int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare st public.stagioni; prima public.stagioni; ci int; cic int; vci int; vcic int; n1 int; n2 int; kc int;
begin
  select * into st from public.stagioni where id = p_stagione;
  select * into prima from public.stagioni where numero < st.numero order by numero desc limit 1;
  if not exists (select 1 from public.categorie where paese = 'it') then return 'Nessuna coppa.'; end if;
  delete from public.coppe where stagione_id = p_stagione;
  select vincitore into vci from public.coppe where stagione_id = prima.id and codice = 'ci';
  select vincitore into vcic from public.coppe where stagione_id = prima.id and codice = 'cic';
  select id into kc from public.categorie where paese = 'it' and livello = 3;

  -- Coppa Italia Serie C: le 60 di Serie C (ordine: vincitrice dell'anno prima, poi piazzamento dell'anno prima, poi forza)
  if kc is not null then
    insert into public.coppe (stagione_id, codice, nome, tipo, paese, colore, chi, n_turni, giorni, premio_talenti, peso)
      values (p_stagione, 'cic', 'Coppa Italia Serie C', 'it', 'it', '#3d8bff', 'Le squadre di Serie C', 6, '{3,8,13,19,24,30}', 0, 1)
      returning id into cic;
    insert into public.coppa_iscritte (coppa_id, club_id, rk, entra)
      select cic, x.id, x.rk, case when x.rk <= 4 then 2 else 1 end from (
        select c.id, (row_number() over (order by (c.id = vcic) desc nulls last, pz.livello nulls last, pz.posizione nulls last, public.lm_forza(c.id) desc, c.id))::int rk
        from public.club c join public.gironi g on g.id = c.girone_id
        left join public.piazzamenti pz on pz.club_id = c.id and pz.stagione_id = prima.id
        where g.categoria_id = kc) x;
    get diagnostics n2 = row_count;
  end if;

  -- Coppa Italia: 20 di A, 20 di B e le prime 4 della Coppa Italia Serie C qui sopra
  insert into public.coppe (stagione_id, codice, nome, tipo, paese, colore, chi, n_turni, giorni, premio_talenti, peso)
    values (p_stagione, 'ci', 'Coppa Italia', 'it', 'it', '#2e9e4f', 'Serie A, Serie B e 4 squadre di Serie C', 7, '{2,5,9,14,20,26,36}', 0, 3)
    returning id into ci;
  insert into public.coppa_iscritte (coppa_id, club_id, rk, entra)
    select ci, x.id, x.rk, case when x.rk <= 8 then 4 when x.rk <= 36 then 2 else 1 end from (
      select y.id, (row_number() over (order by (y.id = vci) desc nulls last, y.liv, y.pos nulls last, y.f desc, y.id))::int rk from (
        select c.id, coalesce(pz.livello, ca.livello) liv, pz.posizione pos, public.lm_forza(c.id) f
        from public.club c join public.gironi g on g.id = c.girone_id join public.categorie ca on ca.id = g.categoria_id
        left join public.piazzamenti pz on pz.club_id = c.id and pz.stagione_id = prima.id
        where ca.paese = 'it' and ca.livello <= 2
        union all
        select ci2.club_id, 3, ci2.rk, 0 from public.coppa_iscritte ci2 where ci2.coppa_id = cic and ci2.rk <= 4) y) x;
  get diagnostics n1 = row_count;

  perform public.lm_cup_fase(ci, 1);
  if cic is not null then perform public.lm_cup_fase(cic, 1); end if;
  return 'Coppe: Coppa Italia (' || n1 || ' squadre)' || case when cic is not null then ', Coppa Italia Serie C (' || n2 || ' squadre)' else '' end || '.';
end $$;

-- 4) un turno di coppa: chi entra ora + chi ha passato il turno prima, la più in alto contro la più in basso
create or replace function public.lm_cup_fase(p_coppa int, p_fase int) returns int
language plpgsql volatile security definer set search_path = public as $$
declare c public.coppe; st public.stagioni; d jsonb; L int[]; n int; j int := 0; q timestamptz; ult timestamptz; nome text; fin boolean; o int; m int; k int; sid int;
begin
  select * into c from public.coppe where id = p_coppa;
  select * into st from public.stagioni where id = c.stagione_id;
  d := public.lm_cup_def(c.codice);
  if p_fase > jsonb_array_length(d->'nomi') then return 0; end if;
  select array_agg(x.club_id order by x.rk) into L from (
    select ci.club_id, ci.rk from public.coppa_iscritte ci where ci.coppa_id = c.id and ci.entra = p_fase
    union
    select s.vince, ci.rk from public.sp_sfide s join public.coppa_iscritte ci on ci.coppa_id = c.id and ci.club_id = s.vince
      where s.coppa_id = c.id and s.fase = p_fase - 1) x;
  n := coalesce(array_length(L, 1), 0);
  update public.coppe set fase = p_fase where id = c.id;
  if n = 0 then return 0; end if;
  -- giorno: quello del calendario della coppa, mai prima del giorno dopo il turno precedente, alle 18:30
  select max(p.inizio) into ult from public.partite p join public.sp_sfide s on s.id = p.sfida_id where s.coppa_id = c.id;
  q := greatest((((st.inizio + (d->'giorni'->>(p_fase - 1))::int) + time '18:30') at time zone 'Europe/Rome'),
                coalesce((((ult at time zone 'Europe/Rome')::date + 1) + time '18:30') at time zone 'Europe/Rome', '-infinity'),
                now() + interval '10 minutes');
  nome := c.nome || ' · ' || (d->'nomi'->>(p_fase - 1));
  fin := p_fase = jsonb_array_length(d->'nomi');
  o := n % 2;   -- numero dispari: la più in alto passa senza giocare
  if o = 1 then
    sid := public.lm_sp_crea(c.stagione_id, null, null, 'coppa', p_fase, 'f' || p_fase || '_0', nome, 0, L[1], null, 'secca', 'rig', false, q);
    update public.sp_sfide set coppa_id = c.id where id = sid;
  end if;
  m := n - o;
  for k in 1..(m / 2) loop   -- la k-esima più in alto contro la k-esima più in basso, in casa la più in alto
    j := j + 1;
    sid := public.lm_sp_crea(c.stagione_id, null, null, 'coppa', p_fase, case when fin then 'fin' else 'f' || p_fase || '_' || k end, nome, k,
      L[o + k], L[o + m + 1 - k], d->'formato'->>(p_fase - 1), d->'pari'->>(p_fase - 1), (d->'neutro'->>(p_fase - 1))::boolean, q);
    update public.sp_sfide set coppa_id = c.id where id = sid;
  end loop;
  return j;
end $$;

-- 5) le coppe vanno avanti: turno finito → turno dopo; finale finita → trofeo e premi
create or replace function public.lm_coppe_ita_avanza() returns int
language plpgsql volatile security definer set search_path = public as $$
declare c public.coppe; s record; n int := 0; w int; p int; d jsonb; mid uuid;
begin
  for c in select * from public.coppe where tipo = 'it' and stato = 'in_corso' and fase > 0 loop
    for s in select id from public.sp_sfide where coppa_id = c.id and fase = c.fase and vince is null loop
      perform public.lm_sp_risolvi(s.id);
    end loop;
    if exists (select 1 from public.sp_sfide where coppa_id = c.id and fase = c.fase and vince is null) then continue; end if;
    d := public.lm_cup_def(c.codice);
    if c.fase >= jsonb_array_length(d->'nomi') then
      select vince, perde into w, p from public.sp_sfide where coppa_id = c.id and fase = c.fase limit 1;
      update public.coppe set stato = 'finita', vincitore = w where id = c.id;
      if w is not null then
        insert into public.trofei (club_id, coppa, nome, colore, stagione_id) values (w, c.codice, c.nome, c.colore, c.stagione_id);
        if (select manager_id from public.club where id = w) is not null then perform public.lm_movimento(w, c.nome || ': coppa vinta!', 1000000 * c.peso, null); end if;
      end if;
      if p is not null and (select manager_id from public.club where id = p) is not null then perform public.lm_movimento(p, c.nome || ': finale', 400000 * c.peso, null); end if;
    else
      perform public.lm_cup_fase(c.id, c.fase + 1);
    end if;
    n := n + 1;
  end loop;
  return n;
end $$;

-- 6) tabellone di una coppa per il telefono
create or replace function public.lm_coppa_sfide(p_coppa int) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'comp', s.comp, 'fase', s.fase, 'nome', s.nome, 'ord', s.ord, 'chiave', s.chiave,
      'a', s.a, 'b', s.b, 'formato', s.formato, 'neutro', s.neutro, 'vince', s.vince, 'nota', s.nota,
      'partite', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'casa', p.casa, 'trasferta', p.trasferta, 'inizio', p.inizio, 'stato', p.stato,
          'gol_casa', p.gol_casa, 'gol_trasferta', p.gol_trasferta, 'rig_casa', p.rig_casa, 'rig_trasferta', p.rig_trasferta, 'turno', p.turno) order by p.turno), '[]')
        from public.partite p where p.sfida_id = s.id)) order by s.fase desc, s.ord), '[]')
  from public.sp_sfide s where s.coppa_id = p_coppa $$;
grant execute on function public.lm_coppa_sfide(int) to anon, authenticated;


-- 7) chi passa: anche i rigori subito (coppe)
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
    if w is null and s.pari in ('supp_rig', 'rig') then
      perform public.lm_rigori(ult.id);
      select vince into w from public.partite where id = ult.id;
      v_nota := case when s.pari = 'rig' then 'Pari: rigori, passa ' else 'Supplementari senza gol, poi i rigori: passa ' end || (select nome from public.club where id = w);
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
  if mid is not null and s.comp = 'coppa' and s.chiave <> 'fin' then
    perform public.lm_movimento(w, s.nome || ': turno passato', 150000 * coalesce((select peso from public.coppe where id = s.coppa_id), 1), ult.id);
  end if;
end $$;

-- 8) i playoff di Serie C usano la vincitrice della Coppa Italia Serie C
create or replace function public.lm_sp_posto_cic(p_stagione int, p_cat int) returns int
language plpgsql stable security definer set search_path = public as $$
declare cv int; cf int; x int; p int; g int;
begin
  select s.vince, s.perde into cv, cf from public.coppe c join public.sp_sfide s on s.coppa_id = c.id and s.chiave = 'fin'
    where c.stagione_id = p_stagione and c.codice = 'cic' and c.stato = 'finita';
  if cv is not null then
    foreach x in array array[cv, cf] loop
      select t.pos, c.girone_id into p, g from public.club c, lateral (select * from public.lm_sp_tab(c.girone_id)) t where c.id = x and t.club_id = x;
      if p > 10 and g in (select id from public.gironi where categoria_id = p_cat) then return x; end if;
    end loop;
    select c.girone_id into g from public.club c where c.id = cv;
    select club_id into x from public.lm_sp_tab(g) where pos = 4;
    if x is not null then return x; end if;
  end if;
  select t4.club_id into x from public.gironi gg, lateral (select * from public.lm_sp_tab(gg.id) where pos = 4) t4
    where gg.categoria_id = p_cat order by t4.punti desc, t4.dr desc, t4.gf desc, t4.club_id limit 1;
  return x;
end $$;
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
    -- il posto della Coppa Italia Serie C: la vincitrice; se è già promossa o già nei playoff la finalista;
    -- se anche lei, la 4ª del girone della vincitrice. Se la coppa non c'è o non è finita: la migliore quarta.
    mq := public.lm_sp_posto_cic(p_stagione, p_cat);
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

-- 9) il motore fa andare avanti anche le coppe
create or replace function public.lm_spareggi_avanza() returns text
language plpgsql volatile security definer set search_path = public as $$
declare st public.stagioni; k record; sc public.sp_cat; s record; esito text := '';
begin
  select * into st from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  if st.id is null then return 'nessuna stagione'; end if;
  perform public.lm_coppe_ita_avanza();   -- coppe italiane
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


-- 10) le funzioni interne non si chiamano dal telefono
revoke all on function public.lm_crea_coppe(int), public.lm_cup_fase(int, int), public.lm_coppe_ita_avanza(), public.lm_sp_posto_cic(int, int),
  public.lm_sp_risolvi(int), public.lm_sp_fase(int, int, int), public.lm_spareggi_avanza() from public, anon, authenticated;

select 'Coppe pronte: partiranno con la stagione nuova' as esito;

