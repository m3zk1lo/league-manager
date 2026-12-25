-- =====================================================================
-- League Manager: La Scalata · Economia ×10 (scelta di Luca il 25/12)
-- Stipendi, valori dei giocatori, soldi dei club, sponsor, TV, premi delle
-- coppe, costi e manutenzione delle strutture, rilancio minimo delle aste:
-- tutto ×10, così l'equilibrio resta lo stesso con cifre più da calcio.
-- I biglietti restano veri (prezzo da 1 a 40 € e spettatori veri).
-- I soldi che ci sono si moltiplicano una volta sola, anche se lo riesegui.
-- =====================================================================

create table if not exists public.lm_versioni (nome text primary key, fatto timestamptz not null default now());
revoke all on public.lm_versioni from anon, authenticated;

do $$
begin
  if exists (select 1 from public.lm_versioni where nome = 'economia_x10') then
    raise notice 'Economia ×10 già fatta: non moltiplico di nuovo i soldi';
    return;
  end if;
  update public.club set soldi = soldi * 10;
  update public.giocatori set stipendio = stipendio * 10, valore = valore * 10;
  update public.movimenti set importo = importo * 10;
  update public.aste set prezzo = prezzo * 10, partenza = partenza * 10 where not chiusa;
  update public.rilanci set prezzo = prezzo * 10 where asta_id in (select id from public.aste where not chiusa);
  insert into public.lm_versioni (nome) values ('economia_x10');
end $$;

create or replace function public.lm_valore(g int, eta int) returns bigint
language sql immutable as $$
  select (round(200000 * exp((g - 30) * 0.085) *
    case when eta <= 21 then 1.3 when eta <= 26 then 1.15 when eta <= 29 then 1.0 when eta <= 32 then 0.7 else 0.45 end
    / 1000) * 1000)::bigint $$;

create or replace function public.lm_stipendio(g int) returns int
language sql immutable as $$ select (round(exp((g - 30) * 0.09) * 600 / 10) * 10)::int $$;

create or replace function public.lm_crea_club(p_nome text, p_colore1 text, p_colore2 text, p_disegno text,
  p_stadio text, p_star_a bigint, p_star_c bigint, p_star_d bigint) returns public.club
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager; cat public.categorie; cl public.club; costo int; n int;
  stars bigint[] := array[p_star_a, p_star_c, p_star_d];
begin
  select * into m from public.manager where id = uid for update;
  if m.id is null then raise exception 'Crea prima il profilo da manager'; end if;
  if exists (select 1 from public.club where manager_id = uid) then raise exception 'Hai già un club'; end if;
  p_nome := trim(p_nome); p_stadio := trim(p_stadio);
  if length(p_nome) < 3 or length(p_nome) > 22 then raise exception 'Il nome del club deve avere da 3 a 22 caratteri'; end if;
  if length(p_stadio) < 3 or length(p_stadio) > 30 then raise exception 'Il nome dello stadio deve avere da 3 a 30 caratteri'; end if;
  if p_colore1 !~ '^#[0-9a-fA-F]{6}$' or p_colore2 !~ '^#[0-9a-fA-F]{6}$' then raise exception 'Colori non validi'; end if;
  if p_disegno not in ('pieno','diviso','strisce','banda') then raise exception 'Disegno dello stemma non valido'; end if;
  if exists (select 1 from public.club where paese = m.paese and lower(nome) = lower(p_nome)) then raise exception 'Esiste già un club con questo nome'; end if;
  -- le 3 star devono essere offerte sue, una per ruolo
  select count(distinct o.slot), coalesce(sum(o.prezzo), 0) into n, costo
    from public.offerte_star o where o.manager_id = uid and o.giocatore_id = any(stars);
  if n <> 3 then raise exception 'Scegli un attaccante, un centrocampista e un difensore tra le offerte'; end if;
  if costo > m.talenti then raise exception 'Non hai abbastanza Talenti per queste star'; end if;
  -- un club CPU a caso dell'ultima categoria del paese
  select * into cat from public.categorie where paese = m.paese order by livello desc limit 1;
  select c.* into cl from public.club c join public.gironi g on g.id = c.girone_id
    where g.categoria_id = cat.id and c.manager_id is null
    order by random() limit 1 for update of c skip locked;
  if cl.id is null then raise exception 'Nessun posto libero: riprova tra poco'; end if;
  -- la vecchia rosa CPU lascia il posto a quella nuova
  delete from public.giocatori where club_id = cl.id;
  perform public.lm_crea_rosa(cl.id, m.paese, cat.livello, cat.gen_min, cat.gen_max,
    array['POR','POR','DC','DC','TD','TS','CDC','CC','CC','ES','ED','AS','AD','ATT','DC','CC','ATT']);
  update public.giocatori set club_id = cl.id, offerta_per = null where id = any(stars);
  delete from public.giocatori where offerta_per = uid;          -- le offerte non scelte spariscono
  delete from public.offerte_star where manager_id = uid;
  update public.manager set talenti = talenti - costo where id = uid;
  update public.club set nome = p_nome, colore1 = p_colore1, colore2 = p_colore2, stemma_forma = 'classico',
    stemma_disegno = p_disegno, stadio_nome = p_stadio, posti = 500, tifosi = 900, soldi = 5000000,
    manager_id = uid, arrivato_il = now()
    where id = cl.id returning * into cl;
  return cl;
end $$;

create or replace function public.lm_strutture_info() returns jsonb language sql immutable as $$
  select '{"stadio":{"nome":"Stadio","icona":"🏟️","cosa":"Più posti, più incassi","base":400000},
    "allen":{"nome":"Centro allenamento","icona":"🏋️","cosa":"Più progresso a ogni esercizio","base":250000},
    "medico":{"nome":"Centro medico","icona":"➕","cosa":"Infortuni più brevi, fiato più veloce","base":250000},
    "giov":{"nome":"Giovanili","icona":"🌱","cosa":"Il ragazzo della settimana arriva più forte","base":250000},
    "negozio":{"nome":"Negozio","icona":"🛍️","cosa":"Soldi in più a ogni partita in casa","base":200000},
    "park":{"nome":"Parcheggio","icona":"🅿️","cosa":"Più tifosi riescono a venire allo stadio","base":150000},
    "posti":[500,1000,2000,3500,5000,8000,12000,18000,25000,35000],
    "parcheggio":[600,1200,2400,4200,6000,9600,14400,21600,30000,42000],
    "ore":[1,3,6,12,24,36,48,72,96]}'::jsonb $$;

create or replace function public.lm_upkeep(c public.club) returns int
language sql immutable as $$ select (select sum(v::int * v::int * 1500) from jsonb_each_text(c.strutture) x(k, v))::int $$;

create or replace function public.lm_sponsor_info() returns jsonb language sql immutable as $$
  select '{"sicura":{"nome":"Sicura","firma":600000,"giornata":40000,"premi":"niente premi","talenti":0},
    "vincente":{"nome":"Vincente","firma":200000,"giornata":15000,"premi":"+30.000 € a vittoria, +500.000 € se sali","vittoria":30000,"promozione":500000,"talenti":0},
    "talenti":{"nome":"Talenti","firma":300000,"giornata":25000,"premi":"niente premi","talenti":5},
    "tv_sicura":{"nome":"Sicura","giornata":30000,"cosa":"ogni giornata, sempre"},
    "tv_presenza":{"nome":"Presenza","giornata":45000,"cosa":"ogni giornata, ma solo nei giorni in cui entri nel gioco"}}'::jsonb $$;

create or replace function public.lm_prossimo_prezzo(a public.aste) returns bigint
language sql immutable as $$ select case when a.n_rilanci = 0 then a.prezzo
  else greatest(a.prezzo + 10000, (ceil(a.prezzo * 1.05 / 1000) * 1000)::bigint) end $$;

create or replace function public.lm_coppa_incassi(p_partita bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare p public.partite; c public.coppe; cid int; k public.club; inc jsonb; finale boolean; vinto boolean; me public.manager;
begin
  select * into p from public.partite where id = p_partita;
  select * into c from public.coppe where id = p.coppa_id;
  finale := p.gruppo is null and p.turno = c.n_turni;
  foreach cid in array array[p.casa, p.trasferta] loop
    select * into k from public.club where id = cid for update;
    if k.manager_id is null then continue; end if;
    if cid = p.casa and not p.neutro then
      inc := public.lm_incasso(k, k.prezzo_coppe, true);
      perform public.lm_movimento(cid, 'Biglietti ' || c.nome || ' (' || (inc->>'spettatori') || ' spettatori)', (inc->>'biglietti')::bigint, p.id);
      if (inc->>'negozio')::int > 0 then perform public.lm_movimento(cid, 'Negozio', (inc->>'negozio')::bigint, p.id); end if;
    end if;
    vinto := (p.gruppo is not null and ((cid = p.casa and p.gol_casa > p.gol_trasferta) or (cid = p.trasferta and p.gol_trasferta > p.gol_casa)))
      or (p.gruppo is null and p.vince = cid);
    if vinto then perform public.lm_movimento(cid, c.nome || ': vittoria', 50000 * c.peso, p.id); end if;
    if p.gruppo is null then
      if finale and vinto then
        perform public.lm_movimento(cid, c.nome || ': coppa vinta!', 1000000 * c.peso, p.id);
        update public.manager set talenti = talenti + c.premio_talenti where id = k.manager_id;
      elsif finale then
        perform public.lm_movimento(cid, c.nome || ': finale', 400000 * c.peso, p.id);
      elsif vinto then
        perform public.lm_movimento(cid, c.nome || ': turno passato', 150000 * c.peso, p.id);
      end if;
    end if;
  end loop;
end $$;

revoke all on function public.lm_coppa_incassi(bigint) from public, anon, authenticated;

select 'Economia ×10 pronta' as esito,
  (select round(avg(stipendio)) from public.giocatori where club_id is not null) as stipendio_medio_a_giornata;
