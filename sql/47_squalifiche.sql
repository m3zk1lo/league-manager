-- La Scalata: cartellini, squalifiche e formazione salvata (si può rieseguire)
create table if not exists public.cartellini (
  giocatore_id bigint not null references public.giocatori(id) on delete cascade,
  comp text not null,                       -- camp, ci (coppa nazionale), eu, po (playoff)
  stagione int,
  gialli int not null default 0,
  squalifica int not null default 0,        -- partite ancora da saltare
  primary key (giocatore_id, comp)
);
alter table public.cartellini enable row level security;
drop policy if exists cartellini_tutti on public.cartellini;
create policy cartellini_tutti on public.cartellini for select using (true);
revoke all on public.cartellini from anon, authenticated;
grant select on public.cartellini to authenticated;

create or replace function public.lm_comp(p_partita bigint) returns text
language sql stable security definer set search_path = public as $$
  select case when p.amichevole then null
    when c.id is not null then case when c.tipo = 'ue' then 'eu' else 'ci' end
    when p.sfida_id is not null then 'po' else 'camp' end
  from public.partite p left join public.sp_sfide s on s.id = p.sfida_id
    left join public.coppe c on c.id = coalesce(p.coppa_id, s.coppa_id)
  where p.id = p_partita $$;

-- quando il giallo numero n porta alla squalifica (regole vere)
create or replace function public.lm_scatta(p_comp text, n int) returns boolean
language sql immutable as $$
  select case p_comp when 'camp' then n in (5,10,14,17,19) or n > 19
    when 'eu' then n >= 3 and n % 2 = 1
    else n > 0 and n % 2 = 0 end $$;

create or replace function public.lm_fuori(p_giocatore bigint, p_comp text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.cartellini where giocatore_id = p_giocatore and comp = p_comp and squalifica > 0) $$;

drop function if exists public.lm_formazione_auto(int);
create or replace function public.lm_formazione_auto(p_club int, p_comp text default null, out titolari bigint[], out ruoli text[], out panchina bigint[])
language plpgsql stable as $$
declare need int[] := array[1,4,4,2]; grp text[] := array['POR','DIF','CEN','ATT']; k int; rec record;
begin
  titolari := '{}'; ruoli := '{}';
  for k in 1..4 loop
    for rec in select id, ruolo from public.giocatori where club_id = p_club and public.lm_gruppo(ruolo) = grp[k]
               and public.lm_disponibile(infortunio_fino) and not public.lm_fuori(id, p_comp)
               order by gen * (0.75 + 0.25 * fiato / 100.0) desc limit need[k] loop
      titolari := titolari || rec.id; ruoli := ruoli || rec.ruolo;
    end loop;
  end loop;
  -- se non bastano: prima gli altri disponibili, poi chiunque (in campo si va in 11)
  for rec in select id, ruolo from public.giocatori g where club_id = p_club and not (id = any(titolari))
             order by (public.lm_disponibile(infortunio_fino) and not public.lm_fuori(id, p_comp)) desc, gen desc
             limit greatest(0, 11 - coalesce(array_length(titolari, 1), 0)) loop
    titolari := titolari || rec.id; ruoli := ruoli || rec.ruolo;
  end loop;
  select coalesce(array_agg(id order by gen desc), '{}') into panchina from (
    select id, gen from public.giocatori where club_id = p_club and not (id = any(titolari))
      and public.lm_disponibile(infortunio_fino) and not public.lm_fuori(id, p_comp) order by gen desc limit 7) x;
end $$;
revoke all on function public.lm_formazione_auto(int, text) from public, anon, authenticated;

-- formazione salvata: si cambia SOLO chi manca (squalificato, infortunato, venduto)
drop function if exists public.lm_schieramento(int);
create or replace function public.lm_schieramento(p_club int, p_comp text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare pp public.prepartita; au record; pan bigint[]; extra bigint[]; tit bigint[]; i int; ru text[]; sost bigint;
  qui boolean; inf boolean; assenti jsonb := '[]'; rotta boolean := false; marc jsonb;
begin
  select * into pp from public.prepartita where club_id = p_club;
  if pp.club_id is not null then
    tit := pp.titolari; ru := public.lm_ruoli_modulo(pp.modulo);
    for i in 1..11 loop
      select true, not public.lm_disponibile(g.infortunio_fino) into qui, inf
        from public.giocatori g where g.id = pp.titolari[i] and g.club_id = p_club;
      if qui and not inf and not public.lm_fuori(pp.titolari[i], p_comp) then continue; end if;
      sost := null;
      select g.id into sost from public.giocatori g where g.club_id = p_club and not (g.id = any(tit)) and not (g.id = any(pp.titolari))
          and public.lm_disponibile(g.infortunio_fino) and not public.lm_fuori(g.id, p_comp)
        order by public.lm_gruppo(g.ruolo) = public.lm_gruppo(ru[i]) desc, g.id = any(pp.panchina) desc, g.gen desc limit 1;
      if sost is null then
        if qui is null then rotta := true; end if;
      else
        tit[i] := sost;
        assenti := assenti || jsonb_build_object('i', i - 1, 'esce', pp.titolari[i], 'entra', sost,
          'motivo', case when qui is null then 'venduto' when inf then 'infortunato' else 'squalificato' end);
      end if;
    end loop;
  end if;
  if pp.club_id is not null and not rotta then
    select coalesce(array_agg(x order by o), '{}') into pan from unnest(pp.panchina) with ordinality u(x, o)
      where exists (select 1 from public.giocatori g where g.id = u.x and g.club_id = p_club and public.lm_disponibile(g.infortunio_fino))
        and not (u.x = any(tit)) and not public.lm_fuori(u.x, p_comp);
    select coalesce(array_agg(id order by gen desc), '{}') into extra from (select id, gen from public.giocatori
      where club_id = p_club and not (id = any(tit)) and not (id = any(pan)) and public.lm_disponibile(infortunio_fino)
        and not public.lm_fuori(id, p_comp) order by gen desc limit greatest(0, 7 - coalesce(array_length(pan, 1), 0))) z;
    select coalesce(jsonb_object_agg(key, value), '{}') into marc from jsonb_each(pp.marcature)
      where (value #>> '{}')::bigint = any(tit);
    return jsonb_build_object('modulo', pp.modulo, 'titolari', to_jsonb(tit), 'ruoli', to_jsonb(ru),
      'panchina', to_jsonb(pan || extra), 'mentalita', pp.mentalita, 'passaggi', pp.passaggi, 'pressing', pp.pressing,
      'capitano', case when pp.capitano = any(tit) then pp.capitano else tit[2] end,
      'rigorista', case when pp.rigorista = any(tit) then pp.rigorista else tit[11] end,
      'punizioni', case when pp.punizioni = any(tit) then pp.punizioni else tit[8] end,
      'angoli', case when pp.angoli = any(tit) then pp.angoli else tit[6] end,
      'vice', pp.vice, 'marcature', marc, 'assenti', assenti);
  end if;
  select * into au from public.lm_formazione_auto(p_club, p_comp);
  return jsonb_build_object('modulo', '4-4-2', 'titolari', to_jsonb(au.titolari), 'ruoli', to_jsonb(public.lm_ruoli_modulo('4-4-2')),
    'panchina', to_jsonb(au.panchina), 'mentalita', 1, 'passaggi', 1, 'pressing', 1,
    'capitano', au.titolari[1], 'rigorista', au.titolari[11], 'punizioni', au.titolari[8], 'angoli', au.titolari[6],
    'vice', '{"sotto60":true,"sopra80":true,"fiato":true,"ammonito":true}'::jsonb, 'marcature', '{}'::jsonb, 'assenti', '[]'::jsonb);
end $$;
revoke all on function public.lm_schieramento(int, text) from public, anon, authenticated;

create or replace function public.lm_mio_prepartita() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cid int; pid bigint; v text; st int; pp public.prepartita;
begin
  select id into cid from public.club where manager_id = auth.uid();
  if cid is null then raise exception 'Non hai un club'; end if;
  select id, stagione_id into pid, st from public.partite where stato = 'programmata' and (casa = cid or trasferta = cid) order by inizio limit 1;
  v := public.lm_comp(pid);
  select * into pp from public.prepartita where club_id = cid;
  return public.lm_schieramento(cid, v) || jsonb_build_object('salvato', pp.club_id is not null, 'comp', v,
    'salvata', case when pp.club_id is not null then to_jsonb(pp) end,
    'squalificati', coalesce((select jsonb_agg(g.id) from public.giocatori g where g.club_id = cid and public.lm_fuori(g.id, v)), '[]'),
    'diffidati', coalesce((select jsonb_agg(c.giocatore_id) from public.cartellini c join public.giocatori g on g.id = c.giocatore_id
       where g.club_id = cid and c.comp = v and c.stagione = st and c.squalifica = 0 and public.lm_scatta(v, c.gialli + 1)), '[]'),
    'gialli', coalesce((select jsonb_object_agg(c.giocatore_id, c.gialli) from public.cartellini c join public.giocatori g on g.id = c.giocatore_id
       where g.club_id = cid and c.comp = v and c.stagione = st and c.gialli > 0), '{}'));
end $$;
revoke all on function public.lm_mio_prepartita() from public, anon;
grant execute on function public.lm_mio_prepartita() to authenticated;

-- a fine partita: si scontano le squalifiche e si segnano i cartellini (le amichevoli non contano)
create or replace function public.lm_trg_cartellini() returns trigger
language plpgsql volatile security definer set search_path = public as $$
declare v text; r record; c public.cartellini; msg jsonb := '{}'; riga text; nm text; cid int; k text;
  nome_comp text;
begin
  if not (new.stato = 'finita' and old.stato = 'in_corso') then return new; end if;
  v := public.lm_comp(new.id);
  if v is null then return new; end if;
  update public.cartellini x set squalifica = x.squalifica - 1 from public.giocatori g
    where g.id = x.giocatore_id and g.club_id in (new.casa, new.trasferta) and x.comp = v and x.squalifica > 0
      and not exists (select 1 from public.formazioni f where f.partita_id = new.id and g.id = any(f.titolari));
  for r in select giocatore_id g, bool_or(tipo = 'giallo') y, bool_or(tipo = 'rosso') rosso from public.eventi
      where partita_id = new.id and tipo in ('giallo', 'rosso') and giocatore_id is not null group by giocatore_id loop
    select cognome, club_id into nm, cid from public.giocatori where id = r.g;
    if cid is null then continue; end if;
    insert into public.cartellini (giocatore_id, comp, stagione) values (r.g, v, new.stagione_id) on conflict do nothing;
    select * into c from public.cartellini where giocatore_id = r.g and comp = v for update;
    if c.stagione is distinct from new.stagione_id then c.gialli := 0; end if;
    riga := null;
    if r.rosso then
      c.squalifica := c.squalifica + 1;
      riga := '🟥 ' || nm || ': salta la prossima (' || case when r.y then 'doppio giallo' else 'rosso' end || ')';
    elsif r.y then
      c.gialli := c.gialli + 1;
      if public.lm_scatta(v, c.gialli) then
        c.squalifica := c.squalifica + 1; riga := '🟨 ' || nm || ': salta la prossima (' || c.gialli || '° giallo)';
      elsif public.lm_scatta(v, c.gialli + 1) then riga := '⚠️ ' || nm || ' è diffidato';
      end if;
    end if;
    update public.cartellini set stagione = new.stagione_id, gialli = c.gialli, squalifica = c.squalifica where giocatore_id = r.g and comp = v;
    if riga is not null then msg := jsonb_set(msg, array[cid::text], to_jsonb(coalesce(msg->>cid::text || E'\n', '') || riga)); end if;
  end loop;
  nome_comp := case v when 'camp' then 'Campionato' when 'ci' then 'Coppa nazionale' when 'eu' then 'Coppe europee' else 'Playoff' end;
  for k in select jsonb_object_keys(msg) loop
    insert into public.posta (manager_id, icona, mittente, titolo, testo)
      select manager_id, '⚖️', 'Giudice sportivo', nome_comp, msg->>k from public.club where id = k::int and manager_id is not null;
  end loop;
  return new;
end $$;
drop trigger if exists lm_cartellini_partita on public.partite;
create trigger lm_cartellini_partita after update of stato on public.partite for each row execute function public.lm_trg_cartellini();
revoke all on function public.lm_comp(bigint), public.lm_fuori(bigint, text), public.lm_trg_cartellini() from public, anon, authenticated;

-- il calcio d'inizio tiene conto delle squalifiche della competizione
create or replace function public.lm_simula(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; sch jsonb[]; side int; i int; ids bigint[] := '{}'; posto text[] := '{}'; pan bigint[][];
  st jsonb; nat text[] := '{}'; gen int[] := '{}'; fi int[] := '{}'; mo int[] := '{}'; voti jsonb := '{}'; nomi text[];
begin
  select * into p from public.partite where id = p_partita for update;
  if p.stato <> 'programmata' then return; end if;
  sch := array[public.lm_schieramento(p.casa, public.lm_comp(p.id)), public.lm_schieramento(p.trasferta, public.lm_comp(p.id))];
  select array_agg(c.nome order by c.id = p.trasferta) into nomi from public.club c where c.id in (p.casa, p.trasferta);
  pan := array[array[0,0,0,0,0,0,0]::bigint[], array[0,0,0,0,0,0,0]::bigint[]];
  for side in 1..2 loop
    insert into public.formazioni (partita_id, club_id, modulo, titolari, ruoli, panchina)
      select p.id, case side when 1 then p.casa else p.trasferta end, sch[side]->>'modulo',
        array(select jsonb_array_elements_text(sch[side]->'titolari')::bigint),
        array(select jsonb_array_elements_text(sch[side]->'ruoli')),
        array(select jsonb_array_elements_text(sch[side]->'panchina')::bigint)
      on conflict do nothing;
    for i in 1..11 loop
      ids := ids || ((sch[side]->'titolari'->>(i - 1))::bigint);
      posto := posto || (sch[side]->'ruoli'->>(i - 1));
    end loop;
    for i in 1..7 loop pan[side][i] := coalesce((sch[side]->'panchina'->>(i - 1))::bigint, 0); end loop;
  end loop;
  for i in 1..22 loop
    nat := nat || (select ruolo from public.giocatori where id = ids[i]);
    gen := gen || (select g.gen from public.giocatori g where g.id = ids[i]);
    fi := fi || (select fiato from public.giocatori where id = ids[i]);
    mo := mo || (select morale from public.giocatori where id = ids[i]);
    voti := voti || jsonb_build_object(ids[i]::text, 6.0 + (random() - 0.4) * 0.8);
  end loop;
  st := jsonb_build_object('ids', ids, 'nat', nat, 'posto', posto, 'gen', gen, 'fi', fi, 'mo', mo,
    'fuori', array[false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false],
    'pan1', pan[1:1][1:7], 'pan2', pan[2:2][1:7], 'usati', array[0,0],
    'ment', array[(sch[1]->>'mentalita')::int, (sch[2]->>'mentalita')::int],
    'pass', array[(sch[1]->>'passaggi')::int, (sch[2]->>'passaggi')::int],
    'press', array[(sch[1]->>'pressing')::int, (sch[2]->>'pressing')::int],
    'vice', jsonb_build_array(sch[1]->'vice', sch[2]->'vice'), 'marc', jsonb_build_array(sch[1]->'marcature', sch[2]->'marcature'),
    'urla', jsonb_build_array(null, null),
    'cap', jsonb_build_array(sch[1]->'capitano', sch[2]->'capitano'), 'rig', jsonb_build_array(sch[1]->'rigorista', sch[2]->'rigorista'),
    'pun', jsonb_build_array(sch[1]->'punizioni', sch[2]->'punizioni'), 'ang', jsonb_build_array(sch[1]->'angoli', sch[2]->'angoli'),
    'nomi', nomi, 'moduli', array[sch[1]->>'modulo', sch[2]->>'modulo'],
    'gol', array[0,0], 'tiri', array[0,0], 'porta', array[0,0], 'angoli', array[0,0], 'falli', array[0,0], 'ammo', array[0,0],
    'pos_h', 0, 'voti', voti, 'gialli', '{}'::jsonb, 'dentro', ids);
  -- jsonb_build_object trasforma gli array 2D in liste di liste: li appiattisco
  st := st || jsonb_build_object('pan1', st->'pan1'->0, 'pan2', st->'pan2'->0);
  insert into public.eventi (partita_id, minuto, tipo, testo, visibile_dal) values (p.id, 0, 'fischio', 'Fischio d''inizio!', p.inizio);
  perform public.lm_avanza(p.id, st, 1);
  update public.partite set stato = 'in_corso', fine = coalesce(fine, inizio + interval '7 minutes') where id = p.id;
end $$;
revoke all on function public.lm_simula(bigint) from public, anon, authenticated;

select 'Squalifiche pronte' as esito;
