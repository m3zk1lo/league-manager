import json
K=json.load(open('k.json')); s=open('real.html').read()
def r(a,b):
    global s
    assert a in s,a; s=s.replace(a,b,1)
box=K['box']; sc=K['s']
pt=lambda x,y:[round((x-box[0])*sc,1),round((y-box[1])*sc,1)]
anchor=pt(1178,235); foot=pt(235,630)
# scene: camere e portiere. k = [inizio, fine] come [x, y, rotazione]
r("cam:[[1,1.35,-2.9],[2.7,1.78,1.2],1.4]","cam:[[.7,1.35,-4.5],[2.45,1.6,.7],1.38],k:[[.9,1.85,-.55],[2.5,1.4,0],[2.7,1.2,.18]]")
r("cam:[[1.5,1.15,-3.4],[3.25,1.3,0],1.5]","cam:[[1,1.2,-4.5],[2.5,1.35,0],1.35],k:[[1.1,1.85,-.55],[3.05,1.25,.05],[3.15,1.12,.18]]")
r("cam:[[-.2,.9,-3.7],[.95,2.15,0],1.5]","cam:[[-.4,1,-4.6],[.6,1.8,0],1.35],k:[[-.2,1.85,-.6],[1.05,1.95,-.42],[.98,1.7,-.3]]")
r("cam:[[1.7,1.4,-4.6],[3.6,1.75,.3],1.35]","cam:[[1.5,1.4,-5],[3.2,1.7,.3],1.3],k:[[1.4,1.85,-.55],[3.4,1.7,-.05],[3.45,1.28,.15]]")
r("let cur='gol'","""AZ.parata={t:'PARATA',c:'#ffd23f',cam:[[.8,1.3,-4.7],[2.35,1.55,0],1.35],k:[[1,1.85,-.55],[2.88,1.72,0],[3,1.25,.2]],path:[[.9,.4,-5],[2.2,2.5,-2],[2.95,1.74,-.28]],F:.85,after:[[2.95,1.74,-.28],[3.7,2.55,-.5],[4.9,1.7,-1.1]],save:true};
// ---- portiere: foto ritagliata ----
const FOTO=new Image(),ANC=%s,MPP=2.45/900,MAGLIE=[['Blu',null],['Giallo',[245,200,20]],['Arancio',[240,110,30]],['Rosso',[205,35,45]],['Grigio',[140,148,160]]];
let SPR=null,maglia=0;
function prepara(){const c=document.createElement('canvas');c.width=FOTO.width;c.height=FOTO.height;const q=c.getContext('2d');q.drawImage(FOTO,0,0);const col=MAGLIE[maglia][1];
 if(col){const d=q.getImageData(0,0,c.width,c.height),p=d.data;for(let i=0;i<p.length;i+=4){const R=p[i],G=p[i+1],B=p[i+2];if(B>30&&B-R>14&&B>=G){const l=(.3*R+.5*G+.2*B)/105;const m=lim(((B-R)/B-.25)/.25)*lim((B-R-14)/10);for(let j=0;j<3;j++)p[i+j]=p[i+j]*(1-m)+Math.min(255,col[j]*l)*m}}q.putImageData(d,0,0)}
 SPR=c}
function statoPortiere(A,T){const k=A.k,u=ease(lim((T-.22)/(A.F-.22))),v=lim((T-A.F)/1),m=V.mix([k[0][0],k[0][1],0],[k[1][0],k[1][1],0],u);
 let x=m[0],y=m[1]+Math.sin(u*3.14)*.12,rot=k[0][2]*(1-u)+k[1][2]*u;
 if(v>0){const w=v*v;x+=(k[2][0]-k[1][0])*ease(v);y+=(k[2][1]-k[1][1])*w;rot+=(k[2][2]-k[1][2])*v}
 return{x,y,rot,u}}
function disegnaPortiere(A,T){const z=-.05,S=statoPortiere(A,T);
 const metti=(st,al)=>{const q=P([st.x,st.y,z]),px=K.f/q[2]*MPP;g.save();g.globalAlpha=al;g.translate(q[0],q[1]);g.rotate(st.rot);g.drawImage(SPR,-ANC[0]*px,-ANC[1]*px,SPR.width*px,SPR.height*px);g.restore()};
 const o=P([S.x-1,0,z]);g.fillStyle=`rgba(0,0,0,${Math.max(.1,.42-S.y*.14)})`;g.beginPath();g.ellipse(o[0],o[1],K.f/o[2]*.85,K.f/o[2]*.1,0,0,7);g.fill();
 if(T>.3&&T<A.F)for(let i=3;i>0;i--)metti(statoPortiere(A,T-i*.025),.12);
 metti(S,1)}
let cur='gol'""" % json.dumps(anchor))
r("if(dietro){disegna();porta(vw,A.wood)}else{porta(vw,A.wood);disegna()}",
  "if(dietro){disegna();porta(vw,A.wood);disegnaPortiere(A,T)}else{porta(vw,A.wood);if(pos[2]<-.05){disegnaPortiere(A,T);disegna()}else{disegna();disegnaPortiere(A,T)}}\n if(A.save&&dopo>0&&dopo<.35){const h=P(A.path[2]),k=dopo/.35;rs=5;for(let i=0;i<40;i++){const a=rnd()*6.28,d=(30+rnd()*90)*ease(k);g.fillStyle=`rgba(255,255,255,${(1-k)*rnd()})`;g.beginPath();g.arc(h[0]+Math.cos(a)*d,h[1]+Math.sin(a)*d,1+rnd()*2.5,0,7);g.fill()}}")
r("const R=A.F-.14,","const R=A.F-.14,")
r("nomi={gol:'⚽ Gol',","nomi={gol:'⚽ Gol',parata:'🧤 Parata',")
r('<div class="r" id="az"></div>','<div class="r" id="az"></div><p>Maglia del portiere</p><div class="r" id="mg"></div>')
r("C.onclick=parti;tasti();parti();","""function maglie(){mg.innerHTML='';MAGLIE.forEach((m,i)=>{const b=document.createElement('button');b.textContent=m[0];if(i===maglia)b.className='on';b.onclick=()=>{maglia=i;prepara();maglie();parti()};mg.appendChild(b)})}
const mg=document.getElementById('mg');C.onclick=parti;tasti();
FOTO.onload=()=>{prepara();maglie();parti()};FOTO.src='%s';""" % K['src'])
r('button{flex:1 1 90px;','button{flex:1 1 80px;')
open('index.html','w').write(s)

# ---------- contrasto ----------
D=json.load(open('d.json'))
s=open('index.html').read()
r("let cur='gol'","""AZ.contrasto={t:'CONTRASTO',c:'#19c37d',cam:[[.15,.95,-5],[.15,.88,0],1.45],F:.8,duel:true};
AZ.fallo={t:'FALLO',c:'#ffd21f',cam:[[.15,.95,-5],[.15,.88,0],1.45],F:.8,duel:true,giallo:true};
const DU={att:__ATT__,dif:__DIF__},COPPIE=[[null,null],[[205,35,45],[240,240,240]],[[245,200,20],[40,90,200]],[[35,35,40],[240,110,30]]];
let coppia=0;
function tingi(img,col,quale){const c=document.createElement('canvas');c.width=img.width;c.height=img.height;const q=c.getContext('2d');q.drawImage(img,0,0);if(!col)return c;
 const d=q.getImageData(0,0,c.width,c.height),p=d.data;for(let i=0;i<p.length;i+=4){const R=p[i],G=p[i+1],B=p[i+2];let m,l;
  if(quale==='dif'){if(!(B>30&&B-R>14&&B>=G))continue;m=lim(((B-R)/B-.25)/.25)*lim((B-R-14)/10);l=(.3*R+.5*G+.2*B)/105}
  else{if(!(R>50&&R-G>25&&B>G+4))continue;m=lim((B-G-4)/18)*lim((R-G-25)/20);l=(.3*R+.5*G+.2*B)/100}
  for(let j=0;j<3;j++)p[i+j]=p[i+j]*(1-m)+Math.min(255,col[j]*Math.min(1.25,l))*m}
 q.putImageData(d,0,0);return c}
function vesti(){for(const[k,i]of[['dif',0],['att',1]])if(DU[k].img&&DU[k].img.complete&&DU[k].img.width)DU[k].spr=tingi(DU[k].img,COPPIE[coppia][i],k)}
for(const k in DU){DU[k].img=new Image();DU[k].img.onload=vesti;DU[k].img.src=DU[k].src}
function duello(A,T,el){const MP=1.8/540,dopo=T-A.F,u=lim(T/A.F),k=Math.max(0,dopo),e=ease(u);
 const metti=(p,dx,dy,al)=>{const w=[(p.box[0]-600)*MP+dx,(684-p.box[1])*MP+dy,0],q=P(w),px=K.f/q[2]*MP;g.globalAlpha=al;g.drawImage(p.spr,q[0],q[1],p.spr.width*px,p.spr.height*px);g.globalAlpha=1};
 const omb=(x,l,al)=>{const q=P([x,0,0]);g.fillStyle=`rgba(0,0,0,${al})`;g.beginPath();g.ellipse(q[0],q[1],K.f/q[2]*l,K.f/q[2]*l*.1,0,0,7);g.fill()};
 const dif=t=>-1.9*Math.pow(1-lim(t/A.F),1.7)+.28*ease(lim((t-A.F)/.9));
 const att=t=>[-.75*(1-lim(t/A.F))+.55*ease(lim((t-A.F)/1)),Math.sin(lim((t-A.F+.35)/.8)*3.14)*.09-.17*lim((t-A.F-.3)/.5)-.17*(1-lim((t-A.F+.45)/.2))];
 const dx=dif(T),[ax,ay]=att(T);
 omb(ax+.45,.42,.3-ay*.5);omb(dx-.55,.95,.42);
 if(T>.15&&T<A.F+.1)for(let i=3;i>0;i--)metti(DU.dif,dif(T-i*.03),0,.12);
 metti(DU.att,ax,ay,1);metti(DU.dif,dx,0,1);
 // erba che schizza
 rs=31;if(T>.35)for(let i=0;i<90;i++){const nato=.35+rnd()*.75,eta=T-nato,vx=.3+rnd()*1.4,vy=.5+rnd()*1.5,z0=rnd()*.3-.15;if(eta<0||eta>.6)continue;const q=P([dif(nato)+.15-rnd()*.5+vx*eta*.5,Math.max(0,vy*eta-3.2*eta*eta),z0]);g.fillStyle=`hsla(${105+rnd()*30},45%,${28+rnd()*30}%,${1-eta/.6})`;g.fillRect(q[0],q[1],2+rnd()*3,1.5+rnd()*3)}
 // pallone
 const BX=(796-600)*MP,BY=(684-645)*MP,pos=dopo<0?[BX-1.05*(1-u),BY+Math.abs(Math.sin(u*7))*.07*(1-u),-.01]:[BX+2.6*k,BY+Math.max(0,1.9*k-2.2*k*k),-.01-.5*k];
 ombra(pos);const q=P(pos),R=.14*K.f/q[2];sfera(-T*9-k*9,k*4);g.drawImage(SF,q[0]-R,q[1]-R,R*2,R*2);
 if(dopo>0&&dopo<.3){const h=P([BX-.12,BY,0]),f=dopo/.3;rs=8;for(let i=0;i<30;i++){const a=rnd()*6.28,d=(14+rnd()*60)*ease(f);g.fillStyle=`rgba(255,255,255,${(1-f)*rnd()})`;g.beginPath();g.arc(h[0]+Math.cos(a)*d,h[1]+Math.sin(a)*d,1+rnd()*2,0,7);g.fill()}}}
let cur='gol'""".replace("__ATT__",json.dumps(D["att"])).replace("__DIF__",json.dumps(D["dif"])))
r(" rete(A.net&&[pos[0],pos[1],2],amp);"," rete(A.net&&[pos[0],pos[1],2],amp);")
# il contrasto ha il suo disegno: niente porta
r(" const pos=dopo<0?bez(...A.path,u):bez(...A.after,ease(v));"," if(A.duel){duello(A,T,el);finale(A,dopo);if(el<3.6)raf=requestAnimationFrame(frame);return}\n const pos=dopo<0?bez(...A.path,u):bez(...A.after,ease(v));")
r("function frame(now){","""function finale(A,dopo){g.setTransform(1,0,0,1,0,0);
 const vg=g.createRadialGradient(W/2,H/2,H*.35,W/2,H/2,W*.75);vg.addColorStop(0,'#0000');vg.addColorStop(1,'#000a');g.fillStyle=vg;g.fillRect(0,0,W,H);
 const k=lim((dopo-.15)/.25);scritta(A,k);
 if(A.giallo&&k){g.save();g.globalAlpha=k;g.translate(W-92,H-70);g.rotate(.12);g.fillStyle='#ffd21f';g.shadowColor='#000a';g.shadowBlur=14;g.beginPath();g.roundRect(-24,-36,48,70,6);g.fill();g.restore()}}
function frame(now){""")
r(" const vg=g.createRadialGradient(W/2,H/2,H*.35,W/2,H/2,W*.75);vg.addColorStop(0,'#0000');vg.addColorStop(1,'#000a');g.fillStyle=vg;g.fillRect(0,0,W,H);\n scritta(A,lim((dopo-.08)/.25));\n if(el<3.6)"," finale(A,dopo);\n if(el<3.6)") if False else None
r("nomi={gol:'⚽ Gol',","nomi={contrasto:'Contrasto',fallo:'🟨 Fallo',gol:'⚽ Gol',")
r('<p>Maglia del portiere</p><div class="r" id="mg"></div>','<p>Maglia del portiere</p><div class="r" id="mg"></div><p>Maglie nel contrasto</p><div class="r"><button id="cc">Cambia colori</button></div>')
r("const mg=document.getElementById('mg');","const mg=document.getElementById('mg');document.getElementById('cc').onclick=()=>{coppia=(coppia+1)%COPPIE.length;vesti();if(!AZ[cur].duel)cur='contrasto';tasti();parti()};")
open('index.html','w').write(s)

# ---------- esultanza ----------
E=json.load(open('e.json'))
s=open('index.html').read()
r("let cur='gol'","""AZ.esultanza={t:'GOL',c:'#19c37d',cam:[[0,1.05,-3.5],[0,1.02,0],1.2],F:.5,festa:true};
const ES=__E__;ES.img=new Image();function vestiEsu(){if(ES.img.complete&&ES.img.width)ES.spr=tingi(ES.img,COPPIE[coppia][1],'att')}ES.img.onload=vestiEsu;ES.img.src=ES.src;
function esulta(A,T,el){const MP=1.82/(ES.spr.height),avv=ease(lim(el/2.1)),z=3.2*(1-avv),corsa=1-lim((el-1.9)/.7),dy=Math.abs(Math.sin(el*8.5))*.07*corsa+(1-corsa)*Math.abs(Math.sin(el*5))*.02,sw=Math.sin(el*8.5)*.025*corsa;
 // flash dei fotografi
 rs=Math.floor(el*9)*97+13;for(let i=0;i<4;i++){const x=rnd()*W,y=40+rnd()*250,rr=10+rnd()*30;const f=g.createRadialGradient(x,y,0,x,y,rr);f.addColorStop(0,'#fff');f.addColorStop(1,'#fff0');g.fillStyle=f;g.fillRect(x-rr,y-rr,rr*2,rr*2)}
 const o=P([0,0,z]),px=K.f/o[2]*MP,w=ES.spr.width*px,h=ES.spr.height*px;
 g.fillStyle='#0007';g.beginPath();g.ellipse(o[0],o[1],w*(.24-dy),w*.035,0,0,7);g.fill();
 const q=P([0,dy,z]);g.save();g.translate(q[0],q[1]);g.rotate(sw);g.drawImage(ES.spr,-w*.497,-h,w,h);g.restore();
 // coriandoli
 const c=COPPIE[coppia][1],col=[c?`rgb(${c})`:'#e0267a','#ffffff','#ffd23f','#19c37d'];rs=77;for(let i=0;i<110;i++){const x=rnd()*W,y0=-rnd()*H,v=120+rnd()*140,f=rnd()*6.28,yy=y0+el*v*1.6;if(yy<-10||yy>H)continue;g.save();g.translate(x+Math.sin(el*3+f)*14,yy);g.rotate(el*4+f);g.fillStyle=col[i%4];g.fillRect(-5,-2.5,10,5*Math.abs(Math.cos(el*6+f))+1);g.restore()}}
let cur='gol'""".replace("__E__",json.dumps(E)))
r(" if(A.duel){duello(A,T,el);"," if(A.festa){esulta(A,T,el);finale(A,dopo);if(el<4)raf=requestAnimationFrame(frame);return}\n if(A.duel){duello(A,T,el);")
r("if(cur==='gol'){","if(cur==='gol'||cur==='esultanza'){")
r("y+(cur==='gol'?21:33)","y+(cur==='gol'||cur==='esultanza'?21:33)")
r("nomi={contrasto:'Contrasto',","nomi={esultanza:'🎉 Esultanza',contrasto:'Contrasto',")
r("Maglie nel contrasto","Maglie (contrasto ed esultanza)")
r("coppia=(coppia+1)%COPPIE.length;vesti();if(!AZ[cur].duel)cur='contrasto';","coppia=(coppia+1)%COPPIE.length;vesti();vestiEsu();if(!AZ[cur].duel&&!AZ[cur].festa)cur='contrasto';")
open('index.html','w').write(s)

# ---------- dopo il gol parte l'esultanza; niente saltello; il fallo aspetta la sua foto ----------
s=open('index.html').read()
r("const MP=1.82/(ES.spr.height),avv=ease(lim(el/2.1)),z=3.2*(1-avv),corsa=1-lim((el-1.9)/.7),dy=Math.abs(Math.sin(el*8.5))*.07*corsa+(1-corsa)*Math.abs(Math.sin(el*5))*.02,sw=Math.sin(el*8.5)*.025*corsa;",
  "const MP=1.82/(ES.spr.height),z=3.2*(1-Math.sin(lim(el/2.8)*1.5708)),dy=0,sw=0;")
r("if(A.festa){esulta(A,T,el);finale(A,dopo);","if(A.festa){esulta(A,T,el);finale(A,dopo);if(dopoGol&&el<.35){g.fillStyle=`rgba(2,4,10,${1-el/.35})`;g.fillRect(0,0,W,H)}")
r("let el=(now-t0)/1000;const A=AZ[cur];","let el=(now-t0)/1000;if(cur==='gol'&&el>2.7){cur='esultanza';dopoGol=true;t0=now;el=0}const A=AZ[cur];")
r("function parti(){cancelAnimationFrame(raf);","let dopoGol=false;function parti(){if(dopoGol){dopoGol=false;if(cur==='esultanza')cur='gol'}cancelAnimationFrame(raf);")
r("b.onclick=()=>{cur=k;tasti();parti()}","b.onclick=()=>{dopoGol=false;cur=k;tasti();parti()}")
r("delete_marker","") if False else None
r("for(const k in AZ){const b=","for(const k in AZ){if(k==='fallo')continue;const b=")
open('index.html','w').write(s)

# ---------- fallo vero ----------
FA=json.load(open('f.json'))
s=open('index.html').read()
r("AZ.fallo={t:'FALLO',c:'#ffd21f',cam:[[.15,.95,-5],[.15,.88,0],1.45],F:.8,duel:true,giallo:true};","AZ.fallo={t:'FALLO',c:'#ffd21f',cam:[[.25,1,-5.8],[.25,.85,0],1.45],F:.85,fallo:true,giallo:true};")
r("if(k==='fallo')continue;","")
r("let cur='gol'","""const FL=__F__;function vestiFallo(){for(const k in FL){const i=FL[k].img;if(i&&i.complete&&i.width)FL[k].spr=tingi(i,COPPIE[coppia][k==='dif'?0:1],k)}}
for(const k in FL){FL[k].img=new Image();FL[k].img.onload=vestiFallo;FL[k].img.src=FL[k].src}
function fallo(A,T,el){const MP=1.8/540,X0=600,Y0=682,dopo=T-A.F,k=Math.max(0,dopo),u=lim(T/A.F),
 W0=(ix,iy)=>[(ix-X0)*MP,(Y0-iy)*MP],avv=-1.15*Math.pow(1-u,1.5),cade=ease(lim(k/.75));
 // i due insieme fino al contatto, poi l'attaccante vola a terra e il difensore scivola
 const metti=(p,dx,dy,rot,al)=>{const H0=W0(780,450),q=P([H0[0]+dx,H0[1]+dy,0]),px=K.f/q[2]*MP;g.save();g.globalAlpha=al;g.translate(q[0],q[1]);g.rotate(rot);g.drawImage(p.spr,(p.box[0]-780)*px,(p.box[1]-450)*px,p.spr.width*px,p.spr.height*px);g.restore()};
 const ax=avv+.1*cade,ay=-.27*cade*cade,ar=.5*cade,dx=avv+.14*cade;
 const omb=(x,l,al)=>{const q=P([x,0,0]);g.fillStyle=`rgba(0,0,0,${al})`;g.beginPath();g.ellipse(q[0],q[1],K.f/q[2]*l,K.f/q[2]*l*.09,0,0,7);g.fill()};
 omb(dx-.8,.95,.42);omb(ax+1,.6,.2+.2*cade);
 if(T>.2&&T<A.F)for(let i=3;i>0;i--){const o=-1.15*Math.pow(1-lim((T-i*.03)/A.F),1.5);metti(FL.att,o,0,0,.11);metti(FL.dif,o,0,0,.11)}
 metti(FL.att,ax,ay,ar,1);metti(FL.dif,dx,0,0,1);
 rs=53;if(T>.3)for(let i=0;i<110;i++){const nato=.3+rnd()*.8,eta=T-nato,vx=.3+rnd()*1.5,vy=.5+rnd()*1.7;if(eta<0||eta>.6)continue;const q=P([avv+W0(640,600)[0]-rnd()*.6+vx*eta*.5,Math.max(0,vy*eta-3.2*eta*eta),rnd()*.3-.15]);g.fillStyle=`hsla(${105+rnd()*30},45%,${28+rnd()*30}%,${1-eta/.6})`;g.fillRect(q[0],q[1],2+rnd()*3,1.5+rnd()*3)}
 const B=W0(850,640),pos=dopo<0?[B[0]+avv,.14+Math.abs(Math.sin(u*8))*.05,-.05]:[B[0]+1.7*ease(lim(k/1.3)),.14+Math.max(0,.9*k-1.9*k*k),-.05];
 ombra(pos);const q=P(pos),R=.14*K.f/q[2];sfera(-pos[0]*8,pos[0]*3);g.drawImage(SF,q[0]-R,q[1]-R,R*2,R*2);
 if(dopo>-.02&&dopo<.35){const c=W0(650,575),h=P([c[0],c[1],0]),f=lim(dopo/.35);g.save();g.strokeStyle=`rgba(255,255,255,${1-f})`;g.lineWidth=3;for(let i=0;i<11;i++){const a=i*.571+.3,d0=14+f*22,d1=28+f*48;g.beginPath();g.moveTo(h[0]+Math.cos(a)*d0,h[1]+Math.sin(a)*d0);g.lineTo(h[0]+Math.cos(a)*d1,h[1]+Math.sin(a)*d1);g.stroke()}g.restore()}}
let cur='gol'""".replace("__F__",json.dumps(FA)))
r(" if(A.duel){duello(A,T,el);"," if(A.fallo){const sc=dopo>0&&dopo<.3?(.3-dopo)*26:0;g.setTransform(1,0,0,1,Math.sin(el*95)*sc,Math.cos(el*80)*sc);fallo(A,T,el);finale(A,dopo);if(el<4)raf=requestAnimationFrame(frame);return}\n if(A.duel){duello(A,T,el);")
r("coppia=(coppia+1)%COPPIE.length;vesti();vestiEsu();if(!AZ[cur].duel&&!AZ[cur].festa)","coppia=(coppia+1)%COPPIE.length;vesti();vestiEsu();vestiFallo();if(!AZ[cur].duel&&!AZ[cur].festa&&!AZ[cur].fallo)")
r("Maglie (contrasto ed esultanza)","Maglie dei giocatori")
open('index.html','w').write(s)

# ---------- espulsione: fallo duro ----------
XF=json.load(open('x.json'))
s=open('index.html').read()
r("let cur='gol'","""AZ.espulsione={t:'ESPULSIONE',c:'#ff3b30',cam:[[.2,1.15,-6.1],[.2,1,0],1.45],F:.85,duro:true,rosso:true};
const XL=__X__;function vestiDuro(){for(const k in XL){const i=XL[k].img;if(i&&i.complete&&i.width)XL[k].spr=tingi(i,COPPIE[coppia][k==='dif'?0:1],k)}}
for(const k in XL){XL[k].img=new Image();XL[k].img.onload=vestiDuro;XL[k].img.src=XL[k].src}
function duro(A,T,el){const MP=1.8/540,X0=600,Y0=712,dopo=T-A.F,k=Math.max(0,dopo),u=lim(T/A.F),W0=(ix,iy)=>[(ix-X0)*MP,(Y0-iy)*MP];
 const metti=(p,piv,dx,dy,rot,al)=>{const H=W0(...piv),q=P([H[0]+dx,H[1]+dy,0]),px=K.f/q[2]*MP;g.save();g.globalAlpha=al;g.translate(q[0],q[1]);g.rotate(rot);g.drawImage(p.spr,(p.box[0]-piv[0])*px,(p.box[1]-piv[1])*px,p.spr.width*px,p.spr.height*px);g.restore()};
 // prima: il difensore piomba da sinistra, l'attaccante arriva da destra ancora dritto. Dopo: ribaltato e a terra
 const dif=t=>-1.5*Math.pow(1-lim(t/A.F),1.3)+.12*ease(lim((t-A.F)/.6));
 const att=t=>{const a=lim(t/A.F),d=Math.max(0,t-A.F),c=ease(lim(d/.9));return[.55*(1-a)+.22*c,d?Math.max(-.62,.9*d-1.8*d*d):-.12*(1-a),-.55*(1-a*a*a)+.8*c]};
 const PA=[760,450],PD=[400,540],[ax,ay,ar]=att(T),dx=dif(T);
 const omb=(x,l,al)=>{const q=P([x,0,0]);g.fillStyle=`rgba(0,0,0,${al})`;g.beginPath();g.ellipse(q[0],q[1],K.f/q[2]*l,K.f/q[2]*l*.09,0,0,7);g.fill()};
 omb(dx-.65,.8,.35);omb(ax+.7,.7,Math.max(.12,.3-ay*.4));
 if(T>.2&&T<A.F+.25)for(let i=4;i>0;i--){const t=T-i*.028,a=att(t);metti(XL.att,PA,a[0],a[1],a[2],.1);metti(XL.dif,PD,dif(t),0,0,.1)}
 metti(XL.att,PA,ax,ay,ar,1);metti(XL.dif,PD,dx,0,0,1);
 rs=67;if(T>.3)for(let i=0;i<220;i++){const nato=.3+rnd()*.85,eta=T-nato,vx=-.6+rnd()*2.6,vy=.8+rnd()*2.6;if(eta<0||eta>.7)continue;const q=P([dif(nato)+rnd()*.5+vx*eta*.6,Math.max(0,vy*eta-3.4*eta*eta),rnd()*.4-.2]);g.fillStyle=`hsla(${80+rnd()*50},${30+rnd()*25}%,${18+rnd()*32}%,${1-eta/.7})`;g.fillRect(q[0],q[1],2+rnd()*5,2+rnd()*5)}
 const B=W0(1195,600),pos=[B[0]+(dopo<0?-.9*(1-u):1.5*ease(lim(k/1.2))),B[1]-.1+(dopo<0?.0:Math.max(-B[1]+.24,.8*k-1.6*k*k)),-.05];
 ombra(pos);const q=P(pos),R=.14*K.f/q[2];sfera(-pos[0]*8,pos[0]*3);g.drawImage(SF,q[0]-R,q[1]-R,R*2,R*2);
 if(dopo>-.02&&dopo<.45){const c=W0(690,535),h=P([c[0],c[1],0]),f=lim(dopo/.45);g.save();
  const l=g.createRadialGradient(h[0],h[1],0,h[0],h[1],90);l.addColorStop(0,`rgba(255,255,255,${.9*(1-f)})`);l.addColorStop(1,'rgba(255,120,80,0)');g.fillStyle=l;g.fillRect(h[0]-90,h[1]-90,180,180);
  g.strokeStyle=`rgba(255,255,255,${1-f})`;g.lineWidth=5;rs=3;for(let i=0;i<16;i++){const a=i*.393+rnd()*.2,d0=18+f*40,d1=d0+20+rnd()*60;g.beginPath();g.moveTo(h[0]+Math.cos(a)*d0,h[1]+Math.sin(a)*d0);g.lineTo(h[0]+Math.cos(a)*d1,h[1]+Math.sin(a)*d1);g.stroke()}g.restore()}}
let cur='gol'""".replace("__X__",json.dumps(XF)))
r(" if(A.duel){duello(A,T,el);"," if(A.duro){const f=lim(dopo/.45),sc=dopo>0&&f<1?(1-f)*28:0,zz=1+(dopo>0?.09*(1-f):0);g.setTransform(zz,0,0,zz,W/2*(1-zz)+Math.sin(el*95)*sc,H/2*(1-zz)+Math.cos(el*80)*sc);g.drawImage(BG,0,0);duro(A,T,el);g.setTransform(1,0,0,1,0,0);if(dopo>0&&dopo<.09){g.fillStyle=`rgba(255,255,255,${.75*(1-dopo/.09)})`;g.fillRect(0,0,W,H)}if(dopo>0){g.fillStyle=`rgba(200,20,20,${.28*Math.max(0,1-dopo*1.6)})`;g.fillRect(0,0,W,H)}finale(A,dopo);if(el<4)raf=requestAnimationFrame(frame);return}\n if(A.duel){duello(A,T,el);")
r("if(A.giallo&&k){","if(A.rosso&&k){g.save();g.globalAlpha=k;g.translate(W-70,82);g.rotate(.12);g.fillStyle='#e8231a';g.shadowColor='#000a';g.shadowBlur=14;g.beginPath();g.roundRect(-24,-36,48,70,6);g.fill();g.restore()}\n if(A.giallo&&k){")
r("g.fillRect(x+10,y,360,64)","g.fillRect(x+10,y,A.t.length>9?440:360,64)")
r("coppia=(coppia+1)%COPPIE.length;vesti();vestiEsu();vestiFallo();if(!AZ[cur].duel&&!AZ[cur].festa&&!AZ[cur].fallo)","coppia=(coppia+1)%COPPIE.length;vesti();vestiEsu();vestiFallo();vestiDuro();if(!AZ[cur].duel&&!AZ[cur].festa&&!AZ[cur].fallo&&!AZ[cur].duro)")
r("nomi={esultanza:","nomi={espulsione:'🟥 Espulsione',esultanza:")
open('index.html','w').write(s)
# ---------- espulsione in tre tempi: corsa, colpo, a terra ----------
YF=json.load(open('y.json'))
s=open('index.html').read()
i=s.index('function duro(');j=s.index("let cur='gol'",i)
s=s[:i]+open('seq.js').read().replace('__Y__',json.dumps(YF))+s[j:]
r("function vestiDuro(){","function vestiDuro(){if(typeof YF!=='undefined')for(const k in YF){const i=YF[k].img;if(i&&i.complete&&i.width)YF[k].spr=tingi(i,COPPIE[coppia][k.startsWith('dif')?0:1],k.startsWith('dif')?'dif':'att')}")
a=s.index(' if(A.duro){');b=s.index('\n',a)
s=s[:a]+""" if(A.duro){const d2=dopo-.62,f=lim(dopo/.45),sc=(dopo>0&&f<1?(1-f)*28:0)+(d2>0&&d2<.3?(.3-d2)*34:0),zz=1+(dopo>0?.05+.06*(1-f)+.04*ease(lim(d2/1.6)):0);g.setTransform(zz,0,0,zz,W/2*(1-zz)+Math.sin(el*95)*sc,H*.62*(1-zz)+Math.cos(el*80)*sc);g.drawImage(BG,0,0);duro(A,T,el);g.setTransform(1,0,0,1,0,0);if(dopo>0&&dopo<.09){g.fillStyle=`rgba(255,255,255,${.8*(1-dopo/.09)})`;g.fillRect(0,0,W,H)}if(dopo>0){g.fillStyle=`rgba(200,20,20,${.28*Math.max(0,1-dopo*1.6)})`;g.fillRect(0,0,W,H)}finale(A,dopo-.85);if(el<5)raf=requestAnimationFrame(frame);return}"""+s[b:]
r("duro:true,rosso:true};","duro:true,rosso:true};AZ.espulsione.F=1.15;")
open('index.html','w').write(s)
# ---------- fallo da giallo in tre tempi ----------
YG=json.load(open('z.json'))
s=open('index.html').read()
i=s.index('function fallo(');j=s.index('AZ.espulsione=',i)
s=s[:i]+open('seq2.js').read().replace('__Z__',json.dumps(YG))+s[j:]
r("function vestiFallo(){","function vestiFallo(){if(typeof YG!=='undefined')for(const k in YG){const i=YG[k].img;if(i&&i.complete&&i.width)YG[k].spr=tingi(i,COPPIE[coppia][k.startsWith('dif')?0:1],k.startsWith('dif')?'dif':'att')}")
a=s.index(' if(A.fallo){');b=s.index('\n',a)
s=s[:a]+""" if(A.fallo){const d2=dopo-.75,sc=(dopo>0&&dopo<.3?(.3-dopo)*26:0),zz=1+(dopo>0?.05*ease(lim(dopo/.3))+.03*ease(lim(d2/1.6)):0);g.setTransform(zz,0,0,zz,W/2*(1-zz)+Math.sin(el*95)*sc,H*.62*(1-zz)+Math.cos(el*80)*sc);g.drawImage(BG,0,0);fallo(A,T,el);g.setTransform(1,0,0,1,0,0);const buio=1-Math.abs(d2)/.11;if(buio>0){g.fillStyle=`rgba(2,4,10,${Math.min(1,buio*1.25)})`;g.fillRect(0,0,W,H)}finale(A,dopo-.9);if(el<5)raf=requestAnimationFrame(frame);return}"""+s[b:]
s=s.replace("const nomi={","AZ.fallo.F=1.15;const nomi={",1)
open('index.html','w').write(s)
# ---------- l'arbitro chiude i due falli ----------
AR=json.load(open('arb.json'))
s=open('index.html').read()
r("let cur='gol'",open('seq3.js').read().replace('__AR__',json.dumps(AR))+"let cur='gol'")
r(" if(A.fallo){"," if(A.fallo||A.duro){const via=A.duro?2.35:2.3;if(dopo>via){arbitro(A,dopo-via);if(el<6.4)raf=requestAnimationFrame(frame);return}}\n if(A.fallo){")
s=s.replace("finale(A,dopo-.85);","finale(A,-1);").replace("finale(A,dopo-.9);","finale(A,-1);")
open('index.html','w').write(s)
# ---------- infortunio ----------
IN=json.load(open('inf.json'))
s=open('index.html').read()
r("let cur='gol'",open('seq4.js').read().replace('__IN__',json.dumps(IN))+"let cur='gol'")
r(" if(A.fallo){const d2"," if(A.inf){const d2=dopo-1.15,zz=1+.1*ease(lim(dopo/1.4));g.setTransform(zz,0,0,zz,W/2*(1-zz),H*.66*(1-zz));g.drawImage(BG,0,0);infortunio(A,T,el);g.setTransform(1,0,0,1,0,0);const buio=1-Math.abs(d2)/.13;if(buio>0){g.fillStyle=`rgba(2,4,10,${Math.min(1,buio*1.25)})`;g.fillRect(0,0,W,H)}finale(A,d2-.15);if(A.inf&&d2>.3){const a=lim((d2-.3)/.25);g.save();g.globalAlpha=a;g.translate(W-72,H-60);g.fillStyle='#fff';g.shadowColor='#000a';g.shadowBlur=14;g.beginPath();g.roundRect(-32,-32,64,64,12);g.fill();g.shadowBlur=0;g.fillStyle='#e8231a';g.fillRect(-7,-21,14,42);g.fillRect(-21,-7,42,14);g.restore()}if(el<4.6)raf=requestAnimationFrame(frame);return}\n if(A.fallo){const d2")
r("vestiDuro();if(!AZ[cur].duel","vestiDuro();vestiInf();if(!AZ[cur].inf&&!AZ[cur].duel")
r("nomi={","nomi={infortunio:'➕ Infortunio',")
open('index.html','w').write(s)
# ---------- fuorigioco ----------
GL=json.load(open('gl.json'))
s=open('index.html').read()
r("let cur='gol'",open('seq5.js').read().replace('__GL__',json.dumps(GL))+"let cur='gol'")
r(" if(A.fallo){const d2"," if(A.fuori_g){const via=1.75;if(dopo>via){guardalinee(A,dopo-via);if(el<5.6)raf=requestAnimationFrame(frame);return}g.setTransform(1,0,0,1,0,0);g.drawImage(BG,0,0);fuorigioco(A,T,el);if(dopo>0){g.fillStyle=`rgba(255,255,255,${.5*Math.max(0,1-dopo/.18)})`;g.fillRect(0,0,W,H)}finale(A,-1);if(dopo>via-.14){g.fillStyle=`rgba(2,4,10,${lim((dopo-via+.14)/.14)})`;g.fillRect(0,0,W,H)}raf=requestAnimationFrame(frame);return}\n if(A.fallo){const d2")
r("if(!AZ[cur].inf&&","if(!AZ[cur].fuori_g&&!AZ[cur].inf&&")
r("nomi={","nomi={fuorigioco:'🚩 Fuorigioco',")
open('index.html','w').write(s)
# ---------- cambio col quarto uomo ----------
QU=json.load(open('q.json'))
s=open('index.html').read()
r("let cur='gol'",open('seq6.js').read().replace('__QU__',json.dumps(QU))+"let cur='gol'")
r(" if(A.fallo){const d2"," if(A.cambio){if(!BG)BG=A.pronto;quarto(A,el);if(el<4)raf=requestAnimationFrame(frame);return}\n if(A.fallo){const d2")
r("if(!AZ[cur].fuori_g&&","if(!AZ[cur].cambio&&!AZ[cur].fuori_g&&")
r("nomi={","nomi={cambio:'🔁 Cambio',")
open('index.html','w').write(s)
# ---------- rigore ----------
RG=json.load(open('rig.json'))
s=open('index.html').read()
r("let cur='gol'",open('seq7.js').read().replace('__RG__',json.dumps(RG))+"let cur='gol'")
r("const A=AZ[cur];","const A=AZ[cur];if(A.rig){rigore(A,el);if(el<4.6)raf=requestAnimationFrame(frame);return}")
r("if(!AZ[cur].cambio&&","vestiRig();if(!AZ[cur].rig&&!AZ[cur].cambio&&")
r("maglia=i;prepara();","maglia=i;prepara();vestiRig();")
r("nomi={","nomi={rgol:'⚪ Rigore gol',rpar:'⚪ Rigore parato',rpal:'⚪ Rigore palo',rfuo:'⚪ Rigore fuori',")
open('index.html','w').write(s)

s=open('index.html').read()
r("function tingi(img,col,quale){","function tingi(img,col,quale){if(col&&!Array.isArray(col))return tingiKit(img,col,quale);")
r("let cur='gol'",open('seq8.js').read()+"let cur='gol'")
i=s.index("document.getElementById('cc').onclick=");j=s.index("tasti();parti()}",i)+len("tasti();parti()}")
s=s[:i]+"scegliDivise()"+s[j:]
s=s.replace('<p>Maglie dei giocatori</p><div class="r"><button id="cc">Cambia colori</button></div>','<p>Divise delle due squadre</p><div id="dv"></div>')
open('index.html','w').write(s)
