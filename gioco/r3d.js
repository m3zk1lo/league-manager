// ===== Rendering 3D della partita: legge lo stato del motore (campo.js) e lo disegna con Three.js =====
(function(){
const T=THREE;let R3,scene,cam,wrapEl,ow=0,MODELS=new Map(),ballM,ballSh,camPos=new T.Vector3(0,25,60),camLook=new T.Vector3(0,0,0),VIEW='tv';
const X=x=>x-52.5,Z=y=>y-34;
function canvasTex(w,h,fn){const c=document.createElement('canvas');c.width=w;c.height=h;fn(c.getContext('2d'),w,h);const t=new T.CanvasTexture(c);t.anisotropy=4;return t}
function pitch(){const tex=canvasTex(1050,680,(g,w,h)=>{for(let i=0;i<14;i++){g.fillStyle=i%2?'#156e3b':'#125f33';g.fillRect(i*75,0,75,h)}g.strokeStyle='rgba(255,255,255,.85)';g.lineWidth=4;g.strokeRect(2,2,w-4,h-4);g.beginPath();g.moveTo(525,0);g.lineTo(525,h);g.stroke();g.beginPath();g.arc(525,340,91.5,0,7);g.stroke();
  [[0,1],[1050,-1]].forEach(([x,d])=>{g.strokeRect(d>0?0:x-165,340-201.6,165,403.2);g.strokeRect(d>0?0:x-55,340-91.6,55,183.2);g.beginPath();g.arc(x+d*110,340,4,0,7);g.fillStyle='#fff';g.fill();g.beginPath();g.arc(x+d*110,340,91.5,d>0?-0.93:Math.PI-0.93+0,d>0?0.93:Math.PI+0.93);g.stroke()});g.beginPath();g.arc(525,340,5,0,7);g.fill()});
 const m=new T.Mesh(new T.PlaneGeometry(105,68),new T.MeshLambertMaterial({map:tex}));m.rotation.x=-Math.PI/2;scene.add(m);
 const out=new T.Mesh(new T.PlaneGeometry(135,100),new T.MeshLambertMaterial({color:0x0f5a30}));out.rotation.x=-Math.PI/2;out.position.y=-.02;scene.add(out);
 // tribune con il pubblico
 const crowd=canvasTex(512,128,(g,w,h)=>{g.fillStyle='#1b2230';g.fillRect(0,0,w,h);const cs=['#e5e7eb','#ef4444','#3b82f6','#f59e0b','#10b981','#a855f7','#111827','#f472b6'];for(let i=0;i<2600;i++){g.fillStyle=cs[i%8];g.fillRect(Math.random()*w,Math.random()*h,2.4,2.4)}});crowd.wrapS=crowd.wrapT=T.RepeatWrapping;
 const st=(w,x,z,ry,rep)=>{const t=crowd.clone();t.needsUpdate=true;t.repeat.set(rep,2);const m=new T.Mesh(new T.PlaneGeometry(w,22),new T.MeshLambertMaterial({map:t,side:T.DoubleSide}));m.position.set(x,9,z);m.rotation.y=ry;m.rotateX(-0.6);scene.add(m)};
 st(140,0,-52,0,6);st(140,0,52,Math.PI,6);st(100,-70,0,Math.PI/2,4);st(100,70,0,-Math.PI/2,4);
 // porte
 [0,105].forEach(gxw=>{const d=gxw?1:-1,x=X(gxw),wm=new T.MeshLambertMaterial({color:0xffffff});
  const post=z=>{const m=new T.Mesh(new T.CylinderGeometry(.07,.07,2.44,8),wm);m.position.set(x,1.22,z);scene.add(m)};post(-3.66);post(3.66);
  const bar=new T.Mesh(new T.CylinderGeometry(.07,.07,7.32,8),wm);bar.rotation.x=Math.PI/2;bar.position.set(x,2.44,0);scene.add(bar);
  const nm=new T.MeshBasicMaterial({color:0xffffff,transparent:true,opacity:.18,side:T.DoubleSide,wireframe:false});
  const back=new T.Mesh(new T.PlaneGeometry(7.32,2.44),nm);back.rotation.y=Math.PI/2;back.position.set(x+d*1.8,1.22,0);scene.add(back);
  const top=new T.Mesh(new T.PlaneGeometry(1.8,7.32),nm);top.rotation.x=Math.PI/2;top.position.set(x+d*.9,2.44,0);scene.add(top);
  [-3.66,3.66].forEach(z=>{const sd=new T.Mesh(new T.PlaneGeometry(1.8,2.44),nm);sd.position.set(x+d*.9,1.22,z);scene.add(sd)})});
 // torri faro
 [[-60,-48],[60,-48],[-60,48],[60,48]].forEach(([x,z])=>{const m=new T.Mesh(new T.CylinderGeometry(.4,.6,34,6),new T.MeshLambertMaterial({color:0x555c66}));m.position.set(x,17,z);scene.add(m);const l=new T.Mesh(new T.BoxGeometry(6,3,.6),new T.MeshBasicMaterial({color:0xfff8d6}));l.position.set(x,34,z);l.lookAt(0,0,0);scene.add(l)})}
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
  o.px=x;o.pz=z;o.g.position.set(x,0,z);o.g.rotation.y=o.yaw;o.sh.position.set(x,.02,z);pose(o,p,st)}
 ballM.position.set(X(st.ball.x),st.ball.z+.11,Z(st.ball.y));ballM.rotation.x+=dt*4;ballSh.position.set(X(st.ball.x),.02,Z(st.ball.y));
 // telecamera
 let v=VIEW;const bx=X(st.ball.x),bz=Z(st.ball.y),f=st.ball.fly;
 if(v==='regia'){const nG=st.ball.x>52.5?105:0;const near=Math.abs(st.ball.x-nG)<30;v=st.celP?'vicino':(near&&(st.SP||(f&&/shot|pen|cross/.test(f.kind))))?'porta':'tv'}
 let P0,L0;const fx=Math.max(-38,Math.min(38,bx));
 if(v==='tv'){P0=new T.Vector3(fx,15,44);L0=new T.Vector3(fx,0,bz*.45)}
 else if(v==='vicino'){const tg=st.celP?{x:X(st.celP.x),z:Z(st.celP.y)}:{x:bx,z:bz};P0=new T.Vector3(tg.x,6.5,tg.z+14);L0=new T.Vector3(tg.x,1,tg.z)}
 else if(v==='porta'){const G=(st.ball.x>52.5||(!st.SP&&st.poss===0&&!f))?52.5:-52.5;const sgn=Math.sign(G);P0=new T.Vector3(G+sgn*13,7.5,bz*.2);L0=new T.Vector3(G-sgn*22,0,bz*.5)}
 else if(v==='panchina'){P0=new T.Vector3(0,2.4,39);L0=new T.Vector3(fx,0,bz*.6)}
 else if(v==='alto'){P0=new T.Vector3(0,95,4);L0=new T.Vector3(0,0,0)}
 else{P0=new T.Vector3(0,55,70);L0=new T.Vector3(0,0,-4)}
 const k=Math.min(1,dt*3);camPos.lerp(P0,k);camLook.lerp(L0,k);cam.position.copy(camPos);cam.lookAt(camLook);
 const w=wrapEl.clientWidth;if(w!==ow){ow=w;const h=Math.round(w*.62);R3.setSize(w,h);cam.aspect=w/h;cam.updateProjectionMatrix()}
 R3.render(scene,cam)}
window.R3D={init(el){wrapEl=el;R3=new T.WebGLRenderer({antialias:true});R3.setPixelRatio(Math.min(2,window.devicePixelRatio||1));el.appendChild(R3.domElement);R3.domElement.style.cssText='display:block;width:100%;border-radius:12px';
  scene=new T.Scene();scene.background=new T.Color('#0b1018');scene.fog=new T.Fog('#0b1018',120,230);cam=new T.PerspectiveCamera(40,1.6,.5,400);
  scene.add(new T.HemisphereLight(0xffffff,0x2a4a33,.7));const dl=new T.DirectionalLight(0xffffff,.65);dl.position.set(30,60,25);scene.add(dl);
  pitch();ballM=new T.Mesh(new T.SphereGeometry(.12,14,10),new T.MeshLambertMaterial({map:canvasTex(64,32,(g,w,h)=>{g.fillStyle='#fff';g.fillRect(0,0,w,h);g.fillStyle='#222';for(let i=0;i<6;i++){g.beginPath();g.arc(8+i*10,i%2?10:22,4,0,7);g.fill()}})}));scene.add(ballM);
  ballSh=new T.Mesh(new T.CircleGeometry(.2,12),new T.MeshBasicMaterial({color:0,transparent:true,opacity:.35}));ballSh.rotation.x=-Math.PI/2;scene.add(ballSh);
  let last=now();const loop=()=>{const t=now(),dt=Math.min(.05,(t-last)/1000);last=t;try{frame(window.CV&&CV.state(),dt)}catch(x){console.warn(x)}requestAnimationFrame(loop)};loop()},
 view(v){VIEW=v}};
})();
