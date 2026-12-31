-- =====================================================================
-- La Scalata tra amici · ORARI NUOVI: tre appuntamenti al giorno
-- 10:30, 15:30 e 21:30. Due di campionato e uno di coppa; la coppa cambia orario a turno:
-- giorno 1 alle 15:30, giorno 2 alle 21:30, giorno 3 alle 10:30, poi da capo.
-- 38 giornate in 19 giorni. Coppe europee a eliminazione: giorni 15/17, 19/20, 21/22, 23/24, finale 25.
-- Vale per i calendari creati DA ADESSO in poi. Va eseguito dopo i passi 37 e 40. Si può rifare.
-- =====================================================================

-- l'orario della coppa nel giorno N della stagione (1 = primo giorno)
create or replace function public.lm_posto_coppa(p_giorno int) returns time
language sql immutable as $$
  select (array[time '15:30', time '21:30', time '10:30'])[((p_giorno - 1) % 3 + 3) % 3 + 1] $$;

create or replace function public.lm_ora_coppa(p_inizio date, p_giorno int) returns timestamptz
language sql immutable as $$
  select ((p_inizio + p_giorno - 1) + public.lm_posto_coppa(p_giorno)) at time zone 'Europe/Rome' $$;

-- campionato: 2 giornate al giorno, nei due orari che quel giorno non sono della coppa
create or replace function public.lm_ora_giornata(p_inizio date, p_k int) returns timestamptz
language sql immutable as $$
  select ((p_inizio + (p_k + 1) / 2 - 1) + h) at time zone 'Europe/Rome'
  from (select h, row_number() over (order by h) n from unnest(array[time '10:30', time '15:30', time '21:30']) h
        where h <> public.lm_posto_coppa((p_k + 1) / 2)) x
  where n = (p_k - 1) % 2 + 1 $$;

-- il prossimo orario (almeno 45 minuti dopo) di campionato e spareggi, oppure di coppa
create or replace function public.lm_slot_stagione(p_ts timestamptz, p_coppa boolean) returns timestamptz
language sql stable security definer set search_path = public as $$
  select min(x) from (
    select ((g.d + h) at time zone 'Europe/Rome') x
    from (select (p_ts at time zone 'Europe/Rome')::date + i d from generate_series(0, 4) i) g
    cross join unnest(array[time '10:30', time '15:30', time '21:30']) h
    where p_ts is not null and (h = public.lm_posto_coppa(g.d - coalesce((select inizio from public.stagioni where stato = 'attiva' order by numero desc limit 1), g.d) + 1)) = p_coppa) s
  where x >= p_ts + interval '45 minutes' $$;

create or replace function public.lm_slot_coppa(p_ts timestamptz) returns timestamptz
language sql stable security definer set search_path = public as $$
  select public.lm_slot_stagione(p_ts, true) $$;

-- spareggi e ritorni non di coppa (il secondo valore non serve più, resta per le funzioni già scritte)
create or replace function public.lm_slot_dopo(p_ts timestamptz, p_ore time[] default array[time '10:30', time '15:30']) returns timestamptz
language sql stable security definer set search_path = public as $$
  select public.lm_slot_stagione(p_ts, false) $$;

-- coppe italiane
create or replace function public.lm_cup_fase(p_coppa int, p_fase int) returns int
language plpgsql volatile security definer set search_path = public as $$
declare c public.coppe; st public.stagioni; d jsonb; L int[]; n int; j int := 0; q timestamptz; ult timestamptz; nome text; fin boolean; o int; m int; k int; sid int; rit timestamptz;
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
  -- giorno: quello del calendario della coppa, nell'orario di coppa di quel giorno, mai prima del turno precedente
  select max(p.inizio) into ult from public.partite p join public.sp_sfide s on s.id = p.sfida_id where s.coppa_id = c.id;
  q := greatest(public.lm_ora_coppa(st.inizio, (d->'giorni'->>(p_fase - 1))::int),
                coalesce(public.lm_slot_coppa(ult), '-infinity'), public.lm_slot_coppa(now()));
  if (d->'rit'->>(p_fase - 1))::int > 0 then
    rit := public.lm_ora_coppa(st.inizio, (q at time zone 'Europe/Rome')::date - st.inizio + 1 + (d->'rit'->>(p_fase - 1))::int);
  end if;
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
      L[o + k], L[o + m + 1 - k], d->'formato'->>(p_fase - 1), d->'pari'->>(p_fase - 1), (d->'neutro'->>(p_fase - 1))::boolean, q, rit);
    update public.sp_sfide set coppa_id = c.id where id = sid;
  end loop;
  return j;
end $$;

-- coppe europee: fase campionato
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
          q := greatest(public.lm_ora_coppa(st.inizio, giorni[case y when 1 then a else b end]), public.lm_slot_coppa(now()));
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

-- coppe europee: eliminazione diretta
create or replace function public.lm_ue_fase(p_coppa int, p_fase int) returns int
language plpgsql volatile security definer set search_path = public as $$
declare c public.coppe; st public.stagioni; T int[]; W int[]; A int[] := '{}'; B int[] := '{}'; i int; m int; q timestamptz; ult timestamptz; nome text; sid int; giorno int; rit timestamptz;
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
  giorno := (array[15, 19, 21, 23, 25])[p_fase - 1];
  select max(p.inizio) into ult from public.partite p join public.sp_sfide s on s.id = p.sfida_id where s.coppa_id = p_coppa;
  q := greatest(public.lm_ora_coppa(st.inizio, giorno), coalesce(public.lm_slot_coppa(ult), '-infinity'), public.lm_slot_coppa(now()));
  -- ritorno: negli spareggi due giorni dopo (il 16 è di Coppa Italia), poi il giorno dopo, sempre nell'orario di coppa di quel giorno
  rit := public.lm_ora_coppa(st.inizio, (q at time zone 'Europe/Rome')::date - st.inizio + 1 + case when p_fase = 2 then 2 else 1 end);
  nome := c.nome || ' · ' || (array['Spareggi','Ottavi di finale','Quarti di finale','Semifinali','Finale'])[p_fase - 1];
  for i in 1..coalesce(array_length(A, 1), 0) loop
    sid := public.lm_sp_crea(c.stagione_id, null, null, 'coppa', p_fase, case when p_fase = 6 then 'fin' else 'u' || p_fase || '_' || i end, nome, i,
      A[i], B[i], case when p_fase = 6 then 'secca' else 'ar' end, 'supp_rig', p_fase = 6, q, rit);
    update public.sp_sfide set coppa_id = p_coppa where id = sid;
  end loop;
  return coalesce(array_length(A, 1), 0);
end $$;

update public.coppe set giorni = '{2,15,19,21,23,25}' where tipo = 'ue';

revoke all on function public.lm_posto_coppa(int), public.lm_ora_coppa(date, int), public.lm_ora_giornata(date, int),
  public.lm_slot_stagione(timestamptz, boolean), public.lm_slot_coppa(timestamptz), public.lm_slot_dopo(timestamptz, time[]),
  public.lm_cup_fase(int, int), public.lm_ue_sorteggio(int, int), public.lm_ue_fase(int, int) from public, anon, authenticated;

select 'Orari nuovi pronti' as esito,
  (select count(*) from public.partite where stato = 'programmata' and not amichevole) as partite_gia_in_calendario;
