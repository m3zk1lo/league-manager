-- La Scalata: posizioni trascinate col dito (si può rieseguire)
alter table public.prepartita add column if not exists posizioni jsonb not null default '{}';
alter table public.formazioni add column if not exists posizioni jsonb not null default '{}';

-- il ruolo di chi è stato spostato, in base alla zona del campo (x 0-100 da sinistra, y 0-100 dall'alto)
create or replace function public.lm_ruolo_zona(x numeric, y numeric) returns text language sql immutable as $$
  select case when y >= 68 then case when x < 28 then 'TS' when x > 72 then 'TD' else 'DC' end
    when x < 28 or x > 72 then case when y >= 40 then case when x < 50 then 'ES' else 'ED' end else case when x < 50 then 'AS' else 'AD' end end
    when y >= 60 then 'CDC' when y >= 44 then 'CC' when y >= 32 then 'COC' else 'ATT' end $$;

create or replace function public.lm_ruoli_posizioni(p_modulo text, p jsonb) returns text[] language plpgsql stable set search_path = public as $$
declare ru text[] := public.lm_ruoli_modulo(p_modulo); i int;
begin
  for i in 1..10 loop
    if p ? i::text then ru[i + 1] := public.lm_ruolo_zona((p->i::text->>0)::numeric, (p->i::text->>1)::numeric); end if;
  end loop;
  return ru;
end $$;

create or replace function public.lm_salva_posizioni(p_posizioni jsonb) returns void
language plpgsql volatile security definer set search_path = public as $$
declare cid int; k text; v jsonb; p jsonb := coalesce(p_posizioni, '{}');
begin
  select id into cid from public.club where manager_id = auth.uid();
  if cid is null then raise exception 'Non hai un club'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Posizioni non valide'; end if;
  for k, v in select * from jsonb_each(p) loop
    if k !~ '^([1-9]|10)$' or jsonb_typeof(v) <> 'array' or jsonb_array_length(v) <> 2
       or jsonb_typeof(v->0) <> 'number' or jsonb_typeof(v->1) <> 'number' then raise exception 'Posizioni non valide'; end if;
    if (v->>0)::numeric not between 0 and 100 or (v->>1)::numeric not between 0 and 100 then raise exception 'Posizioni non valide'; end if;
  end loop;
  update public.prepartita set posizioni = p where club_id = cid;
end $$;
revoke all on function public.lm_salva_posizioni(jsonb) from public, anon;
grant execute on function public.lm_salva_posizioni(jsonb) to authenticated;
revoke all on function public.lm_ruolo_zona(numeric, numeric), public.lm_ruoli_posizioni(text, jsonb) from public, anon, authenticated;

-- al calcio d'inizio la partita si ricorda le posizioni (le vede anche l'avversario)
create or replace function public.lm_trg_posizioni() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'UPDATE' then
    if new.modulo is distinct from old.modulo then new.posizioni := '{}'; end if;
    return new;
  end if;
  new.posizioni := coalesce((select posizioni from public.prepartita where club_id = new.club_id and modulo = new.modulo), '{}');
  return new;
end $$;
drop trigger if exists lm_posizioni on public.formazioni;
create trigger lm_posizioni before insert or update of modulo on public.formazioni for each row execute function public.lm_trg_posizioni();

-- partite di prova: si scende in campo sempre riposati
create or replace function public.lm_trg_prova_fiato() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.prova then update public.giocatori set fiato = 100 where club_id in (new.casa, new.trasferta); end if;
  return new;
end $$;
drop trigger if exists lm_prova_fiato on public.partite;
create trigger lm_prova_fiato after insert or update of prova on public.partite for each row execute function public.lm_trg_prova_fiato();
revoke all on function public.lm_trg_posizioni(), public.lm_trg_prova_fiato() from public, anon, authenticated;

-- chi è spostato conta nel suo nuovo ruolo
create or replace function public.lm_schieramento(p_club int, p_comp text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare pp public.prepartita; au record; pan bigint[]; extra bigint[]; tit bigint[]; i int; ru text[]; sost bigint;
  qui boolean; inf boolean; assenti jsonb := '[]'; rotta boolean := false; marc jsonb;
begin
  select * into pp from public.prepartita where club_id = p_club;
  if pp.club_id is not null then
    tit := pp.titolari; ru := public.lm_ruoli_posizioni(pp.modulo, pp.posizioni);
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
      'vice', pp.vice, 'marcature', marc, 'posizioni', pp.posizioni, 'assenti', assenti);
  end if;
  select * into au from public.lm_formazione_auto(p_club, p_comp);
  return jsonb_build_object('modulo', '4-4-2', 'titolari', to_jsonb(au.titolari), 'ruoli', to_jsonb(public.lm_ruoli_modulo('4-4-2')),
    'panchina', to_jsonb(au.panchina), 'mentalita', 1, 'passaggi', 1, 'pressing', 1,
    'capitano', au.titolari[1], 'rigorista', au.titolari[11], 'punizioni', au.titolari[8], 'angoli', au.titolari[6],
    'vice', '{"sotto60":true,"sopra80":true,"fiato":true,"ammonito":true}'::jsonb, 'marcature', '{}'::jsonb, 'posizioni', '{}'::jsonb, 'assenti', '[]'::jsonb);
end $$;

select 'Posizioni pronte' as esito;
