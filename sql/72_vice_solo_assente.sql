-- Il vice agisce solo se il manager NON sta guardando la partita.

create table if not exists public.presenze_partita (
  partita_id bigint not null references public.partite(id) on delete cascade,
  club_id int not null,
  visto timestamptz not null default now(),
  primary key (partita_id, club_id));
alter table public.presenze_partita enable row level security;
revoke all on public.presenze_partita from anon, authenticated;

-- il motore: se chi guarda c'è, niente vice (cambi, infortunati, mentalità)
do $patch$
declare d text; n text;
begin
  select pg_get_functiondef('public.lm_avanza(bigint,jsonb,int)'::regprocedure) into d;
  if position('lm:guarda' in d) > 0 then return; end if;
  n := replace(d, 'ab jsonb; inf jsonb;', 'ab jsonb; guarda jsonb; inf jsonb;');
  n := replace(n, 'inf := coalesce(st->''inf'', ''{}''::jsonb);',
    'inf := coalesce(st->''inf'', ''{}''::jsonb); guarda := coalesce(st->''guarda'', ''[false,false]''::jsonb); -- lm:guarda');
  n := replace(n, '''inf'', inf))', '''inf'', inf, ''guarda'', guarda))');
  n := replace(n, 'continue when not (inf ? (o + i)::text) or m < (inf->>(o + i)::text)::int + 5;',
    'continue when (guarda->>(side - 1))::boolean or not (inf ? (o + i)::text) or m < (inf->>(o + i)::text)::int + 5;');
  n := regexp_replace(n, '(if m in \(46, 60, 65, 80\) then\s+for side in 1\.\.2 loop)', '\1' || E'\n        continue when (guarda->>(side - 1))::boolean;');
  if position('guarda jsonb;' in n) = 0 or position('lm:guarda' in n) = 0 or position('''guarda'', guarda))' in n) = 0
     or position('continue when (guarda->>(side - 1))::boolean or not' in n) = 0
     or position('continue when (guarda->>(side - 1))::boolean;' in n) = 0 then
    raise exception 'lm_avanza è diversa da quella attesa: non ho cambiato niente';
  end if;
  execute n;
end $patch$;

-- se qualcuno arriva o se ne va, si ricalcola dal minuto dopo
create or replace function public.lm_guarda_aggiorna(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; mn numeric; k int; st jsonb; g jsonb; adesso timestamptz := now();
begin
  select * into p from public.partite where id = p_partita for update;
  if p.id is null or p.stato <> 'in_corso' then return; end if;
  mn := public.lm_minuto_ora(p);
  if mn >= 89 then return; end if;
  k := case when mn = 45.5 then 46 else greatest(1, floor(mn)::int + 1) end;
  select s into st from public.partite_stato where partita_id = p.id and minuto = k;
  if st is null then return; end if;
  g := jsonb_build_array(
    exists (select 1 from public.presenze_partita where partita_id = p.id and club_id = p.casa and visto > adesso - interval '30 seconds'),
    exists (select 1 from public.presenze_partita where partita_id = p.id and club_id = p.trasferta and visto > adesso - interval '30 seconds'));
  if g = coalesce(st->'guarda', '[false,false]'::jsonb) then return; end if;
  delete from public.eventi where partita_id = p.id and minuto >= k and visibile_dal > adesso;
  delete from public.partite_stato where partita_id = p.id and minuto >= k;
  perform public.lm_avanza(p.id, st || jsonb_build_object('guarda', g), k);
  -- all'intervallo il fischio non va scritto due volte
  delete from public.eventi where partita_id = p.id and tipo = 'fischio' and minuto = 45
    and id > (select min(id) from public.eventi where partita_id = p.id and tipo = 'fischio' and minuto = 45);
end $$;

-- il telefono dice "sto guardando" mentre la diretta è aperta
create or replace function public.lm_guardo(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare mio int;
begin
  select c.id into mio from public.partite p join public.club c on c.id in (p.casa, p.trasferta)
   where p.id = p_partita and c.manager_id = auth.uid() and p.stato <> 'finita';
  if mio is null then return; end if;
  insert into public.presenze_partita as x (partita_id, club_id, visto) values (p_partita, mio, now())
    on conflict (partita_id, club_id) do update set visto = now();
  perform public.lm_guarda_aggiorna(p_partita);
end $$;

-- se uno chiude la diretta, il vice riprende il suo posto
create or replace function public.lm_guarda_sveglia() returns void
language plpgsql volatile security definer set search_path = public as $$
declare r record;
begin
  for r in select distinct x.partita_id from public.presenze_partita x join public.partite p on p.id = x.partita_id and p.stato = 'in_corso' loop
    perform public.lm_guarda_aggiorna(r.partita_id);
  end loop;
  delete from public.presenze_partita where visto < now() - interval '1 day';
end $$;

revoke all on function public.lm_guarda_aggiorna(bigint), public.lm_guarda_sveglia() from public, anon, authenticated;
revoke all on function public.lm_guardo(bigint) from public, anon;
grant execute on function public.lm_guardo(bigint) to authenticated;

do $do$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('lm-guarda', '20 seconds', 'select public.lm_guarda_sveglia()');
  end if;
end $do$;

select 'Il vice agisce solo se non guardi' as fatto;
