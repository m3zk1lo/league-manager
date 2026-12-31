# demo «Online o carriera da solo»: usa lo stile e le icone del gioco vero
import re,csv,json,glob,os
R='../../../';g=open(R+'gioco/index.html').read()
css=re.search(r'<style>(.*?)</style>',g,re.S).group(1)
righe=g.split('\n');i=next(n for n,l in enumerate(righe) if l.startswith('const DG='));j=next(n for n,l in enumerate(righe) if l.startswith('const ic='))
ico='\n'.join(righe[i:j+1])
club=[]
for f in sorted(glob.glob(R+'dati/rose/ita3a/*.csv')):
    r=list(csv.reader(open(f),delimiter=';'))
    if r and r[0][0].lower()=='club': r=r[1:]
    att=[x[2] for x in r if x[3] in('ATT','AS','AD','COC')] ; alt=[x[2] for x in r if x[3] in('CC','ES','ED','DC')]
    val=sorted((int(re.sub(r'\D','',x[6]) or 0) for x in r),reverse=True)[:16]
    club.append({'n':r[0][0],'m':att[:5]+alt[:3],'v':sum(val)})
o=sorted(c['v'] for c in club)
for c in club: c['f']=round(44+8*o.index(c.pop('v'))/(len(o)-1))
h=open('tpl.html').read().replace('/*CSS*/',css).replace('/*ICONE*/',ico).replace('/*CLUB*/',json.dumps(club,ensure_ascii=False))
open('index.html','w').write(h)
