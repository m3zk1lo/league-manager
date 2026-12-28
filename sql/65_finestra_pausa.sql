-- 65 · Finestra di pausa: «Riprendi subito» e giocatori spostati col dito durante la partita. Si può rieseguire.
create or replace function public.lm_riprendi(p_partita bigint) returns text
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; mio int; adesso timestamptz := now(); n int; x jsonb; fatti int; resta int;
begin
  select * into p from public.partite where id = p_partita for update;
  if p.id is null then raise exception 'Partita non trovata'; end if;
  select id into mio from public.club where manager_id = auth.uid() and id in (p.casa, p.trasferta);
  if mio is null then raise exception 'Non è una partita del tuo club'; end if;
  if p.stato <> 'in_corso' then raise exception 'La partita non è in corso'; end if;
  -- la mia pausa ancora aperta (si può far ripartire solo la propria)
  select (o - 1)::int, e into n, x from jsonb_array_elements(p.pause) with ordinality a(e, o)
    where (e->>'club')::int = mio and adesso < (e->>'da')::timestamptz + make_interval(secs => (e->>'sec')::int)
    order by o desc limit 1;
  if n is null then return 'Si gioca'; end if;
  fatti := least((x->>'sec')::int, greatest(0, ceil(extract(epoch from adesso - (x->>'da')::timestamptz))::int));
  resta := (x->>'sec')::int - fatti;
  update public.eventi set visibile_dal = visibile_dal - make_interval(secs => resta) where partita_id = p.id and visibile_dal > adesso;
  update public.partite set pause = jsonb_set(pause, array[n::text, 'sec'], to_jsonb(fatti)),
    ritardo = ritardo - resta, fine = fine - make_interval(secs => resta) where id = p.id;
  return 'Si riparte';
end $$;
revoke all on function public.lm_riprendi(bigint) from public, anon;
grant execute on function public.lm_riprendi(bigint) to authenticated;

do $patch$
declare d text; a text := $a$testo := case when st->'moduli'->>(side - 1) = p_dati->>'modulo'$a$; b text := $b$jsonb_build_object('ordine', pan)$b$;
begin
  select pg_get_functiondef('public.lm_comando(bigint,text,jsonb)'::regprocedure) into d;
  if position('lm:mossi' in d) > 0 then return; end if;
  if position(a in d) = 0 or position(b in d) = 0 then
    raise exception 'lm_comando è diversa da quella attesa: non ho cambiato niente';
  end if;
  d := replace(d, a, $n$ru := public.lm_ruoli_posizioni(p_dati->>'modulo', coalesce(p_dati->'mossi', '{}'::jsonb)); -- lm:mossi
    $n$ || a);
  d := replace(d, b, $n$jsonb_build_object('ordine', pan, 'mossi', coalesce(p_dati->'mossi', '{}'::jsonb))$n$);
  execute d;
end $patch$;
select 'Pausa nuova pronta' as esito;
