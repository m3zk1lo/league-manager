// ===== Rendering 3D della partita: legge lo stato del motore (campo.js) e lo disegna con Three.js =====
(function(){
const T=THREE;let INTRO=0,INTRO0=1,R3,scene,cam,wrapEl,ow=0,MODELS=new Map(),ballM,ballSh,camPos=new T.Vector3(0,25,60),camLook=new T.Vector3(0,0,0),VIEW='tv';
const X=x=>x-52.5,Z=y=>y-34;let TEAMC=['#1f4fd6','#d02525'];const L=c=>new T.MeshLambertMaterial({color:c});
function canvasTex(w,h,fn){const c=document.createElement('canvas');c.width=w;c.height=h;fn(c.getContext('2d'),w,h);const t=new T.CanvasTexture(c);t.anisotropy=4;return t}
function pitch(){
 // campo con tagli d'erba verticali, come in TV
 const tex=canvasTex(1260,840,(g,w,h)=>{const sx=w/126,sy=h/84,ox=10.5*sx,oy=8*sy;g.fillStyle='#24682f';g.fillRect(0,0,w,h);for(let i=0;i<18;i++){g.fillStyle=i%2?'#2c7d38':'#276f32';g.fillRect(ox+i*105/18*sx,oy,105/18*sx+1,68*sy)}
  g.strokeStyle='rgba(255,255,255,.95)';g.lineWidth=3.2;const R=(x,y,a,b)=>g.strokeRect(ox+x*sx,oy+y*sy,a*sx,b*sy);R(0,0,105,68);g.beginPath();g.moveTo(ox+52.5*sx,oy);g.lineTo(ox+52.5*sx,oy+68*sy);g.stroke();g.beginPath();g.arc(ox+52.5*sx,oy+34*sy,9.15*sx,0,7);g.stroke();
  R(0,13.84,16.5,40.32);R(0,24.84,5.5,18.32);R(88.5,13.84,16.5,40.32);R(99.5,24.84,5.5,18.32);g.fillStyle='#fff';[[11,34],[94,34],[52.5,34]].forEach(([x,y])=>{g.beginPath();g.arc(ox+x*sx,oy+y*sy,4,0,7);g.fill()});
  g.beginPath();g.arc(ox+11*sx,oy+34*sy,9.15*sx,-0.93,0.93);g.stroke();g.beginPath();g.arc(ox+94*sx,oy+34*sy,9.15*sx,Math.PI-0.93,Math.PI+0.93);g.stroke()});
 const m=new T.Mesh(new T.PlaneGeometry(126,84),new T.MeshLambertMaterial({map:tex}));m.rotation.x=-Math.PI/2;scene.add(m);
 const trk=new T.Mesh(new T.PlaneGeometry(146,104),new T.MeshLambertMaterial({color:0x8f979c}));trk.rotation.x=-Math.PI/2;trk.position.y=-.03;scene.add(trk);
 // cartelloni pubblicitari con sponsor inventati
 const SP=[['ALBORA','#0f766e'],['VENTIX','#1d4ed8'],['MAREDO','#b45309'],['FULGOR','#b91c1c'],['NUVIA','#7c3aed'],['TERRACO','#15803d']];
 const adT=canvasTex(1536,64,(g,w,h)=>{for(let k=0;k<12;k++){const [n,c]=SP[k%SP.length];g.fillStyle=c;g.fillRect(k*128,0,128,h);g.fillStyle='#fff';g.font='bold 26px Arial';g.textAlign='center';g.textBaseline='middle';g.fillText(n,k*128+64,34)}});adT.wrapS=T.RepeatWrapping;
 const board=(w,x,z,ry)=>{const t=adT.clone();t.needsUpdate=true;t.repeat.set(w/96,1);const b=new T.Mesh(new T.BoxGeometry(w,.9,.15),[L('#222'),L('#222'),L('#222'),L('#222'),new T.MeshBasicMaterial({map:t}),L('#222')]);b.position.set(x,.45,z);b.rotation.y=ry;scene.add(b)};
 board(120,0,-38.5,0);board(54,-33,38.5,Math.PI);board(54,33,38.5,Math.PI);board(76,-56.5,0,Math.PI/2);board(76,56.5,0,-Math.PI/2);
 // panchine sul lato vicino
 [-11,11].forEach((x,k)=>{const b=new T.Mesh(new T.BoxGeometry(9,1.6,2.2),new T.MeshLambertMaterial({color:0xdfe7ee,transparent:true,opacity:.55}));b.position.set(x,.8,39.8);scene.add(b);
  for(let s=0;s<8;s++){const p=new T.Mesh(new T.CylinderGeometry(.22,.22,.9,6),L(k?TEAMC[1]:TEAMC[0]));p.position.set(x-3.6+s*1.03,.65,40.2);scene.add(p);const h=new T.Mesh(new T.SphereGeometry(.15,8,6),L('#e0b088'));h.position.set(x-3.6+s*1.03,1.2,40.2);scene.add(h)}});
 // tribune piene: anello di settori in salita con il pubblico
 const crowdT=(c1,c2)=>{const t=canvasTex(512,256,(g,w,h)=>{g.fillStyle='#2a2f38';g.fillRect(0,0,w,h);const cs=[c1,c1,c1,c2,c2,'#f8fafc','#e5e7eb','#94a3b8','#111827',c1];for(let y=0;y<h;y+=5){g.fillStyle='#1f242b';g.fillRect(0,y+4,w,1);for(let x=0;x<w;x+=3.2){g.fillStyle=cs[(Math.random()*cs.length)|0];g.fillRect(x+Math.random(),y+1,2.4,2.8)}}});t.wrapS=t.wrapT=T.RepeatWrapping;return t};
 const ct=crowdT(TEAMC[0],TEAMC[1]);
 const tier=(w,x,z,ry,y0,d,ang,rep)=>{const t=ct.clone();t.needsUpdate=true;t.repeat.set(rep,3);const m=new T.Mesh(new T.PlaneGeometry(w,d),new T.MeshLambertMaterial({map:t,side:T.DoubleSide}));const G=new T.Group();G.position.set(x,0,z);G.rotation.y=ry;m.rotation.x=-Math.PI/2+ang;m.position.set(0,y0+Math.sin(ang)*d/2,-Math.cos(ang)*d/2);G.add(m);scene.add(G);return G};
 const ring=[[150,0,-42,0,6],[150,0,42,Math.PI,6],[112,-62,0,Math.PI/2,4.5],[112,62,0,-Math.PI/2,4.5]];
 ring.forEach(([w,x,z,ry,rep])=>{tier(w,x,z,ry,.6,22,.62,rep);tier(w*1.08,x*1.3,z?z*1.42:0,ry,15,16,.72,rep);
  const wall=new T.Mesh(new T.PlaneGeometry(w*1.15,6),L('#d7dde3'));const G=new T.Group();G.position.set(x?x*1.62:0,0,z?z*1.78:0);G.rotation.y=ry;wall.position.set(0,26,0);G.add(wall);scene.add(G);
  // tetto bianco solo sopra l'anello alto
  const rf=new T.Mesh(new T.PlaneGeometry(w*1.2,16),new T.MeshLambertMaterial({color:0xf1f5f9,side:T.DoubleSide}));const G2=new T.Group();G2.position.set(x?x*1.55:0,0,z?z*1.7:0);G2.rotation.y=ry;rf.rotation.x=-Math.PI/2-.18;rf.position.set(0,30,6);G2.add(rf);scene.add(G2)});
 [[-62,-42],[62,-42],[-62,42],[62,42]].forEach(([x,z])=>{const t=ct.clone();t.needsUpdate=true;t.repeat.set(2,3);const m=new T.Mesh(new T.CircleGeometry(30,10,0,Math.PI/2),new T.MeshLambertMaterial({map:t,side:T.DoubleSide}));m.rotation.x=-Math.PI/2+.62;m.position.set(x+Math.sign(x)*2,9,z+Math.sign(z)*2);m.rotation.z=Math.atan2(-z,x)-Math.PI/4;scene.add(m)});
 // porte
 [0,105].forEach(gxw=>{const d=gxw?1:-1,x=X(gxw),wm=new T.MeshLambertMaterial({color:0xffffff});
  const post=z=>{const m=new T.Mesh(new T.CylinderGeometry(.07,.07,2.44,8),wm);m.position.set(x,1.22,z);scene.add(m)};post(-3.66);post(3.66);
  const bar=new T.Mesh(new T.CylinderGeometry(.07,.07,7.32,8),wm);bar.rotation.x=Math.PI/2;bar.position.set(x,2.44,0);scene.add(bar);
  const net=canvasTex(64,64,(g,w,h)=>{g.strokeStyle='rgba(255,255,255,.75)';g.lineWidth=1;for(let i=0;i<=w;i+=6){g.beginPath();g.moveTo(i,0);g.lineTo(i,h);g.stroke();g.beginPath();g.moveTo(0,i);g.lineTo(w,i);g.stroke()}});net.wrapS=net.wrapT=T.RepeatWrapping;
  const nm=new T.MeshBasicMaterial({map:net,transparent:true,side:T.DoubleSide});
  const back=new T.Mesh(new T.PlaneGeometry(7.32,2.44),nm);back.rotation.y=Math.PI/2;back.position.set(x+d*1.8,1.22,0);scene.add(back);
  const top=new T.Mesh(new T.PlaneGeometry(1.8,7.32),nm);top.rotation.x=Math.PI/2;top.position.set(x+d*.9,2.44,0);scene.add(top);
  [-3.66,3.66].forEach(z=>{const sd=new T.Mesh(new T.PlaneGeometry(1.8,2.44),nm);sd.position.set(x+d*.9,1.22,z);scene.add(sd)});
  // fotografi dietro la porta
  for(let k=0;k<4;k++){const f=new T.Mesh(new T.BoxGeometry(.5,.7,.5),L('#1f2937'));f.position.set(x+d*4.2,.35,(k<2?-1:1)*(9+k%2*3));scene.add(f)}});
 // città intorno (per la ripresa dall'alto)
 const gnd=new T.Mesh(new T.PlaneGeometry(700,700),L('#7c8a7f'));gnd.rotation.x=-Math.PI/2;gnd.position.y=-.06;scene.add(gnd);
 const plaza=new T.Mesh(new T.CircleGeometry(118,40),L('#a9ada8'));plaza.rotation.x=-Math.PI/2;plaza.position.y=-.05;plaza.scale.z=.78;scene.add(plaza);
 const roadM=L('#4b5563');for(let k=-3;k<=3;k++){const a=new T.Mesh(new T.PlaneGeometry(700,7),roadM);a.rotation.x=-Math.PI/2;a.position.set(0,-.04,k*85+(k>0?40:k<0?-40:0)*0);if(Math.abs(k)>=2){scene.add(a)}const b=a.clone();b.rotation.z=Math.PI/2;b.position.set(k*85,-.04,0);if(Math.abs(k)>=2)scene.add(b)}
 const roofs=['#c2410c','#b45309','#9f1239','#475569'];let rs=11;const rr=()=>(rs=rs*16807%2147483647)/2147483647;
 for(let n=0;n<260;n++){const x=(rr()-.5)*620,z=(rr()-.5)*620;if(Math.abs(x)<150&&Math.abs(z)<118)continue;if(rr()<.35){const t=new T.Mesh(new T.SphereGeometry(2+rr()*2,8,6),L('#3f7f3f'));t.position.set(x,2.5,z);scene.add(t);continue}
  const w=6+rr()*8,d=6+rr()*8,h=rr()<.15?12+rr()*20:3+rr()*3;const hb=new T.Mesh(new T.BoxGeometry(w,h,d),L(h>10?'#e5e7eb':'#f5f5f4'));hb.position.set(x,h/2,z);scene.add(hb);
  if(h<10){const rf=new T.Mesh(new T.ConeGeometry(Math.max(w,d)*.72,2.6,4),L(roofs[(rr()*4)|0]));rf.rotation.y=Math.PI/4;rf.position.set(x,h+1.3,z);rf.scale.set(w/Math.max(w,d),1,d/Math.max(w,d));scene.add(rf)}}
 for(let k=0;k<50;k++){const a=k/50*Math.PI*2;const t=new T.Mesh(new T.SphereGeometry(2.2,8,6),L('#4d8a3f'));t.position.set(Math.cos(a)*112,2.4,Math.sin(a)*86);scene.add(t)}
 // torri faro
 [[-78,-60],[78,-60],[-78,60],[78,60]].forEach(([x,z])=>{const m=new T.Mesh(new T.CylinderGeometry(.5,.8,44,6),L('#9ca3af'));m.position.set(x,22,z);scene.add(m);const l=new T.Mesh(new T.BoxGeometry(7,3.5,.6),new T.MeshBasicMaterial({color:0xfffbe6}));l.position.set(x,44,z);l.lookAt(0,0,0);scene.add(l)})}
function numTex(n,c,c2){return canvasTex(64,64,(g,w,h)=>{g.fillStyle=c;g.fillRect(0,0,w,h);g.fillStyle=c2;g.font='bold 40px Arial';g.textAlign='center';g.textBaseline='middle';g.fillText(n,32,36)})}
function model(p,st){const g=new T.Group(),pg=new T.Group();g.add(pg);
 const tm=p.ref?{c:'#facc15',c2:'#111111',sh:'#111111'}:st.TEAM[p.t],gk=!p.ref&&p.i===0,shirt=p.ref?'#facc15':gk?(p.t?'#a855f7':'#22c55e'):tm.c;
 const L=c=>new T.MeshLambertMaterial({color:c}),skin=L(p.sk),M={};
 const limb=(x,y,len,r,mat)=>{const piv=new T.Group();piv.position.set(x,y,0);const m=new T.Mesh(new T.CylinderGeometry(r,r*.85,len,6),mat);m.position.y=-len/2;piv.add(m);pg.add(piv);return piv};
 M.lL=limb(-.12,.92,.9,.085,skin);M.lR=limb(.12,.92,.9,.085,skin);
 [M.lL,M.lR].forEach(l=>{const sock=new T.Mesh(new T.CylinderGeometry(.09,.08,.34,6),L(p.ref?'#111111':tm.c2));sock.position.y=-.7;l.add(sock);const boot=new T.Mesh(new T.BoxGeometry(.12,.08,.24),L('#111111'));boot.position.set(0,-.9,.05);l.add(boot)});
 const shorts=new T.Mesh(new T.BoxGeometry(.44,.26,.27),L(gk?'#111111':tm.sh));shorts.position.y=.92;pg.add(shorts);
 const back=p.ref?L(shirt):new T.MeshLambertMaterial({map:numTex(p.num,shirt,gk?'#111':tm.c2)});const sm=L(shirt);
 const torso=new T.Mesh(new T.BoxGeometry(.48,.62,.27),[sm,sm,sm,sm,sm,back]);torso.position.y=1.36;pg.add(torso);
 if(p.ref){const band=new T.Mesh(new T.BoxGeometry(.49,.12,.28),L('#111111'));band.position.y=1.6;pg.add(band)}
 M.aL=limb(-.31,1.6,.62,.06,gk?sm:skin);M.aR=limb(.31,1.6,.62,.06,gk?sm:skin);
 if(gk)[M.aL,M.aR].forEach(a=>{const gl=new T.Mesh(new T.SphereGeometry(.08,8,6),L('#d9f99d'));gl.position.y=-.64;a.add(gl)});
 const head=new T.Mesh(new T.SphereGeometry(.14,12,10),skin);head.position.y=1.84;pg.add(head);
 const hair=new T.Mesh(new T.SphereGeometry(.145,12,10,0,Math.PI*2,0,Math.PI/2),L('#2a1a0e'));hair.position.y=1.86;pg.add(hair);
 if(p.ref===2){const fl=new T.Mesh(new T.PlaneGeometry(.35,.25),new T.MeshLambertMaterial({color:'#f97316',side:T.DoubleSide}));fl.position.set(.18,-.7,0);M.aR.add(fl);M.flag=fl}
 if(p.ref===1){const cd=new T.Mesh(new T.PlaneGeometry(.16,.22),new T.MeshBasicMaterial({color:'#facc15',side:T.DoubleSide}));cd.position.set(0,-.72,0);cd.visible=false;M.aR.add(cd);M.card=cd}
 const sh=new T.Mesh(new T.CircleGeometry(.45,16),new T.MeshBasicMaterial({color:0x000000,transparent:true,opacity:.28}));sh.rotation.x=-Math.PI/2;sh.position.y=.02;scene.add(sh);
 scene.add(g);return {g,pg,M,sh,px:null,pz:null,yaw:0}}
const now=()=>performance.now();
function pose(o,p,st){const {pg,M}=o;pg.rotation.set(0,0,0);pg.position.set(0,0,0);
 const sw=p.mv?Math.sin(p.ph):0;M.lL.rotation.set(sw*.75,0,0);M.lR.rotation.set(-sw*.75,0,0);M.aL.rotation.set(-sw*.6,0,.08);M.aR.rotation.set(sw*.6,0,-.08);
 const up=()=>{M.aL.rotation.set(-2.9,0,.25);M.aR.rotation.set(-2.9,0,-.25)};const q=p.pose,e=q&&q.t0?(now()-q.t0)/1000:0;
 const gk=!p.ref&&p.i===0;
 if(!q){if(gk&&st.ball.own===p){M.aL.rotation.set(-1.3,0,-.4);M.aR.rotation.set(-1.3,0,.4)}else if(gk&&Math.abs(st.ball.x-(p.t?105:0))<30){pg.position.y=-.1;M.aL.rotation.set(-.3,0,.9);M.aR.rotation.set(-.3,0,-.9);M.lL.rotation.z=.25;M.lR.rotation.z=-.25}}
 else if(q.k==='dive'){const lx=q.tgt[1]-34,side=Math.sign((q.tgt[1]-p.y)*(p.t?1:-1))||1;pg.rotation.z=side*1.35*Math.min(1,e/.22);pg.position.y=e<.6?Math.sin(e/.6*Math.PI)*.8:0;up();M.lL.rotation.x=M.lR.rotation.x=0}
 else if(q.k==='fall'){const k=Math.min(1,e/.55);pg.rotation.x=1.5*k*k}
 else if(q.k==='slide'){const k=Math.min(1,e/.25)*(e>1.1?Math.max(0,1-(e-1.1)/.3):1);pg.rotation.x=-1.2*k;M.lR.rotation.x=-1.2*k;M.aL.rotation.set(0,0,1.2*k);M.aR.rotation.set(0,0,-1.2*k)}
 else if(q==='down'){pg.rotation.x=1.5}
 else if(q==='jump'||q==='alto'){pg.position.y=.6;if(q==='alto')up();else{M.aL.rotation.set(-.6,0,.6);M.aR.rotation.set(-.6,0,-.6)}}
 else if(q==='throw'||q==='lancio'||q==='flag'){if(q==='flag'){M.aR.rotation.set(-3,0,0)}else up()}
 else if(q==='wall'||q==='block'){M.aL.rotation.set(-1.2,0,-.9);M.aR.rotation.set(-1.2,0,.9)}
 else if(q==='presa'){M.aL.rotation.set(-1.3,0,-.4);M.aR.rotation.set(-1.3,0,.4)}
 else if(q==='point'){M.aR.rotation.set(-1.55,0,-.3)}
 else if(q==='ear'){M.aR.rotation.set(-2.5,0,.9)}
 else if(q==='tv'){M.aL.rotation.set(-2.2,0,.5);M.aR.rotation.set(-2.2,0,-.5)}
 else if(q==='hug'){M.aL.rotation.set(-1.5,0,-.8);M.aR.rotation.set(-1.5,0,.8)}
 else if(q==='clap'){const c=Math.sin(now()/90)*.2;M.aL.rotation.set(-1.4,0,-.5-c);M.aR.rotation.set(-1.4,0,.5+c)}
 else if(q==='cele'||q.k==='cel'){const id=q.id||'braccia';up();
  if(id==='pugno'){M.aL.rotation.set(-sw*.6,0,.08)}
  if(id==='aereo'){M.aL.rotation.set(0,0,1.5);M.aR.rotation.set(0,0,-1.5);pg.rotation.z=Math.sin(e*3)*.25}
  if(id==='ginocchio'&&e>1.2){pg.position.y=-.45;M.lL.rotation.x=M.lR.rotation.x=1.3;M.aL.rotation.set(-2.6,0,.7);M.aR.rotation.set(-2.6,0,-.7)}
  if(id==='capriola'&&e>1&&e<1.7){const k=(e-1)/.7;pg.position.y=Math.sin(k*Math.PI)*1.2;pg.rotation.x=-k*Math.PI*2}
  if(id==='giravolta'&&e>1&&e<1.7){pg.position.y=Math.sin((e-1)/.7*Math.PI)*1.1;pg.rotation.y=(e-1)/.7*Math.PI*2}
  if(id==='inchino'&&e>1.4){pg.rotation.x=.7*Math.min(1,(e-1.4)/.3);M.aL.rotation.set(0,0,0);M.aR.rotation.set(0,0,0)}
  if(id==='ballo'&&e>1){pg.position.x=Math.sin(e*9)*.15;const s2=Math.sin(e*6)>0;M.aL.rotation.set(s2?-2.8:-.4,0,.4);M.aR.rotation.set(s2?-.4:-2.8,0,-.4)}
  if(id==='statua'&&e>1.3){M.aL.rotation.set(-1.2,0,-.9);M.aR.rotation.set(-1.2,0,.9)}
  if(id==='telefono'&&e>1.4){M.aR.rotation.set(-2.5,0,.9);M.aL.rotation.set(0,0,.1)}
  if(id==='stemma'&&e>1.4){M.aR.rotation.set(-1.2,0,.8)}}
 if(M.card){M.card.visible=!!(st.REF.card);if(st.REF.card){M.card.material.color.set(st.REF.card.c==='giallo'?'#facc15':'#e11d48');M.aR.rotation.set(-3,0,0)}}}
function frame(st,dt){if(!st)return;
 const list=[...st.P,st.REF,...st.AS];
 for(const p of list){let o=MODELS.get(p);if(!o){o=model(p,st);MODELS.set(p,o)}
  o.g.visible=o.sh.visible=!p.out;if(p.out)continue;
  const x=X(p.x),z=Z(p.y);if(o.px!=null){const vx=x-o.px,vz=z-o.pz;if(Math.hypot(vx,vz)>.005){const ty=Math.atan2(vx,vz);let d=ty-o.yaw;d=Math.atan2(Math.sin(d),Math.cos(d));o.yaw+=d*Math.min(1,dt*10)}else{const ty=Math.atan2(X(st.ball.x)-x,Z(st.ball.y)-z);let d=ty-o.yaw;d=Math.atan2(Math.sin(d),Math.cos(d));o.yaw+=d*Math.min(1,dt*4)}}
  o.px=x;o.pz=z;o.g.position.set(x,0,z);o.g.scale.setScalar(1.45);o.sh.scale.setScalar(1.45);o.g.rotation.y=o.yaw;o.sh.position.set(x,.02,z);pose(o,p,st)}
 ballM.position.set(X(st.ball.x),st.ball.z+.11,Z(st.ball.y));ballM.rotation.x+=dt*4;ballSh.position.set(X(st.ball.x),.02,Z(st.ball.y));
 // telecamera
 let v=VIEW;const bx=X(st.ball.x),bz=Z(st.ball.y),f=st.ball.fly;
 let P0,L0;const fx=Math.max(-30,Math.min(30,bx));
 if(INTRO>0){INTRO-=dt;const a=(1-INTRO/INTRO0);const ang=-1.2+a*1.3,rad=260-a*170,hgt=210-a*150;P0=new T.Vector3(Math.sin(ang)*rad,hgt,Math.cos(ang)*rad);L0=new T.Vector3(0,0,0);if(INTRO<=0&&window.onIntroEnd)onIntroEnd()}
 else if(v==='tv'){P0=new T.Vector3(fx*.9,46,66);L0=new T.Vector3(fx*.9,0,2)}
 else if(v==='vicino'){const tg=st.celP?{x:X(st.celP.x),z:Z(st.celP.y)}:{x:bx,z:bz};P0=new T.Vector3(tg.x,24,tg.z+26);L0=new T.Vector3(tg.x,0,tg.z-2)}
 else if(v==='porta'){const G=st.ball.x>52.5?52.5:-52.5;const sgn=Math.sign(G);P0=new T.Vector3(G+sgn*18,16,bz*.2);L0=new T.Vector3(G-sgn*24,0,bz*.4)}
 else if(v==='intero'){P0=new T.Vector3(0,70,78);L0=new T.Vector3(0,0,3)}
 else{P0=new T.Vector3(0,120,1);L0=new T.Vector3(0,0,0)}
 if(v==='regia'&&INTRO<=0){const nG=st.ball.x>52.5?105:0;const near=Math.abs(st.ball.x-nG)<26;if(st.celP){const tg={x:X(st.celP.x),z:Z(st.celP.y)};P0=new T.Vector3(tg.x,22,tg.z+24);L0=new T.Vector3(tg.x,0,tg.z-2)}else if(near&&(st.SP||(f&&/shot|pen|cross/.test(f.kind)))){P0=new T.Vector3(fx*.9,30,44);L0=new T.Vector3(fx*.95,0,bz*.4)}else{P0=new T.Vector3(fx*.9,46,66);L0=new T.Vector3(fx*.9,0,2)}}
 const k=INTRO>0?1:Math.min(1,dt*2.5);camPos.lerp(P0,k);camLook.lerp(L0,k);cam.position.copy(camPos);cam.lookAt(camLook);
 const w=wrapEl.clientWidth;if(w!==ow){ow=w;const h=Math.round(w*.62);R3.setSize(w,h);cam.aspect=w/h;cam.updateProjectionMatrix()}
 R3.render(scene,cam)}
window.R3D={intro(s){INTRO=INTRO0=s},init(el,cols){if(cols)TEAMC=cols;wrapEl=el;R3=new T.WebGLRenderer({antialias:true});R3.setPixelRatio(Math.min(2,window.devicePixelRatio||1));el.appendChild(R3.domElement);R3.domElement.style.cssText='display:block;width:100%;border-radius:12px';
  scene=new T.Scene();scene.background=new T.Color('#b9d7ee');scene.fog=new T.Fog('#b9d7ee',500,1100);cam=new T.PerspectiveCamera(34,1.6,.5,1200);
  scene.add(new T.HemisphereLight(0xffffff,0x56635a,.72));const dl=new T.DirectionalLight(0xffffff,.55);dl.position.set(30,60,25);scene.add(dl);
  pitch();ballM=new T.Mesh(new T.SphereGeometry(.12,14,10),new T.MeshLambertMaterial({map:canvasTex(64,32,(g,w,h)=>{g.fillStyle='#fff';g.fillRect(0,0,w,h);g.fillStyle='#222';for(let i=0;i<6;i++){g.beginPath();g.arc(8+i*10,i%2?10:22,4,0,7);g.fill()}})}));scene.add(ballM);
  ballSh=new T.Mesh(new T.CircleGeometry(.2,12),new T.MeshBasicMaterial({color:0,transparent:true,opacity:.35}));ballSh.rotation.x=-Math.PI/2;scene.add(ballSh);
  let last=now();const loop=()=>{const t=now(),dt=Math.min(.05,(t-last)/1000);last=t;try{frame(window.CV&&CV.state(),dt)}catch(x){console.warn(x)}requestAnimationFrame(loop)};loop()},
 view(v){VIEW=v}};
})();
