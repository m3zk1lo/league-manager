const RG=__RG__;function vestiRig(){for(const k in RG){const i=RG[k].img;if(!i||!i.complete||!i.width)continue;RG[k].spr=k==='attesa'?tingi(i,MAGLIE[maglia][1],'dif'):tingi(i,COPPIE[coppia][1],'att');if(k!=='attesa')stampa(RG[k],k==='calcio'?[408,385]:[431,370],k==='calcio'?-.09:0)}}
function stampa(p,n,rot){const c=p.spr,q=c.getContext('2d'),kit=COPPIE[coppia][1];let col='#fff',bordo='#0008';if(kit){const a=kit.a||hexDi(kit),l=lum(a);if(l>150){col='#101828';bordo='#fff9'}}
 q.save();q.globalCompositeOperation='source-atop';q.translate(n[0]-p.box[0],n[1]-p.box[1]);q.rotate(rot);q.textAlign='center';q.textBaseline='middle';q.lineJoin='round';if(kit&&['strisce','cerchi','meta','diagonale'].includes(kit.d)){q.fillStyle=kit.a;q.beginPath();q.roundRect(-68,-88,136,200,18);q.fill()}
 q.fillStyle=col;q.strokeStyle=bordo;
 for(const[t,f,y,w]of[['ROSSI','800 38px system-ui',-60,4],['9','900 150px system-ui',42,8]]){q.font=f;q.lineWidth=w;q.strokeText(t,0,y);q.fillText(t,0,y)}q.restore()}
for(const k in RG){RG[k].img=new Image();RG[k].img.onload=vestiRig;RG[k].img.src=RG[k].src}
{const base={cam:[[.9,2.5,-19],[0,0,-3.1],2],rig:true,F:2.05},S=[0,.14,-11];
 AZ.rgol={...base,t:'RIGORE: GOL',c:'#19c37d',dir:-1,path:[S,[1.3,1.7,-5],[2.8,1.75,1.85]],after:[[2.8,1.75,1.85],[2.85,.9,1.95],[2.65,.14,1.6]],net:true};
 AZ.rpar={...base,t:'RIGORE PARATO',c:'#ffd23f',dir:1,path:[S,[1.3,1.7,-5],[2.45,1.4,-.2]],after:[[2.45,1.4,-.2],[3.6,2.5,-1],[4.7,.14,-2.4]]};
 AZ.rpal={...base,t:'RIGORE: PALO',c:'#e8eefc',dir:1,corto:true,path:[S,[1.8,1.2,-5],[3.56,.95,-.1]],after:[[3.56,.95,-.1],[2.7,1.5,-2.2],[1.5,.14,-4.5]],wood:true};
 AZ.rfuo={...base,t:'RIGORE FUORI',c:'#9fb0d0',dir:-1,zoom:.03,path:[S,[1.5,2.3,-5],[2.6,2.85,0]],after:[[2.6,2.85,0],[3,3,1.8],[3.3,2.3,3.6]]}}
function figura(p,piv,mpp,pos,rot,al,specchio){if(!p.spr)return;const q=P(pos),px=K.f/q[2]*mpp;g.save();g.globalAlpha=al;g.translate(q[0],q[1]);if(specchio)g.scale(-1,1);g.rotate(rot);g.drawImage(p.spr,(p.box[0]-piv[0])*px,(p.box[1]-piv[1])*px,p.spr.width*px,p.spr.height*px);g.restore();return{q,px}}
function ombraT(x,z,l,al){const q=P([x,0,z]);g.fillStyle=`rgba(0,0,0,${al})`;g.beginPath();g.ellipse(q[0],q[1],K.f/q[2]*l,K.f/q[2]*l*.16,0,0,7);g.fill()}
function campoRigore(){const q=BG.getContext('2d');const quad=(pts,col)=>{q.fillStyle=col;q.beginPath();pts.map(P).forEach((p,i)=>i?q.lineTo(p[0],p[1]):q.moveTo(p[0],p[1]));q.fill()};
 for(const z of[-16,-11.6,-7.2])quad([[-14,0,z],[14,0,z],[14,0,z+2.2],[-14,0,z+2.2]],'#ffffff0e');
 const L='#eef3ffcc';quad([[-9.16,0,-5.56],[9.16,0,-5.56],[9.16,0,-5.44],[-9.16,0,-5.44]],L);for(const x of[-9.16,9.16])quad([[x-.06,0,-5.5],[x+.06,0,-5.5],[x+.06,0,0],[x-.06,0,0]],L);
 q.fillStyle=L;const c=P([0,0,-11]),r=.13*K.f/c[2];q.beginPath();q.ellipse(c[0],c[1],r,r*.35,0,0,7);q.fill()}
function portiereRig(A,el,T){const d=A.dir,u=ease(lim((T-1.53)/(A.F-1.53))),v=lim((T-A.F)/.55);
 if(T<1.56){const x=.16*Math.sin(el*3.3),y=.03*Math.abs(Math.sin(el*6.6));ombraT(x,-.05,.7,.32);figura(RG.attesa,[432,1065],.00188,[x,y,-.05],0,1);return}
 if(!SPR)return;const fine=A.corto?[2.15,1.05]:[2.45,1.42];
 const stato=uu=>({x:(.55+(fine[0]-.55)*uu)*d,y:1.55+(fine[1]-1.55)*uu+.12*Math.sin(uu*3.14),rot:-.5*(1-uu)});
 let s=stato(u);if(v>0){s.x+=.28*ease(v)*d;s.y-=(fine[1]-.62)*v*v;s.rot+=.24*v}
 ombraT(s.x-d*1.1,-.05,.95,Math.max(.14,.4-s.y*.12));
 const metti=(st,al)=>{const q=P([st.x,st.y,-.05]),px=K.f/q[2]*MPP;g.save();g.globalAlpha=al;g.translate(q[0],q[1]);g.scale(d,1);g.rotate(st.rot);g.drawImage(SPR,-ANC[0]*px,-ANC[1]*px,SPR.width*px,SPR.height*px);g.restore()};
 if(T<A.F)for(let i=3;i>0;i--)metti(stato(ease(lim((T-i*.025-1.53)/(A.F-1.53)))),.12);metti(s,1)}
function rigore(A,el){if(!A.pronto){camera(A.cam[0],A.cam[1],A.cam[2]);sfondo();campoRigore();A.pronto=BG}BG=A.pronto;camera(A.cam[0],A.cam[1],A.cam[2]);
 const KICK=1.55,R=A.F-.12,T=el<R?el:el<R+.45?R+(el-R)*.38:R+.171+(el-R-.45),dopo=T-A.F,u=lim((T-KICK)/(A.F-KICK)),v=lim(dopo/1);
 const pos=T<KICK?A.path[0].slice():dopo<0?bez(...A.path,u):bez(...A.after,A.net?ease(v):lim(v));
 const z=1+.02*lim(el/1.5)+(A.zoom||.2)*ease(lim((T-KICK)/.8)),sc=dopo>0&&dopo<.3&&(A.wood||A.net)?(.3-dopo)*24:0,cx=365,cy=125;
 g.setTransform(z,0,0,z,cx*(1-z)+Math.sin(el*95)*sc,cy*(1-z)+Math.cos(el*80)*sc);g.drawImage(BG,0,0);
 const amp=A.net&&dopo>-.03?(.62+Math.exp(-Math.max(0,dopo)*2.6)*(.55+.45*Math.sin(dopo*17)))*lim((dopo+.03)*12):0;
 rete(A.net&&[pos[0],pos[1],2],amp);
 const palla=()=>{ombra(pos[2]<-8?[pos[0],pos[1],-7.9]:pos);const q=P(pos),r=.13*K.f/q[2],gir=Math.max(0,T-KICK)*14;sfera(-gir*.8,gir*.35);
  if(T>KICK&&dopo<0)for(let i=6;i>0;i--){const w=u-i*.025;if(w<0)continue;const p=bez(...A.path,w),a=P(p),rr=.13*K.f/a[2];g.globalAlpha=.11*(1-i/7);g.drawImage(SF,a[0]-rr,a[1]-rr,rr*2,rr*2)}
  g.globalAlpha=1;g.drawImage(SF,q[0]-r,q[1]-r,r*2,r*2)};
 if(T<KICK){const q=P([pos[0],0,pos[2]]);g.fillStyle='rgba(0,0,0,.45)';g.beginPath();g.ellipse(q[0],q[1],.15*K.f/q[2],.045*K.f/q[2],0,0,7);g.fill()}
 const dietro=pos[2]>0;if(dietro)palla();porta(A.wood&&dopo>0?Math.max(0,1-dopo*1.5):0,'p');portiereRig(A,el,T);if(!dietro)palla();
 // il tiratore: fermo, rincorsa, calcio
 const run=lim((el-.75)/(KICK-.75)),calcia=T>=KICK,f=ease(lim((T-KICK)/.35));
 const kx=calcia?-.55+.12*f:-.9+.3*run,kz=calcia?-11.2+.3*f:-12.5+1.25*run,ky=calcia?.05*Math.sin(lim((T-KICK)/.4)*3.14):.07*Math.abs(Math.sin(run*9.4));
 ombraT(kx,kz,.42,.38);const spr=calcia?RG.calcio:RG.fermo,piv=calcia?[490,1055]:[432,1080];
 figura(spr,piv,.00178,[kx,ky,kz],calcia?0:.035*Math.sin(run*18.8)*(run<1),1);

 if(A.save&&0){}
 if(!A.net&&!A.wood&&A.dir>0&&dopo>0&&dopo<.35){const h=P(A.path[2]),k=dopo/.35;rs=5;for(let i=0;i<30;i++){const a=rnd()*6.28,dd=(20+rnd()*60)*ease(k);g.fillStyle=`rgba(255,255,255,${(1-k)*rnd()})`;g.beginPath();g.arc(h[0]+Math.cos(a)*dd,h[1]+Math.sin(a)*dd,1+rnd()*2,0,7);g.fill()}}
 g.setTransform(1,0,0,1,0,0);
 const vg=g.createRadialGradient(W/2,H/2,H*.35,W/2,H/2,W*.75);vg.addColorStop(0,'#0000');vg.addColorStop(1,'#000a');g.fillStyle=vg;g.fillRect(0,0,W,H);
 const et=1-lim((el-KICK)/.2);if(et>0){g.save();g.globalAlpha=et*lim(el/.3);g.fillStyle='#061022ee';g.fillRect(24,24,230,52);g.fillStyle='#39ff9a';g.fillRect(24,24,8,52);g.font='900 28px system-ui';g.textBaseline='middle';g.fillText('RIGORE',46,51);g.fillStyle='#fff';g.font='700 17px system-ui';g.fillText("67'",185,51);g.restore()}
 scritta(A,lim((dopo-.15)/.25))}
