const AR=__AR__;for(const c of['g','r']){const i=new Image();i.src=AR[c];AR['i'+c]=i}
function arbitro(A,t){const img=A.rosso?AR.ir:AR.ig,e=ease(lim(t/.6)),s=1.3+(.68-1.3)*e+.02*lim((t-.6)/2),cx=432+(405-432)*e,cy=290+(412-290)*e,sx=W/2+70*e,sy=H/2;
 g.setTransform(1,0,0,1,0,0);const z=1.25-.1*e;g.drawImage(BG,W/2*(1-z),H/2*(1-z),W*z,H*z);g.fillStyle='rgba(2,6,18,.38)';g.fillRect(0,0,W,H);
 if(img.complete&&img.width)g.drawImage(img,(AR.box[0]-cx)*s+sx,(AR.box[1]-cy)*s+sy,img.width*s,img.height*s);
 const h=[(326-cx)*s+sx,(74-cy)*s+sy],f=(t-.55)/.6;
 if(f>0&&f<1){const l=g.createRadialGradient(h[0],h[1],0,h[0],h[1],120);l.addColorStop(0,A.rosso?`rgba(255,60,40,${.6*(1-f)})`:`rgba(255,220,60,${.6*(1-f)})`);l.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=l;g.fillRect(h[0]-120,h[1]-120,240,240)}
 const vg=g.createRadialGradient(W/2,H/2,H*.35,W/2,H/2,W*.75);vg.addColorStop(0,'#0000');vg.addColorStop(1,'#000a');g.fillStyle=vg;g.fillRect(0,0,W,H);
 scritta(A,lim((t-.45)/.25));
 if(t<.18){g.fillStyle=`rgba(2,4,10,${1-t/.18})`;g.fillRect(0,0,W,H)}}
