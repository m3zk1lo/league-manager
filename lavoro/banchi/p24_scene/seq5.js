AZ.fuorigioco={t:'FUORIGIOCO',c:'#ffd21f',cam:[[.2,1.15,-6.1],[.2,1,0],1.45],F:1.2,fuori_g:true};
const GL=__GL__;for(const k in GL){GL[k].img=new Image();GL[k].img.src=GL[k].src}
function fuorigioco(A,T,el){const MP=1.8/540,X0=600,dopo=T-A.F,Y0=670,W0=(ix,iy)=>[(ix-X0)*MP,(Y0-iy)*MP];
 const metti=(p,piv,dx,dy,rot,al)=>{if(!p.spr)return;const H=W0(...piv),q=P([H[0]+dx,H[1]+dy,0]),px=K.f/q[2]*MP;g.save();g.globalAlpha=al;g.translate(q[0],q[1]);g.rotate(rot);g.drawImage(p.spr,(p.box[0]-piv[0])*px,(p.box[1]-piv[1])*px,p.spr.width*px,p.spr.height*px);g.restore()};
 const omb=(x,l,al)=>{const q=P([x,0,0]);g.fillStyle=`rgba(0,0,0,${al})`;g.beginPath();g.ellipse(q[0],q[1],K.f/q[2]*l,K.f/q[2]*l*.09,0,0,7);g.fill()};
 const t=Math.min(T,A.F),a=lim(t/A.F),vivo=dopo<0?1:0,passo=(f,fa)=>[.022*Math.abs(Math.sin(t*f+fa))*vivo,.024*Math.sin(t*f+fa)*vivo];
 // l'attaccante scatta oltre la linea, parte il lancio, fermo immagine con la linea
 const ax=-1.3*(1-a),dx=-.8*(1-a);
 const linea=(x,col,k)=>{if(k<=0)return;const p0=P([x,0,-1.3]),p1=P([x,0,-1.3+4.6*k]);g.strokeStyle=col;g.lineWidth=5;g.shadowColor=col;g.shadowBlur=12;g.beginPath();g.moveTo(p0[0],p0[1]);g.lineTo(p1[0],p1[1]);g.stroke();g.shadowBlur=0};
 linea((662-X0)*MP,'#3db2ff',ease(lim(dopo/.45)));linea((938-X0)*MP,'#ff4438',ease(lim((dopo-.35)/.45)));
 omb(dx-.6,.6,.3);omb(ax+.85,.6,.3);
 const[y1,r1]=passo(13,0),[y2,r2]=passo(14,1.5);
 metti(YG.dif_p,[420,420],dx,y2,r2,1);metti(YG.att_p,[850,420],ax,y1,r1,1);
 const arrivo=W0(1010,636),l=lim((t-.35)/(A.F-.35)),da=[-3.6,.3],pos=[da[0]+(arrivo[0]-da[0])*l,.14+Math.sin(l*3.14)*.9,-.25];
 if(T>.35){ombra(pos);const q=P(pos),R=.14*K.f/q[2];sfera(-l*14,l*5);g.drawImage(SF,q[0]-R,q[1]-R,R*2,R*2)}}
function guardalinee(A,t){const c=GL.corpo,f=GL.bandiera,e=ease(lim(t/.6)),s=1.2+(.66-1.2)*e+.015*lim((t-.6)/2),cx=420+(402-420)*e,cy=250+(415-250)*e,sx=W/2+70*e,sy=H/2,px=ix=>(ix-cx)*s+sx,py=iy=>(iy-cy)*s+sy;
 g.setTransform(1,0,0,1,0,0);const z=1.25-.1*e;g.drawImage(BG,W/2*(1-z),H/2*(1-z),W*z,H*z);g.fillStyle='rgba(2,6,18,.38)';g.fillRect(0,0,W,H);
 if(c.img.complete&&c.img.width)g.drawImage(c.img,px(c.box[0]),py(c.box[1]),c.img.width*s,c.img.height*s);
 // la bandierina sventola: la disegno a strisce
 if(f.img.complete&&f.img.width){const w=f.img.width,h=f.img.height,n=44,lw=w/n,colpo=1+1.6*Math.exp(-Math.max(0,t-.3)*2.5);for(let i=0;i<n;i++){const k=i/n,dy=Math.sin(k*7-t*12)*9*k*colpo;g.drawImage(f.img,i*lw,0,lw,h,px(f.box[0]+i*lw),py(f.box[1]+dy),lw*s+.8,h*s)}}
 const vg=g.createRadialGradient(W/2,H/2,H*.35,W/2,H/2,W*.75);vg.addColorStop(0,'#0000');vg.addColorStop(1,'#000a');g.fillStyle=vg;g.fillRect(0,0,W,H);
 scritta(A,lim((t-.45)/.25));
 if(t<.18){g.fillStyle=`rgba(2,4,10,${1-t/.18})`;g.fillRect(0,0,W,H)}}
