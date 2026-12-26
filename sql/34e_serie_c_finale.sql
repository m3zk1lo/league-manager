-- La Scalata tra amici · Passo 18 · parte finale
-- soldi dei club di Serie C, forza della categoria, classifica vuota
update public.club c set soldi = greatest(1500000, round(0.12 * (select coalesce(sum(valore), 0) from public.giocatori where club_id = c.id) / 100000) * 100000)
  where c.girone_id in (select g.id from public.gironi g join public.categorie k on k.id = g.categoria_id where k.paese = 'it' and k.livello = 3);
update public.categorie k set
  gen_min = (select percentile_disc(0.1) within group (order by gen) from public.giocatori p join public.club c on c.id = p.club_id join public.gironi g on g.id = c.girone_id where g.categoria_id = k.id),
  gen_max = (select percentile_disc(0.9) within group (order by gen) from public.giocatori p join public.club c on c.id = p.club_id join public.gironi g on g.id = c.girone_id where g.categoria_id = k.id)
  where k.paese = 'it' and k.livello = 3;
insert into public.classifica (club_id, girone_id) select id, girone_id from public.club on conflict do nothing;
select 'Serie C pronta: ' || (select count(*) from public.club) || ' club e ' || (select count(*) from public.giocatori) || ' giocatori in tutto' as esito;
