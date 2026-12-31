create or replace function public.lm_carica_rose(p_paese text, p_testo text) returns int
language plpgsql volatile security definer set search_path = public as $$
declare riga text; f text[]; cid int; n int := 0; full_ text; v_nome text; v_cogn text; e int; v_ruolo text; val bigint; tgt int; off int[]; base int[]; q smallint[]; sh int; i int; k int; g int;
begin
  -- Windows incolla con un carattere in più a fine riga (chr 13): si toglie
  foreach riga in array string_to_array(replace(p_testo, chr(13), ''), chr(10)) loop
    if riga = '' then continue; end if;
    if left(riga, 1) = '#' then
      select id into cid from public.club where paese = p_paese and nome = substr(riga, 2);
      if cid is null then raise exception 'Manca il club %: esegui prima la parte A', substr(riga, 2); end if;
      delete from public.giocatori where club_id = cid;
      continue;
    end if;
    f := string_to_array(riga, ';');
    full_ := f[2]; e := f[4]::int; v_ruolo := f[5]; val := f[6]::bigint;
    if position(' ' in full_) > 0 then v_nome := split_part(full_, ' ', 1); v_cogn := substr(full_, length(v_nome) + 2);
    else v_nome := ''; v_cogn := full_; end if;
    tgt := greatest(42, least(92, round(50 + 14 * log(greatest(val, 1)::numeric / 300000) + least(6, greatest(0, e - 29)))));
    off := case public.lm_gruppo(v_ruolo) when 'POR' then array[8,-4,2] when 'DIF' then array[8,-4,-1] when 'CEN' then array[-2,5,-1] else array[-6,8,0] end;
    base := '{}';
    for i in 0..14 loop base := base || (off[i / 5 + 1] + (('x' || substr(md5(full_ || '|' || i), 1, 8))::bit(32)::bigint % 13)::int - 6); end loop;
    sh := 0;
    for k in 1..4 loop
      q := '{}';
      for i in 1..15 loop q := q || greatest(10, least(99, tgt + sh + base[i]))::smallint; end loop;
      g := public.lm_gen(v_ruolo, q);
      exit when g = tgt;
      sh := sh + tgt - g;
    end loop;
    insert into public.giocatori (club_id, nome, cognome, nazione, numero, eta, ruolo, gen, stelle, qualita, valore, stipendio, contratto_fino, potenziale)
      values (cid, v_nome, v_cogn, f[3], nullif(f[1], '')::smallint, e, v_ruolo, g, public.lm_stelle(g), q, val,
        greatest(100, round(val * 0.07 / 38 / 100) * 100)::int, 1 + (('x' || substr(md5(full_ || '|99'), 1, 8))::bit(32)::bigint % (case when e < 33 then 4 else 2 end))::int,
        least(95, g + greatest(0, 24 - e) * 2));
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.lm_carica_rose(text, text) from public, anon, authenticated;

-- nomi per ragazzi del vivaio e svincolati: presi dai giocatori veri di quella nazione
create or replace function public.lm_nomi(naz text, out nomi text[], out cognomi text[])
language plpgsql stable security definer set search_path = public as $$
begin
  select array_agg(distinct g.nome) filter (where g.nome <> ''), array_agg(distinct g.cognome) into nomi, cognomi from public.giocatori g where g.nazione = naz;
  if coalesce(array_length(nomi, 1), 0) < 10 or coalesce(array_length(cognomi, 1), 0) < 10 then
    select array_agg(distinct g.nome) filter (where g.nome <> ''), array_agg(distinct g.cognome) into nomi, cognomi from public.giocatori g;
  end if;
end $$;
revoke all on function public.lm_nomi(text) from public, anon, authenticated;

-- si inizia solo dove c'è una scala da salire
create or replace function public.lm_trg_paese_iniziale() returns trigger language plpgsql as $$
begin
  if new.paese not in ('it','en','es','de','fr') then raise exception 'La carriera inizia in Italia, Inghilterra, Spagna, Germania o Francia'; end if;
  return new;
end $$;
drop trigger if exists paese_iniziale on public.manager;
create trigger paese_iniziale before insert on public.manager for each row execute function public.lm_trg_paese_iniziale();

-- all'estero salgono 3 e scendono 3
create or replace function public.lm_sp_esito(p_stagione int, p_club int, p_cat int, p_paese text, p_liv int, p_pos int, p_n int, p_ultima boolean) returns text
language plpgsql stable security definer set search_path = public as $$
declare fin int; po int; haspo boolean; haspl boolean;
begin
  select vince into fin from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat and comp = 'playoff' and chiave = 'fin';
  select perde into po from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat and comp = 'playout';
  haspo := exists (select 1 from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat and comp = 'playout');
  haspl := exists (select 1 from public.sp_sfide where stagione_id = p_stagione and categoria_id = p_cat and comp = 'playoff');
  if p_paese = 'it' then
    if p_liv = 1 then
      return case when not p_ultima and p_pos > p_n - 3 then 'giu' end;
    elsif p_liv = 2 then
      if p_pos <= 2 or p_club = fin or (not haspl and p_pos = 3) then return 'su'; end if;
      if not p_ultima and (p_pos > p_n - 3 or p_club = po or (not haspo and p_pos = p_n - 3)) then return 'giu'; end if;
      return null;
    else
      if p_pos = 1 or p_club = fin then return 'su'; end if;
      return case when not p_ultima and p_pos = p_n then 'giu' end;
    end if;
  end if;
  if p_pos <= 3 and p_liv > 1 then return 'su'; end if;
  return case when not p_ultima and p_pos > p_n - 3 then 'giu' end;
end $$;
create or replace function public.lm_obiettivo_calc(p_club integer) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r int; liv int; n int; ult boolean; estero boolean;
begin
  select k.pos, k.n into r, n from (
    select c.id, rank() over (order by public.lm_forza(c.id) desc) pos, count(*) over () n
    from public.club c where c.girone_id = (select girone_id from public.club where id = p_club)) k where k.id = p_club;
  select ca.livello, ca.livello >= (select max(livello) from public.categorie where paese = ca.paese) into liv, ult
    from public.club c join public.gironi g on g.id = c.girone_id join public.categorie ca on ca.id = g.categoria_id where c.id = p_club;
  select c.paese <> 'it' into estero from public.club c where c.id = p_club;
  if estero and liv > 1 and r <= 3 then return jsonb_build_object('max', 3, 'testo', 'Promozione (primi 3)'); end if;
  if estero and liv > 1 and r <= round(n * 0.4) then return jsonb_build_object('max', round(n * 0.4)::int, 'testo', 'Zona alta (primi ' || round(n * 0.4) || ')'); end if;
  if estero and liv > 1 and r <= round(n * 0.6) then return jsonb_build_object('max', round(n * 0.6)::int, 'testo', 'Metà classifica (primi ' || round(n * 0.6) || ')'); end if;
  if estero and liv > 1 then return jsonb_build_object('max', n - 3, 'testo', 'Salvezza (primi ' || (n - 3) || ')'); end if;
  return case
    when r <= (case when liv = 3 then 1 else 2 end) then jsonb_build_object('max', case when liv = 3 then 1 else 2 end,
      'testo', case when liv = 1 then 'Primi 2 posti' when liv = 3 then 'Promozione (primo posto)' else 'Promozione (primi 2)' end)
    when liv = 2 and r <= 8 then jsonb_build_object('max', 8, 'testo', 'Playoff (primi 8)')
    when liv = 3 and r <= 10 then jsonb_build_object('max', 10, 'testo', 'Playoff (primi 10)')
    when liv = 1 and r <= round(n * 0.3) then jsonb_build_object('max', round(n * 0.3)::int, 'testo', 'Zona coppe (primi ' || round(n * 0.3) || ')')
    when r <= round(n * 0.6) then jsonb_build_object('max', round(n * 0.6)::int, 'testo', 'Metà classifica (primi ' || round(n * 0.6) || ')')
    when ult then jsonb_build_object('max', n - 3, 'testo', 'Salvezza tranquilla (primi ' || (n - 3) || ')')
    when liv = 2 then jsonb_build_object('max', n - 5, 'testo', 'Salvezza senza playout (primi ' || (n - 5) || ')')
    else jsonb_build_object('max', n - 3, 'testo', 'Salvezza (primi ' || (n - 3) || ')') end;
end $$;
select 'Parte A fatta: ' || count(*) || ' club in tutto' as esito from public.club;
