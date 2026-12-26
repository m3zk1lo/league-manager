-- ============================================================
-- La Scalata · Passo 10: carriera dell'allenatore
-- Reputazione, patentino (con esame), scelta del primo club (1 di 3),
-- obiettivo e fiducia della società, ultimatum ed esonero, dimissioni,
-- offerte di lavoro, club liberi e candidature, storia, Posta.
-- ============================================================

alter table public.manager add column if not exists reputazione int not null default 0;
alter table public.manager add column if not exists patentino int not null default 0;      -- 0 UEFA C, 1 B, 2 A, 3 Pro
alter table public.manager add column if not exists esame_il timestamptz;                  -- ultimo esame non passato
alter table public.manager add column if not exists cambi_stagione int;                    -- stagione dei cambi contati
alter table public.manager add column if not exists cambi_n int not null default 0;
alter table public.manager add column if not exists senza_club_dal timestamptz;
alter table public.manager add column if not exists vinte int not null default 0;
alter table public.manager add column if not exists pari int not null default 0;
alter table public.manager add column if not exists perse int not null default 0;
alter table public.manager add column if not exists n_trofei int not null default 0;

alter table public.club add column if not exists fiducia int not null default 60;
alter table public.club add column if not exists ultimatum int not null default 0;
alter table public.club add column if not exists obiettivo jsonb;                           -- {stagione, max, testo}

insert into public.impostazioni (chiave, valore) values ('candidature_ore', '24') on conflict (chiave) do nothing;

-- ---------- tabelle ----------
create table if not exists public.carriera (
  id bigserial primary key,
  manager_id uuid not null references public.manager(id) on delete cascade,
  stagione_id int references public.stagioni(id) on delete set null,
  club_id int references public.club(id) on delete set null,
  club_nome text not null,
  livello int not null,
  categoria text not null,
  dal timestamptz not null default now(),
  al timestamptz,
  posizione int,
  esito text                     -- in corso | campione | promosso | salvo | retrocesso | lasciato | dimesso | esonerato
);
create index if not exists carriera_mgr_ix on public.carriera (manager_id, dal desc);

create table if not exists public.posta (
  id bigserial primary key,
  manager_id uuid not null references public.manager(id) on delete cascade,
  quando timestamptz not null default now(),
  icona text not null default '📩',
  mittente text not null,
  titolo text not null,
  testo text not null default '',
  tipo text,
  rif bigint,
  letto boolean not null default false
);
create index if not exists posta_mgr_ix on public.posta (manager_id, id desc);

create table if not exists public.offerte_lavoro (
  id bigserial primary key,
  manager_id uuid not null references public.manager(id) on delete cascade,
  club_id int not null references public.club(id) on delete cascade,
  creato timestamptz not null default now(),
  scade timestamptz not null default now() + interval '3 days',
  obiettivo text not null,
  budget bigint not null,
  stato text not null default 'attesa' check (stato in ('attesa','accettata','rifiutata','scaduta'))
);
create index if not exists offerte_lavoro_mgr_ix on public.offerte_lavoro (manager_id, stato);

create table if not exists public.candidature (
  id bigserial primary key,
  manager_id uuid not null references public.manager(id) on delete cascade,
  club_id int not null references public.club(id) on delete cascade,
  creato timestamptz not null default now(),
  decide timestamptz not null,
  stato text not null default 'attesa' check (stato in ('attesa','presa','scartata'))
);
create index if not exists candidature_dec_ix on public.candidature (stato, decide);

create table if not exists public.esami_domande (
  id serial primary key,
  domanda text not null,
  risposte text[] not null,
  giusta int not null
);

do $$ declare t text; begin
  foreach t in array array['carriera','posta','offerte_lavoro','candidature','esami_domande'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;
-- la storia delle carriere è pubblica (profili), il resto si legge con le funzioni
drop policy if exists leggi on public.carriera;
create policy leggi on public.carriera for select using (true);
grant select on public.carriera to anon, authenticated;

insert into public.esami_domande (domanda, risposte, giusta)
select * from (values
  ('Quanti cambi si possono fare in una partita?', array['3','5','7'], 1),
  ('In un 4-3-3 quanti attaccanti ci sono?', array['2','3','4'], 1),
  ('Se alzi la linea difensiva…', array['rischi più contropiedi','il portiere para di più','i giocatori si stancano meno'], 0),
  ('Il pressing alto…', array['stanca di più i giocatori','fa giocare più piano','toglie i cartellini'], 0),
  ('Un attaccante è in fuorigioco se, quando parte il passaggio, è…', array['oltre il penultimo difensore','dietro la palla','nella sua metà campo'], 0),
  ('Con quanti gialli si viene espulsi nella stessa partita?', array['1','2','3'], 1),
  ('Quanto dura un tempo regolamentare?', array['40 minuti','45 minuti','50 minuti'], 1),
  ('Chi tira un calcio di rigore deve…', array['calciare una volta sola, senza toccarla di nuovo prima di un altro','toccarla due volte','aspettare il portiere fermo fuori area'], 0),
  ('Un 3-5-2 ha quanti difensori centrali?', array['2','3','4'], 1),
  ('Il «falso nove» è…', array['un attaccante che si abbassa a centrocampo','un portiere di riserva','un difensore che fa il terzino'], 0),
  ('Giocare «a zona» in difesa vuol dire…', array['ognuno copre uno spazio del campo','ognuno segue un avversario','tutti restano in area'], 0),
  ('Quando si usa il contropiede?', array['dopo aver recuperato palla con l''avversario sbilanciato','solo sui calci d''angolo','solo nei supplementari'], 0),
  ('In campo ogni squadra ha…', array['10 giocatori','11 giocatori','12 giocatori'], 1),
  ('Il «regista» di solito gioca…', array['davanti alla difesa','in porta','sull''ala'], 0),
  ('Una squadra stanca a fine partita conviene che…', array['abbassi il ritmo e faccia cambi','pressi ancora più alto','alzi la linea'], 0)
) v(d, r, g)
where not exists (select 1 from public.esami_domande);

-- ---------- funzioni di base ----------
create or replace function public.lm_stagione_attiva() returns int
language sql stable security definer set search_path = public as $$
  select id from public.stagioni where stato = 'attiva' order by numero desc limit 1 $$;

create or replace function public.lm_rep_liv(p int) returns int language sql immutable as $$
  select case when p >= 3500 then 5 when p >= 1800 then 4 when p >= 900 then 3 when p >= 400 then 2 when p >= 150 then 1 else 0 end $$;
create or replace function public.lm_rep_nome(l int) returns text language sql immutable as $$
  select (array['Sconosciuto','Locale','Regionale','Nazionale','Continentale','Leggenda'])[l + 1] $$;
create or replace function public.lm_rep_soglia(l int) returns int language sql immutable as $$
  select (array[0,150,400,900,1800,3500])[l + 1] $$;
create or replace function public.lm_pat_nome(p int) returns text language sql immutable as $$
  select (array['UEFA C','UEFA B','UEFA A','UEFA Pro'])[p + 1] $$;
-- quante categorie sopra l'ultima può allenare ogni patentino
create or replace function public.lm_pat_dist(p int) returns int language sql immutable as $$
  select (array[2,4,5,99])[p + 1] $$;

-- distanza del club dall'ultima categoria del suo paese (0 = ultima)
create or replace function public.lm_dist(p_club int) returns int
language sql stable security definer set search_path = public as $$
  select (select max(livello) from public.categorie where paese = c.paese) - ca.livello
  from public.club c join public.gironi g on g.id = c.girone_id join public.categorie ca on ca.id = g.categoria_id where c.id = p_club $$;

-- reputazione che serve per un club (livello 0..5)
create or replace function public.lm_req_rep(p_club int) returns int
language sql stable security definer set search_path = public as $$ select greatest(0, public.lm_dist(p_club) - 1) $$;

create or replace function public.lm_pat_ok(p_pat int, p_club int) returns boolean
language sql stable security definer set search_path = public as $$ select public.lm_dist(p_club) <= public.lm_pat_dist(p_pat) $$;

create or replace function public.lm_posta(p_mgr uuid, p_icona text, p_mittente text, p_titolo text, p_testo text, p_tipo text default null, p_rif bigint default null) returns void
language sql volatile security definer set search_path = public as $$
  insert into public.posta (manager_id, icona, mittente, titolo, testo, tipo, rif)
  select p_mgr, p_icona, p_mittente, p_titolo, coalesce(p_testo, ''), p_tipo, p_rif where p_mgr is not null $$;

-- obiettivo dalla forza del club nel suo girone
create or replace function public.lm_obiettivo_calc(p_club int) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r int; liv int;
begin
  select k.pos into r from (
    select c.id, rank() over (order by public.lm_forza(c.id) desc) pos
    from public.club c where c.girone_id = (select girone_id from public.club where id = p_club)) k where k.id = p_club;
  select ca.livello into liv from public.club c join public.gironi g on g.id = c.girone_id join public.categorie ca on ca.id = g.categoria_id where c.id = p_club;
  return case
    when r <= 2 then jsonb_build_object('max', 2, 'testo', case when liv = 1 then 'Primi 2 posti' else 'Promozione (primi 2)' end)
    when r <= 5 then jsonb_build_object('max', 5, 'testo', 'Zona alta (primi 5)')
    when r <= 9 then jsonb_build_object('max', 9, 'testo', 'Metà classifica (primi 9)')
    else jsonb_build_object('max', 10, 'testo', 'Salvezza (primi 10)') end;
end $$;

-- categoria e posizione di un club
create or replace function public.lm_cat_info(p_club int) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('livello', ca.livello, 'categoria', ca.nome, 'girone', g.numero,
    'posizione', (select k.pos from (select cl.club_id, rank() over (order by cl.punti desc, cl.gol_fatti - cl.gol_subiti desc, cl.gol_fatti desc) pos
                   from public.classifica cl where cl.girone_id = c.girone_id) k where k.club_id = c.id),
    'giocate', (select giocate from public.classifica where club_id = c.id))
  from public.club c join public.gironi g on g.id = c.girone_id join public.categorie ca on ca.id = g.categoria_id where c.id = p_club $$;

-- se è cambiata la stagione: obiettivo nuovo, fiducia 60, riga nuova di storia
create or replace function public.lm_obiettivo(p_club int) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.club; st int := public.lm_stagione_attiva(); o jsonb; ci jsonb;
begin
  select * into c from public.club where id = p_club;
  if c.obiettivo is not null and (c.obiettivo->>'stagione')::int is not distinct from st then return c.obiettivo; end if;
  o := public.lm_obiettivo_calc(p_club) || jsonb_build_object('stagione', st);
  update public.club set obiettivo = o, fiducia = case when c.obiettivo is null then fiducia else 60 end, ultimatum = 0 where id = p_club;
  if c.manager_id is not null and st is not null
     and not exists (select 1 from public.carriera where manager_id = c.manager_id and club_id = p_club and stagione_id = st) then
    ci := public.lm_cat_info(p_club);
    update public.carriera set al = coalesce(al, now()) where manager_id = c.manager_id and club_id = p_club and al is null and stagione_id is distinct from st;
    insert into public.carriera (manager_id, stagione_id, club_id, club_nome, livello, categoria, esito)
      values (c.manager_id, st, p_club, c.nome, (ci->>'livello')::int, ci->>'categoria', 'in corso');
    perform public.lm_posta(c.manager_id, '🏛️', 'La società', 'Obiettivo della stagione: ' || (o->>'testo'),
      'Il ' || c.nome || ' in ' || (ci->>'categoria') || ' si aspetta: ' || (o->>'testo') || '. La fiducia riparte dal 60%.', 'obiettivo');
  end if;
  return o;
end $$;

-- il manager prende un club (dal computer)
create or replace function public.lm_prendi_club(p_mgr uuid, p_club int, p_budget bigint, p_come text) returns void
language plpgsql volatile security definer set search_path = public as $$
declare c public.club; ci jsonb; st int := public.lm_stagione_attiva(); o jsonb;
begin
  select * into c from public.club where id = p_club for update;
  if c.manager_id is not null then raise exception 'Questo club ha già un manager'; end if;
  if exists (select 1 from public.club where manager_id = p_mgr) then raise exception 'Hai già un club'; end if;
  o := public.lm_obiettivo_calc(p_club) || jsonb_build_object('stagione', st);
  update public.club set manager_id = p_mgr, arrivato_il = now(), soldi = greatest(soldi, p_budget),
    fiducia = 65, ultimatum = 0, obiettivo = o where id = p_club;
  update public.manager set senza_club_dal = null where id = p_mgr;
  ci := public.lm_cat_info(p_club);
  insert into public.carriera (manager_id, stagione_id, club_id, club_nome, livello, categoria, esito)
    values (p_mgr, st, p_club, c.nome, (ci->>'livello')::int, ci->>'categoria', 'in corso');
  update public.candidature set stato = 'scartata' where manager_id = p_mgr and stato = 'attesa';
  perform public.lm_posta(p_mgr, '✍️', 'La società', 'Benvenuto! Ora alleni: ' || c.nome,
    p_come || ' ' || (ci->>'categoria') || ', girone ' || (ci->>'girone') || '. Obiettivo: ' || (o->>'testo') || '. Budget: '
    || replace(to_char(greatest(c.soldi, p_budget), 'FM999,999,999,999'), ',', '.') || ' €.', 'club', p_club);
end $$;

-- il manager lascia il club (che torna al computer)
create or replace function public.lm_lascia_club(p_mgr uuid, p_esito text) returns int
language plpgsql volatile security definer set search_path = public as $$
declare c public.club; ci jsonb;
begin
  select * into c from public.club where manager_id = p_mgr for update;
  if c.id is null then return null; end if;
  ci := public.lm_cat_info(c.id);
  update public.carriera set al = now(), esito = p_esito, posizione = (ci->>'posizione')::int
    where manager_id = p_mgr and club_id = c.id and al is null;
  update public.club set manager_id = null, fiducia = 60, ultimatum = 0 where id = c.id;
  delete from public.prepartita where club_id = c.id;
  if to_regclass('public.scambi') is not null then
    execute 'update public.scambi set stato = ''scaduto'', deciso = now() where stato = ''attesa'' and $1 in (da, a)' using c.id;
  end if;
  update public.manager set senza_club_dal = now() where id = p_mgr;
  return c.id;
end $$;

create or replace function public.lm_esonera(p_mgr uuid) returns void
language plpgsql volatile security definer set search_path = public as $$
declare cn text;
begin
  select nome into cn from public.club where manager_id = p_mgr;
  perform public.lm_lascia_club(p_mgr, 'esonerato');
  update public.manager set reputazione = greatest(0, reputazione - 60) where id = p_mgr;
  perform public.lm_posta(p_mgr, '❌', 'La società', 'Sei stato esonerato',
    coalesce(cn, 'Il club') || ' ha deciso di cambiare allenatore. Reputazione −60. Ora puoi candidarti a un club libero o aspettare un''offerta.', 'esonero');
end $$;

-- ---------- dopo ogni partita: reputazione, fiducia, ultimatum, esonero ----------
create or replace function public.lm_trg_carriera() returns trigger
language plpgsql security definer set search_path = public as $$
declare cid int; mid uuid; f int; s int; es text; c public.club; o jsonb; pos int; ult int; nf int;
begin
  if not (new.stato = 'finita' and old.stato is distinct from 'finita') or coalesce(new.amichevole, false) then return new; end if;
  foreach cid in array array[new.casa, new.trasferta] loop
    select * into c from public.club where id = cid;
    mid := c.manager_id;
    if mid is null then continue; end if;
    f := case when cid = new.casa then new.gol_casa else new.gol_trasferta end;
    s := case when cid = new.casa then new.gol_trasferta else new.gol_casa end;
    es := case when f > s then 'V' when f < s then 'P' else 'N' end;
    if new.coppa_id is not null and new.vince is not null and f = s then es := case when new.vince = cid then 'V' else 'P' end; end if;
    update public.manager set reputazione = greatest(0, reputazione + case es when 'V' then 6 when 'N' then 2 else -3 end),
      vinte = vinte + (es = 'V')::int, pari = pari + (es = 'N')::int, perse = perse + (es = 'P')::int where id = mid;
    if new.coppa_id is not null then continue; end if;      -- la fiducia si muove solo in campionato
    o := public.lm_obiettivo(cid);
    select * into c from public.club where id = cid;
    pos := (public.lm_cat_info(cid)->>'posizione')::int;
    nf := c.fiducia + case es when 'V' then 5 when 'N' then 1 else -6 end;
    if coalesce(new.giornata, 0) > 4 then
      if pos > (o->>'max')::int then nf := nf - least(4, pos - (o->>'max')::int); else nf := nf + 1; end if;
    end if;
    nf := greatest(0, least(100, nf));
    ult := c.ultimatum;
    update public.club set fiducia = nf where id = cid;
    if nf < 10 then perform public.lm_esonera(mid); continue; end if;
    if ult > 0 then
      ult := ult - 1;
      update public.club set ultimatum = ult where id = cid;
      if ult = 0 then
        if nf < 25 then perform public.lm_esonera(mid); continue;
        else perform public.lm_posta(mid, '🏛️', 'La società', 'Ultimatum superato', 'La squadra ha reagito: la società ti dà ancora fiducia.', 'fiducia'); end if;
      end if;
    elsif nf < 25 then
      update public.club set ultimatum = 3 where id = cid;
      perform public.lm_posta(mid, '⚠️', 'La società', 'ULTIMATUM: 3 partite per rimediare',
        'La fiducia è scesa al ' || nf || '%. Se dopo 3 partite di campionato è ancora sotto il 25% sarai esonerato.', 'ultimatum');
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists lm_carriera_partita on public.partite;
create trigger lm_carriera_partita after update of stato on public.partite for each row execute function public.lm_trg_carriera();

-- trofei: +80
create or replace function public.lm_trg_carriera_trofeo() returns trigger
language plpgsql security definer set search_path = public as $$
declare mid uuid;
begin
  if new.coppa = 'torneo' then return new; end if;
  select manager_id into mid from public.club where id = new.club_id;
  if mid is not null then
    update public.manager set reputazione = reputazione + 80, n_trofei = n_trofei + 1 where id = mid;
    perform public.lm_posta(mid, '🏆', 'Notizie', 'Hai vinto: ' || new.nome || '!', 'Reputazione +80.', 'trofeo');
  end if;
  return new;
end $$;
drop trigger if exists lm_carriera_trofeo on public.trofei;
create trigger lm_carriera_trofeo after insert on public.trofei for each row execute function public.lm_trg_carriera_trofeo();

-- fine stagione: obiettivo +40, promozione +120, retrocessione −100
create or replace function public.lm_trg_carriera_piazz() returns trigger
language plpgsql security definer set search_path = public as $$
declare c public.club; maxl int; d int := 0; v_esito text; txt text := ''; omax int;
begin
  select * into c from public.club where id = new.club_id;
  if c.manager_id is null then return new; end if;
  select max(livello) into maxl from public.categorie where paese = new.paese;
  omax := coalesce((c.obiettivo->>'max')::int, 10);
  if new.posizione <= omax then d := d + 40; txt := 'Obiettivo raggiunto (+40). '; else txt := 'Obiettivo mancato. '; end if;
  if new.posizione <= 2 and new.livello > 1 then d := d + 120; txt := txt || 'Promozione (+120)! '; v_esito := 'promosso';
  elsif new.posizione >= 11 and new.livello < maxl then d := d - 100; txt := txt || 'Retrocessione (−100). '; v_esito := 'retrocesso';
  else v_esito := 'salvo'; end if;
  if new.posizione = 1 then v_esito := 'campione'; end if;
  update public.manager set reputazione = greatest(0, reputazione + d), cambi_n = 0, cambi_stagione = null where id = c.manager_id;
  update public.carriera set posizione = new.posizione, esito = v_esito
    where manager_id = c.manager_id and club_id = c.id and stagione_id = new.stagione_id;
  perform public.lm_posta(c.manager_id, '📅', 'La società', 'Stagione finita: ' || new.posizione || '° posto', txt, 'stagione');
  return new;
end $$;
drop trigger if exists lm_carriera_piazz on public.piazzamenti;
create trigger lm_carriera_piazz after insert on public.piazzamenti for each row execute function public.lm_trg_carriera_piazz();

-- ---------- primo club: 1 di 3 ----------
create or replace function public.lm_club_iniziali() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager; cat public.categorie;
begin
  select * into m from public.manager where id = uid;
  if m.id is null then raise exception 'Crea prima il profilo'; end if;
  select * into cat from public.categorie where paese = m.paese order by livello desc limit 1;
  return (select jsonb_agg(x order by x->>'ord') from (
    select jsonb_build_object('id', k.id, 'nome', k.nome, 'citta', k.citta, 'colore1', k.colore1, 'colore2', k.colore2,
      'stemma_disegno', k.stemma_disegno, 'stemma_forma', k.stemma_forma, 'stadio', k.stadio_nome, 'posti', k.posti, 'tifosi', k.tifosi,
      'forza', round(public.lm_forza(k.id)), 'eta', (select round(avg(eta), 1) from public.giocatori where club_id = k.id),
      'budget', (array[4200000, 5000000, 6500000])[k.r], 'ord', k.r::text,
      'tipo', (array['Rosa forte, pochi soldi','Rosa nella media','Rosa debole, tanti soldi'])[k.r],
      'girone', (select numero from public.gironi where id = k.girone_id), 'categoria', cat.nome) x
    from (select z.*, row_number() over (order by public.lm_forza(z.id) desc) r from (
      select c.* from public.club c join public.gironi g on g.id = c.girone_id
      where g.categoria_id = cat.id and c.manager_id is null
      order by md5(c.id::text || uid::text) limit 3) z) k) q);
end $$;

create or replace function public.lm_scegli_iniziale(p_club int) returns void
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); L jsonb; x jsonb;
begin
  if exists (select 1 from public.carriera where manager_id = uid) then raise exception 'Il primo club l''hai già scelto: ora cerca tra i club liberi'; end if;
  L := public.lm_club_iniziali();
  select e into x from jsonb_array_elements(L) e where (e->>'id')::int = p_club;
  if x is null then raise exception 'Questo club non è più tra le tue scelte: ricarica'; end if;
  perform public.lm_prendi_club(uid, p_club, (x->>'budget')::bigint, 'Inizi la carriera in');
  update public.club set soldi = (x->>'budget')::bigint where id = p_club;
end $$;

-- ---------- offerte di lavoro (ogni giorno) ----------
create or replace function public.lm_offerte_lavoro_giorno() returns int
language plpgsql volatile security definer set search_path = public as $$
declare r record; lv int; ch float; sopra int; dist_t int; tgt int; n int := 0; st int := public.lm_stagione_attiva(); maxl int; o jsonb;
begin
  update public.offerte_lavoro set stato = 'scaduta' where stato = 'attesa' and scade < now();
  for r in select m.*, c.id cid, c.paese cpaese from public.manager m join public.club c on c.manager_id = m.id loop
    if r.cambi_stagione is not distinct from st and r.cambi_n >= 1 then continue; end if;
    if (select count(*) from public.offerte_lavoro where manager_id = r.id and stato = 'attesa') >= 2 then continue; end if;
    if coalesce((public.lm_cat_info(r.cid)->>'giocate')::int, 0) < 5 then continue; end if;
    lv := public.lm_rep_liv(r.reputazione);
    ch := case when (public.lm_cat_info(r.cid)->>'posizione')::int <= 3 then 0.18 when (public.lm_cat_info(r.cid)->>'posizione')::int <= 6 then 0.07 else 0.02 end + lv * 0.03;
    if random() > ch then continue; end if;
    sopra := 1 + floor(random() * least(2, 1 + lv / 2))::int;
    select max(livello) into maxl from public.categorie where paese = r.cpaese;
    dist_t := least(maxl - 1, public.lm_dist(r.cid) + sopra);
    if dist_t > public.lm_pat_dist(r.patentino) then
      if random() < 0.5 then perform public.lm_posta(r.id, '🎓', 'Agente', 'Un club più in alto ti voleva',
        'Ma con il patentino ' || public.lm_pat_nome(r.patentino) || ' non puoi allenare in quella categoria. Fai l''esame nella Carriera.', 'patentino'); end if;
      continue;
    end if;
    select c.id into tgt from public.club c join public.gironi g on g.id = c.girone_id join public.categorie ca on ca.id = g.categoria_id
      where ca.paese = r.cpaese and ca.livello = maxl - dist_t and c.manager_id is null
      order by random() limit 1;
    if tgt is null then continue; end if;
    o := public.lm_obiettivo_calc(tgt);
    insert into public.offerte_lavoro (manager_id, club_id, obiettivo, budget)
      values (r.id, tgt, o->>'testo', (round(5000000 * power(1.5, dist_t) * (0.8 + random() * 0.5) / 100000) * 100000)::bigint);
    perform public.lm_posta(r.id, '💼', 'Offerta di lavoro', (select nome from public.club where id = tgt) || ' ti vuole!',
      (public.lm_cat_info(tgt)->>'categoria') || ' · obiettivo: ' || (o->>'testo') || '. Vale 3 giorni: rispondi nella Carriera.', 'offerta', tgt);
    n := n + 1;
  end loop;
  return n;
end $$;

-- ---------- candidature (decise dalla sveglia) ----------
create or replace function public.lm_candidature_decidi() returns int
language plpgsql volatile security definer set search_path = public as $$
declare k record; best record; p float; n int := 0;
begin
  for k in select distinct club_id from public.candidature where stato = 'attesa' and decide <= now() loop
    select cd.*, m.reputazione, m.patentino into best from public.candidature cd join public.manager m on m.id = cd.manager_id
      where cd.club_id = k.club_id and cd.stato = 'attesa' and cd.decide <= now()
        and not exists (select 1 from public.club where manager_id = cd.manager_id)
      order by m.reputazione desc, cd.creato limit 1;
    if best.id is not null and (select manager_id from public.club where id = k.club_id) is null then
      p := case when public.lm_dist(k.club_id) = 0 then 1 else least(0.95, greatest(0.3, 0.55 + 0.1 * (public.lm_rep_liv(best.reputazione) - public.lm_req_rep(k.club_id)))) end;
      if random() < p then
        update public.candidature set stato = 'presa' where id = best.id;
        perform public.lm_prendi_club(best.manager_id, k.club_id, (round(3000000 * power(1.5, public.lm_dist(k.club_id)) / 100000) * 100000)::bigint, 'La società ha scelto te:');
        n := n + 1;
      end if;
    end if;
    -- tutti gli altri candidati a questo club
    for best in select cd.* from public.candidature cd where cd.club_id = k.club_id and cd.stato = 'attesa' and cd.decide <= now() loop
      update public.candidature set stato = 'scartata' where id = best.id;
      perform public.lm_posta(best.manager_id, '📨', 'Candidatura', (select nome from public.club where id = k.club_id) || ' ha scelto un altro allenatore',
        'La società ha preferito un altro allenatore. Prova con un altro club libero.', 'candidatura');
    end loop;
  end loop;
  return n;
end $$;

create or replace function public.lm_carriera_sveglia() returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.lm_candidature_decidi();
  update public.offerte_lavoro set stato = 'scaduta' where stato = 'attesa' and scade < now();
end $$;

-- ---------- RPC per il telefono ----------
create or replace function public.lm_mia_carriera() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager; c public.club; lv int; st int := public.lm_stagione_attiva(); o jsonb; ci jsonb; req text; dis boolean;
begin
  select * into m from public.manager where id = uid;
  if m.id is null then raise exception 'Crea prima il profilo'; end if;
  select * into c from public.club where manager_id = uid;
  if c.id is not null then o := public.lm_obiettivo(c.id); select * into c from public.club where id = c.id; ci := public.lm_cat_info(c.id); end if;
  lv := public.lm_rep_liv(m.reputazione);
  -- requisiti dell'esame
  req := case m.patentino when 0 then case when lv < 2 then 'Serve reputazione «Regionale»' end
                          when 1 then case when lv < 3 then 'Serve reputazione «Nazionale»'
                                           when (select count(distinct stagione_id) from public.carriera where manager_id = uid) < 2 then 'Servono 2 stagioni da allenatore' end
                          when 2 then case when lv < 4 then 'Serve reputazione «Continentale»' end
                          else 'Hai già il patentino più alto' end;
  if req is null and m.esame_il > now() - interval '24 hours' then req := 'Puoi riprovare l''esame dopo 24 ore'; end if;
  return jsonb_build_object(
    'nick', m.nick, 'reputazione', m.reputazione, 'liv', lv, 'liv_nome', public.lm_rep_nome(lv),
    'prossimo', case when lv < 5 then jsonb_build_object('nome', public.lm_rep_nome(lv + 1), 'soglia', public.lm_rep_soglia(lv + 1), 'da', public.lm_rep_soglia(lv)) end,
    'patentino', m.patentino, 'pat_nome', public.lm_pat_nome(m.patentino),
    'pat_fino', (select nome from public.categorie where paese = m.paese and livello = greatest(1, (select max(livello) from public.categorie where paese = m.paese) - public.lm_pat_dist(m.patentino))),
    'pat_prossimo', case when m.patentino < 3 then public.lm_pat_nome(m.patentino + 1) end,
    'esame_ok', req is null and m.patentino < 3, 'esame_req', req,
    'vinte', m.vinte, 'pari', m.pari, 'perse', m.perse, 'trofei', m.n_trofei,
    'senza_club', c.id is null, 'senza_dal', m.senza_club_dal, 'prima_volta', not exists (select 1 from public.carriera where manager_id = uid),
    'club', case when c.id is not null then jsonb_build_object('id', c.id, 'nome', c.nome, 'fiducia', c.fiducia, 'ultimatum', c.ultimatum,
      'obiettivo', o->>'testo', 'obiettivo_max', (o->>'max')::int, 'posizione', (ci->>'posizione')::int, 'categoria', ci->>'categoria', 'giocate', (ci->>'giocate')::int) end,
    'cambi_rimasti', case when m.cambi_stagione is not distinct from st then greatest(0, 1 - m.cambi_n) else 1 end,
    'storia', coalesce((select jsonb_agg(jsonb_build_object('stagione', (select numero from public.stagioni where id = k.stagione_id),
        'club', k.club_nome, 'categoria', k.categoria, 'posizione', k.posizione, 'esito', k.esito, 'dal', k.dal, 'al', k.al) order by k.dal desc, k.id desc)
      from public.carriera k where k.manager_id = uid), '[]'),
    'offerte', coalesce((select jsonb_agg(jsonb_build_object('id', ol.id, 'club_id', ol.club_id, 'nome', cl.nome, 'colore1', cl.colore1, 'colore2', cl.colore2,
        'stemma_disegno', cl.stemma_disegno, 'stemma_forma', cl.stemma_forma, 'obiettivo', ol.obiettivo, 'budget', ol.budget, 'scade', ol.scade,
        'categoria', public.lm_cat_info(ol.club_id)->>'categoria', 'forza', round(public.lm_forza(ol.club_id))) order by ol.creato desc)
      from public.offerte_lavoro ol join public.club cl on cl.id = ol.club_id where ol.manager_id = uid and ol.stato = 'attesa' and ol.scade > now()), '[]'),
    'candidature', coalesce((select jsonb_agg(jsonb_build_object('id', cd.id, 'club_id', cd.club_id, 'nome', cl.nome, 'decide', cd.decide) order by cd.creato)
      from public.candidature cd join public.club cl on cl.id = cd.club_id where cd.manager_id = uid and cd.stato = 'attesa'), '[]'),
    'posta_nuova', (select count(*) from public.posta where manager_id = uid and not letto));
end $$;

create or replace function public.lm_accetta_offerta(p_id bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); ol public.offerte_lavoro; m public.manager; st int := public.lm_stagione_attiva(); vecchio text;
begin
  select * into ol from public.offerte_lavoro where id = p_id and manager_id = uid for update;
  if ol.id is null or ol.stato <> 'attesa' or ol.scade < now() then raise exception 'Questa offerta non è più valida'; end if;
  select * into m from public.manager where id = uid for update;
  if m.cambi_stagione is not distinct from st and m.cambi_n >= 1 then raise exception 'Quest''anno hai già cambiato club una volta'; end if;
  if not public.lm_pat_ok(m.patentino, ol.club_id) then raise exception 'Ti serve un patentino più alto per questa categoria'; end if;
  if (select manager_id from public.club where id = ol.club_id) is not null then
    update public.offerte_lavoro set stato = 'scaduta' where id = p_id; raise exception 'Il club ha già preso un altro allenatore';
  end if;
  if exists (select 1 from public.partite p join public.club c on c.id in (p.casa, p.trasferta) where c.manager_id = uid and p.stato = 'in_corso') then
    raise exception 'Aspetta la fine della tua partita';
  end if;
  select nome into vecchio from public.club where manager_id = uid;
  perform public.lm_lascia_club(uid, 'lasciato');
  update public.manager set cambi_stagione = st, cambi_n = case when cambi_stagione is not distinct from st then cambi_n + 1 else 1 end where id = uid;
  perform public.lm_prendi_club(uid, ol.club_id, ol.budget, 'Hai accettato l''offerta.' || coalesce(' ' || vecchio || ' torna al computer.', '') || ' Ora sei in');
  update public.offerte_lavoro set stato = case when id = p_id then 'accettata' else 'rifiutata' end where manager_id = uid and stato = 'attesa';
end $$;

create or replace function public.lm_rifiuta_offerta(p_id bigint) returns void
language sql volatile security definer set search_path = public as $$
  update public.offerte_lavoro set stato = 'rifiutata' where id = p_id and manager_id = auth.uid() and stato = 'attesa' $$;

create or replace function public.lm_dimettiti() returns void
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); cn text;
begin
  select nome into cn from public.club where manager_id = uid;
  if cn is null then raise exception 'Non alleni nessun club'; end if;
  if exists (select 1 from public.partite p join public.club c on c.id in (p.casa, p.trasferta) where c.manager_id = uid and p.stato = 'in_corso') then
    raise exception 'Aspetta la fine della tua partita';
  end if;
  perform public.lm_lascia_club(uid, 'dimesso');
  update public.manager set reputazione = greatest(0, reputazione - 30) where id = uid;
  perform public.lm_posta(uid, '🚪', 'La società', 'Ti sei dimesso: ' || cn, 'Reputazione −30. Candidati a un club libero o aspetta un''offerta.', 'dimissioni');
end $$;

create or replace function public.lm_club_liberi() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager; lv int; maxl int;
begin
  select * into m from public.manager where id = uid;
  lv := public.lm_rep_liv(m.reputazione);
  select max(livello) into maxl from public.categorie where paese = m.paese;
  return coalesce((select jsonb_agg(x order by (x->>'dist')::int, x->>'nome') from (
    select jsonb_build_object('id', k.id, 'nome', k.nome, 'colore1', k.colore1, 'colore2', k.colore2, 'stemma_disegno', k.stemma_disegno, 'stemma_forma', k.stemma_forma,
      'categoria', ca.nome, 'dist', maxl - ca.livello, 'forza', round(public.lm_forza(k.id)),
      'req', greatest(0, maxl - ca.livello - 1), 'req_nome', public.lm_rep_nome(greatest(0, maxl - ca.livello - 1)),
      'pat_ok', (maxl - ca.livello) <= public.lm_pat_dist(m.patentino), 'rep_ok', lv >= greatest(0, maxl - ca.livello - 1),
      'candidato', exists (select 1 from public.candidature cd where cd.manager_id = uid and cd.club_id = k.id and cd.stato = 'attesa')) x
    from public.categorie ca
    cross join lateral (select c.* from public.club c join public.gironi g on g.id = c.girone_id
      where g.categoria_id = ca.id and c.manager_id is null order by md5(c.id::text || current_date::text || uid::text) limit 2) k
    where ca.paese = m.paese) q), '[]');
end $$;

create or replace function public.lm_candidati(p_club int) returns timestamptz
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager; d timestamptz;
begin
  select * into m from public.manager where id = uid;
  if exists (select 1 from public.club where manager_id = uid) then raise exception 'Alleni già un club: per cambiare aspetta un''offerta o dimettiti'; end if;
  if (select manager_id from public.club where id = p_club) is not null then raise exception 'Questo club ha già un manager'; end if;
  if not public.lm_pat_ok(m.patentino, p_club) then raise exception 'Ti serve un patentino più alto per questa categoria'; end if;
  if public.lm_rep_liv(m.reputazione) < public.lm_req_rep(p_club) then raise exception 'Ti serve reputazione «%»', public.lm_rep_nome(public.lm_req_rep(p_club)); end if;
  if exists (select 1 from public.candidature where manager_id = uid and club_id = p_club and stato = 'attesa') then raise exception 'Ti sei già candidato a questo club'; end if;
  if (select count(*) from public.candidature where manager_id = uid and stato = 'attesa') >= 3 then raise exception 'Massimo 3 candidature alla volta'; end if;
  d := now() + make_interval(hours => coalesce((public.lm_imp('candidature_ore'))::text::int, 24));
  insert into public.candidature (manager_id, club_id, decide) values (uid, p_club, d);
  return d;
end $$;

create or replace function public.lm_esame_domande() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c jsonb;
begin
  c := public.lm_mia_carriera();
  if not (c->>'esame_ok')::boolean then raise exception '%', coalesce(c->>'esame_req', 'Esame non disponibile'); end if;
  return (select jsonb_agg(jsonb_build_object('id', id, 'domanda', domanda, 'risposte', risposte)) from (select * from public.esami_domande order by random() limit 3) z);
end $$;

create or replace function public.lm_esame_rispondi(p_ids int[], p_risposte int[]) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); c jsonb; ok int := 0; i int; m public.manager;
begin
  c := public.lm_mia_carriera();
  if not (c->>'esame_ok')::boolean then raise exception '%', coalesce(c->>'esame_req', 'Esame non disponibile'); end if;
  if cardinality(p_ids) <> 3 or cardinality(p_risposte) <> 3 or (select count(distinct x) from unnest(p_ids) x) <> 3 then raise exception 'Risposte non valide'; end if;
  for i in 1..3 loop
    if exists (select 1 from public.esami_domande where id = p_ids[i] and giusta = p_risposte[i]) then ok := ok + 1; end if;
  end loop;
  if ok >= 2 then
    update public.manager set patentino = patentino + 1, esame_il = null where id = uid returning * into m;
    perform public.lm_posta(uid, '🎓', 'Federazione', 'Patentino ' || public.lm_pat_nome(m.patentino) || ' preso!',
      'Hai risposto bene a ' || ok || ' domande su 3. Ora puoi allenare in categorie più alte.', 'patentino');
    return jsonb_build_object('passato', true, 'giuste', ok, 'patentino', public.lm_pat_nome(m.patentino));
  end if;
  update public.manager set esame_il = now() where id = uid;
  return jsonb_build_object('passato', false, 'giuste', ok);
end $$;

create or replace function public.lm_mia_posta() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'quando', quando, 'icona', icona, 'mittente', mittente, 'titolo', titolo, 'testo', testo, 'tipo', tipo, 'letto', letto) order by id desc), '[]')
  from (select * from public.posta where manager_id = auth.uid() order by id desc limit 60) z $$;

create or replace function public.lm_posta_letta() returns void
language sql volatile security definer set search_path = public as $$
  update public.posta set letto = true where manager_id = auth.uid() and not letto $$;

-- admin: candidature più veloci per le prove
create or replace function public.lm_admin_imposta(p_chiave text, p_valore jsonb) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  if p_chiave not in ('iscrizioni', 'solo_tester', 'aste', 'chat', 'pagamenti', 'manutenzione', 'prova_ripeti', 'scambi', 'scambi_giorni', 'candidature_ore') then raise exception 'Impostazione sconosciuta'; end if;
  insert into public.impostazioni values (p_chiave, p_valore) on conflict (chiave) do update set valore = excluded.valore;
  perform public.lm_log('imposta', jsonb_build_object(p_chiave, p_valore));
end $$;

-- ---------- i manager che ci sono già: riga di storia per il club attuale ----------
insert into public.carriera (manager_id, stagione_id, club_id, club_nome, livello, categoria, dal, esito)
select c.manager_id, public.lm_stagione_attiva(), c.id, c.nome, (public.lm_cat_info(c.id)->>'livello')::int, public.lm_cat_info(c.id)->>'categoria', coalesce(c.arrivato_il, now()), 'in corso'
from public.club c where c.manager_id is not null and not exists (select 1 from public.carriera k where k.manager_id = c.manager_id);
update public.club c set obiettivo = public.lm_obiettivo_calc(c.id) || jsonb_build_object('stagione', public.lm_stagione_attiva())
where c.manager_id is not null and c.obiettivo is null;

-- ---------- chi può chiamare cosa ----------
do $$ declare f text; begin
  foreach f in array array['lm_stagione_attiva()', 'lm_dist(int)', 'lm_req_rep(int)', 'lm_pat_ok(int, int)', 'lm_posta(uuid, text, text, text, text, text, bigint)',
    'lm_obiettivo_calc(int)', 'lm_cat_info(int)', 'lm_obiettivo(int)', 'lm_prendi_club(uuid, int, bigint, text)', 'lm_lascia_club(uuid, text)',
    'lm_esonera(uuid)', 'lm_offerte_lavoro_giorno()', 'lm_candidature_decidi()', 'lm_carriera_sveglia()'] loop
    execute 'revoke all on function public.' || f || ' from public, anon, authenticated';
  end loop;
  foreach f in array array['lm_club_iniziali()', 'lm_scegli_iniziale(int)', 'lm_mia_carriera()', 'lm_accetta_offerta(bigint)', 'lm_rifiuta_offerta(bigint)',
    'lm_dimettiti()', 'lm_club_liberi()', 'lm_candidati(int)', 'lm_esame_domande()', 'lm_esame_rispondi(int[], int[])', 'lm_mia_posta()', 'lm_posta_letta()'] loop
    execute 'revoke all on function public.' || f || ' from public, anon';
    execute 'grant execute on function public.' || f || ' to authenticated';
  end loop;
end $$;

select cron.unschedule(jobid) from cron.job where jobname in ('lm-carriera', 'lm-offerte-lavoro');
select cron.schedule('lm-carriera', '*/10 * * * *', 'select public.lm_carriera_sveglia()');
select cron.schedule('lm-offerte-lavoro', '17 9 * * *', 'select public.lm_offerte_lavoro_giorno()');

select 'Carriera pronta' as esito;
