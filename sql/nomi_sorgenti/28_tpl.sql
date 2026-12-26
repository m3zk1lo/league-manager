-- ============================================================
-- Passo 12: NOMI INVENTATI (niente nomi veri sotto licenza) + PARTITE DI PROVA LIBERE PER I TESTER
-- Campionati italiani, patentini, coppa europea e club con nomi inventati che sembrano veri.
-- I club con un nome scelto dal manager non cambiano. I tester giocano una partita di prova quando vogliono.
-- ============================================================

-- 1) campionati italiani
update public.categorie c set nome = v.nome from (values (1,'Lega Élite'),(2,'Lega Cadetta'),(3,'Lega Nazionale'),(4,'Lega Interregionale'),(5,'Lega Regionale d''Oro'),(6,'Lega Regionale'),(7,'Lega Provinciale')) v(liv, nome)
 where c.paese = 'it' and c.livello = v.liv;

-- 2) patentini senza «UEFA»
create or replace function public.lm_pat_nome(p int) returns text language sql immutable as $$
  select (array['Patentino C','Patentino B','Patentino A','Patentino Pro'])[p + 1] $$;

-- 3) coppa europea principale: nome nuovo (anche per le stagioni che verranno)
update public.coppe set nome = 'Coppa delle Stelle d''Europa' where codice = 'ccE';
create or replace function public.lm_trg_nome_coppa() returns trigger language plpgsql as $$
begin
  if new.codice = 'ccE' then new.nome := 'Coppa delle Stelle d''Europa'; end if;
  return new;
end $$;
drop trigger if exists lm_nome_coppa on public.coppe;
create trigger lm_nome_coppa before insert or update on public.coppe for each row execute function public.lm_trg_nome_coppa();

-- 4) città inventate per i mondi che verranno creati
@FN@

-- 5) i club di oggi: città inventata al posto di quella vera (solo i nomi generati dal gioco)
create temp table _citta (paese text, citta text);
insert into _citta select 'it', unnest(@IT@);
insert into _citta select 'en', unnest(@EN@);
insert into _citta select 'es', unnest(@ES@);
insert into _citta select 'de', unnest(@DE@);
insert into _citta select 'fr', unnest(@FR@);
do $$
declare r record; nc text; nn text; pre text; dopo text; prova int; usati text[] := '{}';
begin
  for r in select c.id, c.paese, c.nome, c.citta, c.stadio_nome from public.club c order by c.id loop
    if r.nome like '% ' || r.citta then pre := left(r.nome, length(r.nome) - length(r.citta) - 1); dopo := null;
    elsif r.nome like r.citta || ' %' then dopo := substr(r.nome, length(r.citta) + 2); pre := null;
    else usati := usati || lower(r.nome); continue; end if;   -- nome scelto dal manager: resta
    prova := 0;
    loop
      select citta into nc from _citta where paese = r.paese order by random() limit 1;
      nn := case when pre is not null then pre || ' ' || nc else nc || ' ' || dopo end;
      prova := prova + 1;
      exit when (not (lower(nn) = any(usati)) and not exists (select 1 from public.club x where x.paese = r.paese and lower(x.nome) = lower(nn) and x.id <> r.id)) or prova > 80;
    end loop;
    usati := usati || lower(nn);
    update public.club set nome = nn, citta = nc, stadio_nome = replace(r.stadio_nome, r.citta, nc) where id = r.id;
  end loop;
end $$;
update public.carriera k set club_nome = c.nome from public.club c where c.id = k.club_id and k.esito = 'in corso';

-- 6) mai giocatori con il nome di un campione vero
create table if not exists public.nomi_vietati (nome text, cognome text, primary key (nome, cognome));
alter table public.nomi_vietati enable row level security;
insert into public.nomi_vietati values @FAM@ on conflict do nothing;
create or replace function public.lm_trg_nome_vietato() returns trigger language plpgsql as $$
begin
  while exists (select 1 from public.nomi_vietati v where lower(v.nome) = lower(new.nome) and lower(v.cognome) = lower(new.cognome)) loop
    new.cognome := (array['Ferri','Bassi','Galli','Monti','Neri','Pace','Riva','Sala','Testa','Villa'])[1 + floor(random() * 10)::int];
  end loop;
  return new;
end $$;
drop trigger if exists lm_nome_vietato on public.giocatori;
create trigger lm_nome_vietato before insert or update of nome, cognome on public.giocatori for each row execute function public.lm_trg_nome_vietato();
update public.giocatori g set cognome = g.cognome from public.nomi_vietati v where lower(v.nome) = lower(g.nome) and lower(v.cognome) = lower(g.cognome);

-- 7) TESTER: partita di prova quando vogliono (contro un club del computer del girone, tra 2 minuti)
create or replace function public.lm_mia_prova() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare me public.manager; cid int := public.lm_mio_club(); g int; avv int; st int; q timestamptz := date_trunc('minute', now()) + interval '2 minutes'; pid bigint; an text;
begin
  select * into me from public.manager where id = auth.uid();
  if not (me.tester or me.admin) then raise exception 'Le partite di prova sono solo per chi fa i test'; end if;
  if cid is null then raise exception 'Non alleni nessun club'; end if;
  if not public.lm_libero(cid, q) then raise exception 'Hai già una partita vicino a quest''ora: aspetta che finisca'; end if;
  select girone_id into g from public.club where id = cid;
  select id, nome into avv, an from public.club k where k.girone_id = g and k.manager_id is null and public.lm_libero(k.id, q) order by random() limit 1;
  if avv is null then select id, nome into avv, an from public.club k where k.manager_id is null and public.lm_libero(k.id, q) order by random() limit 1; end if;
  select id into st from public.stagioni where stato = 'attiva' order by numero desc limit 1;
  insert into public.partite (stagione_id, girone_id, giornata, casa, trasferta, inizio, amichevole, prova)
    values (st, null, null, cid, avv, q, true, true) returning id into pid;
  return jsonb_build_object('partita', pid, 'quando', q, 'avversario', an);
end $$;
revoke all on function public.lm_mia_prova() from public, anon;
grant execute on function public.lm_mia_prova() to authenticated;
revoke all on function public.lm_trg_nome_coppa(), public.lm_trg_nome_vietato() from public, anon, authenticated;

select 'Nomi nuovi pronti' as fatto;
