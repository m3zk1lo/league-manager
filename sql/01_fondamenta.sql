-- =====================================================================
-- League Manager: La Scalata · Passo 1: le fondamenta
-- Mondo (paesi, categorie, gironi, club, giocatori), manager e club.
-- Sicurezza: i telefoni possono solo LEGGERE. Ogni modifica passa da
-- una funzione del server (security definer) che controlla le regole.
-- Si può rieseguire: non cancella dati già creati.
-- =====================================================================

-- ---------- Tabelle ----------
create table if not exists public.nazioni (
  code text primary key,
  nome text not null,
  bandiera text not null
);

create table if not exists public.paesi (
  code text primary key references public.nazioni(code),
  nome text not null,
  ordine int not null
);

create table if not exists public.categorie (
  id serial primary key,
  paese text not null references public.paesi(code),
  livello int not null,              -- 1 = la più alta
  nome text not null,
  n_gironi int not null,
  gen_min int not null,
  gen_max int not null,
  unique (paese, livello)
);

create table if not exists public.gironi (
  id serial primary key,
  categoria_id int not null references public.categorie(id),
  numero int not null,
  unique (categoria_id, numero)
);

create table if not exists public.stagioni (
  id serial primary key,
  numero int not null unique,
  inizio date not null,
  stato text not null default 'attiva'
);

create table if not exists public.manager (
  id uuid primary key references auth.users(id) on delete cascade,
  nick text not null,
  paese text not null references public.paesi(code),
  foto_url text,
  livello int not null default 1,
  esperienza int not null default 0,
  talenti int not null default 45 check (talenti >= 0),
  premio_giorno date,
  creato_il timestamptz not null default now()
);
create unique index if not exists manager_nick_uq on public.manager (lower(nick));

create table if not exists public.club (
  id serial primary key,
  girone_id int not null references public.gironi(id),
  paese text not null references public.paesi(code),
  nome text not null,
  citta text not null,
  colore1 text not null,
  colore2 text not null,
  stemma_forma text not null default 'classico',
  stemma_disegno text not null default 'diviso',
  stadio_nome text not null,
  posti int not null default 500,
  tifosi int not null default 900,
  soldi bigint not null default 0,
  manager_id uuid unique references public.manager(id) on delete set null,
  arrivato_il timestamptz,
  creato_il timestamptz not null default now()
);
create unique index if not exists club_nome_uq on public.club (paese, lower(nome));
create index if not exists club_girone_ix on public.club (girone_id);

create table if not exists public.giocatori (
  id bigserial primary key,
  club_id int references public.club(id) on delete cascade,
  offerta_per uuid references public.manager(id) on delete cascade,
  nome text not null,
  cognome text not null,
  nazione text not null references public.nazioni(code),
  eta int not null,
  ruolo text not null,
  gen int not null,
  stelle numeric(3,1) not null,
  qualita smallint[] not null check (array_length(qualita, 1) = 15),
  fiato smallint not null default 100,
  morale smallint not null default 3,
  valore bigint not null,
  stipendio int not null,              -- a giornata
  contratto_fino int not null,         -- numero di stagione
  star boolean not null default false,
  abilita jsonb not null default '{}'::jsonb,
  creato_il timestamptz not null default now()
);
create index if not exists giocatori_club_ix on public.giocatori (club_id);
create index if not exists giocatori_offerta_ix on public.giocatori (offerta_per);

create table if not exists public.offerte_star (
  manager_id uuid not null references public.manager(id) on delete cascade,
  slot text not null check (slot in ('A','C','D')),
  giocatore_id bigint not null references public.giocatori(id) on delete cascade,
  prezzo int not null,
  primary key (manager_id, giocatore_id)
);

create table if not exists public.classifica (
  club_id int primary key references public.club(id) on delete cascade,
  girone_id int not null references public.gironi(id),
  giocate int not null default 0,
  vinte int not null default 0,
  pari int not null default 0,
  perse int not null default 0,
  gol_fatti int not null default 0,
  gol_subiti int not null default 0,
  punti int not null default 0
);
create index if not exists classifica_girone_ix on public.classifica (girone_id);

-- ---------- Sicurezza: tutti leggono, nessuno scrive dal telefono ----------
do $$
declare t text;
begin
  foreach t in array array['nazioni','paesi','categorie','gironi','stagioni','manager','club','giocatori','classifica','offerte_star'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke insert, update, delete, truncate on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to anon, authenticated', t);
  end loop;
end $$;

drop policy if exists leggi on public.nazioni;    create policy leggi on public.nazioni    for select using (true);
drop policy if exists leggi on public.paesi;      create policy leggi on public.paesi      for select using (true);
drop policy if exists leggi on public.categorie;  create policy leggi on public.categorie  for select using (true);
drop policy if exists leggi on public.gironi;     create policy leggi on public.gironi     for select using (true);
drop policy if exists leggi on public.stagioni;   create policy leggi on public.stagioni   for select using (true);
drop policy if exists leggi on public.manager;    create policy leggi on public.manager    for select using (true);
drop policy if exists leggi on public.club;       create policy leggi on public.club       for select using (true);
drop policy if exists leggi on public.classifica; create policy leggi on public.classifica for select using (true);
-- i giocatori in offerta li vede solo chi li ha ricevuti
drop policy if exists leggi on public.giocatori;  create policy leggi on public.giocatori  for select using (offerta_per is null or offerta_per = auth.uid());
drop policy if exists leggi on public.offerte_star; create policy leggi on public.offerte_star for select using (manager_id = auth.uid());

-- ---------- Dati di base ----------
insert into public.nazioni (code, nome, bandiera) values
 ('it','Italia','🇮🇹'), ('en','Inghilterra','🏴󠁧󠁢󠁥󠁮󠁧󠁿'), ('es','Spagna','🇪🇸'),
 ('de','Germania','🇩🇪'), ('fr','Francia','🇫🇷'), ('br','Brasile','🇧🇷'), ('ar','Argentina','🇦🇷')
on conflict (code) do nothing;

insert into public.paesi (code, nome, ordine) values
 ('it','Italia',1), ('en','Inghilterra',2), ('es','Spagna',3), ('de','Germania',4), ('fr','Francia',5)
on conflict (code) do nothing;

insert into public.stagioni (numero, inizio) values (1, current_date) on conflict (numero) do nothing;

-- ---------- Funzioni di aiuto (solo per il server) ----------
create or replace function public.lm_rnd(a int, b int) returns int
language sql volatile as $$ select a + floor(random() * (b - a + 1))::int $$;

create or replace function public.lm_pick(arr text[]) returns text
language sql volatile as $$ select arr[1 + floor(random() * array_length(arr, 1))::int] $$;

create or replace function public.lm_nomi(naz text, out nomi text[], out cognomi text[])
language plpgsql immutable as $$
begin
  case naz
  when 'it' then
    nomi := array['Dario','Elio','Mirko','Tiziano','Sandro','Nevio','Leandro','Ottavio','Silvano','Ermes','Brando','Teo','Aldo','Cesco','Gino','Nico','Pietro','Raoul','Ivo','Ruben','Fabio','Marco','Luca','Matteo','Simone','Davide','Stefano','Alessio','Riccardo','Tommaso','Emanuele','Giacomo','Samuele','Edoardo','Filippo','Nicola','Valerio','Ettore','Lorenzo','Michele','Giulio','Renato','Bruno','Claudio','Enea','Ivano','Manuel','Diego'];
    cognomi := array['Marvelli','Torsani','Brenca','Galdino','Ferulli','Castrovi','Penzo','Lombrisi','Avanzi','Morleo','Quaranti','Selvetti','Dorati','Fiorese','Rizzaldo','Tessaro','Vianelli','Corradi','Sbarra','Lucchin','Brambati','Cerrone','Dalmasso','Esposti','Falcetti','Gandolfi','Lattuada','Mancosu','Nardelli','Orlandini','Pagliuca','Ravasi','Scarpelli','Tarantola','Uggeri','Vezzoli','Zampieri','Bellotti','Carrozza','Dellavalle','Ferrandi','Giraldi','Iacopini','Lorusso','Marzorati','Nocera','Osella','Pellizzari','Quadri','Rubino','Santangelo','Trevisan','Vaccaro','Zanella','Albanesi','Benassi','Cappellini','Donadoni','Fumagalli','Grossi','Lanzoni','Mazzola','Negrini','Piccinini','Rossetto','Saponara','Tomasi','Valentini','Zoppi','Bertolini','Casiraghi','Ferrario','Gualtieri','Moretti','Paganin','Rinaldi','Sartori','Testa','Venturi','Zanetti'];
  when 'en' then
    nomi := array['Jack','Oliver','Harry','George','Callum','Liam','Owen','Ryan','Connor','Lewis','Jamie','Kieran','Ben','Sam','Tom','Alfie','Reece','Dylan','Ethan','Mason'];
    cognomi := array['Ashworth','Whitby','Penrose','Hadley','Crowther','Lindley','Fairbairn','Holloway','Kershaw','Marsden','Pennock','Radcliffe','Sowerby','Thwaite','Wadsworth','Blakemore','Cartwright','Dunmore','Elswick','Fenwick','Garside','Hepworth','Ingham','Langley','Mottram','Oakes','Pilling','Rowbotham','Slater','Tolley'];
  when 'es' then
    nomi := array['Iker','Hugo','Álvaro','Pablo','Mateo','Dani','Sergio','Rubén','Adrián','Marcos','Jorge','Raúl','Óscar','Víctor','Íñigo','Unai','Aitor','Borja','Nacho','Gonzalo'];
    cognomi := array['Ortuño','Valcárcel','Lozano','Baena','Arrieta','Carrizo','Echevarría','Garrido','Lucena','Mendizábal','Olmedo','Peñalver','Quiroga','Roldán','Salcedo','Tejero','Urrutia','Villena','Zubiri','Aranda','Bermejo','Cifuentes','Doblado','Escudero','Fuentes','Gallardo','Herrero','Iglesias','Jurado','Manzano'];
  when 'de' then
    nomi := array['Lukas','Jonas','Felix','Moritz','Tim','Nico','Jan','Leon','Paul','Finn','Niklas','Tobias','Max','Erik','Fabian','Lars','Sven','Dominik','Florian','Marvin'];
    cognomi := array['Brandt','Kessler','Lorenz','Hartmann','Seidel','Vogt','Albrecht','Bauer','Dietz','Ebert','Fuchs','Graf','Haas','Jung','Kraus','Lindner','Maier','Neumann','Otto','Pohl','Ritter','Schulte','Thiel','Ulrich','Vetter','Winkler','Ziegler','Busch','Engel','Frank'];
  when 'fr' then
    nomi := array['Théo','Lucas','Hugo','Enzo','Noah','Jules','Louis','Gabriel','Arthur','Nathan','Maxime','Antoine','Romain','Clément','Bastien','Yanis','Kylian','Mathis','Quentin','Rémi'];
    cognomi := array['Morvan','Lesage','Duclos','Fauré','Vasseur','Garnier','Aubert','Barbier','Chevalier','Delorme','Esnault','Fontaine','Gautier','Hébert','Jacquet','Lambert','Marchal','Noël','Ollivier','Perrin','Renaud','Sauvage','Tessier','Vidal','Bouvier','Carré','Dumont','Ferrand','Guérin','Leclerc'];
  when 'br' then
    nomi := array['Thiago','Caio','Rafael','Lucas','Gabriel','Matheus','Vinícius','Felipe','Douglas','Wellington'];
    cognomi := array['Moreira','Lacerda','Ribas','Carvalho','Azevedo','Barbosa','Cardoso','Teixeira','Nogueira','Pinheiro'];
  else -- ar
    nomi := array['Mateo','Joaquín','Tomás','Facundo','Nicolás','Agustín','Franco','Lautaro','Ezequiel','Santiago'];
    cognomi := array['Ferreyra','Acosta','Godoy','Benítez','Coronel','Ledesma','Medina','Ojeda','Quiroga','Villalba'];
  end case;
end $$;

-- città e modo di comporre i nomi dei club
create or replace function public.lm_dati_paese(p text, out citta text[], out affissi text[], out prima boolean, out categorie text[], out nomi_stadio text[])
language plpgsql immutable as $$
begin
  case p
  when 'it' then
    prima := true;
    categorie := array['Serie A','Serie B','Serie C','Serie D','Eccellenza','Promozione','Prima Categoria'];
    affissi := array['Sporting','Real','Olympia','Atletico','Dinamo','Unione','Virtus','Polisportiva','Audace','Libertas','Fortitudo','Aurora','Folgore','Juvenes','Stella','Gioventù'];
    nomi_stadio := array['Stadio Comunale','Campo Sportivo','Stadio dei Pini','Stadio del Sole','Arena','Stadio della Vittoria','Campo dei Tigli','Stadio San Rocco'];
    citta := array['Chieri','Matera','Cremona','Pisa','Trento','Rimini','Foggia','Asti','Gubbio','Siena','Lucca','Viterbo','Ragusa','Alba','Varese','Como','Cesena','Carpi','Monza','Fano','Lodi','Treviso','Sora','Imola','Bari','Lecce','Udine','Parma','Napoli','Torino','Biella','Novara','Pavia','Mantova','Rovigo','Belluno','Feltre','Bassano','Schio','Thiene','Chioggia','Jesolo','Pordenone','Gorizia','Cividale','Bolzano','Merano','Rovereto','Arco','Sondrio','Lecco','Erba','Saronno','Legnano','Busto','Gallarate','Vigevano','Voghera','Crema','Chiari','Desenzano','Salò','Lonato','Rho','Abbiategrasso','Magenta','Vimercate','Cantù','Seregno','Lissone','Treviglio','Romano','Clusone','Lovere','Darfo','Breno','Savona','Albenga','Imperia','Sanremo','Ventimiglia','Chiavari','Rapallo','Sarzana','Pinerolo','Saluzzo','Fossano','Bra','Mondovì','Cuneo','Ivrea','Casale','Tortona','Novi','Acqui','Ovada','Valenza','Piacenza','Fidenza','Reggio','Sassuolo','Mirandola','Vignola','Correggio','Guastalla','Faenza','Lugo','Ravenna','Cervia','Riccione','Cattolica','Forlì','Comacchio','Cento','Ferrara','Argenta','Pesaro','Urbino','Senigallia','Jesi','Osimo','Fabriano','Macerata','Tolentino','Fermo','Civitanova','Recanati','Loreto','Arezzo','Cortona','Montevarchi','Prato','Pistoia','Empoli','Pontedera','Cascina','Viareggio','Massa','Carrara','Grosseto','Follonica','Piombino','Cecina','Volterra','Poggibonsi','Colle','Perugia','Foligno','Spoleto','Terni','Orvieto','Todi','Assisi','Rieti','Frosinone','Latina','Anzio','Velletri','Tivoli','Fiumicino','Civitavecchia','Formia','Gaeta','Fondi','Cassino','Teramo','Giulianova','Pescara','Chieti','Lanciano','Vasto','Avezzano','Sulmona','Isernia','Campobasso','Termoli','Caserta','Aversa','Nola','Sorrento','Salerno','Cava','Battipaglia','Eboli','Avellino','Ariano','Benevento','Andria','Barletta','Trani','Molfetta','Bitonto','Altamura','Gravina','Monopoli','Fasano','Ostuni','Brindisi','Taranto','Martina','Manduria','Gallipoli','Nardò','Galatina','Maglie','Casarano','Cerignola','Manfredonia','Potenza','Melfi','Policoro','Cosenza','Rende','Castrovillari','Crotone','Catanzaro','Lamezia','Vibo','Palmi','Locri','Messina','Milazzo','Patti','Taormina','Acireale','Paternò','Caltagirone','Modica','Vittoria','Siracusa','Noto','Gela','Licata','Agrigento','Sciacca','Marsala','Trapani','Alcamo','Termini','Cefalù','Enna','Sassari','Alghero','Olbia','Nuoro','Oristano','Iglesias','Carbonia','Tempio','Ozieri','Aosta','Châtillon','Domodossola','Verbania','Arona','Borgomanero','Vercelli','Trino','Este','Monselice','Cittadella','Montebelluna','Conegliano','Oderzo','Portogruaro','Mestre','Mira','Dolo','Adria','Lendinara'];
  when 'en' then
    prima := false;
    categorie := array['First Division','Second Division','Third Division','Fourth Division'];
    affissi := array['Athletic','Rovers','Wanderers','Albion','Borough','Rangers','Harriers','Town'];
    nomi_stadio := array['Park Lane','Meadow Road','Victoria Ground','Mill Field','Castle Park','The Green'];
    citta := array['Ashford','Banbury','Bicester','Bridport','Buxton','Chesham','Cirencester','Dorking','Evesham','Frome','Grantham','Hexham','Ilkley','Kendal','Ledbury','Malton','Newbury','Oakham','Penrith','Ripon','Saltash','Tadcaster','Uttoxeter','Wantage','Whitstable','Yeovil','Thirsk','Settle','Selby','Skipton','Beverley','Morpeth','Alnwick','Ludlow','Stroud','Tiverton'];
  when 'es' then
    prima := true;
    categorie := array['Primera','Segunda','Tercera','Cuarta'];
    affissi := array['Real','Atlético','Deportivo','Racing','Unión','Sporting','Juventud','Club'];
    nomi_stadio := array['Estadio Municipal','Campo de la Vega','Estadio del Río','Nuevo Estadio','Campo del Sol','Estadio La Ermita'];
    citta := array['Lugo','Zamora','Teruel','Ávila','Toledo','Soria','Cuenca','Segovia','Palencia','Huesca','Jaca','Calatayud','Alcañiz','Tudela','Estella','Haro','Ponferrada','Astorga','Benavente','Plasencia','Mérida','Zafra','Linares','Úbeda','Baeza','Antequera','Ronda','Écija','Lorca','Yecla','Jumilla','Alcoy','Elda','Gandía','Ontinyent','Manresa'];
  when 'de' then
    prima := true;
    categorie := array['Erste Liga','Zweite Liga','Dritte Liga','Vierte Liga'];
    affissi := array['SV','FC','TSV','SC','VfR','SpVgg','Eintracht','Union'];
    nomi_stadio := array['Waldstadion','Sportpark','Stadion am See','Talstadion','Rheinwiese','Sportfeld'];
    citta := array['Fulda','Trier','Zwickau','Celle','Goslar','Hameln','Wetzlar','Marburg','Gießen','Siegen','Lörrach','Konstanz','Ravensburg','Kempten','Landshut','Passau','Bamberg','Coburg','Hof','Plauen','Görlitz','Bautzen','Stendal','Husum','Flensburg','Wismar','Stralsund','Lüneburg','Cuxhaven','Emden','Lingen','Minden','Detmold','Soest','Meschede','Worms'];
  else -- fr
    prima := true;
    categorie := array['Première','Deuxième','Troisième','Quatrième'];
    affissi := array['AS','FC','US','Stade','Olympique','Racing','Sporting','Union'];
    nomi_stadio := array['Stade Municipal','Parc des Sports','Stade du Moulin','Stade des Peupliers','Stade de la Plaine','Stade du Lac'];
    citta := array['Rodez','Laval','Sedan','Niort','Annecy','Dax','Mâcon','Vichy','Millau','Cahors','Périgueux','Saintes','Cognac','Vannes','Quimper','Lannion','Fougères','Vitré','Alençon','Dieppe','Fécamp','Calais','Arras','Épinal','Colmar','Haguenau','Thionville','Verdun','Chaumont','Auxerre','Nevers','Moulins','Aurillac','Albi','Agen','Bayonne'];
  end case;
end $$;

-- GEN calcolato dalle 15 qualità secondo il ruolo
create or replace function public.lm_gruppo(r text) returns text
language sql immutable as $$
  select case when r = 'POR' then 'POR' when r in ('DC','TD','TS') then 'DIF'
              when r in ('CDC','CC','COC','ED','ES') then 'CEN' else 'ATT' end $$;

create or replace function public.lm_gen(r text, q smallint[]) returns int
language plpgsql immutable as $$
declare w numeric[]; s numeric := 0; t numeric := 0; i int;
begin
  w := case public.lm_gruppo(r) when 'POR' then array[3,1,2] when 'DIF' then array[3,1,1.5]
       when 'CEN' then array[1.2,2.5,1.5] else array[0.6,3,1.6] end;
  for i in 1..15 loop s := s + q[i] * w[(i - 1) / 5 + 1]; t := t + w[(i - 1) / 5 + 1]; end loop;
  return round(s / t);
end $$;

create or replace function public.lm_stelle(g int) returns numeric
language sql immutable as $$ select greatest(0.5, round(((g - 25) / 13.0) * 2) / 2) $$;

create or replace function public.lm_valore(g int, eta int) returns bigint
language sql immutable as $$
  select (round(20000 * exp((g - 30) * 0.085) *
    case when eta <= 21 then 1.3 when eta <= 26 then 1.15 when eta <= 29 then 1.0 when eta <= 32 then 0.7 else 0.45 end
    / 1000) * 1000)::bigint $$;

create or replace function public.lm_stipendio(g int) returns int
language sql immutable as $$ select (round(exp((g - 30) * 0.09) * 60 / 10) * 10)::int $$;

-- crea un giocatore (per un club o come offerta per un manager)
create or replace function public.lm_crea_giocatore(p_club int, p_naz text, p_ruolo text, p_gmin int, p_gmax int,
  p_star boolean default false, p_offerta uuid default null) returns bigint
language plpgsql volatile as $$
declare n record; target int; q smallint[] := '{}'; off int[]; i int; g int; eta int; id_ bigint; stag int;
begin
  select * into n from public.lm_nomi(p_naz);
  target := public.lm_rnd(p_gmin, p_gmax);
  off := case public.lm_gruppo(p_ruolo) when 'POR' then array[8,-4,2] when 'DIF' then array[8,-4,-1]
         when 'CEN' then array[-2,5,-1] else array[-6,8,0] end;
  for i in 1..15 loop
    q := q || least(99, greatest(10, target + off[(i - 1) / 5 + 1] + public.lm_rnd(-6, 6)))::smallint;
  end loop;
  g := public.lm_gen(p_ruolo, q);
  eta := public.lm_rnd(18, 34);
  select coalesce(max(numero), 1) into stag from public.stagioni;
  insert into public.giocatori (club_id, offerta_per, nome, cognome, nazione, eta, ruolo, gen, stelle, qualita,
    valore, stipendio, contratto_fino, star)
  values (p_club, p_offerta, public.lm_pick(n.nomi), public.lm_pick(n.cognomi), p_naz, eta, p_ruolo, g,
    public.lm_stelle(g), q, public.lm_valore(g, eta), public.lm_stipendio(g), stag + public.lm_rnd(1, 4), p_star)
  returning id into id_;
  return id_;
end $$;

-- nazione di un giocatore nuovo: quasi sempre del paese, qualche straniero salendo
create or replace function public.lm_naz_giocatore(p_paese text, p_livello int) returns text
language plpgsql volatile as $$
declare quota numeric := case p_livello when 1 then 0.3 when 2 then 0.2 when 3 then 0.12 else 0.05 end;
begin
  if random() < quota then
    return public.lm_pick(array_remove(array['it','en','es','de','fr','br','ar'], p_paese));
  end if;
  return p_paese;
end $$;

-- la rosa di un club CPU (18 giocatori)
create or replace function public.lm_crea_rosa(p_club int, p_paese text, p_livello int, p_gmin int, p_gmax int, p_ruoli text[] default null)
returns void language plpgsql volatile as $$
declare r text;
begin
  foreach r in array coalesce(p_ruoli, array['POR','POR','DC','DC','DC','TD','TS','CDC','CC','CC','COC','ES','ED','AS','AD','ATT','ATT','CC']) loop
    perform public.lm_crea_giocatore(p_club, public.lm_naz_giocatore(p_paese, p_livello), r, p_gmin, p_gmax);
  end loop;
end $$;

-- ---------- Generazione del mondo, un paese alla volta ----------
-- Italia: 7 categorie con 1, 2, 4, 8, 16, 32, 64 gironi da 14 (salgono 2, scendono 4)
-- Altri paesi: 4 categorie con 1, 2, 4, 8 gironi
create or replace function public.lm_genera_paese(p text) returns text
language plpgsql volatile security definer set search_path = public as $$
declare d record; liv int; cat_id int; gir_id int; k int; j int; club_id_ int; nome_ text; citta_ text;
  usati text[] := '{}'; gr int[]; gmin int; gmax int; tifosi_ int[] := array[40000,20000,9000,4000,2200,1400,900];
  posti_ int[] := array[30000,15000,6000,3000,1500,1000,500]; cols text[][] := array[
   ['#1f3f9e','#f8fafc'],['#b91c1c','#f8fafc'],['#15803d','#f8fafc'],['#7c3aed','#facc15'],['#f97316','#1e3a8a'],
   ['#0ea5e9','#f8fafc'],['#facc15','#1f2937'],['#111827','#f8fafc'],['#be185d','#f8fafc'],['#14b8a6','#111827'],
   ['#7f1d1d','#facc15'],['#1e3a8a','#facc15']]; c int; tent int; n_club int := 0;
  vietati text[] := array['Pro Vercelli','Real Vicenza','Virtus Entella','Virtus Verona','Virtus Francavilla',
   'Unione Venezia','Sporting Lisbona','Real Sociedad','Racing Club','Union Berlin','Stade Rennes','Racing Strasbourg'];
begin
  if exists (select 1 from public.categorie where paese = p) then
    return 'Il paese ' || p || ' è già stato creato: non faccio niente.';
  end if;
  select * into d from public.lm_dati_paese(p);
  for liv in 1..array_length(d.categorie, 1) loop
    gr := case liv when 1 then array[68,84] when 2 then array[60,74] when 3 then array[52,68] when 4 then array[46,60]
          when 5 then array[40,55] when 6 then array[35,50] else array[30,45] end;
    gmin := gr[1]; gmax := gr[2];
    insert into public.categorie (paese, livello, nome, n_gironi, gen_min, gen_max)
      values (p, liv, d.categorie[liv], power(2, liv - 1)::int, gmin, gmax) returning id into cat_id;
    for k in 1..power(2, liv - 1)::int loop
      insert into public.gironi (categoria_id, numero) values (cat_id, k) returning id into gir_id;
      for j in 1..14 loop
        tent := 0;
        loop
          citta_ := public.lm_pick(d.citta);
          nome_ := case when d.prima then public.lm_pick(d.affissi) || ' ' || citta_ else citta_ || ' ' || public.lm_pick(d.affissi) end;
          exit when not (nome_ = any(usati)) and not (nome_ = any(vietati));
          tent := tent + 1;
          if tent > 500 then raise exception 'Nomi dei club finiti per %', p; end if;
        end loop;
        usati := usati || nome_;
        c := public.lm_rnd(1, array_length(cols, 1));
        insert into public.club (girone_id, paese, nome, citta, colore1, colore2, stemma_disegno, stadio_nome, posti, tifosi)
          values (gir_id, p, nome_, citta_, cols[c][1], cols[c][2], public.lm_pick(array['pieno','diviso','strisce','banda']),
                  public.lm_pick(d.nomi_stadio) || ' ' || citta_, posti_[least(liv, 7)],
                  (tifosi_[least(liv, 7)] * (0.7 + random() * 0.6))::int)
          returning id into club_id_;
        insert into public.classifica (club_id, girone_id) values (club_id_, gir_id);
        perform public.lm_crea_rosa(club_id_, p, liv, gmin, gmax);
        n_club := n_club + 1;
      end loop;
    end loop;
  end loop;
  return 'Creato ' || p || ': ' || n_club || ' club.';
end $$;

-- ---------- Funzioni che i telefoni possono chiamare ----------

-- 1) crea il profilo del manager
create or replace function public.lm_crea_manager(p_nick text, p_paese text) returns public.manager
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager;
begin
  if uid is null then raise exception 'Devi accedere prima'; end if;
  if exists (select 1 from public.manager where id = uid) then raise exception 'Hai già un profilo da manager'; end if;
  p_nick := trim(p_nick);
  if p_nick !~ '^[A-Za-z0-9_.À-ÿ ]{3,16}$' then raise exception 'Il nome deve avere da 3 a 16 lettere o numeri'; end if;
  if exists (select 1 from public.manager where lower(nick) = lower(p_nick)) then raise exception 'Questo nome è già usato'; end if;
  if not exists (select 1 from public.categorie where paese = p_paese) then raise exception 'Paese non disponibile'; end if;
  insert into public.manager (id, nick, paese) values (uid, p_nick, p_paese) returning * into m;
  return m;
end $$;

-- 2) le 3 offerte per ogni star (attaccante, centrocampista, difensore), create una volta sola
create or replace function public.lm_offerte_star() returns table (slot text, giocatore_id bigint, prezzo int)
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager; cat public.categorie; s text; i int; t int; gid bigint; ruoli text[];
  top_ int; p int;
begin
  select * into m from public.manager where id = uid;
  if m.id is null then raise exception 'Crea prima il profilo da manager'; end if;
  if exists (select 1 from public.club where manager_id = uid) then raise exception 'Hai già un club'; end if;
  if not exists (select 1 from public.offerte_star o where o.manager_id = uid) then
    select * into cat from public.categorie where paese = m.paese order by livello desc limit 1;
    top_ := cat.gen_max;
    foreach s in array array['A','C','D'] loop
      ruoli := case s when 'A' then array['ATT','AS','AD'] when 'C' then array['CC','COC','CDC'] else array['DC','TD','TS'] end;
      for i in 1..3 loop
        p := case i when 1 then 10 when 2 then 15 else 20 end;
        for t in 1..20 loop    -- le star restano dentro il limite di stelle della categoria
          gid := public.lm_crea_giocatore(null, m.paese, ruoli[i], top_ - 3 + i * 2, top_ - 1 + i * 2, true, uid);
          exit when (select stelle from public.giocatori where id = gid) <= public.lm_stelle(top_ + 5);
          delete from public.giocatori where id = gid;
        end loop;
        insert into public.offerte_star (manager_id, slot, giocatore_id, prezzo) values (uid, s, gid, p);
      end loop;
    end loop;
  end if;
  return query select o.slot, o.giocatore_id, o.prezzo from public.offerte_star o where o.manager_id = uid order by o.slot, o.prezzo;
end $$;

-- 3) crea il club: prende il posto di una squadra CPU dell'ultima categoria ed eredita punti e partite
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
    stemma_disegno = p_disegno, stadio_nome = p_stadio, posti = 500, tifosi = 900, soldi = 500000,
    manager_id = uid, arrivato_il = now()
    where id = cl.id returning * into cl;
  return cl;
end $$;

-- 4) il Talento dell'accesso giornaliero (una volta al giorno, ora italiana)
create or replace function public.lm_premio_giorno() returns int
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); oggi date := (now() at time zone 'Europe/Rome')::date; t int;
begin
  update public.manager set talenti = talenti + 1, premio_giorno = oggi
    where id = uid and (premio_giorno is null or premio_giorno < oggi) returning talenti into t;
  if t is null then raise exception 'Premio di oggi già preso'; end if;
  return t;
end $$;

-- chi può chiamare cosa
revoke all on function public.lm_genera_paese(text) from public, anon, authenticated;
revoke all on function public.lm_crea_giocatore(int, text, text, int, int, boolean, uuid) from public, anon, authenticated;
revoke all on function public.lm_crea_rosa(int, text, int, int, int, text[]) from public, anon, authenticated;
revoke all on function public.lm_naz_giocatore(text, int) from public, anon, authenticated;
revoke all on function public.lm_crea_manager(text, text) from public, anon;
revoke all on function public.lm_offerte_star() from public, anon;
revoke all on function public.lm_crea_club(text, text, text, text, text, bigint, bigint, bigint) from public, anon;
revoke all on function public.lm_premio_giorno() from public, anon;
grant execute on function public.lm_crea_manager(text, text) to authenticated;
grant execute on function public.lm_offerte_star() to authenticated;
grant execute on function public.lm_crea_club(text, text, text, text, text, bigint, bigint, bigint) to authenticated;
grant execute on function public.lm_premio_giorno() to authenticated;

select 'Fondamenta pronte. Ora genera il mondo.' as esito;
