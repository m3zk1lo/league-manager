#!/usr/bin/env python3
# Dal CSV di FC 27 (Live Editor) alle rose in dati/rose/<lega>/. Uso: converti.py fc27_scalata.csv
import csv, sys, os, re, datetime, collections, unicodedata, glob
ROOT = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + '/../..')
src = open(ROOT + '/sql/mondo_vero/mk33.py').read(); ns = {}
i = src.index('NAZ = {'); exec(src[i:src.index('\n}\n', i) + 3], ns)
ISO = {v[2]: k for k, v in ns['NAZ'].items()}
exec(open(ROOT + '/lavoro/fc27/nazioni.py').read(), ns)
NOMI = ns['NOMI']
RUOLI = ['POR','DC','TD','TD','DC','DC','DC','TS','TS','CDC','CDC','CDC','ES','CC','CC','CC','ED','COC','COC','COC','ATT','ATT','ATT','AD','ATT','ATT','ATT','AS']
# codice 12 = esterno destro, 16 = esterno sinistro
RUOLI[12], RUOLI[16] = 'ED', 'ES'
# prime divisioni estere complete: id FC -> cartella
LEGHE = {'13':'eng1','53':'esp1','19':'ger1','16':'fra1','308':'por1','10':'ned1','4':'bel1','68':'tur1','41':'nor1',
 '80':'aut1','50':'sco1','1':'den1','66':'pol1','189':'sui1','56':'swe1','330':'rou1'}
PRIME = set(LEGHE)
# seconde e terze divisioni dei grandi paesi (per dopo)
LEGHE.update({'14':'eng2','60':'eng3','54':'esp2','20':'ger2','2076':'ger3','17':'fra2'})
# Italia: nome nel file FC -> nome nel gioco (in FC Inter, Milan e Atalanta hanno nomi finti)
ITALIA = {'31': ('ita1', {'Lombardia FC':'Inter','Milano FC':'Milan','Bergamo Calcio':'Atalanta','Juventus FC':'Juventus','SSC Napoli':'Napoli',
 'Parma Calcio':'Parma','AS Roma':'Roma','Torino FC':'Torino','Udinese Calcio':'Udinese','Bologna FC':'Bologna','Venezia FC':'Venezia',
 'US Lecce':'Lecce','Como 1907':'Como 1907','Cagliari Calcio':'Cagliari','ACF Fiorentina':'Fiorentina','Genoa CFC':'Genoa',
 'Frosinone Calcio':'Frosinone','AC Monza':'Monza','US Sassuolo Calcio':'Sassuolo','SS Lazio':'Lazio'}),
 '32': ('ita2', {'Calcio Padova':'Padova','S.S. Juve Stabia 1907':'Juve Stabia','Carrarese Calcio 1908':'Carrarese','L. R. Vicenza':'Vicenza',
 **{n:n for n in ('Hellas Verona','Modena','Empoli','Sampdoria','Palermo','Ascoli','Avellino','Pisa','Arezzo','Catanzaro','Cesena','Mantova','Cremonese','Benevento','Südtirol','Virtus Entella')}})}
RESTO = '76'
# squadre delle coppe già presenti nel file (campionato non completo)
QUALIFICATE_RESTO = ['AEK Athens','Olympiacos FC','Panathinaikos FC','SK Slavia Praha','AC Sparta Praha','FC Viktoria Plzeň',
 'Shakhtar Donetsk','Omonia FC','GNK Dinamo Zagreb','HNK Hajduk Split','Ferencvárosi TC','Qarabağ FK']
# posto mancante -> sostituta presa dal gruppo "resto del mondo"
SOSTITUTE_RESTO = ['PAOK FC','APOEL FC','Dynamo Kyiv','PFC Ludogorets 1945','HJK Helsinki']

def eta(n):
    d = datetime.date(1582,10,14) + datetime.timedelta(days=int(n))
    o = datetime.date(2026,12,26)
    return o.year - d.year - ((o.month, o.day) < (d.month, d.day))

def naz(x):
    if x['naz'] in NOMI: return NOMI[x['naz']]
    return ISO[x['naz_iso']]

def valore(x, anni):
    # inverso della formula forza di mk33: la forza nel gioco = overall di FC 27
    return round(300000 * 10 ** ((int(x['overall']) - 50 - min(6, max(0, anni - 29))) / 14))

def slug(s):
    s = unicodedata.normalize('NFKD', s.replace('ø','o').replace('ł','l').replace('Ł','L')).encode('ascii','ignore').decode()
    return re.sub(r'[^a-z0-9]', '', s.lower())

def scrivi(cartella, nome, rosa):
    os.makedirs(f'{ROOT}/dati/rose/{cartella}', exist_ok=True)
    with open(f'{ROOT}/dati/rose/{cartella}/{slug(nome)}.csv', 'w', encoding='utf-8') as f:
        f.write('club;numero;nome;ruolo;eta;naz;valore\n')
        for x in rosa:
            a = eta(x['nascita'])
            f.write(';'.join([nome, x['numero'], x['nome'].replace('\ufffd','').strip(), RUOLI[int(x['ruolo'])], str(a), naz(x), str(valore(x, a))]) + '\n')

righe = list(csv.DictReader(open(sys.argv[1], encoding='utf-8', errors='replace'), delimiter=';'))
club = collections.defaultdict(dict)
for x in righe: club[(x['lega_id'], x['squadra'].strip())][x['giocatore_id']] = x
club = {k: list(v.values()) for k, v in club.items()}
forza = lambda k: sum(sorted((int(x['overall']) for x in club[k]), reverse=True)[:16]) / 16

for d in list(LEGHE.values()) + ['coppe', 'ita1', 'ita2']:
    for f in glob.glob(f'{ROOT}/dati/rose/{d}/*.csv'): os.remove(f)
for (lid, nome), rosa in club.items():
    if lid in LEGHE: scrivi(LEGHE[lid], nome, rosa)
for (lid, nome), rosa in club.items():
    if lid in ITALIA: scrivi(ITALIA[lid][0], ITALIA[lid][1][nome], rosa)
for nome in QUALIFICATE_RESTO + SOSTITUTE_RESTO: scrivi('coppe', nome, club[(RESTO, nome)])

# gli altri 15 posti: le più forti NON qualificate fuori dai 5 grandi campionati
GIA = {'Sporting CP','FC Porto','SL Benfica','SC Braga','PSV','Feyenoord','AZ','N.E.C. Nijmegen','FC Twente','Ajax',
 'Club Brugge','Royale Union Saint-Gilloise','RSC Anderlecht','Sint-Truidense VV','KAA Gent','Galatasaray SK','Fenerbahçe SK',
 'Beşiktaş JK','Trabzonspor','FK Bodø/Glimt','Viking FK','Lillestrøm SK','SK Brann','LASK','FC Red Bull Salzburg','SK Sturm Graz',
 'Celtic','Heart of Midlothian','FC København','FC Midtjylland','FC Nordsjælland','AGF','Jagiellonia Białystok','Lech Poznań',
 'FC Lugano','FC Thun','Mjällby AIF','U Craiova 1948 Club Sportiv'}
assert GIA <= {n for l, n in club}, GIA - {n for l, n in club}
piccole = [k for k in club if k[0] in PRIME and k[0] not in ('13','53','19','16') and k[1] not in GIA]
scelte = sorted(piccole, key=forza, reverse=True)[:20 - len(SOSTITUTE_RESTO)]
with open(f'{ROOT}/lavoro/fc27/sostitute.txt', 'w', encoding='utf-8') as f:
    for n in SOSTITUTE_RESTO: f.write(n + '\n')
    for k in scelte: f.write(k[1] + '\n')
print('sostitute:', SOSTITUTE_RESTO + [k[1] for k in scelte])
for d in ['ita1', 'ita2'] + list(LEGHE.values()) + ['coppe']:
    fs = glob.glob(f'{ROOT}/dati/rose/{d}/*.csv')
    print(d, len(fs), sum(sum(1 for _ in open(f, encoding='utf-8')) - 1 for f in fs))
for n in ('Real Madrid','Arsenal','FC Bayern München','Celtic','HJK Helsinki'):
    k = [k for k in club if k[1] == n and k[0] in list(LEGHE) + [RESTO]][0]; print(n, round(forza(k), 1))
