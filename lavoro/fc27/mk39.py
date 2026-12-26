#!/usr/bin/env python3
# Genera sql/39a|b|c: campionati esteri (FC 27). Si parte dalla lega più bassa in ENG, ESP, GER, FRA (e Serie C).
import csv, glob, os
ROOT = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + '/../..')
src = open(ROOT + '/sql/mondo_vero/mk33.py').read(); ns = {'math': __import__('math'), 'hashlib': __import__('hashlib')}
exec(src[src.index('NAZ = {'):src.index('\nout = []')], ns)
exec(open(ROOT + '/lavoro/fc27/nazioni.py').read(), ns)
NAZ, lit, h, forza, bandiera = (ns[k] for k in ('NAZ','lit','h','forza','bandiera'))
COL = dict(w='#ffffff', k='#111111', r='#c8102e', b='#1d4f9c', n='#0b2a5c', s='#6cabdd', y='#ffd200', g='#1b7a3e', o='#f26522', m='#7a1f3d', p='#5b2c83', d='#c9a227')
CLUB = {}
for riga in open(ROOT + '/lavoro/fc27/club_esteri.txt', encoding='utf-8'):
    if riga.startswith('#') or not riga.strip(): continue
    n, col, citta, stadio, posti = riga.rstrip('\n').split('|')
    CLUB[n] = (COL[col[0]], COL[col[1]], citta, stadio, int(posti))
# codice paese, nome, bandiera, ordine
PAESI = [('en','Inghilterra','ENG',2),('es','Spagna','ES',3),('de','Germania','DE',4),('fr','Francia','FR',5),('pt','Portogallo','PT',6),
 ('nl','Paesi Bassi','NL',7),('be','Belgio','BE',8),('tr','Turchia','TR',9),('no','Norvegia','NO',10),('at','Austria','AT',11),('sco','Scozia','SCO',12),
 ('dk','Danimarca','DK',13),('pl','Polonia','PL',14),('ch','Svizzera','CH',15),('se','Svezia','SE',16),('ro','Romania','RO',17)]
FILE = {
 '39b': [('eng1','en',1,'Premier League'),('eng2','en',2,'Championship'),('eng3','en',3,'League One'),('esp1','es',1,'LaLiga'),('esp2','es',2,'Segunda División')],
 '39c': [('ger1','de',1,'Bundesliga'),('ger2','de',2,'2. Bundesliga'),('ger3','de',3,'3. Liga'),('fra1','fr',1,'Ligue 1'),('fra2','fr',2,'Ligue 2'),('por1','pt',1,'Primeira Liga'),('ned1','nl',1,'Eredivisie')],
 '39d': [('bel1','be',1,'Pro League'),('tur1','tr',1,'Süper Lig'),('nor1','no',1,'Eliteserien'),('aut1','at',1,'Bundesliga austriaca'),('sco1','sco',1,'Premiership'),
         ('den1','dk',1,'Superliga'),('pol1','pl',1,'Ekstraklasa'),('sui1','ch',1,'Super League'),('swe1','se',1,'Allsvenskan'),('rou1','ro',1,'SuperLiga')],
}
def guardia():
    return "do $$ begin if exists (select 1 from public.partite where stato = 'in_corso') then raise exception 'C''è una partita in corso: riprova tra qualche minuto'; end if; end $$;"

# ---- leggo le rose ----
codici, dati = set(), {}
for nome_file, leghe in FILE.items():
    for cart, paese, liv, cat in leghe:
        squadre = []
        for f in sorted(glob.glob(f'{ROOT}/dati/rose/{cart}/*.csv')):
            rows = list(csv.DictReader(open(f, encoding='utf-8'), delimiter=';'))
            cn = rows[0]['club']
            if cn not in CLUB: raise SystemExit('Manca il club ' + cn)
            codici.update(r['naz'] for r in rows); squadre.append((cn, rows))
        dati[cart] = squadre

# ---- parte A: paesi, nazioni, categorie, club, funzioni ----
A = ['-- La Scalata · Passo 23 · parte A: paesi, campionati e club esteri. Si può rifare.', guardia()]
for c in sorted(codici):
    code, nome, iso = NAZ[c]
    A.append(f"insert into public.nazioni (code, nome, bandiera) values ({lit(code)}, {lit(nome)}, {lit(bandiera(iso))}) on conflict (code) do nothing;")
for code, nome, iso, ordine in PAESI:
    A.append(f"insert into public.nazioni (code, nome, bandiera) values ({lit(code)}, {lit(nome)}, {lit(bandiera(iso))}) on conflict (code) do nothing;")
    A.append(f"insert into public.paesi (code, nome, ordine) values ({lit(code)}, {lit(nome)}, {ordine}) on conflict (code) do update set nome = excluded.nome, ordine = excluded.ordine;")
for leghe in FILE.values():
    for cart, paese, liv, cat in leghe:
        A.append(f"insert into public.categorie (paese, livello, nome, n_gironi, gen_min, gen_max) values ({lit(paese)}, {liv}, {lit(cat)}, 1, 40, 90) on conflict (paese, livello) do update set nome = excluded.nome, n_gironi = 1;")
        A.append(f"insert into public.gironi (categoria_id, numero) select id, 1 from public.categorie where paese = {lit(paese)} and livello = {liv} on conflict do nothing;")
        vals = []
        for cn, rows in dati[cart]:
            c1, c2, citta, stadio, posti = CLUB[cn]
            forma = 'classico'
            vals.append(f"({lit(cn)},{lit(citta)},{lit(c1)},{lit(c2)},{lit(stadio)},{posti})")
        A.append(f"""insert into public.club (girone_id, paese, nome, citta, colore1, colore2, stemma_forma, stemma_disegno, stadio_nome, posti, tifosi, soldi, maglia, maglia2)
  select g.id, {lit(paese)}, v.nome, v.citta, v.c1, v.c2, 'classico', 'diviso', v.stadio, v.posti, round(v.posti * {0.9 if liv == 1 else 0.75 if liv == 2 else 0.6}), 0,
    jsonb_build_object('d','unita','c1',v.c1,'c2',v.c2), jsonb_build_object('d','unita','c1',v.c2,'c2',v.c1)
  from (values\n""" + ',\n'.join(vals) + f"""\n) v(nome, citta, c1, c2, stadio, posti)
  join public.categorie k on k.paese = {lit(paese)} and k.livello = {liv} join public.gironi g on g.categoria_id = k.id
  where not exists (select 1 from public.club x where x.paese = {lit(paese)} and x.nome = v.nome);""")

A.append('''
-- carica i giocatori: una riga per giocatore "numero;nome e cognome;nazione;età;ruolo;valore", "#Club" prima di ogni squadra
create or replace function public.lm_carica_rose(p_paese text, p_testo text) returns int
language plpgsql volatile security definer set search_path = public as $$
declare riga text; f text[]; cid int; n int := 0; full_ text; v_nome text; v_cogn text; e int; v_ruolo text; val bigint; tgt int; off int[]; base int[]; q smallint[]; sh int; i int; k int; g int;
begin
  -- Windows incolla con un carattere in più a fine riga (chr 13): si toglie
  foreach riga in array string_to_array(replace(p_testo, chr(13), ''), chr(10)) loop
    if riga = '' then continue; end if;
    if left(riga, 1) = '#' then
      select id into cid from public.club where paese = p_paese and nome = substr(riga, 2);
      if cid is null then raise exception 'Manca il club %: esegui prima la parte A', substr(riga, 2); end if;
      delete from public.giocatori where club_id = cid;
      continue;
    end if;
    f := string_to_array(riga, ';');
    full_ := f[2]; e := f[4]::int; v_ruolo := f[5]; val := f[6]::bigint;
    if position(' ' in full_) > 0 then v_nome := split_part(full_, ' ', 1); v_cogn := substr(full_, length(v_nome) + 2);
    else v_nome := ''; v_cogn := full_; end if;
    tgt := greatest(42, least(92, round(50 + 14 * log(greatest(val, 1)::numeric / 300000) + least(6, greatest(0, e - 29)))));
    off := case public.lm_gruppo(v_ruolo) when 'POR' then array[8,-4,2] when 'DIF' then array[8,-4,-1] when 'CEN' then array[-2,5,-1] else array[-6,8,0] end;
    base := '{}';
    for i in 0..14 loop base := base || (off[i / 5 + 1] + (('x' || substr(md5(full_ || '|' || i), 1, 8))::bit(32)::bigint % 13)::int - 6); end loop;
    sh := 0;
    for k in 1..4 loop
      q := '{}';
      for i in 1..15 loop q := q || greatest(10, least(99, tgt + sh + base[i]))::smallint; end loop;
      g := public.lm_gen(v_ruolo, q);
      exit when g = tgt;
      sh := sh + tgt - g;
    end loop;
    insert into public.giocatori (club_id, nome, cognome, nazione, numero, eta, ruolo, gen, stelle, qualita, valore, stipendio, contratto_fino, potenziale)
      values (cid, v_nome, v_cogn, f[3], nullif(f[1], '')::smallint, e, v_ruolo, g, public.lm_stelle(g), q, val,
        greatest(100, round(val * 0.07 / 38 / 100) * 100)::int, 1 + (('x' || substr(md5(full_ || '|99'), 1, 8))::bit(32)::bigint % (case when e < 33 then 4 else 2 end))::int,
        least(95, g + greatest(0, 24 - e) * 2));
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.lm_carica_rose(text, text) from public, anon, authenticated;

-- nomi per ragazzi del vivaio e svincolati: presi dai giocatori veri di quella nazione
create or replace function public.lm_nomi(naz text, out nomi text[], out cognomi text[])
language plpgsql stable security definer set search_path = public as $$
begin
  select array_agg(distinct g.nome) filter (where g.nome <> ''), array_agg(distinct g.cognome) into nomi, cognomi from public.giocatori g where g.nazione = naz;
  if coalesce(array_length(nomi, 1), 0) < 10 or coalesce(array_length(cognomi, 1), 0) < 10 then
    select array_agg(distinct g.nome) filter (where g.nome <> ''), array_agg(distinct g.cognome) into nomi, cognomi from public.giocatori g;
  end if;
end $$;
revoke all on function public.lm_nomi(text) from public, anon, authenticated;

-- si inizia solo dove c'è una scala da salire
create or replace function public.lm_trg_paese_iniziale() returns trigger language plpgsql as $$
begin
  if new.paese not in ('it','en','es','de','fr') then raise exception 'La carriera inizia in Italia, Inghilterra, Spagna, Germania o Francia'; end if;
  return new;
end $$;
drop trigger if exists paese_iniziale on public.manager;
create trigger paese_iniziale before insert on public.manager for each row execute function public.lm_trg_paese_iniziale();
''')
# all'estero salgono e scendono 3 (così i campionati restano della stessa grandezza)
s35 = open(ROOT + '/sql/35_spareggi.sql', encoding='utf-8').read()
i = s35.index('create or replace function public.lm_sp_esito'); j = s35.index('end $$;', i) + len('end $$;')
esito = s35[i:j]
vecchio = "if p_pos <= 2 and p_liv > 1 then return 'su'; end if;"
assert vecchio in esito
A.append('-- all\'estero salgono 3 e scendono 3\n' + esito.replace(vecchio, "if p_pos <= 3 and p_liv > 1 then return 'su'; end if;"))
# obiettivi della società all'estero: niente playoff, salgono le prime 3
i = s35.index('create or replace function public.lm_obiettivo_calc'); j = s35.index('end $$;', i) + len('end $$;')
ob = s35[i:j]
punto = "  return case\n"
assert punto in ob and 'declare r int; liv int; n int; ult boolean;' in ob
ob = ob.replace('ult boolean;', "ult boolean; estero boolean;").replace(punto,
  "  select c.paese <> 'it' into estero from public.club c where c.id = p_club;\n"
  "  if estero and liv > 1 and r <= 3 then return jsonb_build_object('max', 3, 'testo', 'Promozione (primi 3)'); end if;\n"
  "  if estero and liv > 1 and r <= round(n * 0.4) then return jsonb_build_object('max', round(n * 0.4)::int, 'testo', 'Zona alta (primi ' || round(n * 0.4) || ')'); end if;\n"
  "  if estero and liv > 1 and r <= round(n * 0.6) then return jsonb_build_object('max', round(n * 0.6)::int, 'testo', 'Metà classifica (primi ' || round(n * 0.6) || ')'); end if;\n"
  "  if estero and liv > 1 then return jsonb_build_object('max', n - 3, 'testo', 'Salvezza (primi ' || (n - 3) || ')'); end if;\n" + punto, 1)
A.append(ob)
A.append("select 'Parte A fatta: ' || count(*) || ' club in tutto' as esito from public.club;")
open(f'{ROOT}/sql/39a_estero_club.sql', 'w', encoding='utf-8').write('\n'.join(A) + '\n')

# ---- parti B, C, D: giocatori ----
tot = 0
for nome_file, leghe in FILE.items():
    P = [f'-- La Scalata · Passo 23 · parte {nome_file[-1].upper()}: giocatori. Va dopo la parte A. Si può rifare.', guardia()]
    for cart, paese, liv, cat in leghe:
        T = []
        for cn, rows in dati[cart]:
            T.append('#' + cn)
            for r in rows:
                T.append(';'.join([r['numero'].strip(), r['nome'].strip().replace(';', ' '), NAZ[r['naz']][0], r['eta'], r['ruolo'], r['valore']])); tot += 1
        testo = '\n'.join(T)
        assert '$r$' not in testo
        P.append(f"select {lit(cat)} as campionato, public.lm_carica_rose({lit(paese)}, $r$\n{testo}\n$r$) as giocatori;")
    if nome_file == '39d':
        P.append('''update public.club c set soldi = greatest(case when k.livello = 1 then 3000000 else 1500000 end,
    round(0.12 * (select coalesce(sum(valore), 0) from public.giocatori where club_id = c.id) / 100000) * 100000)
  from public.gironi g join public.categorie k on k.id = g.categoria_id where g.id = c.girone_id and k.paese <> 'it' and c.manager_id is null;
update public.categorie k set
  gen_min = (select percentile_disc(0.1) within group (order by gen) from public.giocatori p join public.club c on c.id = p.club_id join public.gironi g on g.id = c.girone_id where g.categoria_id = k.id),
  gen_max = (select percentile_disc(0.9) within group (order by gen) from public.giocatori p join public.club c on c.id = p.club_id join public.gironi g on g.id = c.girone_id where g.categoria_id = k.id)
  where k.paese <> 'it';
insert into public.classifica (club_id, girone_id) select id, girone_id from public.club on conflict do nothing;
select 'Campionati esteri pronti: ' || (select count(*) from public.club) || ' club e ' || (select count(*) from public.giocatori) || ' giocatori in tutto' as esito;''')
    open(f'{ROOT}/sql/{nome_file}_estero_giocatori.sql', 'w', encoding='utf-8').write('\n'.join(P) + '\n')
print('giocatori', tot)
