import subprocess, sys
def fdef(sig):
    # versioni di prima del passo 19 (copiate dal database), così il file si può rigenerare
    return open('orig/'+sig.split('.')[1].split('(')[0]+'.sql').read().strip()
def rep(s,a,b):
    assert s.count(a)==1,(a[:60],s.count(a)); return s.replace(a,b)
out=[open('35_tpl.sql').read()]
# lm_chiudi: le partite di spareggio non toccano la classifica
s=fdef('public.lm_chiudi(bigint)')
s=rep(s,"  elsif p.coppa_id is null then\n","  elsif p.sfida_id is not null then\n    null;   -- spareggio: chi passa lo decide lm_sp_risolvi\n  elsif p.coppa_id is null then\n")
out.append('-- 15) lm_chiudi: gli spareggi non toccano la classifica\n'+s+';')
# lm_tick
s=fdef('public.lm_tick()')
s=rep(s,"tt int := 0;","tt int := 0; sp int := 0;")
s=rep(s,"select id, coppa_id, amichevole, torneo_id from","select id, coppa_id, amichevole, torneo_id, sfida_id from")
s=rep(s,"elsif r.coppa_id is null then perform public.lm_incassi(r.id);","elsif r.sfida_id is not null then perform public.lm_sp_incassi(r.id); sp := sp + 1;\n    elsif r.coppa_id is null then perform public.lm_incassi(r.id);")
s=rep(s,"  if tt > 0 then perform public.lm_tornei_avanza(); end if;","  if tt > 0 then perform public.lm_tornei_avanza(); end if;\n  if c > 0 then perform public.lm_spareggi_avanza(); end if;   -- fine campionato o turno di spareggio finito")
out.append('-- 16) lm_tick: incassi degli spareggi e turno dopo\n'+s+';')
# trigger premi: niente carta Bronzo negli spareggi
s=fdef('public.lm_trg_partita()')
s=rep(s,"if vinto and new.coppa_id is null then","if vinto and new.coppa_id is null and new.sfida_id is null then")
out.append('-- 17) premi: la carta Bronzo solo per le vittorie in campionato\n'+s+';')
s=fdef('public.lm_trg_carriera()')
s=rep(s,"if new.coppa_id is not null then continue; end if;","if new.coppa_id is not null or new.sfida_id is not null then continue; end if;")
out.append('-- 18) fiducia: si muove solo in campionato (non negli spareggi)\n'+s+';')
# fine stagione
s=fdef('public.lm_fine_stagione()')
a=s.index("  -- 1) piazzamenti"); b=s.index("  delete from mov where a is null;")
nuovo='''  -- 0) prima si finiscono playoff, playout e spareggi
  perform public.lm_spareggi_avanza();
  if exists (select 1 from public.categorie kc where exists (select 1 from public.gironi gg join public.partite pp on pp.girone_id = gg.id where gg.categoria_id = kc.id and pp.stagione_id = st.id)
             and not exists (select 1 from public.sp_cat sc where sc.stagione_id = st.id and sc.categoria_id = kc.id and sc.finito)) then
    return 'Ci sono ancora playoff o playout da giocare';
  end if;

  -- 1) piazzamenti (gli spareggi della Serie A decidono chi sta sopra)
  create temp table pzt on commit drop as
    select c.club_id, ca.id cat, ca.paese, ca.livello, c.girone_id,
      (row_number() over (partition by c.girone_id order by c.punti desc, c.gol_fatti - c.gol_subiti desc, c.gol_fatti desc, c.vinte desc, c.club_id))::int pos,
      (count(*) over (partition by c.girone_id))::int n,
      ca.livello >= (select max(livello) from public.categorie x where x.paese = ca.paese) ultima, null::text ves
    from public.classifica c join public.gironi gi on gi.id = c.girone_id join public.categorie ca on ca.id = gi.categoria_id;
  for r in select * from public.sp_sfide where stagione_id = st.id and comp = 'spareggio' and vince is not null loop
    select pos into k from pzt where club_id = r.a; select pos into i from pzt where club_id = r.b;
    update pzt set pos = case when club_id = r.vince then least(k, i) else greatest(k, i) end where club_id in (r.a, r.b);
  end loop;
  update pzt set ves = public.lm_sp_esito(st.id, pzt.club_id, pzt.cat, pzt.paese, pzt.livello, pzt.pos, pzt.n, pzt.ultima);
  delete from public.piazzamenti where stagione_id = st.id;
  insert into public.piazzamenti (stagione_id, club_id, paese, livello, posizione, esito)
    select st.id, pzt.club_id, pzt.paese, pzt.livello, pzt.pos, pzt.ves from pzt;

  -- 2) trofei del campionato (e della finale playoff non serve: la promozione è il premio)
  insert into public.trofei (club_id, coppa, nome, colore, stagione_id)
    select pz.club_id, 'campionato', ca.nome || case when ca.n_gironi > 1 then ' · girone ' || chr(64 + gi.numero) else '' end, '#ffd700', st.id
    from public.piazzamenti pz join public.club c on c.id = pz.club_id join public.gironi gi on gi.id = c.girone_id join public.categorie ca on ca.id = gi.categoria_id
    where pz.stagione_id = st.id and pz.posizione = 1;

  -- 3) chi sale e chi scende (dai verdetti veri)
  create temp table mov (club_id int primary key, paese text, da int, a int, girone_vecchio int) on commit drop;
  insert into mov
    select pz.club_id, pz.paese, pz.livello,
      case when pz.esito = 'su' then pz.livello - 1 when pz.esito = 'giu' then pz.livello + 1 end,
      c.girone_id
    from public.piazzamenti pz join public.club c on c.id = pz.club_id
    where pz.stagione_id = st.id;
'''
s=s[:a]+nuovo+s[b:]
out.append('-- 19) fine stagione: aspetta gli spareggi e usa i verdetti veri\n'+s+';')
out.append('''
-- 20) le funzioni interne non si chiamano dal telefono
revoke all on function public.lm_sp_tab(int), public.lm_sp_rank(int), public.lm_sp_quando(int, int),
  public.lm_sp_crea(int, int, int, text, int, text, text, int, int, int, text, text, boolean, timestamptz),
  public.lm_sp_supp(int, int), public.lm_sp_risolvi(int), public.lm_sp_incassi(bigint), public.lm_sp_fase(int, int, int),
  public.lm_spareggi_avanza(), public.lm_sp_esito(int, int, int, text, int, int, int, boolean) from public, anon, authenticated;

-- 21) se un campionato è già finito, partono subito
select public.lm_spareggi_avanza() as spareggi;
''')
open('../35_spareggi.sql','w').write('\n\n'.join(out)+'\n')
print('ok')
