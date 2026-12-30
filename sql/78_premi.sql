-- Passo: PREMI DI FINE STAGIONE, con cifre vicine a quelle vere. Si può rieseguire.
create table if not exists public.premi (
  id bigserial primary key,
  stagione_id int not null references public.stagioni(id) on delete cascade,
  categoria_id int,                       -- null = tutto il gioco (Pallone d'oro)
  tipo text not null,                     -- marcatore assist portiere difensore centrocampista pallone
  giocatore_id bigint not null,
  nome text not null,
  club_id int references public.club(id) on delete set null,
  club_nome text not null,
  lega text not null,
  valore text not null,
  unique nulls not distinct (stagione_id, categoria_id, tipo));
alter table public.premi enable row level security;
drop policy if exists leggi on public.premi;
create policy leggi on public.premi for select using (true);
revoke all on public.premi from anon, authenticated;
grant select on public.premi to anon, authenticated;

-- soldi per il piazzamento in prima divisione (come i diritti TV 2025/26)
create or replace function public.lm_premio_posto(p int) returns bigint language sql immutable as $$
  select (array[157,132,113,94,81,69,56,50,44,38,31,28,25,22,19,16,13,9,6,3])[least(greatest(p, 1), 20)] * 100000::bigint $$;

-- finali delle coppe
create or replace function public.lm_premio_finale(p_codice text, p_vinta boolean) returns bigint language sql immutable as $$
  select case p_codice
    when 'ci' then case when p_vinta then 4400000 else 1900000 end
    when 'ucl' then case when p_vinta then 25000000 else 18500000 end
    when 'uel' then case when p_vinta then 13000000 else 7000000 end
    when 'uecl' then case when p_vinta then 7000000 else 4000000 end
    else case when p_vinta then 1000000 else 400000 end end::bigint $$;

-- si chiama da lm_fine_stagione, prima di spostare squadre e giocatori
create or replace function public.lm_premi_stagione(p_stagione int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare r record; n int := 0;
begin
  if exists (select 1 from public.premi where stagione_id = p_stagione) then return 'Premi già assegnati'; end if;

  -- 1) soldi del campionato (solo club dei manager)
  for r in select pz.club_id, pz.livello, pz.posizione, pz.esito from public.piazzamenti pz
           join public.club c on c.id = pz.club_id where pz.stagione_id = p_stagione and c.manager_id is not null loop
    if r.livello = 1 then
      perform public.lm_movimento(r.club_id, 'Campionato: ' || r.posizione || '° posto', public.lm_premio_posto(r.posizione), null);
    end if;
    if r.esito = 'su' and r.livello = 2 then perform public.lm_movimento(r.club_id, 'Premio promozione', 40000000, null); end if;
    if r.esito = 'su' and r.livello = 3 then perform public.lm_movimento(r.club_id, 'Premio promozione', 1000000, null); end if;
  end loop;

  -- 2) premi ai giocatori di ogni campionato
  create temp table stat on commit drop as
    with partite_lega as (
      select p.id, gi.categoria_id from public.partite p join public.gironi gi on gi.id = p.girone_id
      where p.stagione_id = p_stagione and not p.amichevole and p.stato = 'finita'),
    giornate as (
      select categoria_id, max(quante) tot from (
        select pl.categoria_id, t.club_id, count(distinct t.partita_id) quante from public.tabellino t join partite_lega pl on pl.id = t.partita_id group by 1, 2) x group by 1)
    select pl.categoria_id, t.giocatore_id, count(*)::int gare, sum(t.gol)::int gol, sum(t.assist)::int assist, avg(t.voto)::numeric media,
           count(*) >= ceil(gg.tot * 2.0 / 3) abbastanza
    from public.tabellino t join partite_lega pl on pl.id = t.partita_id join giornate gg on gg.categoria_id = pl.categoria_id
    group by pl.categoria_id, t.giocatore_id, gg.tot;

  insert into public.premi (stagione_id, categoria_id, tipo, giocatore_id, nome, club_id, club_nome, lega, valore)
  select p_stagione, v.categoria_id, v.tipo, g.id, btrim(g.nome || ' ' || g.cognome), c.id, c.nome, ca.nome, v.valore
  from (
    select distinct on (categoria_id, tipo) * from (
      select s.categoria_id, s.giocatore_id, 'marcatore' tipo, s.gol::numeric punti, s.gare, s.gol || ' gol' valore from stat s where s.gol > 0
      union all select s.categoria_id, s.giocatore_id, 'assist', s.assist, s.gare, s.assist || ' assist' from stat s where s.assist > 0
      union all select s.categoria_id, s.giocatore_id,
          case public.lm_gruppo(x.ruolo) when 'POR' then 'portiere' when 'DIF' then 'difensore' else 'centrocampista' end,
          s.media, s.gare, 'media ' || replace(round(s.media, 2)::text, '.', ',')
        from stat s join public.giocatori x on x.id = s.giocatore_id where s.abbastanza and public.lm_gruppo(x.ruolo) <> 'ATT'
    ) t order by categoria_id, tipo, punti desc, gare, giocatore_id
  ) v join public.giocatori g on g.id = v.giocatore_id join public.club c on c.id = g.club_id join public.categorie ca on ca.id = v.categoria_id;

  -- 3) Pallone d'oro: come nella realtà, solo chi gioca in prima divisione (voto, gol, assist, titoli)
  insert into public.premi (stagione_id, categoria_id, tipo, giocatore_id, nome, club_id, club_nome, lega, valore)
  select p_stagione, null, 'pallone', g.id, btrim(g.nome || ' ' || g.cognome), c.id, c.nome, ca.nome,
         s.gol || ' gol, ' || s.assist || ' assist, media ' || replace(round(s.media, 2)::text, '.', ',')
  from stat s join public.giocatori g on g.id = s.giocatore_id join public.club c on c.id = g.club_id
    join public.categorie ca on ca.id = s.categoria_id
  where s.abbastanza and ca.livello = 1
  order by (greatest(s.media - 6, 0) * 30 + s.gol + s.assist * 0.7
            + 5 * (select count(*) from public.trofei t where t.club_id = c.id and t.stagione_id = p_stagione)
           ) desc, s.gare, g.id
  limit 1;

  -- 4) un messaggio a chi ha un premiato
  for r in select pr.*, c.manager_id from public.premi pr join public.club c on c.id = pr.club_id
           where pr.stagione_id = p_stagione and c.manager_id is not null loop
    perform public.lm_posta(r.manager_id, '🏅', 'La Lega',
      case r.tipo when 'pallone' then 'Pallone d''oro' when 'marcatore' then 'Capocannoniere' when 'assist' then 'Re degli assist'
        when 'portiere' then 'Miglior portiere' when 'difensore' then 'Miglior difensore' else 'Miglior centrocampista' end,
      r.nome || ' (' || r.lega || '): ' || r.valore || '.');
    n := n + 1;
  end loop;
  return n || ' premi ai tuoi giocatori';
end $$;
revoke all on function public.lm_premi_stagione(int) from public, anon, authenticated;

-- aggancio alle funzioni che ci sono già
do $$
declare f text; d text;
begin
  -- fine stagione: assegna i premi, e alla fine il morale dei premiati va a 5
  d := pg_get_functiondef('public.lm_fine_stagione()'::regprocedure);
  if position('lm_premi_stagione' in d) = 0 then
    if position('-- 3) chi sale' in d) = 0 or position('return st.nome || '' finita: ''' in d) = 0 then raise exception 'lm_fine_stagione diversa dal previsto'; end if;
    d := replace(d, '-- 3) chi sale', E'perform public.lm_premi_stagione(st.id);\n\n  -- 3) chi sale');
    d := replace(d, 'return st.nome || '' finita: ''',
      E'update public.giocatori set morale = 5 where id in (select giocatore_id from public.premi where stagione_id = st.id);\n  return st.nome || '' finita: ''');
    execute d;
  end if;
  -- finali delle coppe
  foreach f in array array['public.lm_coppe_ita_avanza()', 'public.lm_coppe_ue_avanza()'] loop
    d := pg_get_functiondef(f::regprocedure);
    if position('lm_premio_finale' in d) = 0 then
      if position('1000000 * c.peso' in d) = 0 or position('400000 * c.peso' in d) = 0 then raise exception '% diversa dal previsto', f; end if;
      d := replace(d, '1000000 * c.peso', 'public.lm_premio_finale(c.codice, true)');
      d := replace(d, '400000 * c.peso', 'public.lm_premio_finale(c.codice, false)');
      execute d;
    end if;
  end loop;
  -- Coppa Italia: turni come quelli veri (ottavi 400.000, quarti 800.000, semifinale 1.500.000)
  d := pg_get_functiondef('public.lm_sp_risolvi(int)'::regprocedure);
  if position('lm_premio_turno' in d) = 0 then
    if position('150000 * coalesce((select peso from public.coppe where id = s.coppa_id), 1)' in d) = 0 then raise exception 'lm_sp_risolvi diversa dal previsto'; end if;
    d := replace(d, 's.comp = ''coppa'' and s.chiave <> ''fin''', 's.comp = ''coppa'' and s.chiave <> ''fin'' and public.lm_premio_turno(s.coppa_id, s.fase) > 0');
    d := replace(d, '150000 * coalesce((select peso from public.coppe where id = s.coppa_id), 1)', 'public.lm_premio_turno(s.coppa_id, s.fase)');
    execute d;
  end if;
end $$;

create or replace function public.lm_premio_turno(p_coppa int, p_fase int) returns bigint language sql stable as $$
  select case when c.codice = 'ci' then case p_fase when 3 then 400000 when 4 then 800000 when 5 then 1500000 else 0 end
              else 150000 * c.peso end::bigint from public.coppe c where c.id = p_coppa $$;

select 'Premi attivi' as esito;
