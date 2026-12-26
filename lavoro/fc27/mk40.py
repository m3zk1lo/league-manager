#!/usr/bin/env python3
# Genera sql/40_europee.sql: club del resto d'Europa + Champions, Europa League e Conference
import csv, glob, os
ROOT = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + '/../..')
src = open(ROOT + '/sql/mondo_vero/mk33.py', encoding='utf-8').read(); ns = {'math': __import__('math'), 'hashlib': __import__('hashlib')}
exec(src[src.index('NAZ = {'):src.index('\nout = []')], ns)
exec(open(ROOT + '/lavoro/fc27/nazioni.py', encoding='utf-8').read(), ns)
NAZ, lit, bandiera = (ns[k] for k in ('NAZ', 'lit', 'bandiera'))

# club senza campionato nel gioco: nazione, colori, città, stadio, posti
X = {
 'AC Sparta Praha': ('cz','#7a1f3d','#ffffff','Praga','epet ARENA',18900),
 'AEK Athens': ('gr','#ffd200','#111111','Atene','Agia Sophia',32500),
 'APOEL FC': ('cy','#ffd200','#1d4f9c','Nicosia','GSP',22800),
 'Dynamo Kyiv': ('ua','#ffffff','#1d4f9c','Kiev','Lobanovskyi',16900),
 'FC Viktoria Plzeň': ('cz','#c8102e','#1d4f9c','Plzeň','Doosan Arena',11700),
 'Ferencvárosi TC': ('hu','#1b7a3e','#ffffff','Budapest','Groupama Aréna',23700),
 'GNK Dinamo Zagreb': ('hr','#1d4f9c','#ffffff','Zagabria','Maksimir',24000),
 'HJK Helsinki': ('fi','#1d4f9c','#ffffff','Helsinki','Bolt Arena',10700),
 'HNK Hajduk Split': ('hr','#ffffff','#1d4f9c','Spalato','Poljud',33900),
 'Olympiacos FC': ('gr','#c8102e','#ffffff','Pireo','Karaiskakis',33300),
 'Omonia FC': ('cy','#1b7a3e','#ffffff','Nicosia','GSP',22800),
 'PAOK FC': ('gr','#111111','#ffffff','Salonicco','Toumba',28700),
 'PFC Ludogorets 1945': ('bg','#1b7a3e','#ffffff','Razgrad','Huvepharma Arena',10400),
 'Panathinaikos FC': ('gr','#1b7a3e','#ffffff','Atene','Apostolos Nikolaidis',16000),
 'Qarabağ FK': ('az','#111111','#ffffff','Baku','Tofiq Bahramov',31200),
 'SK Slavia Praha': ('cz','#c8102e','#ffffff','Praga','Eden Arena',19400),
 'Shakhtar Donetsk': ('ua','#f26522','#111111','Donetsk','Arena Lviv',34900),
}
# qualificate 2026/27 (dove il club manca in FC 27 c'è la sostituta)
UE = {
 'ucl': ['Inter','Napoli','Roma','Como 1907','Liverpool','Arsenal','Manchester City','Aston Villa','Manchester United',
   'Real Madrid','FC Barcelona','Real Betis Balompié','Atlético de Madrid','Villarreal CF','Borussia Dortmund','FC Bayern München','VfB Stuttgart','RB Leipzig',
   'Paris Saint-Germain','LOSC','RC Lens','Sporting CP','FC Porto','PSV','Feyenoord','Club Brugge','Galatasaray SK','Fenerbahçe SK','FK Bodø/Glimt','Viking FK',
   'LASK','AEK Athens','SK Slavia Praha','Shakhtar Donetsk','Dynamo Kyiv','PAOK FC'],
 'uel': ['Juventus','Milan','AFC Bournemouth','Sunderland','Crystal Palace','Real Sociedad','Real Club Celta de Vigo','Bayer 04 Leverkusen','TSG Hoffenheim',
   'Olympique Lyonnais','Stade Rennais FC','Olympique de Marseille','SL Benfica','AZ','N.E.C. Nijmegen','Royale Union Saint-Gilloise','RSC Anderlecht','Beşiktaş JK','Lillestrøm SK',
   'FC Red Bull Salzburg','SK Sturm Graz','Olympiacos FC','AC Sparta Praha','FC Viktoria Plzeň','Celtic','Jagiellonia Białystok','Lech Poznań','Omonia FC','GNK Dinamo Zagreb','Ferencvárosi TC',
   'Rangers','KRC Genk','BSC Young Boys','FC Utrecht','PFC Ludogorets 1945','İstanbul Başakşehir FK'],
 'uecl': ['Atalanta','Brighton & Hove Albion','Getafe CF','Sport-Club Freiburg','AS Monaco','SC Braga','FC Twente','Ajax','Sint-Truidense VV','KAA Gent','Trabzonspor','SK Brann',
   'Panathinaikos FC','HNK Hajduk Split','FC Lugano','FC Thun','FC København','FC Midtjylland','FC Nordsjælland','AGF','Heart of Midlothian','Mjällby AIF','U Craiova 1948 Club Sportiv',
   'APOEL FC','HJK Helsinki','FC Arouca','FC Famalicão','Standard de Liège','Arca Çorum FK','Tümosan Konyaspor','RTS Widzew Łódź','Vitória SC','KV Mechelen','Servette FC','Estoril Praia','Molde FK'],
}
tutti = [c for l in UE.values() for c in l]
assert [len(v) for v in UE.values()] == [36, 36, 36] and len(set(tutti)) == 108, [len(v) for v in UE.values()]
noti = {}
for f in glob.glob(ROOT + '/dati/rose/*/*.csv'):
    r = next(csv.DictReader(open(f, encoding='utf-8'), delimiter=';')); noti[r['club']] = f.split('/')[-2]
assert not [c for c in tutti if c not in noti], [c for c in tutti if c not in noti]

rose, codici = [], set()
for f in sorted(glob.glob(ROOT + '/dati/rose/coppe/*.csv')):
    rows = list(csv.DictReader(open(f, encoding='utf-8'), delimiter=';')); cn = rows[0]['club']; assert cn in X
    rose.append('#' + cn)
    for r in rows:
        codici.add(r['naz']); rose.append(';'.join([r['numero'].strip(), r['nome'].strip().replace(';', ' '), NAZ[r['naz']][0], r['eta'], r['ruolo'], r['valore']]))
testo = '\n'.join(rose); assert '$r$' not in testo

pre = ['-- La Scalata · Passo 24: COPPE EUROPEE. File generato da lavoro/fc27/mk40.py. Si può rifare.',
 "do $$ begin if exists (select 1 from public.partite where stato = 'in_corso') then raise exception 'C''è una partita in corso: riprova tra qualche minuto'; end if; end $$;"]
for c in sorted(codici) + ['CZE','GRE','CYP','UKR','HUN','CRO','FIN','BUL','AZE']:
    if c in NAZ:
        code, nome, iso = NAZ[c]
        pre.append(f"insert into public.nazioni (code, nome, bandiera) values ({lit(code)}, {lit(nome)}, {lit(bandiera(iso))}) on conflict (code) do nothing;")
pre.append("""insert into public.nazioni (code, nome, bandiera) values ('xx', 'Resto d''Europa', '🇪🇺') on conflict (code) do nothing;
insert into public.paesi (code, nome, ordine) values ('xx', 'Resto d''Europa', 99) on conflict (code) do nothing;
insert into public.categorie (paese, livello, nome, n_gironi, gen_min, gen_max) values ('xx', 1, 'Club delle coppe', 1, 60, 80) on conflict (paese, livello) do nothing;
insert into public.gironi (categoria_id, numero) select id, 1 from public.categorie where paese = 'xx' and livello = 1 on conflict do nothing;""")
vals = ',\n'.join(f"({lit(n)},{lit(v[3])},{lit(v[1])},{lit(v[2])},{lit(v[4])},{v[5]})" for n, v in X.items())
pre.append(f"""insert into public.club (girone_id, paese, nome, citta, colore1, colore2, stemma_forma, stemma_disegno, stadio_nome, posti, tifosi, soldi, maglia, maglia2)
  select g.id, 'xx', v.nome, v.citta, v.c1, v.c2, 'classico', 'diviso', v.stadio, v.posti, round(v.posti * 0.9), 0,
    jsonb_build_object('d','unita','c1',v.c1,'c2',v.c2), jsonb_build_object('d','unita','c1',v.c2,'c2',v.c1)
  from (values
{vals}
) v(nome, citta, c1, c2, stadio, posti)
  join public.categorie k on k.paese = 'xx' join public.gironi g on g.categoria_id = k.id
  where not exists (select 1 from public.club x where x.paese = 'xx' and x.nome = v.nome);""")
pre.append(f"select public.lm_carica_rose('xx', $r$\n{testo}\n$r$) as giocatori;")
pre.append("""update public.club set soldi = greatest(3000000, round(0.12 * (select coalesce(sum(valore), 0) from public.giocatori where club_id = club.id) / 100000) * 100000)
  where paese = 'xx' and manager_id is null;
insert into public.classifica (club_id, girone_id) select id, girone_id from public.club where paese = 'xx' on conflict do nothing;

-- di che nazione è ogni club senza campionato, e le qualificate di quest'anno
create table if not exists public.ue_nazione (club_id int primary key references public.club(id) on delete cascade, naz text not null);
create table if not exists public.ue_prima (codice text not null, club_id int not null references public.club(id) on delete cascade, primary key (club_id));
alter table public.ue_nazione enable row level security;
alter table public.ue_prima enable row level security;
delete from public.ue_nazione; delete from public.ue_prima;""")
pre.append("insert into public.ue_nazione (club_id, naz) select c.id, v.naz from (values " + ', '.join(f"({lit(n)},{lit(v[0])})" for n, v in X.items()) + ") v(nome, naz) join public.club c on c.nome = v.nome and c.paese = 'xx';")
righe = []
for cod, lista in UE.items():
    for n in lista:
        cart = noti[n]
        paese = 'xx' if cart == 'coppe' else {'ita1':'it','eng1':'en','esp1':'es','ger1':'de','fra1':'fr','por1':'pt','ned1':'nl','bel1':'be','tur1':'tr','nor1':'no','aut1':'at','sco1':'sco','den1':'dk','pol1':'pl','sui1':'ch','swe1':'se','rou1':'ro'}[cart]
        righe.append(f"({lit(cod)},{lit(paese)},{lit(n)})")
pre.append("insert into public.ue_prima (codice, club_id) select v.cod, c.id from (values\n" + ',\n'.join(righe) + "\n) v(cod, paese, nome) join public.club c on c.nome = v.nome and c.paese = v.paese;")

motore = open(ROOT + '/lavoro/fc27/40_motore.sql', encoding='utf-8').read()
# le funzioni del Passo 20 e 21, con dentro le europee
def funz(file, nome):
    s = open(f'{ROOT}/sql/{file}', encoding='utf-8').read(); i = s.rindex(f'create or replace function public.{nome}('); return s[i:s.index('end $$;', i) + 7]
cc = funz('36_coppe_italia.sql', 'lm_crea_coppe'); a = "  return 'Coppe: Coppa Italia ("; assert a in cc
cc = cc.replace(a, "  perform public.lm_crea_europee(p_stagione);\n" + a)
sa = funz('36_coppe_italia.sql', 'lm_spareggi_avanza'); a = "  perform public.lm_coppe_ita_avanza();"; assert a in sa
sa = sa.replace(a, "  perform public.lm_coppe_ue_avanza();\n" + a)
cal = funz('37_calendario.sql', 'lm_crea_calendario'); a = "on c.id = gi.categoria_id loop"; assert a in cal
cal = cal.replace(a, "on c.id = gi.categoria_id where c.paese <> 'xx' loop")
open(ROOT + '/sql/40_europee.sql', 'w', encoding='utf-8').write('\n'.join(pre + [motore, cc, sa, cal,
  "revoke all on function public.lm_crea_coppe(int), public.lm_spareggi_avanza(), public.lm_crea_calendario(int) from public, anon, authenticated;",
  "select codice as coppa, count(*) as squadre from public.ue_prima group by codice order by codice;"]) + '\n')
