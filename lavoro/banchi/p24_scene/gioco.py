# genera gioco/scene.js dalla demo (demo.html): python3 gioco.py
import re,os
d=open('demo.html').read()
s=d[d.index('<script>')+8:d.rindex('</script>')]
def r(a,b,n=1):
    global s
    assert s.count(a)>=1,a[:80]; s=s.replace(a,b) if n==0 else s.replace(a,b,n)
r("const C=document.getElementById('c'),","const C=document.createElement('canvas'),")
# tutto quello che serve solo alla demo se ne va
i=s.index('const DISEGNI=');j=s.index("let cur='gol'",i);s=s[:i]+s[j:]
i=s.index("AZ.fallo.F=1.15;const nomi=");s=s[:i]+"AZ.fallo.F=1.15;\n"
# testi veri
r('g.fillText("Rossi  67\'",','g.fillText(I.nome+"  "+I.min,')
r("g.fillText('2 - 1',","g.fillText(I.punt,")
r('g.fillText("67\'",185,51)','g.fillText(I.min,185,51)')
r("g.fillRect(x+10,y,A.t.length>9?440:360,64)","g.fillRect(x+10,y,larga(A),64)")
r("function scritta(A,k){","function larga(A){g.save();g.font='900 34px system-ui';let w=g.measureText(A.t).width;g.font='700 19px system-ui';w+=g.measureText(I.nome+'  '+I.min).width+52;g.restore();return Math.max(360,w)}\nfunction scritta(A,k){")
r("num('9',360,","num(String(I.numEsce),360,"); r("num('17',507,","num(String(I.numEntra),507,")
r("g.fillText('CAMBIO  67\\'',","g.fillText('CAMBIO  '+I.min,")
r("g.fillText('▼ Esce  Rossi',","g.fillText('▼ Esce  '+I.esce,")
r("g.fillText('▲ Entra  Bianchi',","g.fillText('▲ Entra  '+I.nome,")
r("g.fillRect(x+10,y,310,82)","g.fillRect(x+10,y,360,82)")
r("x+26,y+50);","x+26,y+50,335);"); r("x+26,y+70)","x+26,y+70,335)")
r("col=[c?`rgb(${c})`:'#e0267a',","col=[c?c.a:'#e0267a',")
# nome e numero sulla schiena
i=s.index('function stampa(');j=s.index('for(const k in RG){RG[k].img=new Image()',i)
s=s[:i]+"""function stampa(p,n,rot){const c=p.spr,q=c.getContext('2d'),kit=COPPIE[coppia][1];let col='#fff',bordo='#0008';if(kit&&lum(kit.a)>150){col='#101828';bordo='#fff9'}
 q.save();q.globalCompositeOperation='source-atop';q.translate(n[0]-p.box[0],n[1]-p.box[1]);q.rotate(rot);q.textAlign='center';q.textBaseline='middle';q.lineJoin='round';
 if(kit&&DUE.includes(kit.d)){q.fillStyle=kit.a;q.beginPath();q.roundRect(-68,-88,136,200,18);q.fill()}
 q.fillStyle=col;q.strokeStyle=bordo;
 for(const[t,f,y,w,mw]of[[String(I.nome).toUpperCase(),'38px KitNome,system-ui',-60,4,128],[String(I.num),'800 150px KitNum,system-ui',42,8,150]]){q.font=f;q.lineWidth=w;q.strokeText(t,0,y,mw);q.fillText(t,0,y,mw)}q.restore()}
"""+s[j:]
# i 16 disegni delle divise
i=s.index(' const s=a=>a.slice().sort');j=s.index(' for(let i=0,j=0;j<n;j++,i+=4){const m=M[j];if(!m)continue;const col=due(',i)
s=s[:i]+""" const s=a=>a.slice().sort((x,y)=>x-y),X=s(xs),Y=s(ys),x0=X[X.length*.03|0]||0,x1=X[X.length*.97|0]||c.width,y0=Y[Y.length*.02|0]||0,y1=Y[Y.length*.98|0]||c.height;
 const cx=(x0+x1)/2,cy=(y0+y1)/2,S=Math.max(1,Math.min(x1-x0,y1-y0))/150,mod=(a,b)=>((a%b)+b)%b;
 const rgb=h=>[1,3,5].map(i=>parseInt(h.slice(i,i+2),16)),A=rgb(kit.a),B=rgb(kit.b);
 // stesse misure di divise.js (maglia larga 200, alta 230)
 const F={strisce:(u,v)=>mod(u-6,25)<12.5,fini:u=>mod(u-15,10)<3.5,larghe:u=>(u>72&&u<90)||(u>110&&u<128),cerchi:(u,v)=>mod(v-40,34)<17,meta:u=>u>100,quarti:(u,v)=>u>100?v<112:v>=112,
  centrale:u=>u>80&&u<120,petto:(u,v)=>v>88&&v<118,diagonale:(u,v)=>{const l=45+(190-v)*.515;return u>=l&&u<l+32},vu:(u,v)=>{const x=Math.abs(u-100);return x<55&&v>112-x*1.22&&v<138-x*1.24},
  spalle:(u,v)=>v<62,fianchi:(u,v)=>Math.abs(u-100)>30&&v>80,scacchi:(u,v)=>(Math.floor(v/22)+Math.floor((u+10)/22))%2===0,gessato:u=>mod(u-18,12)<2}[kit.d];
 const due=(x,y)=>{const u=100+(x-cx)/S,v=117+(y-cy)/S;return kit.d==='sfumata'?false:F?F(u,v):false};
 const sf=y=>kit.d==='sfumata'?lim(((117+(y-cy)/S)/230-.25)/.6):0;
"""+s[j:]
r("const col=due(j%c.width,j/c.width|0)?B:A;","const t=sf(j/c.width|0),col=t?A.map((a,k)=>a+(B[k]-a)*t):due(j%c.width,j/c.width|0)?B:A;")
coda="""
// ---- collegamento con la partita ----
const rgbA=h=>[1,3,5].map(i=>parseInt(String(h||'#888888').slice(i,i+2),16));
const tutte=[FOTO,...[DU,FL,YG,XL,YF,IN,RG,GL,QU,AR].flatMap(o=>o?Object.values(o).map(x=>x.img).filter(Boolean):[]),ES.img,AR.ig,AR.ir];
FOTO.src=__FOTO__;
const carica=Promise.all(tutte.map(i=>i.complete&&i.width?1:new Promise(ok=>{i.addEventListener('load',ok,{once:true});i.addEventListener('error',ok,{once:true})})));
let pronta=false;carica.then(()=>{pronta=true});
// quali foto ricolorare per ogni scena
const VESTI={gol:()=>{prepara();vestiEsu()},palo:prepara,traversa:prepara,fuori:prepara,parata:prepara,rgol:()=>{prepara();vestiRig()},rpar:()=>{prepara();vestiRig()},rpal:()=>{prepara();vestiRig()},rfuo:()=>{prepara();vestiRig()},fallo:vestiFallo,espulsione:vestiDuro,infortunio:()=>{vestiFallo();vestiInf()},fuorigioco:()=>{vesti();vestiFallo()},cambio:()=>{}};
return{ pronta:()=>pronta, carica,
 // scena: una di VESTI; o: {nome,num,min,punt,esce,numEsce,numEntra,att:{d,a,b},dif:{d,a,b},gk:'#rrggbb'}
 play(scena,o,dove){if(!pronta||!AZ[scena])return false;cancelAnimationFrame(raf);
  Object.assign(I,{nome:'',num:'',min:'',punt:'',esce:'',numEsce:'',numEntra:''},o);
  COPPIE[0]=[o.dif||null,o.att||null];coppia=0;MAGLIE[0][1]=o.gk?rgbA(o.gk):null;maglia=0;
  for(const k in AZ)AZ[k].pronto=null;BG=null;dopoGol=false;cur=scena;t0=0;
  if(VESTI[scena])VESTI[scena]();
  dove.appendChild(C);raf=requestAnimationFrame(frame);return true},
 stop(){cancelAnimationFrame(raf)}}
"""
foto=re.search(r"FOTO\.onload=.*?FOTO\.src=('data:[^']+');",d,re.S)
assert foto
coda=coda.replace('__FOTO__',foto.group(1))
s=re.sub(r"const mg=document\.getElementById\('mg'\);.*$","",s,flags=re.S)
out="/* La Scalata · scene delle azioni (foto su schermo verde). Generato da lavoro/banchi/p24_scene/gioco.py: non modificare a mano. */\nwindow.SC=(function(){\nconst I={},DUE=['strisce','larghe','cerchi','meta','quarti','scacchi','centrale','diagonale','fini','gessato'];\n"+s+coda+"})();\n"
open('../../../gioco/scene.js','w').write(out)
