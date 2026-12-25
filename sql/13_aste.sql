-- =====================================================================
-- League Manager: La Scalata · Passo 4: le aste
-- Regole (Pezzo 4): ogni rilancio +5% e 1 Talento; chi è primo ha i
-- soldi messi da parte; se perdi torna metà dei Talenti spesi (per
-- difetto); posti = rosa + aste in cui sei primo ≤ 25; limite stelle =
-- stelle della tua categoria + ½; tassa 10% a chi vende; partenza tra
-- 50% e 200% del valore; «Vendi subito» al gioco a metà valore.
-- Rilancio negli ultimi 30 secondi: l'asta dura 30 secondi in più.
-- Il gioco mette sempre all'asta giocatori liberi per ogni categoria,
-- e ogni sera alle 21 un'asta serale di un'ora con un giocatore forte.
-- I club CPU non comprano. Si può rieseguire.
-- =====================================================================

create table if not exists public.aste (
  id bigserial primary key,
  giocatore_id bigint not null references public.giocatori(id) on delete cascade,
  paese text not null,
  livello int not null,
  tipo text not null check (tipo in ('gioco', 'serale', 'manager')),
  venditore int references public.club(id) on delete set null,
  partenza bigint not null,
  prezzo bigint not null,
  leader int references public.club(id) on delete set null,
  n_rilanci int not null default 0,
  inizio timestamptz not null default now(),
  fine timestamptz not null,
  chiusa boolean not null default false,
  esito text
);
create index if not exists aste_aperte_ix on public.aste (chiusa, fine);
create index if not exists aste_paese_ix on public.aste (paese, chiusa);
create index if not exists aste_leader_ix on public.aste (leader) where not chiusa;
create index if not exists aste_gioc_ix on public.aste (giocatore_id);

create table if not exists public.rilanci (
  id bigserial primary key,
  asta_id bigint not null references public.aste(id) on delete cascade,
  club_id int not null references public.club(id) on delete cascade,
  prezzo bigint not null,
  quando timestamptz not null default now()
);
create index if not exists rilanci_asta_ix on public.rilanci (asta_id, id desc);
create index if not exists rilanci_club_ix on public.rilanci (club_id, asta_id);

alter table public.aste enable row level security;
alter table public.rilanci enable row level security;
drop policy if exists leggi on public.aste;
create policy leggi on public.aste for select using (true);
drop policy if exists leggi on public.rilanci;
create policy leggi on public.rilanci for select using (true);
revoke all on public.aste, public.rilanci from anon, authenticated;
grant select on public.aste, public.rilanci to anon, authenticated;

-- ---------- conti ----------
create or replace function public.lm_livello_club(p_club int) returns int
language sql stable as $$ select ca.livello from public.club c join public.gironi g on g.id = c.girone_id join public.categorie ca on ca.id = g.categoria_id where c.id = p_club $$;

create or replace function public.lm_max_stelle(p_club int) returns numeric
language sql stable as $$ select round(public.lm_stelle(ca.gen_max) + 0.5, 1) from public.club c join public.gironi g on g.id = c.girone_id join public.categorie ca on ca.id = g.categoria_id where c.id = p_club $$;

create or replace function public.lm_soldi_bloccati(p_club int) returns bigint
language sql stable as $$ select coalesce(sum(prezzo), 0)::bigint from public.aste where leader = p_club and not chiusa $$;

create or replace function public.lm_posti(p_club int) returns int
language sql stable as $$ select ((select count(*) from public.giocatori where club_id = p_club)
  + (select count(*) from public.aste where leader = p_club and not chiusa))::int $$;

create or replace function public.lm_prossimo_prezzo(a public.aste) returns bigint
language sql immutable as $$ select case when a.n_rilanci = 0 then a.prezzo
  else greatest(a.prezzo + 1000, (ceil(a.prezzo * 1.05 / 1000) * 1000)::bigint) end $$;

-- ---------- il gioco mette all'asta ----------
create or replace function public.lm_asta_gioco(p_paese text, p_livello int, p_tipo text, p_gioc bigint default null) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare ca public.categorie; gid bigint := p_gioc; g public.giocatori; ru text; pr bigint; dur interval; aid bigint;
begin
  select * into ca from public.categorie where paese = p_paese and livello = p_livello;
  if gid is null then
    ru := public.lm_pick(array['POR','DC','DC','TD','TS','CDC','CC','CC','COC','ED','ES','AD','AS','ATT','ATT']);
    if p_tipo = 'serale' then
      gid := public.lm_crea_giocatore(null, public.lm_naz_giocatore(p_paese, p_livello), ru, ca.gen_max, ca.gen_max + 3);
    else
      gid := public.lm_crea_giocatore(null, public.lm_naz_giocatore(p_paese, p_livello), ru, ca.gen_min, ca.gen_max + 2);
    end if;
  end if;
  select * into g from public.giocatori where id = gid;
  pr := greatest(1000, round(g.valore * (case when p_tipo = 'serale' then 0.6 else 0.5 + random() * 0.4 end) / 1000) * 1000);
  dur := case when p_tipo = 'serale' then interval '1 hour' else make_interval(mins => public.lm_rnd(60, 480)) end;
  insert into public.aste (giocatore_id, paese, livello, tipo, partenza, prezzo, fine)
    values (gid, p_paese, p_livello, p_tipo, pr, pr, now() + dur) returning id into aid;
  return aid;
end $$;

-- tiene sempre 8 aste del gioco aperte per ogni categoria; alle 21 (ora italiana) l'asta serale
create or replace function public.lm_aste_rifornisci() returns int
language plpgsql volatile security definer set search_path = public as $$
declare ca record; n int; tot int := 0; ora timestamptz := now(); oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  for ca in select paese, livello from public.categorie loop
    select count(*) into n from public.aste where paese = ca.paese and livello = ca.livello and tipo = 'gioco' and not chiusa;
    while n < 8 loop
      perform public.lm_asta_gioco(ca.paese, ca.livello, 'gioco'); n := n + 1; tot := tot + 1;
    end loop;
    if extract(hour from ora at time zone 'Europe/Rome') = 21 and not exists (select 1 from public.aste
         where paese = ca.paese and livello = ca.livello and tipo = 'serale' and (inizio at time zone 'Europe/Rome')::date = oggi) then
      perform public.lm_asta_gioco(ca.paese, ca.livello, 'serale'); tot := tot + 1;
    end if;
  end loop;
  return tot;
end $$;

-- chiude le aste finite
create or replace function public.lm_aste_chiudi() returns int
language plpgsql volatile security definer set search_path = public as $$
declare a public.aste; g public.giocatori; r record; n int := 0; nm text;
begin
  for a in select * from public.aste where not chiusa and fine <= now() order by fine for update skip locked loop
    select * into g from public.giocatori where id = a.giocatore_id;
    nm := g.nome || ' ' || g.cognome;
    if a.leader is not null and g.id is not null then
      update public.giocatori set club_id = a.leader, offerta_per = null where id = g.id;
      perform public.lm_movimento(a.leader, 'Asta vinta: ' || nm, -a.prezzo);
      if a.venditore is not null then
        perform public.lm_movimento(a.venditore, 'Venduto all''asta: ' || nm || ' (meno il 10% di tassa)', round(a.prezzo * 0.9)::bigint);
      end if;
      update public.aste set chiusa = true, esito = 'venduto' where id = a.id;
    else
      update public.aste set chiusa = true, esito = 'nessuno' where id = a.id;
      if a.tipo <> 'manager' and g.id is not null and g.club_id is null then
        begin
          delete from public.giocatori where id = g.id and club_id is null;
        exception when others then null;   -- ha già giocato: resta libero
        end;
      end if;
    end if;
    -- a chi ha perso torna metà dei Talenti spesi (per difetto)
    for r in select rl.club_id, count(*) k from public.rilanci rl where rl.asta_id = a.id and rl.club_id is distinct from a.leader group by rl.club_id loop
      update public.manager set talenti = talenti + (r.k / 2)::int where id = (select manager_id from public.club where id = r.club_id) and r.k >= 2;
    end loop;
    n := n + 1;
  end loop;
  return n;
end $$;

create or replace function public.lm_aste_sveglia() returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.lm_aste_chiudi();
  perform public.lm_aste_rifornisci();
end $$;

-- ---------- per il telefono ----------
create or replace function public.lm_aste_info() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); c public.club; liv int;
begin
  select * into c from public.club where id = cid;
  liv := public.lm_livello_club(cid);
  return jsonb_build_object('club', cid, 'paese', c.paese, 'livello', liv,
    'categoria', (select nome from public.categorie where paese = c.paese and livello = liv),
    'max_stelle', public.lm_max_stelle(cid), 'soldi', c.soldi, 'bloccati', public.lm_soldi_bloccati(cid),
    'rosa', (select count(*) from public.giocatori where club_id = cid),
    'da_primo', (select count(*) from public.aste where leader = cid and not chiusa),
    'talenti', (select talenti from public.manager where id = auth.uid()), 'ora', now());
end $$;

create or replace function public.lm_rilancia(p_asta bigint) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); a public.aste; g public.giocatori; me public.manager; np bigint; libero bigint; fine_ timestamptz;
begin
  select * into a from public.aste where id = p_asta for update;
  if a.id is null or a.chiusa or a.fine <= now() then raise exception 'L''asta è finita'; end if;
  select * into g from public.giocatori where id = a.giocatore_id;
  if a.venditore = cid or g.club_id = cid then raise exception 'È un tuo giocatore'; end if;
  if a.leader = cid then raise exception 'Sei già il primo'; end if;
  if g.stelle > public.lm_max_stelle(cid) then
    raise exception 'Nella tua categoria puoi prendere giocatori fino a % stelle', replace(replace(public.lm_max_stelle(cid)::text, '.0', ''), '.5', '½');
  end if;
  select * into me from public.manager where id = auth.uid() for update;
  if me.talenti < 1 then raise exception 'Ti serve almeno 1 Talento'; end if;
  perform 1 from public.club where id = cid for update;
  np := public.lm_prossimo_prezzo(a);
  select soldi - public.lm_soldi_bloccati(cid) into libero from public.club where id = cid;
  if libero < np then raise exception 'Non hai abbastanza soldi liberi'; end if;
  if public.lm_posti(cid) >= 25 then raise exception 'Posti finiti: rosa più aste in cui sei primo fanno già 25'; end if;
  update public.manager set talenti = talenti - 1 where id = me.id;
  fine_ := case when a.fine - now() < interval '30 seconds' then a.fine + interval '30 seconds' else a.fine end;
  update public.aste set prezzo = np, leader = cid, n_rilanci = n_rilanci + 1, fine = fine_ where id = a.id;
  insert into public.rilanci (asta_id, club_id, prezzo) values (a.id, cid, np);
  return jsonb_build_object('prezzo', np, 'fine', fine_, 'talenti', me.talenti - 1, 'allungata', fine_ <> a.fine);
end $$;

create or replace function public.lm_metti_asta(p_gioc bigint, p_pct int, p_minuti int) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); g public.giocatori; c public.club; pr bigint; aid bigint;
begin
  select * into g from public.giocatori where id = p_gioc for update;
  if g.club_id is distinct from cid then raise exception 'Non è un tuo giocatore'; end if;
  if exists (select 1 from public.aste where giocatore_id = g.id and not chiusa) then raise exception 'È già all''asta'; end if;
  if p_pct < 50 or p_pct > 200 then raise exception 'La partenza va dal 50%% al 200%% del valore'; end if;
  if p_minuti not in (10, 60, 360, 1440) then raise exception 'Durata non valida'; end if;
  if (select count(*) from public.giocatori where club_id = cid)
     - (select count(*) from public.aste where venditore = cid and not chiusa) <= 16 then
    raise exception 'Devi tenere almeno 16 giocatori';
  end if;
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and cid in (p.casa, p.trasferta)) then
    raise exception 'Aspetta la fine della tua partita';
  end if;
  select * into c from public.club where id = cid;
  pr := greatest(1000, round(g.valore * p_pct / 100.0 / 1000) * 1000);
  insert into public.aste (giocatore_id, paese, livello, tipo, venditore, partenza, prezzo, fine)
    values (g.id, c.paese, public.lm_livello_club(cid), 'manager', cid, pr, pr, now() + make_interval(mins => p_minuti)) returning id into aid;
  return aid;
end $$;

create or replace function public.lm_vendi_subito(p_gioc bigint) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); g public.giocatori; c public.club; incasso bigint;
begin
  select * into g from public.giocatori where id = p_gioc for update;
  if g.club_id is distinct from cid then raise exception 'Non è un tuo giocatore'; end if;
  if exists (select 1 from public.aste where giocatore_id = g.id and not chiusa) then raise exception 'È già all''asta'; end if;
  if (select count(*) from public.giocatori where club_id = cid)
     - (select count(*) from public.aste where venditore = cid and not chiusa) <= 16 then
    raise exception 'Devi tenere almeno 16 giocatori';
  end if;
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and cid in (p.casa, p.trasferta)) then
    raise exception 'Aspetta la fine della tua partita';
  end if;
  select * into c from public.club where id = cid;
  incasso := round(g.valore / 2.0 / 1000) * 1000;
  update public.giocatori set club_id = null where id = g.id;
  perform public.lm_movimento(cid, 'Venduto subito: ' || g.nome || ' ' || g.cognome, incasso);
  perform public.lm_asta_gioco(c.paese, public.lm_livello_club(cid), 'gioco', g.id);
  return incasso;
end $$;

-- chi può chiamare cosa
revoke all on function public.lm_asta_gioco(text, int, text, bigint) from public, anon, authenticated;
revoke all on function public.lm_aste_rifornisci() from public, anon, authenticated;
revoke all on function public.lm_aste_chiudi() from public, anon, authenticated;
revoke all on function public.lm_aste_sveglia() from public, anon, authenticated;
revoke all on function public.lm_aste_info() from public, anon;
revoke all on function public.lm_rilancia(bigint) from public, anon;
revoke all on function public.lm_metti_asta(bigint, int, int) from public, anon;
revoke all on function public.lm_vendi_subito(bigint) from public, anon;
grant execute on function public.lm_aste_info(), public.lm_rilancia(bigint), public.lm_metti_asta(bigint, int, int), public.lm_vendi_subito(bigint) to authenticated;

-- la sveglia: ogni minuto chiude le aste finite e ne apre di nuove
select cron.unschedule(jobid) from cron.job where jobname = 'lm-aste';
select cron.schedule('lm-aste', '* * * * *', 'select public.lm_aste_sveglia()');

select public.lm_aste_rifornisci() as aste_aperte, 'Aste pronte' as esito;
