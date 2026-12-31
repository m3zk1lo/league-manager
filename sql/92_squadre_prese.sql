-- Nella scelta del club si vedono tutte le squadre, con il nome di chi le ha prese
create or replace function public.lm_club_iniziali() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager;
begin
  select * into m from public.manager where id = uid;
  if m.id is null then raise exception 'Crea prima il profilo'; end if;
  if not m.approvato then raise exception 'Aspetta che Luca approvi la tua richiesta'; end if;
  return coalesce((select jsonb_agg(x order by (x->>'stelle')::numeric desc, x->>'nome') from (
    select jsonb_build_object('id', k.id, 'nome', k.nome, 'citta', k.citta, 'colore1', k.colore1, 'colore2', k.colore2,
      'stemma_disegno', k.stemma_disegno, 'stemma_forma', k.stemma_forma, 'stadio', k.stadio_nome, 'posti', k.posti, 'tifosi', k.tifosi,
      'stelle', public.lm_stelle(round(public.lm_forza(k.id))::int), 'eta', (select round(avg(eta), 1) from public.giocatori where club_id = k.id),
      'budget', k.soldi, 'girone', g.numero, 'categoria', cat.nome, 'paese', cat.paese,
      'allenatore', (select nick from public.manager where id = k.manager_id),
      'giocate', (select giocate from public.classifica where club_id = k.id),
      'punti', (select punti from public.classifica where club_id = k.id),
      'posizione', (select z.pos from (select cl.club_id, rank() over (order by cl.punti desc, cl.gol_fatti - cl.gol_subiti desc, cl.gol_fatti desc) pos
                    from public.classifica cl where cl.girone_id = k.girone_id) z where z.club_id = k.id)) x
    from (select distinct on (paese) * from public.categorie where paese in ('it','en','es','de','fr') order by paese, livello desc) cat
    join public.gironi g on g.categoria_id = cat.id
    join public.club k on k.girone_id = g.id) q), '[]'::jsonb);
end $$;

select 'Squadre prese visibili' as esito;
