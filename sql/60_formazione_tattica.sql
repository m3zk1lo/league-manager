-- La Scalata: formazione automatica per ruolo e tattica visibile in partita (si può rifare)
create or replace function public.lm_formazione_auto(p_club int, p_comp text default null, out titolari bigint[], out ruoli text[], out panchina bigint[])
language plpgsql stable set search_path = public as $$
declare posti text[] := public.lm_ruoli_modulo('4-4-2'); scelti bigint[] := array_fill(0::bigint, array[11]); r record; n int;
begin
  -- a ogni giro si riempie un posto: prima il ruolo esatto, poi stesso reparto, poi gli altri
  for n in 1..11 loop
    select s.i, g.id into r
      from generate_series(1, 11) s(i), public.giocatori g
      where g.club_id = p_club and scelti[s.i] = 0 and not (g.id = any(scelti))
      order by (public.lm_disponibile(g.infortunio_fino) and not public.lm_fuori(g.id, p_comp)) desc,
        ((g.ruolo = 'POR') = (posti[s.i] = 'POR')) desc,
        public.lm_resa(g.ruolo, posti[s.i]) desc,
        g.gen * (0.75 + 0.25 * g.fiato / 100.0) desc
      limit 1;
    exit when r.id is null;
    scelti[r.i] := r.id;
  end loop;
  titolari := array_remove(scelti, 0); ruoli := posti[1:coalesce(array_length(titolari, 1), 0)];
  select coalesce(array_agg(id order by gen desc), '{}') into panchina from (
    select id, gen from public.giocatori where club_id = p_club and not (id = any(titolari))
      and public.lm_disponibile(infortunio_fino) and not public.lm_fuori(id, p_comp) order by gen desc limit 7) x;
end $$;
revoke all on function public.lm_formazione_auto(int, text) from public, anon, authenticated;

-- la tattica che la mia squadra sta usando adesso
create or replace function public.lm_mia_tattica(p_partita bigint) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare p public.partite; cid int; side int; mn numeric; k int; st jsonb;
begin
  select id into cid from public.club where manager_id = auth.uid();
  select * into p from public.partite where id = p_partita;
  if cid is null or p.id is null or p.stato <> 'in_corso' or (p.casa <> cid and p.trasferta <> cid) then return null; end if;
  side := case when p.casa = cid then 0 else 1 end;
  mn := public.lm_minuto_ora(p);
  k := case when mn = 45.5 then 46 else floor(mn)::int + 1 end;
  select s into st from public.partite_stato where partita_id = p.id and minuto <= k order by minuto desc limit 1;
  if st is null then return null; end if;
  return jsonb_build_object('mentalita', (st->'ment'->>side)::int, 'passaggi', (st->'pass'->>side)::int, 'pressing', (st->'press'->>side)::int);
end $$;
revoke all on function public.lm_mia_tattica(bigint) from public, anon;
grant execute on function public.lm_mia_tattica(bigint) to authenticated;

select 'Formazione e tattica pronte' as esito;
