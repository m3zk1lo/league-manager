-- Scelta del primo club tra le serie più basse di tutti i paesi di partenza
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
      'giocate', (select giocate from public.classifica where club_id = k.id),
      'punti', (select punti from public.classifica where club_id = k.id),
      'posizione', (select z.pos from (select cl.club_id, rank() over (order by cl.punti desc, cl.gol_fatti - cl.gol_subiti desc, cl.gol_fatti desc) pos
                    from public.classifica cl where cl.girone_id = k.girone_id) z where z.club_id = k.id)) x
    from (select distinct on (paese) * from public.categorie where paese in ('it','en','es','de','fr') order by paese, livello desc) cat
    join public.gironi g on g.categoria_id = cat.id
    join public.club k on k.girone_id = g.id
    where k.manager_id is null) q), '[]'::jsonb);
end $$;

create or replace function public.lm_scegli_iniziale(p_club int) returns void
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); x jsonb;
begin
  if exists (select 1 from public.carriera where manager_id = uid) then raise exception 'Il primo club l''hai già scelto: ora cerca tra i club liberi'; end if;
  select e into x from jsonb_array_elements(public.lm_club_iniziali()) e where (e->>'id')::int = p_club;
  if x is null then raise exception 'Questo club non è più libero: ricarica'; end if;
  perform public.lm_prendi_club(uid, p_club, (x->>'budget')::bigint, 'Inizi la carriera in');
  update public.manager set paese = x->>'paese' where id = uid;
end $$;

select 'Scelta del club in 5 paesi pronta' as esito;
