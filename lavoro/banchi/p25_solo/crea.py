# demo «Online o carriera da solo»: usa lo stile e le icone del gioco vero
import re,csv,json,glob,os
R='../../../';g=open(R+'gioco/index.html').read()
css=re.search(r'<style>(.*?)</style>',g,re.S).group(1)
righe=g.split('\n');i=next(n for n,l in enumerate(righe) if l.startswith('const DG='));j=next(n for n,l in enumerate(righe) if l.startswith('const ic='))
ico='\n'.join(righe[i:j+1])
club=[];import math
NOMI={'ita':'Italia','eng':'Inghilterra','esp':'Spagna','ger':'Germania','fra':'Francia','por':'Portogallo','ned':'Olanda','bel':'Belgio','tur':'Turchia','sco':'Scozia','aut':'Austria','den':'Danimarca','nor':'Norvegia','pol':'Polonia','rou':'Romania','sui':'Svizzera','swe':'Svezia'}
SERIE={'ita1':'Serie A','ita2':'Serie B','ita3a':'Serie C · girone A','ita3b':'Serie C · girone B','ita3c':'Serie C · girone C','eng1':'Premier League','eng2':'Championship','eng3':'League One','esp1':'LaLiga','esp2':'Segunda','ger1':'Bundesliga','ger2':'2. Bundesliga','ger3':'3. Liga','fra1':'Ligue 1','fra2':'Ligue 2'}
camp=[]
for d in sorted(os.listdir(R+'dati/rose'),key=lambda x:(list(NOMI).index(x[:3]) if x[:3] in NOMI else 99,x)):
    if d=='coppe': continue
    ids=[]
    for f in sorted(glob.glob(R+'dati/rose/'+d+'/*.csv')):
        r=list(csv.reader(open(f),delimiter=';'))
        if r and r[0][0].lower()=='club': r=r[1:]
        att=[x[2] for x in r if x[3] in('ATT','AS','AD','COC')];alt=[x[2] for x in r if x[3] in('CC','ES','ED','DC')]
        val=sorted((int(re.sub(r'\D','',x[6]) or 0) for x in r),reverse=True)[:16]
        v=max(sum(val)/max(len(val),1),25000)
        ids.append(len(club));club.append({'n':r[0][0],'m':att[:5]+alt[:3],'f':round(max(45,min(90,50+14*math.log10(v/300000))),1)})
    camp.append({'p':NOMI[d[:3]],'n':SERIE.get(d,'Prima divisione'),'c':ids})
h=open('tpl.html').read().replace('/*CSS*/',css).replace('/*ICONE*/',ico).replace('/*CLUB*/',json.dumps(club,ensure_ascii=False)).replace('/*CAMP*/',json.dumps(camp,ensure_ascii=False))
open('index.html','w').write(h)
