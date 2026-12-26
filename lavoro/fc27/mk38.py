#!/usr/bin/env python3
# Genera sql/38_rose_fc27.sql: Serie A e B con le rose e i voti di FC 27 (la Serie C non cambia)
import csv, glob, os
ROOT = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + '/../..')
src = open(ROOT + '/sql/mondo_vero/mk33.py').read(); ns = {'math': __import__('math'), 'hashlib': __import__('hashlib')}
exec(src[src.index('NAZ = {'):src.index('\nout = []')], ns)
exec(open(ROOT + '/lavoro/fc27/nazioni.py').read(), ns)
NAZ, lit, h, forza, qualita, gen_of, bandiera = (ns[k] for k in ('NAZ','lit','h','forza','qualita','gen_of','bandiera'))
out = ['-- La Scalata · Serie A e B con FC 27. File generato da lavoro/fc27/mk38.py. Si può eseguire più volte.',
  "do $$ begin if exists (select 1 from public.partite where stato = 'in_corso') then raise exception 'C''è una partita in corso: riprova tra qualche minuto'; end if; end $$;"]
codici, parti, tot = set(), [], {}
for cart, liv in (('ita1', 1), ('ita2', 2)):
    vals, clubs = [], []
    for f in sorted(glob.glob(f'{ROOT}/dati/rose/{cart}/*.csv')):
        for r in csv.DictReader(open(f, encoding='utf-8'), delimiter=';'):
            cn = r['club']; full = r['nome'].strip(); p = full.split(' ', 1)
            nome, cognome = (p[0], p[1]) if len(p) == 2 else ('', p[0])
            eta, val, ruolo = int(r['eta']), int(r['valore']), r['ruolo']
            q = qualita(full, ruolo, forza(val, eta)); g = gen_of(ruolo, q)
            codici.add(r['naz']); num = r['numero'].strip()
            contr = 1 + h(full, 99) % (4 if eta < 33 else 2)
            clubs.append(cn)
            vals.append(f"({lit(cn)},{num+'::smallint' if num else 'null::smallint'},{lit(nome)},{lit(cognome)},{lit(NAZ[r['naz']][0])},{eta},{lit(ruolo)},{g},'{{{','.join(map(str,q))}}}'::smallint[],{val}::bigint,{contr})")
    nomi = ','.join(lit(c) for c in sorted(set(clubs))); tot[cart] = (len(set(clubs)), len(vals))
    parti.append(f"delete from public.giocatori where club_id in (select id from public.club where paese = 'it' and nome in ({nomi}));\n"
      "insert into public.giocatori (club_id, nome, cognome, nazione, numero, eta, ruolo, gen, stelle, qualita, valore, stipendio, contratto_fino, potenziale)\n"
      "  select c.id, v.nome, v.cognome, v.naz, v.numero, v.eta, v.ruolo, v.gen, public.lm_stelle(v.gen), v.q, v.valore,\n"
      "    greatest(100, round(v.valore * 0.07 / 38 / 100) * 100)::int, v.contratto, least(95, v.gen + greatest(0, 24 - v.eta) * 2)\n"
      "  from (values\n" + ',\n'.join(vals) + "\n) v(club, numero, nome, cognome, naz, eta, ruolo, gen, q, valore, contratto)\n"
      "  join public.club c on c.nome = v.club and c.paese = 'it';")
for c in sorted(codici):
    code, nome, iso = NAZ[c]
    out.append(f"insert into public.nazioni (code, nome, bandiera) values ({lit(code)}, {lit(nome)}, {lit(bandiera(iso))}) on conflict (code) do nothing;")
out += parti
out.append('''update public.club c set soldi = greatest(3000000, round(0.12 * (select coalesce(sum(valore), 0) from public.giocatori where club_id = c.id) / 100000) * 100000)
  from public.gironi g join public.categorie k on k.id = g.categoria_id where g.id = c.girone_id and k.paese = 'it' and k.livello <= 2 and c.manager_id is null;
update public.categorie k set
  gen_min = (select percentile_disc(0.1) within group (order by gen) from public.giocatori p join public.club c on c.id = p.club_id join public.gironi g on g.id = c.girone_id where g.categoria_id = k.id),
  gen_max = (select percentile_disc(0.9) within group (order by gen) from public.giocatori p join public.club c on c.id = p.club_id join public.gironi g on g.id = c.girone_id where g.categoria_id = k.id)
  where k.paese = 'it' and k.livello <= 2;
select k.nome as serie, count(distinct c.id) as club, count(p.id) as giocatori, round(avg(p.gen)) as forza_media
  from public.categorie k join public.gironi g on g.categoria_id = k.id join public.club c on c.girone_id = g.id join public.giocatori p on p.club_id = c.id
  where k.paese = 'it' group by k.livello, k.nome order by k.livello;''')
open(f'{ROOT}/sql/38_rose_fc27.sql', 'w', encoding='utf-8').write('\n'.join(out) + '\n')
print(tot)
