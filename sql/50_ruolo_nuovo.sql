-- =====================================================================
-- League Manager: La Scalata · imparare un ruolo nuovo
-- Si può rifare senza danni.
-- =====================================================================
alter table public.giocatori add column if not exists ruolo_nuovo text;
alter table public.giocatori add column if not exists ruolo_fatti int not null default 0;
alter table public.giocatori add column if not exists ruolo_serve int not null default 0;

-- quanti allenamenti servono: vicino 6, medio 12, lontano 20; giovani meno, dai 30 di più
create or replace function public.lm_ruolo_serve(p_da text, p_a text, p_eta int) returns int
language plpgsql immutable as $$
declare v jsonb := '{"DC":["TD","TS","CDC"],"TD":["TS","DC","ED"],"TS":["TD","DC","ES"],"CDC":["CC","DC"],"CC":["CDC","COC"],
  "COC":["CC","ATT","AS","AD"],"ED":["TD","AD","ES"],"ES":["TS","AS","ED"],"AS":["ES","AD","ATT","COC"],"AD":["ED","AS","ATT","COC"],"ATT":["AS","AD","COC"]}';
  visti text[] := array[p_da]; fronte text[] := array[p_da]; d int := 0;
begin
  while not (p_a = any(fronte)) and d < 3 loop
    fronte := array(select distinct x from unnest(fronte) f(r), jsonb_array_elements_text(v->f.r) x where not (x = any(visti)));
    visti := visti || fronte; d := d + 1;
  end loop;
  return round((array[6, 12, 20])[greatest(1, least(3, d))] * case when p_eta <= 21 then 0.7 when p_eta >= 30 then 1.5 else 1 end);
end $$;

-- il resto della resa: ruolo imparato = vale quanto il suo; a metà strada sale piano piano
create or replace function public.lm_gen_ruolo(p_ids bigint[], p_gen int[], p_nat text[], p_posto text[]) returns int[]
language plpgsql stable security definer set search_path = public as $$
declare out_ int[] := p_gen; i int; g record; base numeric; eff numeric;
begin
  for i in 1..coalesce(array_length(p_gen, 1), 0) loop
    select ruolo_nuovo, ruolo_fatti, ruolo_serve into g from public.giocatori where id = p_ids[i];
    if g.ruolo_nuovo is null then continue; end if;
    base := public.lm_resa(p_nat[i], p_posto[i]);
    if g.ruolo_fatti >= g.ruolo_serve then eff := greatest(base, public.lm_resa(g.ruolo_nuovo, p_posto[i]));
    elsif g.ruolo_nuovo = p_posto[i] then eff := base + (1 - base) * g.ruolo_fatti / greatest(1, g.ruolo_serve);
    else continue; end if;
    out_[i] := round(p_gen[i] * eff / base);
  end loop;
  return out_;
end $$;

create or replace function public.lm_impara_ruolo(p_giocatore bigint, p_ruolo text) returns int
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); g public.giocatori; n int;
begin
  perform 1 from public.club where id = cid for update;
  select * into g from public.giocatori where id = p_giocatore and club_id = cid for update;
  if g.id is null then raise exception 'Non è un tuo giocatore'; end if;
  if g.ruolo = 'POR' or p_ruolo = 'POR' then raise exception 'I portieri non cambiano ruolo'; end if;
  if p_ruolo not in ('DC','TD','TS','CDC','CC','COC','ED','ES','AD','AS','ATT') or p_ruolo = g.ruolo then raise exception 'Ruolo non valido'; end if;
  if g.ruolo_nuovo is not null then raise exception 'Ha già un ruolo nuovo: prima toglilo'; end if;
  if (select count(*) from public.giocatori where club_id = cid and ruolo_nuovo is not null and ruolo_fatti < ruolo_serve) >= 3 then
    raise exception 'Al massimo 3 giocatori insieme';
  end if;
  n := public.lm_ruolo_serve(g.ruolo, p_ruolo, g.eta);
  update public.giocatori set ruolo_nuovo = p_ruolo, ruolo_fatti = 0, ruolo_serve = n where id = g.id;
  return n;
end $$;

create or replace function public.lm_togli_ruolo(p_giocatore bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  update public.giocatori set ruolo_nuovo = null, ruolo_fatti = 0, ruolo_serve = 0 where id = p_giocatore and club_id = public.lm_mio_club();
  if not found then raise exception 'Non è un tuo giocatore'; end if;
end $$;

-- messaggio in Posta quando ha imparato
create or replace function public.lm_trg_ruolo() returns trigger language plpgsql security definer set search_path = public as $$
declare mgr uuid;
begin
  select manager_id into mgr from public.club where id = new.club_id;
  if mgr is not null then
    perform public.lm_posta(mgr, '🎓', 'Allenatore in seconda', 'Ruolo imparato',
      new.cognome || ' ora sa giocare anche da ' || new.ruolo_nuovo || '.');
  end if;
  return new;
end $$;
drop trigger if exists lm_ruolo_imparato on public.giocatori;
create trigger lm_ruolo_imparato after update of ruolo_fatti on public.giocatori for each row
  when (new.ruolo_nuovo is not null and old.ruolo_fatti < old.ruolo_serve and new.ruolo_fatti >= new.ruolo_serve)
  execute function public.lm_trg_ruolo();

-- la pagina Allenamento riceve anche il ruolo nuovo
create or replace function public.lm_mio_allenamento() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; me public.manager;
begin
  select * into c from public.club where id = cid;
  select * into me from public.manager where id = auth.uid();
  return jsonb_build_object('affiatamento', c.affiatamento, 'centro', c.centro_livello, 'allenato_il', c.allenato_il,
    'ricariche', 3 - case when me.ricariche_giorno = (now() at time zone 'Europe/Rome')::date then me.ricariche_n else 0 end,
    'talenti', me.talenti, 'abilita', public.lm_abilita(),
    'giocatori', (select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta,
        'gen', g.gen, 'stelle', g.stelle, 'qualita', g.qualita, 'fiato', g.fiato, 'progresso', g.progresso, 'punti', g.punti,
        'intensita', g.intensita, 'infortunio_fino', g.infortunio_fino, 'abilita', g.abilita, 'abilita_punti', g.abilita_punti,
        'ruolo_nuovo', g.ruolo_nuovo, 'ruolo_fatti', g.ruolo_fatti, 'ruolo_serve', g.ruolo_serve)
        order by public.lm_gruppo(g.ruolo) = 'ATT', public.lm_gruppo(g.ruolo) = 'CEN', public.lm_gruppo(g.ruolo) = 'DIF', g.gen desc), '[]')
      from public.giocatori g where g.club_id = cid));
end $$;

-- allenamento e partita: si aggiunge solo quello che serve alle funzioni che ci sono già
do $$
declare d text;
begin
  d := pg_get_functiondef('public.lm_allena(text)'::regprocedure);
  if position('ruolo_fatti' in d) = 0 then
    if position('punti = punti + nuovi where id = g.id' in d) = 0 then raise exception 'lm_allena diversa dal previsto'; end if;
    execute replace(d, 'punti = punti + nuovi where id = g.id',
      'punti = punti + nuovi, ruolo_fatti = case when ruolo_nuovo is null then ruolo_fatti else least(ruolo_serve, ruolo_fatti + 1) end where id = g.id');
  end if;
  d := pg_get_functiondef('public.lm_avanza(bigint,jsonb,integer)'::regprocedure);
  if position('lm_gen_ruolo' in d) = 0 then
    if position('lm_forza(gen[1:11],' in d) = 0 or position('lm_forza(gen[12:22],' in d) = 0 then raise exception 'lm_avanza diversa dal previsto'; end if;
    d := replace(d, 'lm_forza(gen[1:11],', 'lm_forza(public.lm_gen_ruolo(ids[1:11], gen[1:11], nat[1:11], posto[1:11]),');
    d := replace(d, 'lm_forza(gen[12:22],', 'lm_forza(public.lm_gen_ruolo(ids[12:22], gen[12:22], nat[12:22], posto[12:22]),');
    execute d;
  end if;
end $$;

revoke all on function public.lm_gen_ruolo(bigint[], int[], text[], text[]), public.lm_trg_ruolo() from public, anon, authenticated;
revoke all on function public.lm_impara_ruolo(bigint, text), public.lm_togli_ruolo(bigint), public.lm_mio_allenamento() from public, anon;
grant execute on function public.lm_impara_ruolo(bigint, text), public.lm_togli_ruolo(bigint), public.lm_mio_allenamento() to authenticated;

select 'Ruolo nuovo pronto' as risultato;
