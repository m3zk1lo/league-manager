const YF=__Y__;for(const k in YF){YF[k].img=new Image();YF[k].img.onload=()=>vestiDuro();YF[k].img.src=YF[k].src}
function duro(A,T,el){const MP=1.8/540,X0=600,dopo=T-A.F,k=Math.max(0,dopo),u=lim(T/A.F),CAD=.62,t2=k-CAD,fase=dopo<0?0:t2<0?1:2,Y0=[678,712,698][fase],W0=(ix,iy,y0=Y0)=>[(ix-X0)*MP,(y0-iy)*MP];
 const metti=(p,piv,dx,dy,rot,al)=>{if(!p.spr)return;const H=W0(...piv),q=P([H[0]+dx,H[1]+dy,0]),px=K.f/q[2]*MP;g.save();g.globalAlpha=al;g.translate(q[0],q[1]);g.rotate(rot);g.drawImage(p.spr,(p.box[0]-piv[0])*px,(p.box[1]-piv[1])*px,p.spr.width*px,p.spr.height*px);g.restore()};
 const omb=(x,l,al)=>{const q=P([x,0,0]);g.fillStyle=`rgba(0,0,0,${al})`;g.beginPath();g.ellipse(q[0],q[1],K.f/q[2]*l,K.f/q[2]*l*.09,0,0,7);g.fill()};
 const zolle=(x0,da,n,sp,alto,seme)=>{rs=seme;for(let i=0;i<n;i++){const nato=da+rnd()*.25,eta=T-nato,vx=(rnd()-.35)*sp,vy=.5+rnd()*alto,ox=rnd()*.5-.25,z=rnd()*.4-.2,col=`${80+rnd()*50},${30+rnd()*25}%,${18+rnd()*32}%`,s=2+rnd()*5;if(eta<0||eta>.7)continue;const q=P([x0+ox+vx*eta,Math.max(0,vy*eta-3.4*eta*eta),z]);g.fillStyle=`hsla(${col},${1-eta/.7})`;g.fillRect(q[0],q[1],s,s)}};
 // 1) corsa: l'attaccante porta palla, il difensore gli piomba alle spalle
 const att0=t=>{const a=lim(t/A.F);return[-1.25*(1-a),.025*Math.abs(Math.sin(t*13)),.025*Math.sin(t*13)]};
 const dif0=t=>-2.1*Math.pow(1-lim(t/A.F),1.15);
 let palla,giro;
 if(fase===0){const[ax,ay,ar]=att0(T),dx=dif0(T);omb(dx-.65,.8,.35);omb(ax+.85,.6,.3);
  for(let i=3;i>0;i--){const t=T-i*.025;if(t<0)continue;const a=att0(t);metti(YF.att_p,[850,420],a[0],a[1],a[2],.09);metti(YF.dif_p,[420,540],dif0(t),0,0,.12)}
  metti(YF.att_p,[850,420],ax,ay,ar,1);metti(YF.dif_p,[420,540],dx,0,0,1);
  rs=21;for(let i=0;i<50;i++){const c=rnd(),s=2+rnd()*4;if(T<.25)break;const q=P([dx-.5-c*1.1,rnd()*.22*(1-c),rnd()*.3-.15]);g.fillStyle=`hsla(${85+rnd()*40},35%,${20+rnd()*30}%,${1-c})`;g.fillRect(q[0],q[1],s,s)}
  const b=W0(979,636);palla=[b[0]+ax+.012*Math.sin(T*9),b[1]+.01,-.05];giro=T*11}
 else{
  if(fase===1){const c=ease(lim(k/CAD)),ay=.55*k-2.3*k*k,ax=.14*c,ar=.95*c,dx=.14*ease(lim(k/.5));
   omb(dx-.65,.8,.35);omb(ax+.7,.7,Math.max(.14,.32-Math.max(0,ay)));
   for(let i=3;i>0;i--){const kk=k-i*.03;if(kk<0)continue;const cc=ease(lim(kk/CAD));metti(XL.att,[790,450],.14*cc,.55*kk-2.3*kk*kk,.95*cc,.1)}
   metti(XL.att,[790,450],ax,ay,ar,1);metti(XL.dif,[400,540],dx,0,0,1)}
  else{const a=ease(lim(t2/.45)),rimbalzo=Math.max(0,.16*Math.sin(lim(t2/.28)*3.14)),dolore=.022*Math.sin(t2*7)*lim(t2*2)*(1-lim((t2-1.2)/1.5));
   omb(-.7,.8,.33);omb(.8+-.22*(1-a),.95,.4);
   metti(YF.att_d,[830,660],-.22*(1-a),rimbalzo,.16*(1-lim(t2/.2))+dolore,1);
   metti(YF.dif_d,[380,600],0,-.09*(1-ease(lim(t2/.5))),-.05*(1-ease(lim(t2/.5))),1)}
  const b=W0(979,636,678),r=ease(lim(k/1.5));palla=[b[0]+.45*r,Math.max(.14,b[1]+1.5*k-3.6*k*k,.14+.25*Math.abs(Math.sin(k*7))*(1-lim(k/1.1))),-.05];giro=A.F*11+9*r}
 rs=1;zolle(dif0(A.F)+.2,A.F,170,2.8,2.6,67);zolle(.55,A.F+CAD,110,2.2,1.7,91);
 const fz=Y=>Math.max(.14,Y);palla[1]=fz(palla[1]);ombra(palla);const q=P(palla),R=.14*K.f/q[2];sfera(-giro*.8,giro*.3);g.drawImage(SF,q[0]-R,q[1]-R,R*2,R*2);
 if(dopo>-.02&&dopo<.42){const c=W0(690,535,712),h=P([c[0],c[1],0]),f=lim(dopo/.42);g.save();
  const l=g.createRadialGradient(h[0],h[1],0,h[0],h[1],90);l.addColorStop(0,`rgba(255,255,255,${.9*(1-f)})`);l.addColorStop(1,'rgba(255,120,80,0)');g.fillStyle=l;g.fillRect(h[0]-90,h[1]-90,180,180);
  g.strokeStyle=`rgba(255,255,255,${1-f})`;g.lineWidth=5;rs=3;for(let i=0;i<16;i++){const a=i*.393+rnd()*.2,d0=18+f*40,d1=d0+20+rnd()*60;g.beginPath();g.moveTo(h[0]+Math.cos(a)*d0,h[1]+Math.sin(a)*d0);g.lineTo(h[0]+Math.cos(a)*d1,h[1]+Math.sin(a)*d1);g.stroke()}g.restore()}}
