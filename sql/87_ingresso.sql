-- Chi entra a stagione in corso: posizione e punti nella scelta del club, obiettivo adatto alla classifica.
-- Se si riesegue 39a o 33d va rieseguito anche questo file.
create or replace function public.lm_obiettivo_calc(p_club integer) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r int; pos int; g int; liv int; n int; ult boolean; estero boolean;
begin
  select k.pos, k.n into r, n from (
    select c.id, rank() over (order by public.lm_forza(c.id) desc) pos, count(*) over () n
    from public.club c where c.girone_id = (select girone_id from public.club where id = p_club)) k where k.id = p_club;
  -- chi arriva a stagione in corso: l'obiettivo tiene conto della classifica (può solo diventare più facile)
  select x.pos, x.giocate into pos, g from (
    select cl.club_id, cl.giocate, rank() over (order by cl.punti desc, cl.gol_fatti - cl.gol_subiti desc, cl.gol_fatti desc) pos
    from public.classifica cl where cl.girone_id = (select girone_id from public.club where id = p_club)) x where x.club_id = p_club;
  if g >= 4 and pos > r then
    r := round(r + (pos - r) * (0.5 + 0.5 * least(1.0, g / (2.0 * greatest(n - 1, 1)))));
  end if;
  select ca.livello, ca.livello >= (select max(livello) from public.categorie where paese = ca.paese) into liv, ult
    from public.club c join public.gironi g on g.id = c.girone_id join public.categorie ca on ca.id = g.categoria_id where c.id = p_club;
  select c.paese <> 'it' into estero from public.club c where c.id = p_club;
  if estero and liv > 1 and r <= 3 then return jsonb_build_object('max', 3, 'testo', 'Promozione (primi 3)'); end if;
  if estero and liv > 1 and r <= round(n * 0.4) then return jsonb_build_object('max', round(n * 0.4)::int, 'testo', 'Zona alta (primi ' || round(n * 0.4) || ')'); end if;
  if estero and liv > 1 and r <= round(n * 0.6) then return jsonb_build_object('max', round(n * 0.6)::int, 'testo', 'Metà classifica (primi ' || round(n * 0.6) || ')'); end if;
  if estero and liv > 1 then return jsonb_build_object('max', n - 3, 'testo', 'Salvezza (primi ' || (n - 3) || ')'); end if;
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

create or replace function public.lm_club_iniziali() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager; cat public.categorie;
begin
  select * into m from public.manager where id = uid;
  if m.id is null then raise exception 'Crea prima il profilo'; end if;
  if not m.approvato then raise exception 'Aspetta che Luca approvi la tua richiesta'; end if;
  select * into cat from public.categorie where paese = m.paese order by livello desc limit 1;
  return coalesce((select jsonb_agg(x order by (x->>'stelle')::numeric desc, x->>'nome') from (
    select jsonb_build_object('id', k.id, 'nome', k.nome, 'citta', k.citta, 'colore1', k.colore1, 'colore2', k.colore2,
      'stemma_disegno', k.stemma_disegno, 'stemma_forma', k.stemma_forma, 'stadio', k.stadio_nome, 'posti', k.posti, 'tifosi', k.tifosi,
      'stelle', public.lm_stelle(round(public.lm_forza(k.id))::int), 'eta', (select round(avg(eta), 1) from public.giocatori where club_id = k.id),
      'budget', k.soldi, 'girone', (select numero from public.gironi where id = k.girone_id), 'categoria', cat.nome,
      'giocate', (select giocate from public.classifica where club_id = k.id),
      'punti', (select punti from public.classifica where club_id = k.id),
      'posizione', (select z.pos from (select cl.club_id, rank() over (order by cl.punti desc, cl.gol_fatti - cl.gol_subiti desc, cl.gol_fatti desc) pos
                    from public.classifica cl where cl.girone_id = k.girone_id) z where z.club_id = k.id)) x
    from public.club k join public.gironi g on g.id = k.girone_id
    where g.categoria_id = cat.id and k.manager_id is null) q), '[]'::jsonb);
end $$;

select 'Ingresso a stagione in corso pronto' as esito;
