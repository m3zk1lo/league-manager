#!/usr/bin/env python3
# Genera il Passo 18 (Serie C, 3 gironi) dalle rose in dati/rose/ita3a|ita3b|ita3c
# Usa le stesse formule di mk33.py (forza, qualità, nazioni). Si aggiunge al mondo: non cancella niente.
import csv, glob, os
R = os.path.dirname(os.path.abspath(__file__))
src = open(R + '/mk33.py', encoding='utf-8').read()
exec(src[:src.index('out = []')])   # helpers: NAZ, lit, h, forza, qualita, gen_of, bandiera, ROOT

PAESE, LIV, CAT = 'it', 3, 'Serie C'
GIRONI = [('ita3a', 1), ('ita3b', 2), ('ita3c', 3)]

# club: colore1, colore2, città, stadio, posti
CLUBC = {
 'Juventus Next Gen': ('#111111','#ffffff','Alessandria','Giuseppe Moccagatta',5827),
 'Union Brescia': ('#0d3c8c','#ffffff','Brescia','Mario Rigamonti',23072),
 'Trento': ('#ffd200','#1d3c8c','Trento','Briamasco',4200),
 'Cittadella': ('#8b1a1a','#ffffff','Cittadella','Piercesare Tombolato',7623),
 'AlbinoLeffe': ('#4aa3df','#1d3c8c','Zanica','AlbinoLeffe Stadium',1791),
 'Dolomiti Bellunesi': ('#1b7a3e','#ffffff','Feltre','Zugni Tauro',1766),
 'Lecco': ('#0b3c8c','#7ec8f0','Lecco','Rigamonti-Ceppi',4997),
 'Arzignano Valchiampo': ('#ffd200','#4aa3df','Arzignano','Dal Molin',1340),
 'Alcione Milano': ('#f26522','#1d3c8c','Milano','Comunale Ferruccio',3700),
 'Treviso': ('#ffffff','#5ba4e6','Treviso','Omobono Tenni',9435),
 'Renate': ('#0b2a5c','#c9a227','Meda','Città di Meda - Mino Favini',2500),
 'Ospitaletto Franciacorta': ('#e86a1c','#1d3c8c','Ospitaletto','Comunale Gino Corioni',9000),
 'Lumezzane': ('#c8102e','#1d3c8c','Lumezzane','Tullio Saleri',4150),
 'Pro Vercelli': ('#ffffff','#111111','Vercelli','Silvio Piola',5526),
 'Pergolettese': ('#ffd200','#1d3c8c','Crema','Giuseppe Voltini',4100),
 'Novara': ('#1d3c8c','#ffffff','Novara','Silvio Piola',17875),
 'Desenzano': ('#1e6fd9','#ffffff','Desenzano del Garda','Comunale Francesco Ghizzi',1100),
 'Folgore Caratese': ('#1e6fd9','#ffffff','Carate Brianza','Sportitalia Village',3000),
 'Carpi': ('#c8102e','#ffffff','Carpi','Sandro Cabassi',5510),
 'Giana Erminio': ('#1d4f9c','#ffffff','Gorgonzola','Comunale Città di Gorgonzola',3766),
 'Atalanta U23': ('#1e71b8','#111111','Caravaggio','Comunale di Caravaggio',2180),
 'Spezia': ('#ffffff','#111111','La Spezia','Alberto Picco',12273),
 'Ravenna': ('#ffd200','#c8102e','Ravenna','Bruno Benelli',12020),
 'Pescara': ('#4aa3df','#ffffff','Pescara','Adriatico',20476),
 'Reggiana': ('#8b1a2b','#ffffff','Reggio Emilia','Mapei Stadium - Città del Tricolore',21584),
 'Perugia': ('#c8102e','#ffffff','Perugia','Renato Curi',28000),
 'Campobasso': ('#c8102e','#1d3c8c','Campobasso','Molinari Stadium',25000),
 'Guidonia Montecelio': ('#1d3c8c','#c8102e','Guidonia Montecelio',"Città dell'Aria",2900),
 'Livorno': ('#8b1a2b','#ffffff','Livorno','Armando Picchi',19238),
 'Latina': ('#1d3c8c','#111111','Latina','Domenico Francioni',9310),
 'Sambenedettese': ('#c8102e','#1d3c8c','San Benedetto del Tronto','Riviera delle Palme',13683),
 'Forlì': ('#c8102e','#ffffff','Forlì','Tullo Morgagni',3466),
 'Pianese': ('#ffffff','#111111','Piancastagnaio','Comunale di Piancastagnaio',1500),
 'Pineto': ('#4aa3df','#ffffff','Pineto','Mimmo Pavone e Alessandro Mariani',1500),
 'Torres': ('#c8102e','#ffffff','Sassari','Vanni Sanna',7480),
 'Grosseto': ('#c8102e','#ffffff','Grosseto','Carlo Zecchini',9909),
 'Vis Pesaro': ('#c8102e','#ffffff','Pesaro','Tonino Benelli',4898),
 'Vado': ('#c8102e','#1d3c8c','Vado Ligure','Comunale Ferruccio Chittolina',2000),
 'Ostiamare': ('#6a2c91','#ffffff','Roma','Pasquale Giannattasio',1750),
 'Gubbio': ('#c8102e','#1d3c8c','Gubbio','Pietro Barbetti',4939),
 'Inter U23': ('#0068a8','#111111','Sesto San Giovanni','Ernesto Breda',4500),
 'Catania': ('#c8102e','#1d6fd9','Catania','Cibali - Angelo Massimino',20881),
 'Bari': ('#c8102e','#ffffff','Bari','San Nicola',58270),
 'Salernitana': ('#8b1a2b','#ffffff','Salerno','Arechi',29739),
 'Casertana': ('#c8102e','#1d3c8c','Caserta','Alberto Pinto',6817),
 'Potenza': ('#c8102e','#1d3c8c','Potenza','Alfredo Viviani',5500),
 'Foggia': ('#c8102e','#111111','Foggia','Pino Zaccheria',14530),
 'Sorrento': ('#c8102e','#111111','Sorrento','Donato Curcio',1600),
 'Audace Cerignola': ('#ffd200','#1d6fd9','Cerignola','Domenico Monterisi',7453),
 'Casarano': ('#c8102e','#1d3c8c','Casarano','Giuseppe Capozza',6200),
 'Monopoli': ('#2e7d32','#ffffff','Monopoli','Vito Simone Veneziani',4177),
 'Cosenza': ('#c8102e','#1d3c8c','Cosenza','San Vito-Luigi Marulla',24479),
 'Crotone': ('#c8102e','#1d3c8c','Crotone','Ezio Scida',11780),
 'Altamura': ('#8b1a2b','#ffffff','Altamura',"Tonino D'Angelo",3500),
 'Scafatese': ('#ffd200','#1d3c8c','Scafati','Comunale di Agropoli',2000),
 'Picerno': ('#c8102e','#1d3c8c','Picerno','Donato Curcio',1600),
 'Savoia': ('#ffffff','#c8102e','Torre Annunziata','Alfredo Giraud',12500),
 'Cavese': ('#1d3c8c','#ffffff',"Cava de' Tirreni",'Simonetta Lamberti',5200),
 'Giugliano': ('#ffd200','#1d3c8c','Giugliano in Campania','Alberto De Cristofaro',6045),
 'Barletta': ('#c8102e','#ffffff','Barletta','Cosimo Puttilli',8449),
}

clubs = []; players = {}; codici = set()
for cart, gnum in GIRONI:
    players[cart] = []
    for f in sorted(glob.glob(f'{ROOT}/dati/rose/{cart}/*.csv')):
        rows = list(csv.DictReader(open(f, encoding='utf-8'), delimiter=';'))
        cn = rows[0]['club']
        if cn not in CLUBC: raise SystemExit('Manca il club ' + cn)
        clubs.append((gnum, cn))
        for r in rows:
            naz = r['naz'].split('/')
            for n in naz:
                if n not in NAZ: raise SystemExit('Manca la nazione ' + n)
                codici.add(n)
            players[cart].append((cn, r, naz))

GIR = f"(select g.id from public.gironi g join public.categorie k on k.id = g.categoria_id where k.paese = '{PAESE}' and k.livello = {LIV} and g.numero = %d)"

A = []; L = A.append
L('-- =====================================================================')
L('-- La Scalata tra amici · Passo 18: LA SERIE C (3 gironi da 20)')
L('-- Si aggiunge a Serie A e Serie B: non cancella niente. Si può rifare.')
L('-- File generato da sql/mondo_vero/mk34.py: non modificarlo a mano.')
L('-- =====================================================================')
L('-- 1) nazionalità nuove')
for c in sorted(codici):
    code, nome, iso = NAZ[c]
    L(f"insert into public.nazioni (code, nome, bandiera) values ({lit(code)}, {lit(nome)}, {lit(bandiera(iso))}) on conflict (code) do update set nome = excluded.nome, bandiera = excluded.bandiera;")
L('')
L('-- 2) categoria e gironi')
L(f"insert into public.categorie (paese, livello, nome, n_gironi, gen_min, gen_max) select '{PAESE}', {LIV}, '{CAT}', 3, 40, 70 where not exists (select 1 from public.categorie where paese = '{PAESE}' and livello = {LIV});")
L(f"insert into public.gironi (categoria_id, numero) select k.id, n from public.categorie k, generate_series(1, 3) n where k.paese = '{PAESE}' and k.livello = {LIV} and not exists (select 1 from public.gironi g where g.categoria_id = k.id and g.numero = n);")
L('')
L('-- 3) club')
for gnum, cn in clubs:
    c1, c2, citta, stadio, posti = CLUBC[cn]
    tifosi = round(posti * 0.6)
    L(f"insert into public.club (girone_id, paese, nome, citta, colore1, colore2, stemma_forma, stemma_disegno, stadio_nome, posti, tifosi, soldi, maglia, maglia2) "
      f"select {GIR % gnum}, '{PAESE}', {lit(cn)}, {lit(citta)}, {lit(c1)}, {lit(c2)}, 'classico', 'diviso', {lit(stadio)}, {posti}, {tifosi}, 0, "
      f"jsonb_build_object('d','unita','c1',{lit(c1)},'c2',{lit(c2)}), jsonb_build_object('d','unita','c1',{lit(c2)},'c2',{lit(c1)}) "
      f"where not exists (select 1 from public.club where nome = {lit(cn)});")
L("select 'Parte 1 fatta: ' || count(*) || ' club in Serie C' as esito from public.club c join public.gironi g on g.id = c.girone_id join public.categorie k on k.id = g.categoria_id where k.paese = 'it' and k.livello = 3;")

PARTI = []
for cart, gnum in GIRONI:
    vals = []
    for cn, r, naz in players[cart]:
        full = r['nome'].strip(); parts = full.split(' ', 1)
        nome, cognome = (parts[0], parts[1]) if len(parts) == 2 else ('', parts[0])
        eta = int(r['eta']); val = int(r['valore']); ruolo = r['ruolo']
        g = forza(val, eta); q = qualita(full, ruolo, g); g2 = gen_of(ruolo, q)
        num = int(r['numero']) if r['numero'].strip() else None
        contr = 1 + h(full, 99) % 4 if eta < 33 else 1 + h(full, 99) % 2
        n1 = NAZ[naz[0]][0]; n2 = NAZ[naz[1]][0] if len(naz) > 1 else None
        vals.append(f"({lit(cn)},{'null::smallint' if num is None else str(num)+'::smallint'},{lit(nome)},{lit(cognome)},{lit(n1)},{lit(n2)},{eta},{lit(ruolo)},{g2},'{{{','.join(map(str, q))}}}'::smallint[],{val}::bigint,{contr})")
    let = 'ABC'[gnum - 1]
    P = [f'-- La Scalata tra amici · Passo 18 · giocatori di Serie C girone {let} ({len(vals)})',
         f"delete from public.giocatori where club_id in (select id from public.club where girone_id = {GIR % gnum});",
         'insert into public.giocatori (club_id, nome, cognome, nazione, naz2, numero, eta, ruolo, gen, stelle, qualita, valore, stipendio, contratto_fino, potenziale)',
         '  select c.id, v.nome, v.cognome, v.naz, v.naz2, v.numero, v.eta, v.ruolo, v.gen, public.lm_stelle(v.gen), v.q, v.valore,',
         '    greatest(100, round(v.valore * 0.07 / 38 / 100) * 100)::int, v.contratto, least(95, v.gen + greatest(0, 24 - v.eta) * 2)',
         '  from (values\n' + ',\n'.join(vals) + '\n) v(club, numero, nome, cognome, naz, naz2, eta, ruolo, gen, q, valore, contratto)',
         '  join public.club c on c.nome = v.club;',
         f"select 'Girone {let}: ' || count(*) || ' giocatori caricati' as esito from public.giocatori p join public.club c on c.id = p.club_id where c.girone_id = {GIR % gnum};"]
    PARTI.append('\n'.join(P) + '\n')

F = ['-- La Scalata tra amici · Passo 18 · parte finale',
 '-- soldi dei club di Serie C, forza della categoria, classifica vuota',
 f'''update public.club c set soldi = greatest(1500000, round(0.12 * (select coalesce(sum(valore), 0) from public.giocatori where club_id = c.id) / 100000) * 100000)
  where c.girone_id in (select g.id from public.gironi g join public.categorie k on k.id = g.categoria_id where k.paese = '{PAESE}' and k.livello = {LIV});
update public.categorie k set
  gen_min = (select percentile_disc(0.1) within group (order by gen) from public.giocatori p join public.club c on c.id = p.club_id join public.gironi g on g.id = c.girone_id where g.categoria_id = k.id),
  gen_max = (select percentile_disc(0.9) within group (order by gen) from public.giocatori p join public.club c on c.id = p.club_id join public.gironi g on g.id = c.girone_id where g.categoria_id = k.id)
  where k.paese = '{PAESE}' and k.livello = {LIV};
insert into public.classifica (club_id, girone_id) select id, girone_id from public.club on conflict do nothing;''',
 "select 'Serie C pronta: ' || (select count(*) from public.club) || ' club e ' || (select count(*) from public.giocatori) || ' giocatori in tutto' as esito;"]

for f in glob.glob(f'{ROOT}/sql/34*.sql'): os.remove(f)
open(f'{ROOT}/sql/34a_serie_c_club.sql', 'w', encoding='utf-8').write('\n'.join(A) + '\n')
for k, p in enumerate(PARTI):
    open(f'{ROOT}/sql/34{chr(98+k)}_giocatori_ita3{"abc"[k]}.sql', 'w', encoding='utf-8').write(p)
open(f'{ROOT}/sql/34e_serie_c_finale.sql', 'w', encoding='utf-8').write('\n'.join(F) + '\n')
print(len(clubs), 'club', sum(len(v) for v in players.values()), 'giocatori', len(codici), 'nazioni')
