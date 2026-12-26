#!/usr/bin/env python3
# Genera sql/33_mondo_vero.sql dalle rose in dati/rose/<lega>/*.csv
import csv, glob, hashlib, math, os, json
R = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(R + '/../..')

LEGHE = [  # cartella, paese, livello, nome categoria
  ('ita1', 'it', 1, 'Serie A'),
  ('ita2', 'it', 2, 'Serie B'),
]

# club: colore1, colore2, città, stadio, posti
CLUB = {
 'Atalanta': ('#1e71b8','#111111','Bergamo','Gewiss Stadium',24950),
 'Bologna': ('#a21c26','#1a2f48','Bologna',"Renato Dall'Ara",36462),
 'Cagliari': ('#a51d36','#002350','Cagliari','Unipol Domus',16416),
 'Como 1907': ('#003a70','#ffffff','Como','Giuseppe Sinigaglia',13602),
 'Fiorentina': ('#482e92','#ffffff','Firenze','Artemio Franchi',43147),
 'Frosinone': ('#ffd200','#0047ab','Frosinone','Benito Stirpe',16227),
 'Genoa': ('#a51d36','#002350','Genova','Luigi Ferraris',33205),
 'Inter': ('#0068a8','#111111','Milano','San Siro',75817),
 'Juventus': ('#ffffff','#111111','Torino','Allianz Stadium',41507),
 'Lazio': ('#87d8f7','#ffffff','Roma','Olimpico',70634),
 'Lecce': ('#ffd700','#d71920','Lecce','Via del Mare',31533),
 'Milan': ('#fb090b','#111111','Milano','San Siro',75817),
 'Monza': ('#e30613','#ffffff','Monza','U-Power Stadium',15039),
 'Napoli': ('#12a0d7','#ffffff','Napoli','Diego Armando Maradona',54726),
 'Parma': ('#ffd200','#1b3d8f','Parma','Ennio Tardini',22352),
 'Roma': ('#8e1f2f','#f0bc42','Roma','Olimpico',70634),
 'Sassuolo': ('#00a752','#111111','Sassuolo','Mapei Stadium',21584),
 'Torino': ('#8a1e03','#ffffff','Torino','Olimpico Grande Torino',27958),
 'Udinese': ('#111111','#ffffff','Udine','Bluenergy Stadium',25144),
 'Venezia': ('#f37021','#111111','Venezia','Pier Luigi Penzo',11150),
 'Arezzo': ('#8b0000','#ffffff','Arezzo','Città di Arezzo',13128),
 'Ascoli': ('#111111','#ffffff','Ascoli Piceno','Cino e Lillo Del Duca',20550),
 'Avellino': ('#00843d','#ffffff','Avellino','Partenio-Adriano Lombardi',11688),
 'Benevento': ('#ffd700','#d71920','Benevento','Ciro Vigorito',16867),
 'Carrarese': ('#ffd700','#0047ab','Carrara','Comunale dei Marmi',5587),
 'Catanzaro': ('#ffd700','#d71920','Catanzaro','Nicola Ceravolo',14650),
 'Cesena': ('#111111','#ffffff','Cesena','Orogel Stadium - Dino Manuzzi',23860),
 'Cremonese': ('#d71920','#9e9e9e','Cremona','Giovanni Zini',16003),
 'Empoli': ('#0047ab','#ffffff','Empoli','Carlo Castellani',19847),
 'Virtus Entella': ('#87ceeb','#ffffff','Chiavari','Enrico Sannazzari',5535),
 'Juve Stabia': ('#ffd700','#0047ab','Castellammare di Stabia','Romeo Menti',7114),
 'Mantova': ('#d71920','#ffffff','Mantova','Danilo Martelli',11219),
 'Modena': ('#ffd700','#0047ab','Modena','Alberto Braglia',21151),
 'Padova': ('#ffffff','#d71920','Padova','Euganeo',11671),
 'Palermo': ('#f4a7c0','#111111','Palermo','Renzo Barbera',36365),
 'Pisa': ('#003a70','#111111','Pisa','Cetilar Arena',12508),
 'Sampdoria': ('#0047ab','#ffffff','Genova','Luigi Ferraris',33205),
 'Südtirol': ('#d71920','#ffffff','Bolzano','Druso',5500),
 'Hellas Verona': ('#ffd700','#003a70','Verona','Marcantonio Bentegodi',39211),
 'Vicenza': ('#d71920','#ffffff','Vicenza','Romeo Menti',13173),
}

# nazionalità: codice FIFA -> (codice nel gioco, nome, bandiera ISO2)
NAZ = {
 'NZL':('nz','Nuova Zelanda','NZ'),
 'COM':('km','Comore','KM'),'ERI':('er','Eritrea','ER'),'EST':('ee','Estonia','EE'),'GNQ':('gq','Guinea Equatoriale','GQ'),'MAD':('mg','Madagascar','MG'),'MLT':('mt','Malta','MT'),
 'SEY':('sc','Seychelles','SC'),'ETH':('et','Etiopia','ET'),'LVA':('lv','Lettonia','LV'),
 'ITA':('it','Italia','IT'),'ENG':('en','Inghilterra','ENG'),'ESP':('es','Spagna','ES'),'GER':('de','Germania','DE'),
 'FRA':('fr','Francia','FR'),'BRA':('br','Brasile','BR'),'ARG':('ar','Argentina','AR'),
 'POR':('pt','Portogallo','PT'),'NED':('nl','Paesi Bassi','NL'),'CRO':('hr','Croazia','HR'),'BEL':('be','Belgio','BE'),
 'SUI':('ch','Svizzera','CH'),'SRB':('rs','Serbia','RS'),'POL':('pl','Polonia','PL'),'CIV':('ci',"Costa d'Avorio",'CI'),
 'DEN':('dk','Danimarca','DK'),'SWE':('se','Svezia','SE'),'MAR':('ma','Marocco','MA'),'ROU':('ro','Romania','RO'),
 'ALB':('al','Albania','AL'),'SEN':('sn','Senegal','SN'),'GHA':('gh','Ghana','GH'),'SVN':('si','Slovenia','SI'),
 'SCO':('sco','Scozia','SCO'),'NOR':('no','Norvegia','NO'),'ALG':('dz','Algeria','DZ'),'COL':('co','Colombia','CO'),
 'AUT':('at','Austria','AT'),'USA':('us','Stati Uniti','US'),'NGA':('ng','Nigeria','NG'),'TUR':('tr','Turchia','TR'),
 'MNE':('me','Montenegro','ME'),'KOS':('xk','Kosovo','XK'),'BUL':('bg','Bulgaria','BG'),'BIH':('ba','Bosnia ed Erzegovina','BA'),
 'GRE':('gr','Grecia','GR'),'URU':('uy','Uruguay','UY'),'SVK':('sk','Slovacchia','SK'),'ISL':('is','Islanda','IS'),
 'GNB':('gw','Guinea-Bissau','GW'),'GEO':('ge','Georgia','GE'),'GAM':('gm','Gambia','GM'),'FIN':('fi','Finlandia','FI'),
 'COD':('cd','RD Congo','CD'),'CMR':('cm','Camerun','CM'),'MLI':('ml','Mali','ML'),'LTU':('lt','Lituania','LT'),
 'IRL':('ie','Irlanda','IE'),'ECU':('ec','Ecuador','EC'),'CZE':('cz','Repubblica Ceca','CZ'),'BFA':('bf','Burkina Faso','BF'),
 'AUS':('au','Australia','AU'),'UKR':('ua','Ucraina','UA'),'TUN':('tn','Tunisia','TN'),'TOG':('tg','Togo','TG'),
 'SUR':('sr','Suriname','SR'),'MKD':('mk','Macedonia del Nord','MK'),'MDA':('md','Moldavia','MD'),'LUX':('lu','Lussemburgo','LU'),
 'GUI':('gn','Guinea','GN'),'CUB':('cu','Cuba','CU'),'CPV':('cv','Capo Verde','CV'),'CAN':('ca','Canada','CA'),
 'ANG':('ao','Angola','AO'),'ZAM':('zm','Zambia','ZM'),'TRI':('tt','Trinidad e Tobago','TT'),'SMR':('sm','San Marino','SM'),
 'RUS':('ru','Russia','RU'),'NIG':('ne','Niger','NE'),'MTN':('mr','Mauritania','MR'),'MEX':('mx','Messico','MX'),
 'LAT':('lv','Lettonia','LV'),'JPN':('jp','Giappone','JP'),'ISR':('il','Israele','IL'),'IRN':('ir','Iran','IR'),
 'IDN':('id','Indonesia','ID'),'GAB':('ga','Gabon','GA'),'FRO':('fo','Isole Fær Øer','FO'),'EQG':('gq','Guinea Equatoriale','GQ'),
 'EGY':('eg','Egitto','EG'),'DOM':('do','Rep. Dominicana','DO'),'CYP':('cy','Cipro','CY'),'CHI':('cl','Cile','CL'),
 'CGO':('cg','Congo','CG'),'BEN':('bj','Benin','BJ'),'AZE':('az','Azerbaigian','AZ'),'ARM':('am','Armenia','AM'),
 'WAL':('wal','Galles','WAL'),'NIR':('nir','Irlanda del Nord','NIR'),'PAR':('py','Paraguay','PY'),'VEN':('ve','Venezuela','VE'),
 'PER':('pe','Perù','PE'),'KOR':('kr','Corea del Sud','KR'),'HUN':('hu','Ungheria','HU'),'JAM':('jm','Giamaica','JM'),
}
def bandiera(iso):
    if iso == 'ENG': return '🏴\U000e0067\U000e0062\U000e0065\U000e006e\U000e0067\U000e007f'
    if iso == 'SCO': return '🏴\U000e0067\U000e0062\U000e0073\U000e0063\U000e0074\U000e007f'
    if iso == 'WAL': return '🏴\U000e0067\U000e0062\U000e0077\U000e006c\U000e0073\U000e007f'
    if iso == 'NIR': return '🇬🇧'
    return ''.join(chr(0x1F1E6 + ord(c) - 65) for c in iso)

def lit(v):
    if v is None: return 'null'
    if isinstance(v, (int, float)): return str(v)
    return "'" + str(v).replace("'", "''") + "'"

def h(s, i=0):
    return int(hashlib.md5((s + '|' + str(i)).encode()).hexdigest()[:8], 16)

def forza(valore, eta):
    f = 50 + 14 * math.log10(max(valore, 1) / 300000) + min(6, max(0, eta - 29))
    return max(42, min(92, round(f)))

def gruppo(r):
    return 'POR' if r == 'POR' else 'DIF' if r in ('DC','TD','TS') else 'CEN' if r in ('CDC','CC','COC','ED','ES') else 'ATT'
W = {'POR':[3,1,2], 'DIF':[3,1,1.5], 'CEN':[1.2,2.5,1.5], 'ATT':[0.6,3,1.6]}
OFF = {'POR':[8,-4,2], 'DIF':[8,-4,-1], 'CEN':[-2,5,-1], 'ATT':[-6,8,0]}
def gen_of(r, q):
    w = W[gruppo(r)]; s = t = 0
    for i in range(15): s += q[i] * w[i // 5]; t += w[i // 5]
    return int(math.floor(s / t + 0.5))
def qualita(nome, r, target):
    base = [OFF[gruppo(r)][i // 5] + (h(nome, i) % 13) - 6 for i in range(15)]
    sh = 0
    for _ in range(4):
        q = [max(10, min(99, target + sh + b)) for b in base]
        d = target - gen_of(r, q)
        if d == 0: break
        sh += d
    return q

out = []
clubs = []; players = []; codici = set(); CLUBLEGA = {}
for cart, paese, liv, catnome in LEGHE:
    for f in sorted(glob.glob(f'{ROOT}/dati/rose/{cart}/*.csv')):
        rows = list(csv.DictReader(open(f, encoding='utf-8'), delimiter=';'))
        cn = rows[0]['club']
        if cn not in CLUB: raise SystemExit('Manca il club ' + cn)
        clubs.append((cart, paese, liv, catnome, cn)); CLUBLEGA[cn] = cart
        for r in rows:
            naz = r['naz'].split('/')
            for n in naz:
                if n not in NAZ: raise SystemExit('Manca la nazione ' + n)
                codici.add(n)
            players.append((cn, r, naz))

L = out.append
L('-- =====================================================================')
L('-- La Scalata tra amici · Passo 17: IL MONDO VERO')
L('-- Cancella il mondo inventato (club, giocatori, partite, coppe, stagioni,')
L('-- mercato, carriere) e carica i campionati veri con le rose vere.')
L('-- I profili dei manager restano (senza club). Sito solo su invito.')
L('-- File generato da sql/mondo_vero/mk33.py: non modificarlo a mano.')
L('-- =====================================================================')
L("do $$ begin if exists (select 1 from public.partite where stato = 'in_corso') then")
L("  raise exception 'C''è una partita in corso: riprova tra qualche minuto'; end if; end $$;")
L('')
L('-- 1) via il mondo inventato')
L('truncate public.club, public.giocatori, public.partite, public.gironi, public.categorie, public.stagioni,')
L('  public.coppe, public.tornei, public.messaggi, public.carte, public.pass, public.pass_giorno restart identity cascade;')
L('update public.associazioni set punti = 0; update public.membri set punti = 0;')
L("drop trigger if exists lm_nome_vietato on public.giocatori;")
L("drop trigger if exists lm_nome_coppa on public.coppe;")
L("update public.impostazioni set valore = 'false'::jsonb where chiave in ('pagamenti','aste');")
L('')
L('-- 2) colonne nuove')
L('alter table public.giocatori add column if not exists numero smallint;')
L('alter table public.giocatori add column if not exists naz2 text;')
L('alter table public.manager add column if not exists approvato boolean not null default false;')
L('update public.manager set approvato = true;')
L('')
L('-- 3) nazionalità')
for c in sorted(codici):
    code, nome, iso = NAZ[c]
    L(f"insert into public.nazioni (code, nome, bandiera) values ({lit(code)}, {lit(nome)}, {lit(bandiera(iso))}) on conflict (code) do update set nome = excluded.nome, bandiera = excluded.bandiera;")
L("delete from public.paesi p where not exists (select 1 from public.manager m where m.paese = p.code) and p.code <> 'it';")
L('')
L('-- 4) forza, stelle, valore, stipendio (forza nascosta: si vedono solo le stelle)')
L('''create or replace function public.lm_stelle(g int) returns numeric
language sql immutable as $$ select least(5, greatest(0.5, round(((g - 40) / 10.0) * 2) / 2)) $$;
create or replace function public.lm_valore(g int, eta int) returns bigint
language sql immutable as $$
  select greatest(25000, round(300000 * power(10, (g - 50 - least(6, greatest(0, eta - 29))) / 14.0) / 10000) * 10000)::bigint $$;
create or replace function public.lm_stipendio(g int) returns int
language sql immutable as $$ select greatest(100, round(public.lm_valore(g, 27) * 0.07 / 38 / 100) * 100)::int $$;''')
L('')
L('-- 5) categorie, gironi, stagione')
cats = []
for cart, paese, liv, catnome in LEGHE:
    if (paese, liv) not in [(c[0], c[1]) for c in cats]: cats.append((paese, liv, catnome))
for paese, liv, catnome in cats:
    L(f"insert into public.categorie (paese, livello, nome, n_gironi, gen_min, gen_max) values ({lit(paese)}, {liv}, {lit(catnome)}, 1, 40, 90);")
    L(f"insert into public.gironi (categoria_id, numero) select id, 1 from public.categorie where paese = {lit(paese)} and livello = {liv};")
L("insert into public.stagioni (numero, inizio, stato, nome) values (1, current_date + 30, 'attiva', 'Stagione 2026/27');")
L('')
L('-- 6) club veri')
for cart, paese, liv, catnome, cn in clubs:
    c1, c2, citta, stadio, posti = CLUB[cn]
    tifosi = round(posti * (0.9 if liv == 1 else 0.75))
    L(f"insert into public.club (girone_id, paese, nome, citta, colore1, colore2, stemma_forma, stemma_disegno, stadio_nome, posti, tifosi, soldi, maglia, maglia2) "
      f"select g.id, {lit(paese)}, {lit(cn)}, {lit(citta)}, {lit(c1)}, {lit(c2)}, 'classico', 'diviso', {lit(stadio)}, {posti}, {tifosi}, 0, "
      f"jsonb_build_object('d','unita','c1',{lit(c1)},'c2',{lit(c2)}), jsonb_build_object('d','unita','c1',{lit(c2)},'c2',{lit(c1)}) "
      f"from public.gironi g join public.categorie k on k.id = g.categoria_id where k.paese = {lit(paese)} and k.livello = {liv};")
L('')
L('-- 7) giocatori veri')
PARTI = {}
for cart, paese, liv, catnome in LEGHE:
    vals = []
    for cn, r, naz in players:
        if CLUBLEGA[cn] != cart: continue
        full = r['nome'].strip(); parts = full.split(' ', 1)
        nome, cognome = (parts[0], parts[1]) if len(parts) == 2 else ('', parts[0])
        eta = int(r['eta']); val = int(r['valore']); ruolo = r['ruolo']
        g = forza(val, eta); q = qualita(full, ruolo, g); g2 = gen_of(ruolo, q)
        num = int(r['numero']) if r['numero'].strip() else None
        contr = 1 + h(full, 99) % 4 if eta < 33 else 1 + h(full, 99) % 2
        n1 = NAZ[naz[0]][0]; n2 = NAZ[naz[1]][0] if len(naz) > 1 else None
        vals.append(f"({lit(cn)},{'null::smallint' if num is None else str(num)+'::smallint'},{lit(nome)},{lit(cognome)},{lit(n1)},{lit(n2)},{eta},{lit(ruolo)},{g2},'{{{','.join(map(str, q))}}}'::smallint[],{val}::bigint,{contr})")
    P = []
    P.append(f'-- La Scalata tra amici · Passo 17 · giocatori di {catnome} ({len(vals)})')
    P.append(f"delete from public.giocatori where club_id in (select c.id from public.club c join public.gironi g on g.id = c.girone_id join public.categorie k on k.id = g.categoria_id where k.paese = {lit(paese)} and k.livello = {liv});")
    P.append('insert into public.giocatori (club_id, nome, cognome, nazione, naz2, numero, eta, ruolo, gen, stelle, qualita, valore, stipendio, contratto_fino, potenziale)')
    P.append('  select c.id, v.nome, v.cognome, v.naz, v.naz2, v.numero, v.eta, v.ruolo, v.gen, public.lm_stelle(v.gen), v.q, v.valore,')
    P.append('    greatest(100, round(v.valore * 0.07 / 38 / 100) * 100)::int, v.contratto, least(95, v.gen + greatest(0, 24 - v.eta) * 2)')
    P.append('  from (values\n' + ',\n'.join(vals) + '\n) v(club, numero, nome, cognome, naz, naz2, eta, ruolo, gen, q, valore, contratto)')
    P.append('  join public.club c on c.nome = v.club;')
    P.append(f"select '{catnome}: ' || count(*) || ' giocatori caricati' as esito from public.giocatori p join public.club c on c.id = p.club_id join public.gironi g on g.id = c.girone_id join public.categorie k on k.id = g.categoria_id where k.paese = {lit(paese)} and k.livello = {liv};")
    PARTI[cart] = '\n'.join(P) + '\n'
SPLIT = len(out)
L('')
L('-- 8) soldi dei club, forza delle categorie, classifica vuota')
L('''update public.club c set soldi = greatest(3000000, round(0.12 * (select coalesce(sum(valore), 0) from public.giocatori where club_id = c.id) / 100000) * 100000);
update public.categorie k set
  gen_min = (select percentile_disc(0.1) within group (order by gen) from public.giocatori p join public.club c on c.id = p.club_id join public.gironi g on g.id = c.girone_id where g.categoria_id = k.id),
  gen_max = (select percentile_disc(0.9) within group (order by gen) from public.giocatori p join public.club c on c.id = p.club_id join public.gironi g on g.id = c.girone_id where g.categoria_id = k.id);
insert into public.classifica (club_id, girone_id) select id, girone_id from public.club on conflict do nothing;''')
L('')
L('-- 9) inviti e approvazione')
L('''create table if not exists public.inviti (
  codice text primary key, attivo boolean not null default true, usi int not null default 0, creato_il timestamptz not null default now());
alter table public.inviti enable row level security;
revoke all on public.inviti from anon, authenticated;
insert into public.inviti (codice) select 'SCALATA-' || upper(substr(md5(random()::text), 1, 5)) where not exists (select 1 from public.inviti where attivo);

drop function if exists public.lm_crea_manager(text, text);
create or replace function public.lm_crea_manager(p_nick text, p_paese text, p_codice text) returns public.manager
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager;
begin
  if uid is null then raise exception 'Devi accedere prima'; end if;
  if exists (select 1 from public.manager where id = uid) then raise exception 'Hai già un profilo da manager'; end if;
  if not exists (select 1 from public.inviti where attivo and upper(codice) = upper(trim(p_codice))) then
    raise exception 'Codice d''invito sbagliato: chiedilo a Luca'; end if;
  p_nick := trim(p_nick);
  if p_nick !~ '^[A-Za-z0-9_.À-ÿ ]{3,16}$' then raise exception 'Il nome deve avere da 3 a 16 lettere o numeri'; end if;
  if exists (select 1 from public.manager where lower(nick) = lower(p_nick)) then raise exception 'Questo nome è già usato'; end if;
  if not exists (select 1 from public.categorie where paese = p_paese) then raise exception 'Paese non disponibile'; end if;
  update public.inviti set usi = usi + 1 where upper(codice) = upper(trim(p_codice));
  insert into public.manager (id, nick, paese, approvato, bloccato) values (uid, p_nick, p_paese, false, true) returning * into m;
  return m;
end $$;
revoke all on function public.lm_crea_manager(text, text, text) from public, anon;
grant execute on function public.lm_crea_manager(text, text, text) to authenticated;

create or replace function public.lm_admin_inviti() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  return jsonb_build_object(
    'codice', (select codice from public.inviti where attivo order by creato_il desc limit 1),
    'attesa', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'nick', m.nick, 'email', u.email, 'creato_il', m.creato_il) order by m.creato_il)
       from public.manager m left join auth.users u on u.id = m.id where not m.approvato), '[]'::jsonb));
end $$;

create or replace function public.lm_admin_approva(p_manager uuid, p_si boolean) returns void
language plpgsql volatile security definer set search_path = public as $$
declare n text;
begin
  perform public.lm_solo_admin();
  select nick into n from public.manager where id = p_manager and not approvato;
  if n is null then raise exception 'Richiesta non trovata'; end if;
  if p_si then update public.manager set approvato = true, bloccato = false where id = p_manager;
  else delete from public.manager where id = p_manager; end if;
  perform public.lm_log(case when p_si then 'approva' else 'rifiuta' end, jsonb_build_object('manager', p_manager, 'nick', n));
end $$;

create or replace function public.lm_admin_codice(p_codice text) returns text
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  p_codice := upper(trim(p_codice));
  if p_codice !~ '^[A-Z0-9-]{4,20}$' then raise exception 'Il codice deve avere da 4 a 20 lettere, numeri o trattini'; end if;
  update public.inviti set attivo = false;
  insert into public.inviti (codice) values (p_codice) on conflict (codice) do update set attivo = true;
  perform public.lm_log('codice', jsonb_build_object('codice', p_codice));
  return p_codice;
end $$;
revoke all on function public.lm_admin_inviti(), public.lm_admin_approva(uuid, boolean), public.lm_admin_codice(text) from public, anon;
grant execute on function public.lm_admin_inviti(), public.lm_admin_approva(uuid, boolean), public.lm_admin_codice(text) to authenticated;''')
L('')
L('-- 10) il primo club: si sceglie tra tutti i club liberi dell\'ultima serie caricata')
L('''create or replace function public.lm_club_iniziali() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.manager; cat public.categorie;
begin
  select * into m from public.manager where id = uid;
  if m.id is null then raise exception 'Crea prima il profilo'; end if;
  if not m.approvato then raise exception 'Aspetta che Luca approvi la tua richiesta'; end if;
  select * into cat from public.categorie where paese = m.paese order by livello desc limit 1;
  return coalesce((select jsonb_agg(x order by (x->>'stelle')::numeric desc, x->>'nome') from (
    select jsonb_build_object('id', k.id, 'nome', k.nome, 'citta', k.citta, 'colore1', k.colore1, 'colore2', k.colore2,
      'stemma_disegno', k.stemma_disegno, 'stemma_forma', k.stemma_forma, 'stadio', k.stadio_nome, 'posti', k.posti, 'tifosi', k.tifosi,
      'stelle', public.lm_stelle(round(public.lm_forza(k.id))::int), 'eta', (select round(avg(eta), 1) from public.giocatori where club_id = k.id),
      'budget', k.soldi, 'girone', (select numero from public.gironi where id = k.girone_id), 'categoria', cat.nome) x
    from public.club k join public.gironi g on g.id = k.girone_id
    where g.categoria_id = cat.id and k.manager_id is null) q), '[]'::jsonb);
end $$;

create or replace function public.lm_scegli_iniziale(p_club int) returns void
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid(); x jsonb;
begin
  if exists (select 1 from public.carriera where manager_id = uid) then raise exception 'Il primo club l''hai già scelto: ora cerca tra i club liberi'; end if;
  select e into x from jsonb_array_elements(public.lm_club_iniziali()) e where (e->>'id')::int = p_club;
  if x is null then raise exception 'Questo club non è più libero: ricarica'; end if;
  perform public.lm_prendi_club(uid, p_club, (x->>'budget')::bigint, 'Inizi la carriera in');
end $$;''')
L('')
L("select 'Mondo vero pronto: ' || (select count(*) from public.club) || ' club, ' || (select count(*) from public.giocatori) || ' giocatori. Codice d''invito: ' || (select codice from public.inviti where attivo limit 1) as esito;")

for f in glob.glob(f'{ROOT}/sql/33*.sql'): os.remove(f)
open(f'{ROOT}/sql/33a_mondo_vero_cancella.sql', 'w', encoding='utf-8').write('\n'.join(out[:SPLIT]) + "\nselect 'Parte 1 fatta: mondo inventato cancellato, ' || (select count(*) from public.club) || ' club veri pronti' as esito;\n")
for k, (cart, paese, liv, catnome) in enumerate(LEGHE):
    open(f'{ROOT}/sql/33{chr(98+k)}_giocatori_{cart}.sql', 'w', encoding='utf-8').write(PARTI[cart])
open(f'{ROOT}/sql/33{chr(98+len(LEGHE))}_mondo_vero_finale.sql', 'w', encoding='utf-8').write('-- La Scalata tra amici · Passo 17 · parte finale\n' + '\n'.join(out[SPLIT:]) + '\n')
print(len(clubs), 'club', len(players), 'giocatori', len(codici), 'nazioni')
