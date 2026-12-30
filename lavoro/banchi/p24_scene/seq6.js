AZ.cambio={t:'CAMBIO',c:'#39ff9a',cam:[[.2,1.15,-6.1],[.2,1,0],1.45],F:0,cambio:true};
const QU=__QU__;QU.img=new Image();QU.img.src=QU.src;
function quarto(A,t){const e=ease(lim(t/.8)),s=1.15+(.66-1.15)*e+.012*lim((t-.8)/2),cx=433,cy=240+(410-240)*e,sx=W/2+60*e,sy=H/2,px=ix=>(ix-cx)*s+sx,py=iy=>(iy-cy)*s+sy;
 g.setTransform(1,0,0,1,0,0);const z=1.25-.1*e;g.drawImage(BG,W/2*(1-z),H/2*(1-z),W*z,H*z);g.fillStyle='rgba(2,6,18,.38)';g.fillRect(0,0,W,H);
 if(QU.img.complete&&QU.img.width)g.drawImage(QU.img,px(QU.box[0]),py(QU.box[1]),QU.img.width*s,QU.img.height*s);
 const num=(n,ix,col,da,su)=>{const a=lim((t-da)/.18);if(!a)return;const x=px(ix),y=py(176);g.save();g.globalAlpha=a*(t<da+.6?.55+.45*Math.abs(Math.cos((t-da)*16)):1);g.fillStyle=col;g.shadowColor=col;g.shadowBlur=16*s;g.font=`900 ${104*s}px ui-monospace,Menlo,monospace`;g.textAlign='center';g.textBaseline='middle';g.fillText(n,x,y+6*s);
  const q=su?-1:1,fy=y-64*s*(su?1:1);g.beginPath();g.moveTo(x-16*s,y+58*s-q*9*s);g.lineTo(x+16*s,y+58*s-q*9*s);g.lineTo(x,y+58*s+q*11*s);g.closePath();g.fill();g.restore()};
 num('9',360,'#ff453a',.45,false);num('17',507,'#39ff6a',1.05,true);
 const vg=g.createRadialGradient(W/2,H/2,H*.35,W/2,H/2,W*.75);vg.addColorStop(0,'#0000');vg.addColorStop(1,'#000a');g.fillStyle=vg;g.fillRect(0,0,W,H);
 const k=lim((t-.6)/.25);if(k){const x=24-(1-ease(k))*380,y=H-106;g.save();g.globalAlpha=k;g.fillStyle=A.c;g.fillRect(x,y,10,82);g.fillStyle='#061022ee';g.fillRect(x+10,y,310,82);g.textBaseline='middle';g.fillStyle=A.c;g.font='900 30px system-ui';g.fillText('CAMBIO  67\'',x+26,y+22);
  g.font='700 18px system-ui';g.fillStyle='#ff6a60';g.fillText('▼ Esce  Rossi',x+26,y+50);if(t>1.05){g.fillStyle='#6dffa0';g.fillText('▲ Entra  Bianchi',x+26,y+70)}g.restore()}
 if(t<.18){g.fillStyle=`rgba(2,4,10,${1-t/.18})`;g.fillRect(0,0,W,H)}}
