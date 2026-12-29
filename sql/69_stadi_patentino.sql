-- Stadi veri, pubblico vero, big match e patentino senza esami
alter table public.club add column if not exists capienza int;

-- squadre italiane: capienza e pubblico di una partita normale
update public.club c set capienza = v.cap, tifosi = v.tif from (values
  ('Atalanta',24950,22500),('Bologna',36462,28000),('Cagliari',16416,15500),('Como 1907',13602,12000),
  ('Fiorentina',43147,18000),('Frosinone',16227,12000),('Genoa',33205,31000),('Inter',75817,72000),
  ('Juventus',41507,40500),('Lazio',70634,30000),('Lecce',31533,27000),('Milan',75817,72000),
  ('Monza',15039,10000),('Napoli',54726,50000),('Parma',22352,19000),('Roma',70634,62000),
  ('Sassuolo',21584,12000),('Torino',27958,19000),('Udinese',25144,21000),('Venezia',11150,10000),
  ('Arezzo',13128,4700),('Ascoli',20550,9700),('Avellino',11688,9700),('Benevento',16867,6400),
  ('Carrarese',5587,3800),('Catanzaro',14650,8700),('Cesena',23860,11500),('Cremonese',16003,9500),
  ('Empoli',19847,6800),('Virtus Entella',5535,2800),('Juve Stabia',7114,4200),('Mantova',11219,8000),
  ('Modena',21151,10700),('Padova',11671,7700),('Palermo',36365,28000),('Pisa',12508,10000),
  ('Sampdoria',33205,24000),('Südtirol',5500,3900),('Hellas Verona',39211,18000),('Vicenza',13173,10200),
  ('Juventus Next Gen',5827,700),('Union Brescia',23072,9100),('Trento',4200,1300),('Cittadella',7623,2400),
  ('AlbinoLeffe',1791,550),('Dolomiti Bellunesi',1766,750),('Lecco',4997,2800),('Arzignano Valchiampo',1340,700),
  ('Alcione Milano',3700,600),('Treviso',9435,2000),('Renate',2500,450),('Ospitaletto Franciacorta',9000,600),
  ('Lumezzane',4150,500),('Pro Vercelli',5526,1100),('Pergolettese',4100,750),('Novara',17875,1900),
  ('Desenzano',1100,600),('Folgore Caratese',3000,500),('Carpi',5510,1500),('Giana Erminio',3766,800),
  ('Atalanta U23',2180,800),('Spezia',12273,8800),('Ravenna',12020,4400),('Pescara',20476,8600),
  ('Reggiana',21584,9000),('Perugia',28000,5000),('Campobasso',8000,5000),('Guidonia Montecelio',2900,900),
  ('Livorno',19238,3800),('Latina',9310,1800),('Sambenedettese',13683,6300),('Forlì',3466,1500),
  ('Pianese',1500,500),('Pineto',1500,450),('Torres',7480,3000),('Grosseto',9909,1800),
  ('Vis Pesaro',4898,1900),('Vado',2000,800),('Ostiamare',1750,1000),('Gubbio',4939,1500),
  ('Inter U23',4500,900),('Catania',20881,17000),('Bari',58270,3000),('Salernitana',38500,11500),
  ('Casertana',6817,2500),('Potenza',5500,2900),('Foggia',14530,8200),('Sorrento',1600,500),
  ('Audace Cerignola',7453,1800),('Casarano',6200,2500),('Monopoli',4177,2800),('Cosenza',24479,2000),
  ('Crotone',11780,4000),('Altamura',3500,2000),('Scafatese',2000,1500),('Picerno',1600,900),
  ('Savoia',12500,4000),('Cavese',5200,2800),('Giugliano',6045,1200),('Barletta',8449,6900)
) v(nome, cap, tif) where c.paese = 'it' and c.nome = v.nome;

-- tutte le altre: la capienza salvata (se lo stadio è stato ampliato, si ricava dai tifosi)
update public.club set capienza = case when coalesce((strutture->>'stadio')::int, 1) = 1 then posti
  else greatest(posti, round(tifosi / 0.8)::int) end where capienza is null;

create or replace function public.lm_posti_stadio(c public.club, l int) returns int
language sql stable as $f$ select round(coalesce(c.capienza, c.posti, 500) * (1 + 0.05 * (l - 1)))::int $f$;
update public.club k set posti = public.lm_posti_stadio(k, coalesce((k.strutture->>'stadio')::int, 1));

-- big match: derby, avversaria tra le prime 4, o con il doppio dei tuoi tifosi
create or replace function public.lm_pubblico(c public.club, p_altra int) returns public.club
language plpgsql stable security definer set search_path = public as $f$
declare a public.club; big boolean := false;
begin
  select * into a from public.club where id = p_altra;
  if a.id is null then return c; end if;
  big := a.citta = c.citta or a.tifosi >= c.tifosi * 2;
  if not big and a.girone_id = c.girone_id then
    big := exists (select 1 from (select cl.club_id, cl.giocate, rank() over (order by cl.punti desc, cl.gol_fatti - cl.gol_subiti desc, cl.gol_fatti desc) pos
      from public.classifica cl where cl.girone_id = c.girone_id) k where k.club_id = a.id and k.pos <= 4 and k.giocate >= 5);
  end if;
  if big then c.tifosi := round(c.tifosi * 1.35); end if;
  return c;
end $f$;
revoke all on function public.lm_pubblico(public.club, int) from public, anon, authenticated;

-- funzioni già presenti, ritoccate
do $do$
declare r record; d text; n text;
begin
  for r in select p.oid, p.proname from pg_proc p join pg_namespace s on s.oid = p.pronamespace
    where s.nspname = 'public' and p.proname in ('lm_incasso','lm_migliora','lm_fine_lavori','lm_mio_club_info','lm_incassi','lm_sp_incassi','lm_coppa_incassi','lm_club_liberi','lm_offerte_lavoro_giorno') loop
    d := pg_get_functiondef(r.oid); n := d;
    n := replace(n, '(I->''posti''->>(public.lm_liv(c, ''stadio'') - 1))::int', 'public.lm_posti_stadio(c, public.lm_liv(c, ''stadio''))');
    n := replace(n, '(I->''posti''->>(l - 1))::int', 'public.lm_posti_stadio(c, l)');
    if r.proname = 'lm_migliora' and position('lm_posti_stadio(c, l - 1)' in n) = 0 then
      n := replace(n, 'costo := public.lm_str_costo(l);', 'costo := case when p_struttura = ''stadio'' then (public.lm_posti_stadio(c, l) - public.lm_posti_stadio(c, l - 1)) * 1000::bigint else public.lm_str_costo(l) end;');
    end if;
    if position('''capienza'', c.capienza' in n) = 0 then
      n := replace(n, '''tifosi'', c.tifosi,', '''tifosi'', c.tifosi, ''capienza'', c.capienza,');
    end if;
    n := replace(n, 'lm_incasso(c, c.prezzo_campionato, coppa)', 'lm_incasso(public.lm_pubblico(c, p.trasferta), c.prezzo_campionato, coppa)');
    n := replace(n, 'lm_incasso(k, k.prezzo_coppe, true)', 'lm_incasso(public.lm_pubblico(k, p.trasferta), k.prezzo_coppe, true)');
    n := replace(n, '(maxl - ca.livello) <= public.lm_pat_dist(m.patentino)', 'public.lm_pat_ok(m.patentino, k.id)');
    if position('lm_pat_ok(r.patentino, c.id)' in n) = 0 then
      n := replace(n, 'ca.livello = maxl - dist_t and c.manager_id is null', 'ca.livello = maxl - dist_t and c.manager_id is null and public.lm_pat_ok(r.patentino, c.id)');
    end if;
    n := replace(n, ' Fai l''''esame nella Carriera.', ' Cresci di reputazione per prenderlo.');
    if n <> d then execute n; end if;
  end loop;
end $do$;

-- patentino: C Serie C, B Serie B, A Serie A, Pro anche le squadre delle coppe europee
create or replace function public.lm_pat_dist(p int) returns int language sql immutable as $f$
  select (array[0,1,2,99])[p + 1] $f$;
create or replace function public.lm_pat_ok(p_pat int, p_club int) returns boolean
language sql stable security definer set search_path = public as $f$
  select case when exists (select 1 from public.ue_prima u where u.club_id = p_club) then p_pat >= 3
    else public.lm_dist(p_club) <= public.lm_pat_dist(p_pat) end $f$;

-- sale da solo con la reputazione e non si perde
create or replace function public.lm_trg_pat_auto() returns trigger
language plpgsql security definer set search_path = public as $f$
declare nuovo int := case when new.reputazione >= 900 then 3 when new.reputazione >= 400 then 2 when new.reputazione >= 150 then 1 else 0 end;
begin
  if nuovo > new.patentino then
    new.patentino := nuovo;
    perform public.lm_posta(new.id, '🎓', 'Federazione', 'Patentino ' || public.lm_pat_nome(nuovo) || ' preso!',
      'Te lo sei guadagnato con i risultati. Ora puoi allenare squadre più in alto.', 'patentino');
  end if;
  return new;
end $f$;
drop trigger if exists lm_pat_auto on public.manager;
create trigger lm_pat_auto before update of reputazione on public.manager for each row execute function public.lm_trg_pat_auto();
update public.manager set reputazione = reputazione;

drop function if exists public.lm_esame_domande();
drop function if exists public.lm_esame_rispondi(int[], int[]);

select 'Stadi veri e patentino pronti';
