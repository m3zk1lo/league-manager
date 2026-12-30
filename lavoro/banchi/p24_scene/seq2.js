const YG=__Z__;for(const k in YG){YG[k].img=new Image();YG[k].img.onload=()=>vestiFallo();YG[k].img.src=YG[k].src}
function fallo(A,T,el){const MP=1.8/540,X0=600,dopo=T-A.F,k=Math.max(0,dopo),u=lim(T/A.F),CAD=.75,t2=k-CAD,fase=dopo<0?0:t2<0?1:2,Y0=[670,682,692][fase],W0=(ix,iy,y0=Y0)=>[(ix-X0)*MP,(y0-iy)*MP];
 const metti=(p,piv,dx,dy,rot,al)=>{if(!p.spr)return;const H=W0(...piv),q=P([H[0]+dx,H[1]+dy,0]),px=K.f/q[2]*MP;g.save();g.globalAlpha=al;g.translate(q[0],q[1]);g.rotate(rot);g.drawImage(p.spr,(p.box[0]-piv[0])*px,(p.box[1]-piv[1])*px,p.spr.width*px,p.spr.height*px);g.restore()};
 const omb=(x,l,al)=>{const q=P([x,0,0]);g.fillStyle=`rgba(0,0,0,${al})`;g.beginPath();g.ellipse(q[0],q[1],K.f/q[2]*l,K.f/q[2]*l*.09,0,0,7);g.fill()};
 const zolle=(x0,da,n,sp,alto,seme)=>{rs=seme;for(let i=0;i<n;i++){const nato=da+rnd()*.25,eta=T-nato,vx=(rnd()-.35)*sp,vy=.5+rnd()*alto,ox=rnd()*.5-.25,z=rnd()*.3-.15,col=`${90+rnd()*40},${35+rnd()*20}%,${22+rnd()*30}%`,s=2+rnd()*3;if(eta<0||eta>.6)continue;const q=P([x0+ox+vx*eta,Math.max(0,vy*eta-3.3*eta*eta),z]);g.fillStyle=`hsla(${col},${1-eta/.6})`;g.fillRect(q[0],q[1],s,s)}};
 // 1) l'attaccante porta palla, il difensore lo rincorre
 const att0=t=>{const a=lim(t/A.F);return[-1.2*(1-a),.022*Math.abs(Math.sin(t*13)),.022*Math.sin(t*13)]};
 const dif0=t=>{const a=lim(t/A.F);return[-1.9*Math.pow(1-a,1.1),.028*Math.abs(Math.sin(t*14+1.5)),.03*Math.sin(t*14+1.5)+.1*ease(lim((a-.75)/.25))]};
 let palla,giro;
 if(fase===0){const[ax,ay,ar]=att0(T),[dx,dy,dr]=dif0(T);omb(dx-.6,.6,.3);omb(ax+.85,.6,.3);
  for(let i=3;i>0;i--){const t=T-i*.025;if(t<0)continue;metti(YG.att_p,[850,420],...att0(t),.09);metti(YG.dif_p,[420,420],...dif0(t),.1)}
  metti(YG.att_p,[850,420],ax,ay,ar,1);metti(YG.dif_p,[420,420],dx,dy,dr,1);
  const b=W0(979,636);palla=[b[0]+ax+.012*Math.sin(T*9),b[1],-.05];giro=T*11}
 else{
  if(fase===1){const c=ease(lim(k/CAD)),ax=.1*c+.08,ay=-.27*c*c,ar=.5*c,dx=.14*c+.14;omb(dx-.8,.95,.42);omb(ax+1,.6,.2+.2*c);
   for(let i=3;i>0;i--){const kk=k-i*.03;if(kk<0)continue;const cc=ease(lim(kk/CAD));metti(FL.att,[780,450],.1*cc+.08,-.27*cc*cc,.5*cc,.09)}
   metti(FL.att,[780,450],ax,ay,ar,1);metti(FL.dif,[780,450],dx,0,0,1)}
  else{const s=ease(lim(t2/.5));omb(-.69,.45,.38);omb(.75,.95,.36);
   metti(YG.att_d,[800,660],-.08*(1-s),0,.02*Math.sin(t2*5)*lim(t2*2)*(1-lim((t2-1.2)/1.2)),1);
   metti(YG.dif_d,[385,660],-.14*(1-s),0,-.05*(1-s),1)}
  const b=W0(979,636,670),r=ease(lim(k/1.4));palla=[b[0]+.22*r,Math.max(.14,b[1]+.9*k-1.9*k*k),-.05];giro=A.F*11+7*r}
 rs=1;const sc0=dif0(A.F)[0];zolle(sc0-.3,A.F,100,2,1.8,53);zolle(.5,A.F+CAD-.1,40,1.4,1,91);
 palla[1]=Math.max(.14,palla[1]);ombra(palla);const q=P(palla),R=.14*K.f/q[2];sfera(-giro*.8,giro*.3);g.drawImage(SF,q[0]-R,q[1]-R,R*2,R*2);
 if(dopo>-.02&&dopo<.35){const c=W0(650,575,682),h=P([c[0],c[1],0]),f=lim(dopo/.35);g.save();g.strokeStyle=`rgba(255,255,255,${1-f})`;g.lineWidth=3;for(let i=0;i<11;i++){const a=i*.571+.3,d0=14+f*22,d1=28+f*48;g.beginPath();g.moveTo(h[0]+Math.cos(a)*d0,h[1]+Math.sin(a)*d0);g.lineTo(h[0]+Math.cos(a)*d1,h[1]+Math.sin(a)*d1);g.stroke()}g.restore()}}
