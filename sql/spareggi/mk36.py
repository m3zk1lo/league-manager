import re
T=open('35_tpl.sql').read()
def blocco(nome):
    a=T.index('create or replace function public.'+nome+'(')
    b=T.index('end $$;',a)+len('end $$;')
    return T[a:b]
def rep(s,a,b):
    assert s.count(a)==1,(a[:60],s.count(a)); return s.replace(a,b)
out=[open('36_tpl.sql').read()]
r=blocco('lm_sp_risolvi')
r=rep(r,"    if w is null and s.pari = 'supp_rig' then\n      perform public.lm_rigori(ult.id);\n      select vince into w from public.partite where id = ult.id;\n      v_nota := 'Supplementari senza gol, poi i rigori: passa '",
        "    if w is null and s.pari in ('supp_rig', 'rig') then\n      perform public.lm_rigori(ult.id);\n      select vince into w from public.partite where id = ult.id;\n      v_nota := case when s.pari = 'rig' then 'Pari: rigori, passa ' else 'Supplementari senza gol, poi i rigori: passa ' end")
r=rep(r,"  if mid is not null and s.comp = 'playoff' then\n    perform public.lm_movimento(w, s.nome || ': turno passato', 300000, ult.id);\n  end if;",
        "  if mid is not null and s.comp = 'playoff' then\n    perform public.lm_movimento(w, s.nome || ': turno passato', 300000, ult.id);\n  end if;\n  if mid is not null and s.comp = 'coppa' and s.chiave <> 'fin' then\n    perform public.lm_movimento(w, s.nome || ': turno passato', 150000 * coalesce((select peso from public.coppe where id = s.coppa_id), 1), ult.id);\n  end if;")
out.append('-- 7) chi passa: anche i rigori subito (coppe)\n'+r)
f=blocco('lm_sp_fase')
f=rep(f,"""    -- la «Coppa Italia di C» non c'è: il suo posto va alla migliore quarta dei gironi
    select t4.club_id into mq from public.gironi gg, lateral (select * from public.lm_sp_tab(gg.id) where pos = 4) t4
      where gg.categoria_id = p_cat order by t4.punti desc, t4.dr desc, t4.gf desc, t4.club_id limit 1;""",
"""    -- il posto della Coppa Italia Serie C: la vincitrice; se è già promossa o già nei playoff la finalista;
    -- se anche lei, la 4ª del girone della vincitrice. Se la coppa non c'è o non è finita: la migliore quarta.
    mq := public.lm_sp_posto_cic(p_stagione, p_cat);""")
out.append('-- 8) i playoff di Serie C usano la vincitrice della Coppa Italia Serie C\n'+'''create or replace function public.lm_sp_posto_cic(p_stagione int, p_cat int) returns int
language plpgsql stable security definer set search_path = public as $$
declare cv int; cf int; x int; p int; g int;
begin
  select s.vince, s.perde into cv, cf from public.coppe c join public.sp_sfide s on s.coppa_id = c.id and s.chiave = 'fin'
    where c.stagione_id = p_stagione and c.codice = 'cic' and c.stato = 'finita';
  if cv is not null then
    foreach x in array array[cv, cf] loop
      select t.pos, c.girone_id into p, g from public.club c, lateral (select * from public.lm_sp_tab(c.girone_id)) t where c.id = x and t.club_id = x;
      if p > 10 and g in (select id from public.gironi where categoria_id = p_cat) then return x; end if;
    end loop;
    select c.girone_id into g from public.club c where c.id = cv;
    select club_id into x from public.lm_sp_tab(g) where pos = 4;
    if x is not null then return x; end if;
  end if;
  select t4.club_id into x from public.gironi gg, lateral (select * from public.lm_sp_tab(gg.id) where pos = 4) t4
    where gg.categoria_id = p_cat order by t4.punti desc, t4.dr desc, t4.gf desc, t4.club_id limit 1;
  return x;
end $$;
'''+f)
a=blocco('lm_spareggi_avanza')
a=rep(a,"  if st.id is null then return 'nessuna stagione'; end if;\n","  if st.id is null then return 'nessuna stagione'; end if;\n  perform public.lm_coppe_ita_avanza();   -- coppe italiane\n")
out.append('-- 9) il motore fa andare avanti anche le coppe\n'+a)
out.append('''
-- 10) le funzioni interne non si chiamano dal telefono
revoke all on function public.lm_crea_coppe(int), public.lm_cup_fase(int, int), public.lm_coppe_ita_avanza(), public.lm_sp_posto_cic(int, int),
  public.lm_sp_risolvi(int), public.lm_sp_fase(int, int, int), public.lm_spareggi_avanza() from public, anon, authenticated;

select 'Coppe pronte: partiranno con la stagione nuova' as esito;
''')
open('../36_coppe_italia.sql','w').write('\n\n'.join(out)+'\n')
print('ok')
