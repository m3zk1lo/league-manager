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
