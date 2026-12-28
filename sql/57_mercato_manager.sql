-- 57: nella ricerca del mercato si vedono anche i giocatori dei manager veri
create or replace function public.lm_mercato_trova(p_nome text default null, p_cat int default null, p_club int default null, p_reparto text default null,
  p_eta int default null, p_stelle numeric default null, p_valore bigint default null) returns jsonb
language sql stable security definer set search_path = public as $$
  with f as (
    select g.id, g.gen, k.nome as club, ca.nome as camp
      from public.giocatori g join public.club k on k.id = g.club_id join public.gironi gi on gi.id = k.girone_id join public.categorie ca on ca.id = gi.categoria_id
     where k.id <> coalesce(public.lm_mio_club(), 0)
       and (coalesce(p_nome, '') = '' or public.lm_piatto(g.nome || ' ' || g.cognome) like '%' || public.lm_piatto(trim(p_nome)) || '%')
       and (p_cat is null or ca.id = p_cat) and (p_club is null or k.id = p_club)
       and (p_reparto is null or case when g.ruolo = 'POR' then 'POR' when g.ruolo in ('DC','TD','TS') then 'DIF' when g.ruolo in ('CDC','CC','COC','ED','ES') then 'CEN' else 'ATT' end = p_reparto)
       and (p_eta is null or g.eta <= p_eta) and (p_stelle is null or g.stelle >= p_stelle) and (p_valore is null or g.valore <= p_valore))
  select jsonb_build_object('n', (select count(*) from f), 'lista', coalesce((
    select jsonb_agg(jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta, 'gen', g.gen, 'stelle', g.stelle,
        'pot', public.lm_stelle(least(95, g.gen + greatest(0, 24 - g.eta) * 2)), 'valore', g.valore, 'stipendio', g.stipendio, 'nazione', g.nazione,
        'club', s.club, 'camp', s.camp, 'nick', (select m.nick from public.manager m join public.club kk on kk.manager_id = m.id where kk.id = g.club_id), 'rk', public.lm_rango(g), 'top', public.lm_rango(g) <= 2 and (select kk.manager_id is null from public.club kk where kk.id = g.club_id), 'prestito', g.prestito_da is not null) order by s.gen desc, s.id)
      from (select * from f order by gen desc, id limit 60) s join public.giocatori g on g.id = s.id), '[]'::jsonb)) $$;

-- controllo: il Perugia
select k.nome as squadra, (select count(*) from public.giocatori g where g.club_id = k.id) as giocatori,
  coalesce(m.nick, 'computer') as allenatore
from public.club k left join public.manager m on m.id = k.manager_id where k.nome = 'Perugia';
