AZ.infortunio={t:'INFORTUNIO',c:'#ff8a1f',cam:[[.2,1.15,-6.1],[.2,1,0],1.45],F:1.25,inf:true};
const IN=__IN__;function vestiInf(){for(const k in IN){const i=IN[k].img;if(i&&i.complete&&i.width)IN[k].spr=tingi(i,COPPIE[coppia][1],'att')}}
for(const k in IN){IN[k].img=new Image();IN[k].img.onload=vestiInf;IN[k].img.src=IN[k].src}
function infortunio(A,T,el){const MP=1.8/540,X0=600,dopo=T-A.F,CAD=1.15,t2=dopo-CAD,fase=dopo<0?0:t2<0?1:2,Y0=[668,687,690][fase],W0=(ix,iy,y0=Y0)=>[(ix-X0)*MP,(y0-iy)*MP];
 const metti=(p,piv,dx,dy,rot,al)=>{if(!p.spr)return;const H=W0(...piv),q=P([H[0]+dx,H[1]+dy,0]),px=K.f/q[2]*MP;g.save();g.globalAlpha=al;g.translate(q[0],q[1]);g.rotate(rot);g.drawImage(p.spr,(p.box[0]-piv[0])*px,(p.box[1]-piv[1])*px,p.spr.width*px,p.spr.height*px);g.restore()};
 const omb=(x,l,al)=>{const q=P([x,0,0]);g.fillStyle=`rgba(0,0,0,${al})`;g.beginPath();g.ellipse(q[0],q[1],K.f/q[2]*l,K.f/q[2]*l*.09,0,0,7);g.fill()};
 // corre col pallone, si ferma di colpo, poi è a terra e chiama il medico
 const corsa=t=>{const a=lim(t/A.F);return[-.65-1.7*(1-a),.022*Math.abs(Math.sin(t*13)),.022*Math.sin(t*13)]};
 if(fase===0){const[x,y,r]=corsa(T);omb(x+.9,.6,.3);for(let i=3;i>0;i--){const t=T-i*.025;if(t>0)metti(YG.att_p,[850,420],...corsa(t),.09)}metti(YG.att_p,[850,420],x,y,r,1)}
 else if(fase===1){const s=ease(lim(dopo/.45)),salto=Math.abs(Math.sin(dopo*9))*.09*(1-lim(dopo/.8));omb(.25+.14*(1-s),.55,.33);
  metti(IN.male,[660,660],-.22*(1-s),salto,.09*(1-s)*Math.cos(dopo*8)+.012*Math.sin(dopo*11),1)}
 else{const s=ease(lim(t2/.4));omb(.2,.85,.4);metti(IN.terra,[660,670],0,.07*(1-s),.012*Math.sin(t2*6)*(1-lim(t2/2)),1)}
 // il pallone continua da solo
 const b=W0(979,636,668),k=Math.max(0,dopo),pos=[b[0]-.65+(dopo<0?-1.7*(1-lim(T/A.F))+.012*Math.sin(T*9):1.55*ease(lim(k/1.7))),.14,-.05],giro=dopo<0?T*11:A.F*11+9*ease(lim(k/1.7));
 if(fase<2){ombra(pos);const q=P(pos),R=.14*K.f/q[2];sfera(-giro*.8,giro*.3);g.drawImage(SF,q[0]-R,q[1]-R,R*2,R*2)}
 if(dopo>0&&dopo<.5){const h=P([.3,.62,0]),f=lim(dopo/.5);g.strokeStyle=`rgba(255,90,60,${1-f})`;g.lineWidth=4;for(let i=0;i<2;i++){g.beginPath();g.arc(h[0],h[1],14+i*16+f*30,0,7);g.stroke()}}}
