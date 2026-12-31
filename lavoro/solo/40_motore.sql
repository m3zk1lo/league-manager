create table if not exists public.ue_nazione (club_id int primary key references public.club(id) on delete cascade, naz text not null);
create table if not exists public.ue_prima (codice text not null, club_id int not null references public.club(id) on delete cascade, primary key (club_id));
alter table public.ue_nazione enable row level security;
alter table public.ue_prima enable row level security;
delete from public.ue_nazione; delete from public.ue_prima;
insert into public.ue_nazione (club_id, naz) select c.id, v.naz from (values ('AC Sparta Praha','cz'), ('AEK Athens','gr'), ('APOEL FC','cy'), ('Dynamo Kyiv','ua'), ('FC Viktoria Plzeň','cz'), ('Ferencvárosi TC','hu'), ('GNK Dinamo Zagreb','hr'), ('HJK Helsinki','fi'), ('HNK Hajduk Split','hr'), ('Olympiacos FC','gr'), ('Omonia FC','cy'), ('PAOK FC','gr'), ('PFC Ludogorets 1945','bg'), ('Panathinaikos FC','gr'), ('Qarabağ FK','az'), ('SK Slavia Praha','cz'), ('Shakhtar Donetsk','ua')) v(nome, naz) join public.club c on c.nome = v.nome and c.paese = 'xx';
create or replace function public.lm_naz_giocatore(p_paese text, p_livello int) returns text
language plpgsql volatile as $$
declare quota numeric := case p_livello when 1 then 0.3 when 2 then 0.2 when 3 then 0.12 else 0.05 end;
begin
  if p_paese = 'xx' or random() < quota then
    return public.lm_pick(array_remove(array['it','en','es','de','fr','br','ar'], p_paese));
  end if;
  return p_paese;
end $$;

alter table public.coppe drop constraint if exists coppe_tipo_check;
alter table public.coppe add constraint coppe_tipo_check check (tipo in ('ko', 'eu', 'sup', 'it', 'ue'));

-- la classifica a 36 della fase campionato
create or replace function public.lm_ue_tab(p_coppa int) returns table(club_id int, pos int, giocate int, punti int, gf int, gs int, v int)
language sql stable security definer set search_path = public as $$
  with r as (
    select p.casa c, p.gol_casa f, p.gol_trasferta s from public.partite p join public.sp_sfide x on x.id = p.sfida_id where x.coppa_id = p_coppa and x.fase = 1 and p.stato = 'finita'
    union all
    select p.trasferta, p.gol_trasferta, p.gol_casa from public.partite p join public.sp_sfide x on x.id = p.sfida_id where x.coppa_id = p_coppa and x.fase = 1 and p.stato = 'finita'),
  t as (
    select i.club_id, i.rk, count(r.c)::int g, coalesce(sum(case when r.f > r.s then 3 when r.f = r.s then 1 else 0 end), 0)::int pt,
      coalesce(sum(r.f), 0)::int gf, coalesce(sum(r.s), 0)::int gs, (count(*) filter (where r.f > r.s))::int v
    from public.coppa_iscritte i left join r on r.c = i.club_id where i.coppa_id = p_coppa group by i.club_id, i.rk)
  select t.club_id, (row_number() over (order by t.pt desc, t.gf - t.gs desc, t.gf desc, t.v desc, t.rk))::int, t.g, t.pt, t.gf, t.gs, t.v from t $$;

-- sorteggio della fase campionato: p_n partite a testa, metà in casa, mai contro la stessa nazione né due volte la stessa
create or replace function public.lm_ue_sorteggio(p_coppa int, p_n int) returns int
language plpgsql volatile security definer set search_path = public as $$
declare c public.coppe; st public.stagioni; ids int[]; naz text[]; n int; giro int; r int; t int; i int; j int; ok boolean; cand int[];
  comp int[][]; usate boolean[]; presi boolean[]; visti boolean[]; q timestamptz; sid int; giorni int[]; v int; w int; x int; y int; k int := 0; a int; b int;
begin
  select * into c from public.coppe where id = p_coppa;
  select * into st from public.stagioni where id = c.stagione_id;
  select array_agg(i2.club_id order by i2.rk), array_agg(coalesce(u.naz, cl.paese) order by i2.rk) into ids, naz
    from public.coppa_iscritte i2 join public.club cl on cl.id = i2.club_id left join public.ue_nazione u on u.club_id = cl.id where i2.coppa_id = p_coppa;
  n := coalesce(array_length(ids, 1), 0);
  if n < 2 or n % 2 = 1 then return 0; end if;
  <<tutto>>
  for giro in 1..300 loop
    comp := array_fill(0, array[p_n, n]);        -- comp[turno][squadra] = avversaria
    usate := array_fill(false, array[n * n]);
    ok := true;
    for r in 1..p_n loop
      for t in 1..200 loop
        presi := array_fill(false, array[n]); ok := true;
        for i in select g from generate_series(1, n) g order by random() loop
          if presi[i] then continue; end if;
          select g into j from generate_series(1, n) g
            where g <> i and not presi[g] and naz[g] <> naz[i] and not usate[(i - 1) * n + g] order by random() limit 1;
          if j is null then ok := false; exit; end if;
          presi[i] := true; presi[j] := true; comp[r][i] := j; comp[r][j] := i;
        end loop;
        exit when ok;
      end loop;
      exit when not ok;
      for i in 1..n loop usate[(i - 1) * n + comp[r][i]] := true; end loop;
    end loop;
    exit tutto when ok;
  end loop;
  if not ok then raise exception 'Sorteggio non riuscito per %', c.nome; end if;
  giorni := case when p_n = 8 then array[2,4,6,7,9,10,12,13] else array[2,4,7,9,12,13] end;
  -- turni a coppie: si segue il giro di avversarie, così ognuna gioca una volta in casa e una fuori
  for r in 1..(p_n / 2) loop
    a := 2 * r - 1; b := 2 * r;
    visti := array_fill(false, array[n]);
    for i in 1..n loop
      v := i;
      while not visti[v] loop
        w := comp[a][v]; x := comp[b][w]; visti[v] := true; visti[w] := true;
        -- in casa: v (turno a) contro w; w (turno b) contro x
        foreach y in array array[1, 2] loop
          k := k + 1;
          q := greatest(((st.inizio + giorni[case y when 1 then a else b end] - 1) + time '18:00') at time zone 'Europe/Rome', public.lm_slot_dopo(now(), array[time '18:00']));
          sid := public.lm_sp_crea(c.stagione_id, null, null, 'coppa', 1, 'lega_' || k, c.nome || ' · Fase campionato · ' || (case y when 1 then a else b end) || 'ª', k,
            ids[case y when 1 then v else w end], ids[case y when 1 then w else x end], 'secca', 'a', false, q);
          update public.sp_sfide set coppa_id = c.id where id = sid;
        end loop;
        v := x;
      end loop;
    end loop;
  end loop;
  update public.coppe set fase = 1 where id = c.id;
  return k;
end $$;

-- chi gioca: la prima stagione le qualificate vere, poi le classifiche del gioco con gli stessi posti per nazione
create or replace function public.lm_crea_europee(p_stagione int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare st public.stagioni; prima public.stagioni; z record; q record; cid int; presi int[] := '{}'; scelti int[]; vinc int[]; storico boolean;
begin
  if to_regclass('public.ue_prima') is null then return 'niente'; end if;
  select * into st from public.stagioni where id = p_stagione;
  select * into prima from public.stagioni where numero < st.numero order by numero desc limit 1;
  storico := prima.id is not null and exists (select 1 from public.piazzamenti where stagione_id = prima.id);
  for z in select * from (values ('ucl', 'Champions League', '#1d4fd8', 8, 8), ('uel', 'Europa League', '#f97316', 4, 8), ('uecl', 'Conference League', '#14b8a6', 2, 6)) v(cod, nome, colore, peso, gare) loop
    if not storico then
      select array_agg(club_id) into scelti from public.ue_prima where codice = z.cod;
    else
      -- prima chi ha vinto una coppa europea (Champions ed Europa → Champions, Conference → Europa)
      select coalesce(array_agg(vincitore), '{}') into vinc from public.coppe
        where stagione_id = prima.id and vincitore is not null and not (vincitore = any(presi))
          and codice = any(case z.cod when 'ucl' then array['ucl','uel'] when 'uel' then array['uecl'] else array[]::text[] end);
      scelti := vinc; presi := presi || vinc;
      -- poi i posti di ogni nazione
      for q in select coalesce(u.naz, c.paese) naz, c.paese, count(*)::int n from public.ue_prima p join public.club c on c.id = p.club_id
               left join public.ue_nazione u on u.club_id = c.id where p.codice = z.cod group by 1, 2 order by 1 loop
        for cid in
          select c.id from public.club c left join public.ue_nazione u on u.club_id = c.id
            join public.gironi g on g.id = c.girone_id join public.categorie k on k.id = g.categoria_id
            left join public.piazzamenti pz on pz.club_id = c.id and pz.stagione_id = prima.id
          where c.paese = q.paese and coalesce(u.naz, c.paese) = q.naz and not (c.id = any(presi))
            and (q.paese = 'xx' and exists (select 1 from public.ue_prima p2 where p2.club_id = c.id) or q.paese <> 'xx' and coalesce(pz.livello, k.livello) = 1)
          order by pz.posizione nulls last, public.lm_forza(c.id) desc limit q.n
        loop scelti := scelti || cid; presi := presi || cid; end loop;
      end loop;
      -- sempre 36: fuori le più deboli, o dentro le più forti rimaste
      select array_agg(id) into scelti from (select id from unnest(scelti) id order by (id = any(vinc)) desc, public.lm_forza(id) desc limit 36) x;
      if coalesce(array_length(scelti, 1), 0) < 36 then
        for cid in select c.id from public.club c join public.gironi g on g.id = c.girone_id join public.categorie k on k.id = g.categoria_id
          where k.livello = 1 and not (c.id = any(presi)) order by public.lm_forza(c.id) desc limit 36 - coalesce(array_length(scelti, 1), 0)
        loop scelti := scelti || cid; presi := presi || cid; end loop;
      end if;
    end if;
    if coalesce(array_length(scelti, 1), 0) < 2 then continue; end if;
    insert into public.coppe (stagione_id, codice, nome, tipo, paese, colore, chi, n_turni, giorni, premio_talenti, peso)
      values (p_stagione, z.cod, z.nome, 'ue', null, z.colore, '36 squadre d''Europa', 6, '{2,14,16,18,20,22}', 0, z.peso)
      returning id into cid;
    insert into public.coppa_iscritte (coppa_id, club_id, rk, entra)
      select cid, x.id, (row_number() over (order by public.lm_forza(x.id) desc, x.id))::int, 1 from unnest(scelti) x(id);
    perform public.lm_ue_sorteggio(cid, z.gare);
  end loop;
  return 'Coppe europee create';
end $$;

-- un turno a eliminazione: 2 spareggi (9ª-24ª), 3 ottavi, 4 quarti, 5 semifinali, 6 finale
create or replace function public.lm_ue_fase(p_coppa int, p_fase int) returns int
language plpgsql volatile security definer set search_path = public as $$
declare c public.coppe; st public.stagioni; T int[]; W int[]; A int[] := '{}'; B int[] := '{}'; i int; m int; q timestamptz; ult timestamptz; nome text; sid int; giorno int;
begin
  select * into c from public.coppe where id = p_coppa;
  select * into st from public.stagioni where id = c.stagione_id;
  if p_fase in (2, 3) then select array_agg(x.club_id order by x.pos) into T from public.lm_ue_tab(p_coppa) x; end if;
  select array_agg(vince order by ord) into W from public.sp_sfide where coppa_id = p_coppa and fase = p_fase - 1;
  if p_fase = 2 then
    for i in 1..8 loop
      if T[8 + i] is not null and T[25 - i] is not null then A := A || T[8 + i]; B := B || T[25 - i]; end if;
    end loop;
  elsif p_fase = 3 then
    for i in 1..8 loop
      if T[i] is not null and W[9 - i] is not null then A := A || T[i]; B := B || W[9 - i]; end if;
    end loop;
  else
    m := coalesce(array_length(W, 1), 0);
    for i in 1..(m / 2) loop A := A || W[i]; B := B || W[m + 1 - i]; end loop;
  end if;
  update public.coppe set fase = p_fase where id = p_coppa;
  giorno := (array[14, 16, 18, 20, 22])[p_fase - 1];
  select max(p.inizio) into ult from public.partite p join public.sp_sfide s on s.id = p.sfida_id where s.coppa_id = p_coppa;
  q := greatest(((st.inizio + giorno - 1) + time '21:30') at time zone 'Europe/Rome',
                coalesce(public.lm_slot_dopo(ult, array[time '21:30']), '-infinity'), public.lm_slot_dopo(now(), array[time '21:30']));
  nome := c.nome || ' · ' || (array['Spareggi','Ottavi di finale','Quarti di finale','Semifinali','Finale'])[p_fase - 1];
  for i in 1..coalesce(array_length(A, 1), 0) loop
    sid := public.lm_sp_crea(c.stagione_id, null, null, 'coppa', p_fase, case when p_fase = 6 then 'fin' else 'u' || p_fase || '_' || i end, nome, i,
      A[i], B[i], case when p_fase = 6 then 'secca' else 'ar' end, 'supp_rig', p_fase = 6, q, q + interval '1 day');
    update public.sp_sfide set coppa_id = p_coppa where id = sid;
  end loop;
  return coalesce(array_length(A, 1), 0);
end $$;

create or replace function public.lm_coppe_ue_avanza() returns int
language plpgsql volatile security definer set search_path = public as $$
declare c public.coppe; s record; n int := 0; w int; p int;
begin
  for c in select * from public.coppe where tipo = 'ue' and stato = 'in_corso' and fase > 0 loop
    if c.fase = 1 then
      -- chi ha vinto ogni partita (il pari non dà vincitore)
      update public.sp_sfide s2 set vince = case when pt.gol_casa > pt.gol_trasferta then s2.a when pt.gol_trasferta > pt.gol_casa then s2.b end
        from public.partite pt where pt.sfida_id = s2.id and pt.stato = 'finita' and s2.coppa_id = c.id and s2.fase = 1;
      if exists (select 1 from public.partite pt join public.sp_sfide x on x.id = pt.sfida_id where x.coppa_id = c.id and x.fase = 1 and pt.stato <> 'finita') then continue; end if;
      perform public.lm_ue_fase(c.id, 2); n := n + 1; continue;
    end if;
    for s in select id from public.sp_sfide where coppa_id = c.id and fase = c.fase and vince is null loop
      perform public.lm_sp_risolvi(s.id);
    end loop;
    if exists (select 1 from public.sp_sfide where coppa_id = c.id and fase = c.fase and vince is null) then continue; end if;
    if c.fase >= 6 then
      select vince, perde into w, p from public.sp_sfide where coppa_id = c.id and fase = 6 limit 1;
      update public.coppe set stato = 'finita', vincitore = w where id = c.id;
      if w is not null then
        insert into public.trofei (club_id, coppa, nome, colore, stagione_id) values (w, c.codice, c.nome, c.colore, c.stagione_id);
        if (select manager_id from public.club where id = w) is not null then perform public.lm_movimento(w, c.nome || ': coppa vinta!', 1000000 * c.peso, null); end if;
      end if;
      if p is not null and (select manager_id from public.club where id = p) is not null then perform public.lm_movimento(p, c.nome || ': finale', 400000 * c.peso, null); end if;
    else
      perform public.lm_ue_fase(c.id, c.fase + 1);
    end if;
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.lm_ue_tab(int), public.lm_ue_sorteggio(int, int), public.lm_crea_europee(int), public.lm_ue_fase(int, int), public.lm_coppe_ue_avanza() from public, anon, authenticated;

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
  perform public.lm_crea_europee(p_stagione);
  return 'Coppe: Coppa Italia (' || n1 || ' squadre)' || case when cic is not null then ', Coppa Italia Serie C (' || n2 || ' squadre)' else '' end || '.';
end $$;
create or replace function public.lm_spareggi_avanza() returns text
language plpgsql volatile security definer set search_path = public as $$
declare st public.stagioni; k record; sc public.sp_cat; s record; esito text := '';
begin
  select * into st from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  if st.id is null then return 'nessuna stagione'; end if;
  perform public.lm_coppe_ue_avanza();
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
create or replace function public.lm_crea_calendario(p_stagione integer) returns text
language plpgsql security definer set search_path = public as $$
declare st public.stagioni; g record; t int[]; n int; r int; i int; a int; b int; rot int[]; n_part int := 0;
begin
  select * into st from public.stagioni where id = p_stagione;
  if st.id is null then raise exception 'Stagione non trovata'; end if;
  if exists (select 1 from public.partite where stagione_id = p_stagione and girone_id is not null) then
    return 'Il calendario di ' || st.nome || ' esiste già: non faccio niente.';
  end if;
  for g in select gi.id, c.livello from public.gironi gi join public.categorie c on c.id = gi.categoria_id where c.paese <> 'xx' loop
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
          values (p_stagione, g.id, r, a, b, public.lm_ora_giornata(st.inizio, r)),
                 (p_stagione, g.id, r + n - 1, b, a, public.lm_ora_giornata(st.inizio, r + n - 1));
        n_part := n_part + 2;
      end loop;
      rot := array[rot[1]] || rot[n:n] || rot[2:n - 1];   -- metodo del cerchio
    end loop;
  end loop;
  return 'Calendario di ' || st.nome || ': ' || n_part || ' partite.';
end $$;
revoke all on function public.lm_crea_coppe(int), public.lm_spareggi_avanza(), public.lm_crea_calendario(int) from public, anon, authenticated;
select codice as coppa, count(*) as squadre from public.ue_prima group by codice order by codice;
