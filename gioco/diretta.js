/* La Scalata · diretta: volti, capitani, sovraimpressioni (gol, cartellini, VAR, parate, cambi). Solo grafica: decide tutto il server. */
(function(){
const SKINS=[['#f6d5b8','#e2b48f'],['#eac39e','#cf9f78'],['#d6a47a','#b7845b'],['#b07a50','#8f5f3a'],['#8a5a36','#6c4426'],['#6b4428','#52331d']];
const HAIRC=['#1f150e','#2a1a0e','#3b2412','#5a3a1c','#7a5230','#a8763d','#d7b06a','#111111'];
function rng(str){let h=2166136261;for(const c of String(str)){h^=c.charCodeAt(0);h=Math.imul(h,16777619)}return()=>{h^=h<<13;h^=h>>>17;h^=h<<5;return((h>>>0)%10000)/10000}}
function look(key){const r=rng(key);return {sk:SKINS[Math.floor(r()*6)],hc:HAIRC[Math.floor(r()*8)],hs:Math.floor(r()*7),beard:r()<.35?Math.floor(r()*3):-1,brow:.8+r()*.5,jaw:r()<.5,eye:r()<.5?'#2b1d14':'#3b5a2a'}}
// volto in un riquadro 100x100 (centrato a x50), usato sia nei pallini sia nei capitani
function face(L,id){const [s1,s2]=L.sk,h=L.hc,u='g'+id;
 let hair='';switch(L.hs){
  case 0:hair=`<path d="M28 44 Q27 18 50 16 Q73 18 72 44 Q68 30 50 29 Q33 30 28 44Z" fill="${h}"/>`;break; // corto
  case 1:hair=`<path d="M29 42 Q29 20 50 19 Q71 20 71 42 Q66 31 50 31 Q34 31 29 42Z" fill="${h}" opacity=".55"/>`;break; // rasato
  case 2:hair=`<g fill="${h}">${[...Array(14)].map((_,k)=>`<circle cx="${30+(k%7)*6.7}" cy="${k<7?24:31}" r="${k<7?7:6}"/>`).join('')}</g>`;break; // ricci
  case 3:hair=`<path d="M26 60 Q22 16 50 15 Q78 16 74 60 L70 60 Q70 32 50 30 Q30 32 30 60Z" fill="${h}"/>`;break; // lunghi
  case 4:hair='';break; // pelato
  case 5:hair=`<path d="M44 14 Q50 10 56 14 L56 36 L44 36Z" fill="${h}"/><path d="M29 42 Q29 22 44 20 L44 32 Q34 33 29 42Z M71 42 Q71 22 56 20 L56 32 Q66 33 71 42Z" fill="${h}" opacity=".4"/>`;break; // cresta
  default:hair=`<path d="M27 46 Q24 15 52 15 Q76 17 73 40 Q64 22 44 30 Q32 33 27 46Z" fill="${h}"/>`}  // ciuffo
 const beard=L.beard<0?'':L.beard===0?`<path d="M33 58 Q36 80 50 82 Q64 80 67 58 Q64 70 50 72 Q36 70 33 58Z" fill="${h}" opacity=".85"/>`:L.beard===1?`<path d="M38 66 Q50 76 62 66 Q60 74 50 76 Q40 74 38 66Z" fill="${h}" opacity=".8"/><path d="M42 63 Q50 60 58 63" stroke="${h}" stroke-width="2.4" fill="none"/>`:`<path d="M33 56 Q36 82 50 84 Q64 82 67 56 Q64 74 50 76 Q36 74 33 56Z" fill="${h}" opacity=".35"/>`;
 return `<defs><radialGradient id="${u}" cx="42%" cy="38%" r="65%"><stop offset="0" stop-color="${s1}"/><stop offset="1" stop-color="${s2}"/></radialGradient></defs>
 <rect x="43" y="70" width="14" height="16" fill="${s2}"/>
 <ellipse cx="29" cy="52" rx="4.5" ry="7" fill="${s2}"/><ellipse cx="71" cy="52" rx="4.5" ry="7" fill="${s2}"/>
 <path d="M30 42 Q30 20 50 20 Q70 20 70 42 L70 58 Q${L.jaw?'68 78':'66 76'} 50 ${L.jaw?80:78} Q${L.jaw?'32 78':'34 76'} 30 58Z" fill="url(#${u})"/>
 <path d="M36 44 Q41 ${42-L.brow*2} 46 44" stroke="${h}" stroke-width="${2.2*L.brow}" fill="none" stroke-linecap="round"/><path d="M54 44 Q59 ${42-L.brow*2} 64 44" stroke="${h}" stroke-width="${2.2*L.brow}" fill="none" stroke-linecap="round"/>
 <ellipse cx="41" cy="50" rx="4" ry="2.6" fill="#fff"/><ellipse cx="59" cy="50" rx="4" ry="2.6" fill="#fff"/><circle cx="41.5" cy="50" r="1.9" fill="${L.eye}"/><circle cx="59.5" cy="50" r="1.9" fill="${L.eye}"/>
 <path d="M50 51 Q47 60 46.5 61.5 Q50 63.5 53.5 61.5" stroke="${s2}" stroke-width="1.8" fill="none" stroke-linecap="round"/>
 <path d="M43 68 Q50 71 57 68" stroke="#8a4a3a" stroke-width="2" fill="none" stroke-linecap="round"/>${beard}${hair}`}
function head(c,c2,id){const L=look(id);return `<svg viewBox="12 8 76 86"><rect x="0" y="0" width="100" height="100" fill="#cfd8e3"/>${face(L,'h'+id)}<path d="M18 100 Q22 84 40 82 L50 90 L60 82 Q78 84 82 100Z" fill="${c}"/><path d="M40 82 L50 90 L60 82" stroke="${c2}" stroke-width="3" fill="none"/></svg>`}
function capSvg(o,t){const n=o.name,num=o.num,id=o.id,L=look(id),[s1,s2]=L.sk,c=o.c,c2=o.c2,st=t===0,sh=st?'#0b1f5c':'#f4f4f5',so=st?c2:'#18181b';
 return `<svg viewBox="0 0 200 520"><defs><linearGradient id="sh${t}" x1="0" x2="1"><stop offset="0" stop-color="#000" stop-opacity=".28"/><stop offset=".45" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".32"/></linearGradient>
  <linearGradient id="lg${t}" x1="0" x2="1"><stop offset="0" stop-color="${s2}"/><stop offset=".5" stop-color="${s1}"/><stop offset="1" stop-color="${s2}"/></linearGradient></defs>
 <ellipse cx="100" cy="508" rx="62" ry="9" fill="#000" opacity=".45"/>
 <!-- gambe -->
 <path d="M70 300 Q66 360 72 420 L94 420 Q96 360 98 300Z" fill="url(#lg${t})"/><path d="M130 300 Q134 360 128 420 L106 420 Q104 360 102 300Z" fill="url(#lg${t})"/>
 <path d="M70 400 L72 478 L96 478 L95 400Z" fill="${so}"/><path d="M130 400 L128 478 L104 478 L105 400Z" fill="${so}"/>
 ${st?`<rect x="71" y="410" width="24" height="6" fill="${c}"/><rect x="105" y="410" width="24" height="6" fill="${c}"/>`:`<rect x="71" y="410" width="24" height="5" fill="${c}"/><rect x="105" y="410" width="24" height="5" fill="${c}"/>`}
 <path d="M68 476 L98 476 L100 494 Q84 500 62 496 Q60 486 68 476Z" fill="#111"/><path d="M132 476 L102 476 L100 494 Q116 500 138 496 Q140 486 132 476Z" fill="#111"/><path d="M64 492 L100 492 M100 492 L136 492" stroke="${c}" stroke-width="2"/>
 <!-- pantaloncini -->
 <path d="M60 268 L140 268 L146 330 L104 334 L100 312 L96 334 L54 330Z" fill="${sh}"/><path d="M60 268 L140 268 L146 330 L104 334 L100 312 L96 334 L54 330Z" fill="url(#sh${t})"/>
 <!-- braccia con le mani sui fianchi -->
 <path d="M48 118 Q30 130 26 180 Q24 214 52 262 L64 254 Q44 212 48 180 Q50 150 58 136Z" fill="url(#lg${t})"/><path d="M152 118 Q170 130 174 180 Q176 214 148 262 L136 254 Q156 212 152 180 Q150 150 142 136Z" fill="url(#lg${t})"/>
 <ellipse cx="60" cy="258" rx="11" ry="9" fill="${s1}"/><ellipse cx="140" cy="258" rx="11" ry="9" fill="${s1}"/>
 <!-- maglia -->
 <path d="M62 104 Q100 92 138 104 L160 124 L150 170 L140 160 L144 272 L56 272 L60 160 L50 170 L40 124Z" fill="${c}"/>
 ${st?`<g opacity=".95">${[78,100,122].map(x=>`<rect x="${x-6}" y="100" width="12" height="172" fill="${c2}"/>`).join('')}</g>`:`<rect x="94" y="100" width="12" height="172" fill="${c2}"/>`}
 <path d="M62 104 Q100 92 138 104 L160 124 L150 170 L140 160 L144 272 L56 272 L60 160 L50 170 L40 124Z" fill="url(#sh${t})"/>
 <path d="M40 124 L50 170 L60 160" stroke="${c2}" stroke-width="4" fill="none"/><path d="M160 124 L150 170 L140 160" stroke="${c2}" stroke-width="4" fill="none"/>
 <path d="M82 100 L100 118 L118 100" stroke="${st?'#0b1f5c':c}" stroke-width="7" fill="none"/>
 <text x="100" y="196" text-anchor="middle" font-size="44" font-weight="900" fill="${st?'#facc15':'#111'}" stroke="${st?'#0b1f5c':'#fff'}" stroke-width="1.5" font-family="Inter,Arial">${num}</text>
 <rect x="138" y="132" width="20" height="13" rx="2" fill="#facc15" transform="rotate(10 148 138)"/><text x="148" y="142" font-size="10" font-weight="900" text-anchor="middle" fill="#111" transform="rotate(10 148 138)" font-family="Inter,Arial">C</text>
 <!-- testa -->
 <g transform="translate(46 0) scale(1.08)">${face(L,'c'+t)}</g>
 </svg><div class="cn">${num} · ${n}</div><div class="cs">Capitano</div>`}

const ESU={braccia:['Braccia al cielo',0],pugno:['Pugno al cielo',0],abbraccio:['Abbraccio di squadra',0],stemma:['Mano sullo stemma',0],ginocchio:['Scivolata in ginocchio',0],aereo:['Aeroplanino',0],telefono:['La telefonata',0],ballo:['Il balletto',0],inchino:['Inchino al pubblico',0],capriola:['Capriola',0],giravolta:['Salto con giravolta',0],statua:['La statua',0],corsa:['Corsa sotto la curva',0],applausi:['Applausi ai tifosi',0],indici:['Indici al cielo',0],bacio:['Bacio al cielo',0],silenzio:['Il silenzio',0],cuore:['Cuore con le mani',0],saluto:['Saluto militare',0],violino:['Il violino',0],robot:['Il robot',0],leone:['Il ruggito',0],pesce:['Tuffo a pesce',0]};
// ===== figura intera con braccia snodate (spalla + gomito) =====
const L1=72,L2=66;
function ang(dx,dy){return Math.atan2(-dx,dy)*180/Math.PI}
function ik(sx,sy,tx,ty,bend){let dx=tx-sx,dy=ty-sy,d=Math.hypot(dx,dy);const mx=L1+L2-1;if(d>mx){dx*=mx/d;dy*=mx/d;d=mx}d=Math.max(d,12);
 const base=Math.atan2(dy,dx),al=Math.acos(Math.max(-1,Math.min(1,(L1*L1+d*d-L2*L2)/(2*L1*d)))),u=base+bend*al;
 const ex=sx+L1*Math.cos(u),ey=sy+L1*Math.sin(u),a=ang(ex-sx,ey-sy),a2=ang(sx+dx-ex,sy+dy-ey);let b=a2-a;while(b>180)b-=360;while(b<-180)b+=360;return [a,b]}
// mani: lista di punti [x,y] (più punti = animazione). bend: da che parte va il gomito
function arm2(sx,sy,pts,bend,skin,sleeve,dur,hand=''){const R=pts.map(p=>ik(sx,sy,p[0],p[1],bend));for(let i=1;i<R.length;i++)for(const j of[0,1]){while(R[i][j]-R[i-1][j]>180)R[i][j]-=360;while(R[i][j]-R[i-1][j]<-180)R[i][j]+=360}const A=R[0],ey=sy+L1;
 const an=(i,px,py)=>R.length>1?`<animateTransform attributeName="transform" type="rotate" values="${[...R,R[0]].map(r=>r[i]+' '+px+' '+py).join(';')}" dur="${dur}s" repeatCount="indefinite"${window.__disc?' calcMode="discrete"':''}/>`:'';
 return `<g transform="rotate(${A[0]} ${sx} ${sy})">${an(0,sx,sy)}<path d="M${sx-11} ${sy} Q${sx-13} ${sy+40} ${sx-9} ${ey} L${sx+9} ${ey} Q${sx+12} ${sy+40} ${sx+11} ${sy}Z" fill="${skin}"/><path d="M${sx-15} ${sy-8} L${sx+15} ${sy-8} L${sx+13} ${sy+40} L${sx-13} ${sy+40}Z" fill="${sleeve}"/><circle cx="${sx}" cy="${ey}" r="9" fill="${skin}"/>
 <g transform="rotate(${A[1]} ${sx} ${ey})">${an(1,sx,ey)}<path d="M${sx-9} ${ey} Q${sx-10} ${ey+34} ${sx-6} ${ey+L2} L${sx+6} ${ey+L2} Q${sx+10} ${ey+34} ${sx+9} ${ey}Z" fill="${skin}"/><circle cx="${sx}" cy="${ey+L2+8}" r="10.5" fill="${skin}"/>${hand.replace(/HX/g,sx).replace(/HY/g,ey+L2+8)}</g></g>`}
// ogni esultanza: mani sinistra/destra (punti), gomiti, gambe, extra
const POSE2={
 braccia:{l:[[-20,-60],[-2,-30]],r:[[220,-60],[202,-30]],d:.7},
 pugno:{l:[[42,258]],r:[[180,-60],[150,40]],br:1,d:.55,fist:1},
 abbraccio:{l:[[-60,150]],r:[[260,150]]},
 stemma:{l:[[122,150]],bl:-1,r:[[160,258]],crest:1},
 ginocchio:{l:[[-40,-20],[-20,0]],r:[[240,-20],[220,0]],d:.9,legs:'kneel'},
 aereo:{l:[[-120,150]],r:[[320,90]]},
 telefono:{l:[[44,258]],r:[[150,58]],br:1,phone:1},
 ballo:{l:[[24,170],[54,40]],r:[[150,40],[176,170]],d:.7,legs:'dance'},
 inchino:{l:[[-6,196]],r:[[92,232]],br:-1,bow:1},
 capriola:{l:[[60,196]],r:[[140,196]]},
 giravolta:{l:[[40,-90]],r:[[160,-90]]},
 fermo:{l:[[40,258]],r:[[160,258]]},
 corsa:{l:[[42,258]],r:[[190,-50]],legs:'dance',d:.4},
 applausi:{l:[[92,172],[58,166]],r:[[108,172],[142,166]],d:.35},
 indici:{l:[[58,-78],[66,-66]],r:[[142,-78],[134,-66]],fing:'both',d:.6},
 bacio:{l:[[42,258]],r:[[108,84],[176,-56],[108,84]],br:1,d:1.6},
 silenzio:{l:[[42,258]],r:[[102,88]],br:1,fing:1},
 cuore:{l:[[97,150]],r:[[103,150]],heart:1},
 saluto:{l:[[44,258]],r:[[128,36]],br:1},
 violino:{l:[[44,104]],bl:-1,r:[[96,128],[150,150]],br:1,d:.8,violin:1,bow2:1},
 robot:{l:[[10,120],[54,40],[44,258]],r:[[146,190],[190,120],[160,40]],d:1.5,disc:1},
 leone:{l:[[22,30]],r:[[178,30]],claw:1},
 pesce:{l:[[60,-90]],r:[[140,-90]]},
 statua:{l:[[132,178]],bl:-1,r:[[68,186]],br:1,chin:1},
 arbitro:{l:[[44,258]],r:[[170,-60]],card:1},
 mate_l:{l:[[40,258]],r:[[218,112]],br:1},
 mate_r:{l:[[-18,112]],bl:-1,r:[[160,258]]}};
function figura(o){const L=look(o.id),[s1,s2]=L.sk,c=o.c,c2=o.c2,ref=o.ref,P=POSE2[o.pose]||POSE2.braccia,u='f'+o.id+Math.floor(Math.random()*1e6),d=P.d||1;
 const sh=ref?'#111':o.st?'#0b1f5c':'#f4f4f5',so=ref?'#111':o.st?c2:'#18181b',sl=ref?'#151515':c;
 const FING=`<path d="M HX HY l0 17" stroke="${s1}" stroke-width="6" stroke-linecap="round"/>`,CLAW=`<path d="M HX HY m-9 6 l-4 10 M HX HY m0 9 l0 11 M HX HY m9 6 l4 10" stroke="${s1}" stroke-width="4" stroke-linecap="round"/>`,handL=P.fing==='both'?FING:P.claw?CLAW:'';
 const handR=P.claw?CLAW:P.fing?FING:P.bow2?'<path d="M HX HY m-50 0 l100 0" stroke="#d6b98c" stroke-width="3"/>':P.card?`<rect x="HX" y="HY" width="18" height="26" rx="2" fill="${o.card}" stroke="#0006" transform="translate(-9 -30)"/>`:P.phone?`<path d="M HX HY m-3 -14 l-2 -10 M HX HY m3 12 l3 9" stroke="${s1}" stroke-width="6" stroke-linecap="round"/>`:P.fist?`<circle cx="HX" cy="HY" r="12" fill="${s2}" opacity=".35"/>`:'';
 let legs;
 if(P.legs==='kneel')legs=`<g fill="#3fa34d" opacity=".85"><ellipse cx="10" cy="398" rx="7" ry="4"/><ellipse cx="-12" cy="390" rx="5" ry="3"/><ellipse cx="-30" cy="396" rx="4" ry="2.5"/><ellipse cx="190" cy="398" rx="7" ry="4"/><ellipse cx="212" cy="390" rx="5" ry="3"/><ellipse cx="230" cy="396" rx="4" ry="2.5"/></g><path d="M-60 404 L20 404 M-50 412 L10 412 M180 404 L260 404 M190 412 L250 412" stroke="#ffffff55" stroke-width="3" stroke-linecap="round"/>
 <path d="M64 386 L34 366 L8 356 L14 344 L42 352 L72 372Z" fill="${so}"/><path d="M136 386 L166 366 L192 356 L186 344 L158 352 L128 372Z" fill="${so}"/>
 <path d="M10 358 L-8 352 Q-12 340 0 336 L16 342Z" fill="#111"/><path d="M190 358 L208 352 Q212 340 200 336 L184 342Z" fill="#111"/>
 ${ref?'':`<path d="M44 360 L56 368" stroke="${c}" stroke-width="5"/><path d="M156 360 L144 368" stroke="${c}" stroke-width="5"/>`}
 <path d="M72 300 Q56 340 52 384 L80 392 Q86 344 98 304Z" fill="url(#lg${u})"/><path d="M128 300 Q144 340 148 384 L120 392 Q114 344 102 304Z" fill="url(#lg${u})"/>
 <ellipse cx="64" cy="388" rx="15" ry="9" fill="${s2}"/><ellipse cx="136" cy="388" rx="15" ry="9" fill="${s2}"/>`;
 else{const leg=(x0,dx,ph)=>`<g>${P.legs==='dance'?`<animateTransform attributeName="transform" type="translate" values="0 0;0 ${ph?-22:0};0 0;0 ${ph?0:-22};0 0" dur="${d}s" repeatCount="indefinite"/>`:''}<path d="M${x0} 300 Q${x0-4*dx} 360 ${x0+2*dx} 420 L${x0+24*dx} 420 Q${x0+26*dx} 360 ${x0+28*dx} 300Z" fill="url(#lg${u})"/><path d="M${x0} 400 L${x0+2*dx} 478 L${x0+26*dx} 478 L${x0+25*dx} 400Z" fill="${so}"/>${ref?'':`<rect x="${Math.min(x0+dx,x0+25*dx)}" y="410" width="24" height="5" fill="${c}"/>`}<path d="M${x0-2*dx} 476 L${x0+28*dx} 476 L${x0+30*dx} 494 Q${x0+14*dx} 500 ${x0-8*dx} 496 Q${x0-10*dx} 486 ${x0-2*dx} 476Z" fill="#111"/></g>`;legs=leg(70,1,1)+leg(130,-1,0)}
 const crest=P.crest||!ref?`<path d="M116 136 h16 v10 q0 9 -8 13 q-8 -4 -8 -13z" fill="${c2}" stroke="${o.st?'#0b1f5c':'#111'}" stroke-width="1.5"/>`:'';
 const torso=`<path d="M62 104 Q100 92 138 104 L146 120 L144 272 L56 272 L54 120Z" fill="${sl}"/>
 ${ref?'<rect x="56" y="150" width="88" height="4" fill="#facc15" opacity=".8"/>':o.plain?'':o.st?[78,100,122].map(x=>`<rect x="${x-6}" y="100" width="12" height="172" fill="${c2}"/>`).join(''):`<rect x="94" y="100" width="12" height="172" fill="${c2}"/>`}
 <path d="M62 104 Q100 92 138 104 L146 120 L144 272 L56 272 L54 120Z" fill="url(#sh${u})"/>${crest}
 <path d="M82 100 L100 118 L118 100" stroke="${ref?'#facc15':o.st?'#0b1f5c':c}" stroke-width="7" fill="none"/>
 ${o.num?`<text x="100" y="206" text-anchor="middle" font-size="40" font-weight="900" fill="${o.st?'#facc15':'#111'}" stroke="${o.st?'#0b1f5c':'#fff'}" stroke-width="1.5" font-family="Inter,Arial">${o.num}</text>`:''}
 ${(window.__disc=!!P.disc,'')}${P.violin?'<g transform="rotate(-35 70 112)"><ellipse cx="70" cy="112" rx="16" ry="26" fill="#8b4513"/><ellipse cx="70" cy="106" rx="8" ry="4" fill="#5a2d0c"/><rect x="67" y="60" width="6" height="30" fill="#3b1f0b"/></g>':''}${arm2(54,120,P.l,P.bl||1,s1,sl,d,handL)}${arm2(146,120,P.r,P.br||-1,s1,sl,d,handR)}${(window.__disc=false,'')}${P.heart?'<path d="M100 168 C80 150 76 128 90 124 C96 122 100 128 100 132 C100 128 104 122 110 124 C124 128 120 150 100 168Z" fill="#ef4444" stroke="#fff" stroke-width="2"><animateTransform attributeName="transform" type="scale" values="1;1.12;1" dur=".8s" repeatCount="indefinite" additive="sum"/></path>':''}
 <g transform="translate(46 ${P.chin?-6:0}) scale(1.08)${P.chin?' rotate(-6 50 50)':''}">${face(L,u)}</g>`;
 return `<svg viewBox="-50 -50 300 590"><defs><linearGradient id="lg${u}" x1="0" x2="1"><stop offset="0" stop-color="${s2}"/><stop offset=".5" stop-color="${s1}"/><stop offset="1" stop-color="${s2}"/></linearGradient><linearGradient id="sh${u}" x1="0" x2="1"><stop offset="0" stop-color="#000" stop-opacity=".28"/><stop offset=".45" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".32"/></linearGradient></defs>
 <g ${P.legs==='kneel'?'transform="translate(0 108)"':''}><ellipse cx="100" cy="${P.legs==='kneel'?396:508}" rx="62" ry="9" fill="#000" opacity=".45"/>${legs}
 <path d="M60 268 L140 268 L146 330 L104 334 L100 312 L96 334 L54 330Z" fill="${sh}"/><path d="M60 268 L140 268 L146 330 L104 334 L100 312 L96 334 L54 330Z" fill="url(#sh${u})"/>
 <g ${P.bow?'class="bow"':P.legs==='dance'?'class="hip"':P.legs==='kneel'?'transform="rotate(-4 100 300)"':''}>${torso}</g></g></svg>`}
function figEsu(k,id,T,st,num,mates){if(k==='abbraccio'){const M=mates||[[id+1,2],[id+2,3]];
  return `<div class="hug"><div class="mate l">${figura({id:M[0][0],c:T.c,c2:T.c2,st,num:M[0][1],pose:'mate_l'})}</div><div class="mate c">${figura({id,c:T.c,c2:T.c2,st,num,pose:'abbraccio'})}</div><div class="mate r">${figura({id:M[1][0],c:T.c,c2:T.c2,st,num:M[1][1],pose:'mate_r'})}</div></div>`}
 return figura({id,c:T.c,c2:T.c2,st,num,pose:k})}
let OVQ=[],OVon=false;
let OVT=[];function ovNow(x){OVT.forEach(clearTimeout);OVT=[];OVQ=[x];OVon=false;ovNext()}
let PROVA=null;
function durata(e,X){PROVA=0;try{evento(e,X)}finally{var d=PROVA;PROVA=null}return d?d+350:0}
function ov(x){if(PROVA!==null){PROVA=x.d||2600;return}if(window.__now){window.__now=false;ovNow(x);return}OVQ.push(x);if(OVQ.length>4)OVQ=OVQ.slice(-4);if(!OVon)ovNext()}
function ovNext(){const x=OVQ.shift(),el=document.getElementById('dvov');if(!x){window.SC&&window.SC.stop();OVon=false;el.className='';el.innerHTML='';return}OVon=true;
 el.innerHTML=x.html;el.className='on '+(x.cls||'');if(x.after)x.after(el);OVT.push(setTimeout(()=>{el.className='off '+(x.cls||'');OVT.push(setTimeout(ovNext,350))},x.d||2600))}
const PARATE={presa:['Presa sicura',0,['presa']],tuffo:['Tuffo e presa',0,['presa']],pugno:['Respinta di pugno',0,['respinta']],angolo:['Sulla punta delle dita',0,['angolo']],
 volo:["Volo d'angelo",15,['presa','angolo']],unamano:['Parata a una mano',0,['angolo','respinta']],doppia:['Doppia parata',0,['respinta']],capriola:['Presa con capriola',0,['presa']],muro:['Il Muro',0,['presa','respinta']]};
const GKP={presa:{l:[[92,168]],r:[[108,168]]},tuffo:{l:[[70,-80]],r:[[130,-80]]},pugno:{l:[[84,-40]],r:[[116,-40]],bl:-1,br:1},unamano:{l:[[42,258]],r:[[150,-90]]}};
const HOFF={presa:[0,-70],tuffo:[0,-161],pugno:[0,-146],unamano:[18,-165]};
const GKT={
 presa:{k:[[0,300,250,0,1],[.55,300,244,0,1],[1,300,250,0,1]],b:[[0,300,330,2.4],{t:.55,h:1}],p:'presa',hold:1},
 tuffo:{k:[[0,300,250,0,1],[.22,290,258,-6,1],[.6,330,175,72,1],[.82,345,240,88,1],[1,345,265,90,1]],b:[[0,300,330,2.4],{t:.6,h:1}],p:'tuffo',hold:1},
 angolo:{k:[[0,300,250,0,1],[.22,310,258,6,1],[.6,210,150,-80,1],[.85,200,240,-90,1],[1,200,265,-90,1]],b:[[0,300,330,2.4],{t:.6,h:1},[1,-40,70,1]],p:'tuffo'},
 volo:{k:[[0,300,250,0,1],[.3,310,258,6,1],[.62,245,120,-75,1.05],[.85,230,240,-90,1],[1,230,265,-90,1]],b:[[0,300,330,2.4],{t:.62,h:1}],p:'tuffo',hold:1,slow:1},
 unamano:{k:[[0,300,250,0,1],[.25,290,258,-6,1],[.6,340,150,70,1],[.85,360,240,88,1],[1,360,265,90,1]],b:[[0,300,330,2.4],{t:.6,h:1},[1,600,-30,1]],p:'unamano'},
 pugno:{k:[[0,300,250,0,1],[.3,300,258,0,1],[.55,300,215,0,1],[.8,300,244,0,1],[1,300,250,0,1]],b:[[0,300,330,2.4],{t:.55,h:1},[1,150,-40,1.5]],p:'pugno'},
 doppia:{k:[[0,300,250,0,1],[.15,300,258,0,1],[.35,260,200,-75,1],[.48,250,262,-90,1],[.62,280,250,-10,1],[.8,300,215,70,1],[1,315,265,90,1]],b:[[0,300,330,2.4],{t:.35,h:1},[.62,300,290,1.1],{t:.8,h:1}],p:'tuffo',hold:1},
 capriola:{k:[[0,300,250,0,1],[.22,290,258,-6,1],[.55,330,175,72,1],[.7,345,265,90,1],[.9,370,240,360,1],[1,380,250,360,1]],b:[[0,300,330,2.4],{t:.55,h:1}],p:'tuffo',hold:1},
 muro:{k:[[0,300,250,0,1],[.4,300,250,0,1.3],[1,300,250,0,1.3]],b:[[0,300,330,2.4],{t:.55,h:1},[1,330,380,2.4]],p:'presa',gold:1}};
function gkFig(id,T,pose){const P=GKP[pose]||GKP.tuffo;POSE2.__gk=P;let s=figura({id,c:T.gk,c2:'#111',st:false,plain:1,num:1,pose:'__gk'});
 return s.replace(/r="10\.5" fill="[^"]+"/g,'r="14" fill="#f8fafc" stroke="'+T.gkg+'" stroke-width="4"').replace(/^<svg[^>]*>/,'').replace(/<\/svg>$/,'')}
// tracce portiere: [t, x, y, rot, scala] (perno sui fianchi); palla: [t,x,y,scala] oppure {t,h:1} = nelle mani in quel momento
function lerpTrack(tr,t){let i=0;while(i<tr.length-2&&t>tr[i+1][0])i++;const a=tr[i],b=tr[i+1],u=Math.max(0,Math.min(1,(t-a[0])/(b[0]-a[0]||1))),e=u<.5?2*u*u:1-Math.pow(-2*u+2,2)/2;return a.map((v,j)=>j?v+(b[j]-v)*e:v)}
function handAt(tr,t){const a=lerpTrack(tr.k,t),o=HOFF[tr.p],r=a[3]*Math.PI/180,sc=a[4];return [a[1]+(o[0]*Math.cos(r)-o[1]*Math.sin(r))*sc,a[2]+(o[0]*Math.sin(r)+o[1]*Math.cos(r))*sc]}
function ballAt(tr,t){const B=tr.b.map(q=>Array.isArray(q)?q:[q.t,...handAt(tr,q.t),1]);const lastH=[...tr.b].reverse().find(q=>!Array.isArray(q));
 if(tr.hold&&lastH&&t>=lastH.t){const h=handAt(tr,t);return [t,h[0],h[1],1]}return lerpTrack(B,t)}
function gkScene(id,T,k){const tr=GKT[k];let net='';for(let x=86;x<=514;x+=22)net+=`<line x1="${x}" y1="64" x2="${x}" y2="300" stroke="#ffffff30"/>`;for(let y=64;y<=300;y+=22)net+=`<line x1="86" y1="${y}" x2="514" y2="${y}" stroke="#ffffff30"/>`;
 return `<svg class="gksc" viewBox="0 0 600 340" data-k="${k}"><defs><radialGradient id="gkg"><stop offset="0" stop-color="#ffffff22"/><stop offset="1" stop-color="#0000"/></radialGradient></defs>
 <rect width="600" height="340" fill="#16351f"/><rect y="296" width="600" height="44" fill="#2f8f3e"/><rect x="60" y="20" width="480" height="280" fill="url(#gkg)"/>${net}
 <rect x="76" y="54" width="10" height="248" fill="#f8fafc"/><rect x="514" y="54" width="10" height="248" fill="#f8fafc"/><rect x="76" y="54" width="448" height="10" fill="#f8fafc"/><line x1="0" y1="300" x2="600" y2="300" stroke="#fff" stroke-width="3"/>
 <g class="gkk" ${tr.gold?'style="filter:drop-shadow(0 0 14px #facc15) sepia(.3)"':''}><svg x="-55" y="-150" width="110" height="216" viewBox="-50 -50 300 590" overflow="visible">${gkFig(9000+id,T,tr.p)}</svg></g>
 <ellipse class="gkbs" cx="300" cy="306" rx="10" ry="3" fill="#0006"/>
 <g class="gkb"><circle r="9" fill="#fff" stroke="#111" stroke-width="1.5"/><path d="M-3-3h6l2 5-5 3-5-3z" fill="#111"/></g>
 ${k==='muro'?'<text x="300" y="40" text-anchor="middle" font-size="26" font-weight="900" fill="#facc15" font-family="Inter,Arial" opacity="0">IL MURO<animate attributeName="opacity" values="0;1" begin=".8s" dur=".3s" fill="freeze"/></text>':''}</svg>`}
function gkPlay(root){const sc=root.querySelector('.gksc');if(!sc)return;const k=sc.dataset.k,tr=GKT[k],K=sc.querySelector('.gkk'),B=sc.querySelector('.gkb'),BS=sc.querySelector('.gkbs'),D=tr.slow?2300:1500,t0=performance.now();
 (function f(now){const t=Math.min(1,(now-t0)/D),a=lerpTrack(tr.k,t),b=ballAt(tr,t);K.setAttribute('transform',`translate(${a[1]} ${a[2]}) rotate(${a[3]}) scale(${a[4]})`);B.setAttribute('transform',`translate(${b[1]} ${b[2]}) scale(${b[3]}) rotate(${t*720})`);BS.setAttribute('cx',b[1]);BS.setAttribute('rx',6+b[3]*3);if(t<1&&document.body.contains(sc))requestAnimationFrame(f)})(t0)}
// ===== gestori con i dati veri della partita (X = contesto dato dal gioco) =====
function seedShuffle(arr,seed){const r=rng('lm'+seed),a=[...arr];for(let i=a.length-1;i>0;i--){const j=Math.floor(r()*(i+1));[a[i],a[j]]=[a[j],a[i]]}return a}
// esultanza: mazzo mescolato per partita, il gol n° k prende la carta k: tutti i telefoni vedono la stessa
function esuDi(X,e){const gol=X.ev.filter(x=>x.tipo==='gol'),k=Math.max(0,gol.findIndex(x=>x.id===e.id)),M=seedShuffle(Object.keys(ESU),X.pid);return M[k%M.length]}
function parataDi(X,e){const tipo=(e.dati&&e.dati.parata)||'presa',ok=Object.keys(PARATE).filter(k=>PARATE[k][2].includes(tipo)),sv=X.ev.filter(x=>x.tipo==='occasione'&&x.dati&&x.dati.esito==='parata'&&((x.dati.parata||'presa')===tipo)),k=Math.max(0,sv.findIndex(x=>x.id===e.id));return seedShuffle(ok,X.pid+tipo)[k%ok.length]}
function scoreAt(X,e){let a=0,b=0;for(const x of X.ev){if(x.tipo==='gol'){if(x.club_id===X.casa)a++;else b++}if(x.id===e.id)break}return a+' - '+b}
function varLinee(X,e,annullato,cm){const id=e.giocatore_id,T=X.team(e.club_id),oc=X.altro(e.club_id),O=X.team(oc),did=X.difensore(oc)||id+1,gap=Math.max(10,Math.min(70,cm*1.1))*(annullato?1:-1);
 const X0=(x0,y)=>x0+(340-y)*0.42,dy=322,ay=190,xd0=250,xa0=xd0+gap;
 const fig=(o,cx,fy,w)=>{const h=w*590/300;return `<svg x="${cx-w/2}" y="${fy-0.924*h}" width="${w}" height="${h}" viewBox="-50 -50 300 590" overflow="visible">${figura(o).replace(/^<svg[^>]*>/,'').replace(/<\/svg>$/,'')}</svg>`};
 let stripes='';for(let i=-2;i<9;i++)stripes+=`<polygon points="${X0(i*80,340)},340 ${X0(i*80+40,340)},340 ${X0(i*80+40,0)},0 ${X0(i*80,0)},0" fill="#33963f"/>`;
 const ln=(x0,col,dl)=>`<line x1="${X0(x0,340)}" y1="340" x2="${X0(x0,0)}" y2="0" stroke="${col}" stroke-width="4" stroke-dasharray="400" stroke-dashoffset="400"><animate attributeName="stroke-dashoffset" from="400" to="0" begin="${dl}s" dur=".5s" fill="freeze"/></line>`;
 const mx=(X0(xd0,40)+X0(xa0,40))/2;
 return `<svg class="varsc" viewBox="0 0 600 340"><rect width="600" height="340" fill="#38a047"/>${stripes}<line x1="${X0(560,340)}" y1="340" x2="${X0(560,0)}" y2="0" stroke="#fff" stroke-width="5" opacity=".9"/>
 ${fig({id:did,c:O.c,c2:O.c2,st:O.st,num:X.num(did),pose:'fermo'},X0(xd0,dy),dy,104)}${fig({id,c:T.c,c2:T.c2,st:T.st,num:X.num(id),pose:'fermo'},X0(xa0,ay),ay,80)}
 ${ln(xd0,'#3b82f6',.3)}${ln(xa0,'#ef4444',.8)}<g opacity="0"><animate attributeName="opacity" from="0" to="1" begin="1.3s" dur=".3s" fill="freeze"/><rect x="${mx-46}" y="22" width="92" height="30" rx="6" fill="${annullato?'#e11d48':'#00985f'}"/><text x="${mx}" y="43" text-anchor="middle" font-size="17" font-weight="900" fill="#fff" font-family="Inter,Arial">${cm} cm</text></g>
 <rect x="10" y="10" width="64" height="28" rx="5" fill="#111" stroke="#a78bfa" stroke-width="2"/><text x="42" y="30" text-anchor="middle" font-size="16" font-weight="900" fill="#fff" font-family="Inter,Arial">VAR</text>
 <rect x="10" y="300" width="270" height="30" rx="5" fill="#000b"/><text x="20" y="320" font-size="14" font-weight="800" fill="#fff" font-family="Inter,Arial"><tspan fill="#60a5fa">━</tspan> ultimo difensore  <tspan fill="#f87171">━</tspan> ${esc(X.nome(id))}</text></svg>`}
const esc=s=>String(s??'').replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
// animazioni semplici: porta con il pallone (gol, palo, traversa) e cartellino
function porta(k){const path={gol:'M40 190 Q 90 60 205 62',palo:'M40 190 Q 70 100 56 75 Q 40 100 14 150',trav:'M40 190 Q 110 20 160 33 Q 185 5 225 -10'}[k];let rete='';for(let i=62;i<260;i+=14)rete+=`<path d="M${i} 38V140"/>`;for(let y=50;y<140;y+=14)rete+=`<path d="M52 ${y}H268"/>`;
 return `<svg class="psc" viewBox="0 -20 320 230" width="300"><g stroke="#4d6695" stroke-width="1">${rete}</g><path d="M50 150V34H270V150" fill="none" stroke="#fff" stroke-width="8"/><path d="M0 152H320" stroke="#13a86b" stroke-width="4"/><circle r="13" fill="#fff" stroke="#222" stroke-width="3" stroke-dasharray="7 6"><animateMotion dur=".9s" fill="freeze" begin="indefinite" path="${path}"/></circle></svg>`}
// ---- scene con le foto (scene.js, caricato solo quando serve) ----
let chiesta=false;
function prepara(){if(chiesta)return;chiesta=true;const s=document.createElement('script');s.src='scene.js?v=1';s.onerror=()=>{chiesta=false;s.remove()};document.head.appendChild(s)}
// quale scena per l'evento, con nomi, numeri e divise della partita
function scena(e,X){const id=e.giocatore_id,d=e.dati||{},T=X.team(e.club_id),O=X.team(X.altro(e.club_id)),rig=d.come==='rigore';
 const o={nome:X.nome(id),num:X.num(id),min:e.minuto+"'",punt:'',att:T.kit,dif:O.kit,gk:O.kgk},S=(s,ms,extra)=>({s,d:ms,o:{...o,...extra}});
 if(e.tipo==='gol')return S(rig?'rgol':'gol',rig?4700:6500,{punt:scoreAt(X,e)});
 if(e.tipo==='occasione'){if(d.esito==='parata'){if(rig)return S('rpar',4600);const k=X.portiere(X.altro(e.club_id));return S('parata',3600,k?{nome:X.nome(k),num:X.num(k)}:{})}
  if(d.esito==='palo')return S(rig?'rpal':/travers/i.test(e.testo||'')?'traversa':'palo',rig?4600:3600);
  if(d.esito==='fuori'||d.esito==='alto')return S(rig?'rfuo':'fuori',rig?4600:3600);return null}
 // nei falli la maglia di chi lo subisce è quella avversaria
 if(e.tipo==='giallo'||e.tipo==='rosso')return S(e.tipo==='giallo'?'fallo':'espulsione',e.tipo==='giallo'?6200:6400,{att:O.kit,dif:T.kit});
 if(e.tipo==='infortunio')return S('infortunio',4400);
 if(e.tipo==='fuorigioco')return S('fuorigioco',5200);
 if(e.tipo==='cambio')return S('cambio',3800,{esce:X.nome(e.assist_id),numEsce:X.num(e.assist_id),numEntra:X.num(id)});
 return null}
// con la finestra dei cambi (o un elenco) aperta nessuna animazione copre i comandi
const comandi=()=>!!document.getElementById('pzw')||document.getElementById('ov')?.style.display==='flex';
function ferma(){OVT.forEach(clearTimeout);OVT=[];OVQ=[];OVon=false;window.SC&&window.SC.stop();const el=document.getElementById('dvov');if(el){el.className='';el.innerHTML=''}}
// ogni azione si anima una volta sola, anche se il server la riscrive dopo un cambio
const VISTI=new Set();
function evento(e,X){const id=e.giocatore_id,d=e.dati||{},mn=e.minuto+"'",T=X.team(e.club_id);if(!T)return;const nm=esc(X.nome(id));
 const chiave=[X.pid,e.minuto,e.tipo,id,e.tipo==='tattica'?e.testo:''].join('|');if(PROVA===null){if(VISTI.has(chiave))return;VISTI.add(chiave)}
 if(comandi())return;
 const sc=window.SC&&window.SC.pronta()&&scena(e,X);
 if(sc){ov({d:sc.d,cls:'scena',html:'<div class="ovbg" style="--c:#07101f"></div><div class="ovscena"></div>',after:el=>window.SC.play(sc.s,sc.o,el.querySelector('.ovscena'))});return}
 const box=(sopra,titolo,col,sotto)=>`<div class="ovbg" style="--c:#07101f"></div><div class="ovs">${sopra}<div class="ovt" style="color:${col}">${titolo}</div><div class="ovnm">${sotto}</div><div class="ovsub">${esc(T.n)} · ${mn}</div></div>`;
 const via=el=>el.querySelector('animateMotion')?.beginElement();
 const carta=c=>`<div class="ovc" style="background:${c}"></div>`;
 if(e.tipo==='gol')ov({d:2600,cls:'var',html:box(porta('gol'),'GOL!','#39ff9a',nm+(d.come==='rigore'?' (rigore)':'')+'<br>'+scoreAt(X,e)),after:via});
 else if(e.tipo==='occasione'&&d.esito==='palo'){const tr=/travers/i.test(e.testo||'');ov({d:2200,cls:'var',html:box(porta(tr?'trav':'palo'),tr?'TRAVERSA!':'PALO!','#fff',nm),after:via})}
 else if(e.tipo==='giallo')ov({d:1600,cls:'card',html:box(carta('#ffd21f'),'Ammonito','#ffd21f',nm)});
 else if(e.tipo==='rosso')ov({d:2400,cls:'card',html:box(carta('#e02b2b'),'Espulso','#ff5c5c',nm)});
 else if(e.tipo==='infortunio')ov({d:2400,cls:'card',html:box('<div class="ovic">🚑</div>','Infortunio','#ff8a3d',nm)});
 else if(e.tipo==='var'){const annul=d.esito!=='revocato';ov({d:2600,cls:'var',html:box('<div class="ovic">📺</div>',annul?'Gol annullato':'Rigore revocato','#ff5c5c',nm+(d.tipo==='fuorigioco'?'<br>fuorigioco':''))})}
 else if(e.tipo==='occasione'&&d.esito==='parata'){const oc=X.altro(e.club_id),gk=X.portiere(oc);ov({d:1500,cls:'mini',html:`<div class="ovmini" style="--c:${X.team(oc).c}"><div><div class="ovbig2">🧤 ${d.come==='rigore'?'RIGORE PARATO!':'PARATA!'}</div><div class="ovnm">${esc(gk?X.nome(gk):'')} <span>${mn}</span></div></div></div>`})}
 else if(e.tipo==='fuorigioco')ov({d:1400,cls:'mini',html:`<div class="ovmini" style="--c:${T.c}"><div><div class="ovbig2">🚩 FUORIGIOCO</div><div class="ovnm">${nm} <span>${mn}</span></div></div></div>`});
 else if(e.tipo==='cambio'){const out=e.assist_id;ov({d:2600,cls:'board',html:`<div class="ov4" style="--c:${T.c}"><div class="ovbig2">${esc(T.n)} · ${mn}</div><div class="ov4led"><b class="out">${X.num(out)}</b><b class="in">${X.num(id)}</b></div><div class="ovnm" style="color:#ff6b6b">▼ Esce ${esc(X.nome(out))}</div><div class="ovnm" style="color:#39ff9a">▲ Entra ${nm}</div></div>`})}
 else if(e.tipo==='tattica'&&X.mio&&e.club_id!==X.mio&&[X.casa,X.altro(X.casa)].includes(X.mio))ov({d:2800,cls:'mini',html:`<div class="ovmini" style="--c:#f5c518"><div><div class="ovbig2">📢 AVVERSARIO <span style="color:#9ca3af">${mn}</span></div><div class="ovnm" style="font-size:17px">${esc(String(e.testo||'').replace(/^\S+\s/,''))}</div>${d.perche?`<div class="ovsub">${esc(d.perche)}</div>`:''}</div></div>`});}

const st=document.createElement('style');st.textContent=".ovs{position:relative;text-align:center;font-family:Inter,sans-serif}.ovt{font-size:34px;font-weight:900;margin:8px 0 4px}.ovc{width:84px;height:120px;border-radius:9px;margin:0 auto}.ovic{font-size:80px}\n#dvov .ovbg{background:#07101fee}\n#dvov{position:fixed;inset:0;z-index:50;pointer-events:none;display:none;align-items:center;justify-content:center}\n#dvov.on,#dvov.off{display:flex}#dvov.on>*{animation:ovin .35s ease-out both}#dvov.off>*{animation:ovout .35s ease-in both}\n@keyframes ovin{from{opacity:0;transform:scale(.85)}}@keyframes ovout{to{opacity:0;transform:scale(1.08)}}\n.ovbg{position:absolute;inset:0;background:radial-gradient(circle at 50% 45%,color-mix(in srgb,var(--c) 55%,transparent),#000d 70%)}\n#dvov.gol,#dvov.card,#dvov.var{gap:18px;padding:16px}\n.ovgol{position:absolute;top:8%;left:0;right:0;text-align:center;font:900 clamp(56px,14vw,120px)/1 Inter,sans-serif;color:#fff;text-shadow:0 6px 30px #000,0 0 40px var(--c,#00c46a);letter-spacing:4px;animation:golpop .6s cubic-bezier(.2,1.6,.4,1) both!important}\n@keyframes golpop{from{transform:scale(2.4);opacity:0}}\n.ovfig{position:relative;width:min(34vw,210px);height:min(64vh,420px)}.ovfig svg{width:100%;height:100%;overflow:visible}.ovfig>div>svg{display:block}\n.ovtx{position:relative;max-width:min(52vw,360px)}\n.ovnm{font:800 22px Inter,sans-serif;color:#fff}.ovnm span{color:#9ca3af;font-weight:700;font-size:16px}\n.ovtm{display:inline-block;margin:4px 0;padding:2px 8px;border-radius:6px;background:var(--c);font:800 11px Inter,sans-serif;color:#fff}\n.ovsub{font:700 14px Inter,sans-serif;color:#d1d5db;margin-top:4px}\n.ovesu{margin-top:10px;font:800 15px Inter,sans-serif;color:#fde68a}.tal{background:#facc15;color:#111;border-radius:10px;padding:1px 7px;font-size:12px}.free{background:#374151;color:#e5e7eb;border-radius:10px;padding:1px 7px;font-size:12px}\n.ovbig{font:900 clamp(30px,7vw,54px)/1 Inter,sans-serif;letter-spacing:2px;text-shadow:0 4px 20px #000}\n.ovrow{display:flex;gap:10px;align-items:center;margin-top:10px}.ovav{width:54px;height:54px;border-radius:50%;overflow:hidden;border:3px solid #fff;flex:none}.ovav svg{width:100%;height:100%}\n.ovvar{position:relative;font:900 64px Inter,sans-serif;color:#fff;background:#111;border:4px solid #a78bfa;border-radius:14px;padding:18px 26px;box-shadow:0 0 40px #7c3aed}\n#dvov.mini{align-items:flex-start;padding-top:96px}\n.ovmini{display:flex;gap:12px;align-items:center;background:#0b1220ee;border:2px solid var(--c);border-left:8px solid var(--c);border-radius:14px;padding:10px 16px;box-shadow:0 10px 30px #000a}\n.ovbig2{font:900 18px Inter,sans-serif;color:#fff;letter-spacing:1px}\n.tab{display:flex;flex-direction:column;background:#111;border-radius:6px;padding:4px 8px;font:900 18px monospace}.tab .in{color:#22c55e}.tab .out{color:#ef4444}\n.varbox{position:relative;width:min(92vw,640px);text-align:center}.varsc{width:100%;border-radius:12px;border:3px solid #a78bfa;box-shadow:0 0 40px #7c3aed;display:block}.vdec{font:900 clamp(18px,4.5vw,28px) Inter,sans-serif;margin-top:10px;text-shadow:0 3px 14px #000;opacity:0;animation:vdin .3s 1.6s forwards!important}@keyframes vdin{to{opacity:1}}\n.gksc{width:100%;border-radius:12px;border:3px solid #ffffff40;display:block;background:#16351f}\n/* esultanze */\n.p-corsa{animation:corsa 2.4s linear infinite}@keyframes corsa{0%{transform:translateX(-70%)}100%{transform:translateX(70%)}}\n.p-applausi,.p-cuore,.p-saluto,.p-violino,.p-silenzio{animation:breath 1.2s ease-in-out infinite}.p-indici,.p-bacio{animation:jump 1s ease-in-out infinite}\n.p-robot{animation:robo 1.5s steps(3) infinite}@keyframes robo{0%{transform:translateX(-4%)}50%{transform:translateX(4%)}}\n.p-leone{animation:leone .25s ease-in-out infinite;transform-origin:50% 100%}@keyframes leone{0%,100%{transform:scale(1.02,.96) translateX(-1%)}50%{transform:scale(1.02,.96) translateX(1%)}}\n.p-pesce{animation:pesce 2s cubic-bezier(.3,.7,.4,1) infinite;transform-origin:50% 60%}@keyframes pesce{0%{transform:translateX(-80%) translateY(-10%) rotate(0)}30%{transform:translateX(-40%) translateY(-6%) rotate(70deg)}45%{transform:translateX(-20%) translateY(22%) rotate(84deg)}85%,100%{transform:translateX(35%) translateY(24%) rotate(86deg)}}\n\n.bow{transform-origin:100px 290px;animation:bow 1.8s ease-in-out infinite}@keyframes bow{0%,15%,100%{transform:none}40%,70%{transform:scaleY(.72) translateY(10px)}}\n.hip{transform-origin:100px 290px;animation:hip .7s ease-in-out infinite}@keyframes hip{0%,100%{transform:rotate(-6deg)}50%{transform:rotate(6deg)}}\n.p-ginocchio{animation:slide 1.3s cubic-bezier(.2,.8,.3,1) both}@keyframes slide{from{transform:translateX(-90%)}to{transform:none}}\n.p-aereo{animation:aereo 2.4s ease-in-out infinite}@keyframes aereo{0%,100%{transform:translateX(-45%) rotate(-16deg)}50%{transform:translateX(45%) rotate(16deg)}}\n.p-ballo{animation:ballo .7s ease-in-out infinite}@keyframes ballo{0%,100%{transform:translateX(-5%)}50%{transform:translateX(5%)}}\n.p-capriola{animation:capr 1.6s ease-in-out infinite;transform-origin:50% 55%}@keyframes capr{0%,15%{transform:none}35%{transform:translateY(-22%)}70%{transform:translateY(-22%) rotate(360deg)}85%,100%{transform:rotate(360deg)}}\n.p-giravolta{animation:gira 1.4s ease-in-out infinite}@keyframes gira{0%,100%{transform:translateY(0) scaleX(1)}25%{transform:translateY(-20%) scaleX(0)}50%{transform:translateY(-22%) scaleX(-1)}75%{transform:translateY(-20%) scaleX(0)}}\n.p-statua{filter:sepia(1) saturate(2.4) hue-rotate(-12deg) brightness(1.1) drop-shadow(0 0 18px #facc15)}\n.p-braccia{animation:jump .7s ease-in-out infinite}.p-pugno{animation:jump .55s ease-in-out infinite}@keyframes jump{0%,100%{transform:none}50%{transform:translateY(-6%)}}\n.p-stemma,.p-telefono{animation:breath 1.4s ease-in-out infinite}@keyframes breath{50%{transform:scale(1.03)}}\n.ovfig.wide{width:min(60vw,420px)}.p-abbraccio{}.hug{display:flex;height:100%;justify-content:center;animation:jump 1s ease-in-out infinite}.hug .mate{height:100%;width:38%;flex:none}.hug .mate svg{width:100%;height:100%;overflow:visible}.hug .l{margin-right:-14%;transform:rotate(7deg) scale(.92);transform-origin:50% 100%}.hug .r{margin-left:-14%;transform:rotate(-7deg) scale(.92);transform-origin:50% 100%}.hug .c{z-index:1}\n.ref{animation:none}\n@media(max-width:700px){#dvov.gol,#dvov.card,#dvov.var{flex-direction:column;gap:6px}.ovfig{width:42vw;height:44vh}.ovtx{max-width:90vw;text-align:center}.ovrow{justify-content:center}.ovgol{top:4%}}\n";st.textContent+='.ovscena{position:relative;width:min(96vw,620px,calc(72vh * 4 / 3))}.ovscena canvas{width:100%;display:block;border-radius:14px;border:1px solid #1d3359}';
document.head.appendChild(st);
st.textContent+=".ov4{width:min(78vw,300px);background:#0b0b0b;border:6px solid #f5c518;border-radius:18px;padding:12px;text-align:center;box-shadow:0 20px 50px #000c}.ov4led{display:flex;gap:10px;margin:10px 0}.ov4led b{flex:1;background:#000;border-radius:10px;font:800 68px/1.15 ui-monospace,monospace}.ov4led .out{color:#ff3b30;text-shadow:0 0 16px #ff3b30}.ov4led .in{color:#30ff6a;text-shadow:0 0 16px #30ff6a}";
function mount(){if(!document.getElementById('dvov')){const d=document.createElement('div');d.id='dvov';document.body.appendChild(d)}}
window.DV={head,capSvg,look,face,prepara,ferma,durata(e,X){mount();return durata(e,X)},evento(e,X){mount();evento(e,X)},ESU,PARATE};
})();
