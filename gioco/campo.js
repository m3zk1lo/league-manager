
// ===== Campo vivo: la partita disegnata segue gli eventi decisi dal server =====
window.CV=(function(){
const W0=105,H0=68,SKIN=['#f1c9a5','#d9a679','#a0703f','#6b4423','#f5d5b8'];
let sd=7;const R=()=>(sd=sd*16807%2147483647)/2147483647;
let TEAM=[],P=[],IDS={};
const REF={x:50,y:40,tx:50,ty:40,ph:0,sk:'#e0b088',sp:6.5,ref:1,pose:null,card:null,whistle:0},AS=[{x:30,y:-1.2,tx:30,ty:-1.2,ph:0,sk:'#c99a70',sp:6,ref:2,side:0},{x:75,y:69.2,tx:75,ty:69.2,ph:0,sk:'#f1c9a5',sp:6,ref:2,side:1}];
const ball={x:52.5,y:34,z:0,own:null,fly:null};
let fc=0,lastPass=null,handFlag=null,silT=0,silTxt='',poss=0,dec=0,score=[0,0],clock=0,V=0,camx=52.5,lastTxt='',tackleCd=0,SP=null,HIST=[],histT=0,REPLAY=null,varOn=false,banT=0,varMode='',celP=null,zm=30;
let ONSHOW=null,CUR=null,RES=false,HEADLESS=false,Q=[],EVB=false,EVBt=0,paused=false,running=false,wrap=null,cv=null,cx=null,tickEl=null,banEl=null,CW=400,CH=250,DPR=1,raf=0;
const gx=t=>t?0:105,dirOf=t=>t?-1:1,d2=(a,b,c,d)=>Math.hypot(a-c,b-d),cl=(v,a,b)=>Math.max(a,Math.min(b,v));
const inBox=(t,x,y)=>Math.abs(x-gx(t))<16.5&&y>13.8&&y<54.2;


const live=()=>P.filter(p=>!p.out),mates=t=>live().filter(p=>p.t===t),gkOf=t=>P.find(p=>p.t===t&&p.i===0);
function nearest(t,x,y,ex){let b=null,bd=1e9;for(const p of live())if((t==null||p.t===t)&&p!==ex){const d=d2(p.x,p.y,x,y);if(d<bd){bd=d;b=p}}return [b,bd]}
function best(t){return mates(t).filter(p=>p.i>=9).sort((a,b)=>b.i-a.i)[0]||mates(t).filter(p=>p.i).pop()}

function best(t){return mates(t).filter(p=>p.i>=9).sort((a,b)=>b.i-a.i)[0]||mates(t).filter(p=>p.i).pop()}
function resize(){if(!cv)return;CW=wrap.clientWidth||360;CH=Math.round(CW*(V===2?0.66:0.62));DPR=window.devicePixelRatio||1;cv.width=CW*DPR;cv.height=CH*DPR;cv.style.height=CH+'px';cx.setTransform(DPR,0,0,DPR,0,0)}
function say(t){if(t===lastTxt)return;lastTxt=t;if(tickEl)tickEl.textContent=t}
function banner(t,col,sec){if(!banEl)return;banEl.textContent=t;banEl.style.background=col+'cc';banEl.style.fontSize=t.length>8?'24px':'38px';banEl.style.display='grid';banT=sec}
function silent(t){silTxt=t;silT=2.8}
const now=()=>performance.now();
const STAY=['stemma','telefono','ballo','inchino','statua'];
function script(steps,end){SP={steps,i:0,t:0,st:false,end}}
function runSP(dt){const cur=SP,s=cur.steps[cur.i];if(!cur.st){cur.st=true;cur.t=0;s.enter&&s.enter();if(SP!==cur)return}s.tick&&s.tick(dt);cur.t+=dt;if(SP!==cur)return;
 const done=s.until?s.until(cur.t):cur.t>=(s.d||0);if(done){cur.i++;cur.st=false;if(cur.i>=cur.steps.length){SP=null;cur.end&&cur.end()}}}
function hold(){live().forEach(p=>{p.tx=p.x;p.ty=p.y})}
function place(x,y){ball.own=null;const dd=d2(ball.x,ball.y,x,y);if(dd>1.5){ball.fly={fx:ball.x,fy:ball.y,tx:x,ty:y,t:0,dur:cl(dd/22,.5,1.4),h:dd>20?1.5:.2,cb:null,kind:'posa',z0:ball.z,z1:0}}else{ball.fly=null;ball.x=x;ball.y=y;ball.z=0}}
function fly(tx,ty,dur,h,cb,kind,ex={}){ball.own=null;ball.fly=Object.assign({fx:ball.x,fy:ball.y,tx,ty,t:0,dur,h,cb,kind,z0:ball.z,z1:0},ex)}
function take(q){if(d2(q.x,q.y,ball.x,ball.y)<1.6||ball.own){ball.own=q;ball.pend=null}else{ball.own=null;ball.pend=q}poss=q.t}
function give(p){SP=null;ball.fly=null;take(p);poss=p.t;dec=p.i===0?1.4:.5;if(lastPass&&lastPass.team!==p.t)lastPass=null;if(handFlag&&handFlag.team!==p.t)handFlag=null}
function shape(att,bx,by){for(const p of live()){if(p.i===0){p.tx=p.t?101:4;p.ty=34+(by-34)*.35;continue}const a=p.t===att;const sh=(bx-52.5)*.6+(a?(p.t?-7:7):(p.t?4:-4));p.tx=cl(p.bx+sh+(a&&p.i>=9?dirOf(p.t)*4:0),2,103);p.ty=cl(p.by+(by-34)*.28,2,66)}}
const idx=p=>P.indexOf(p),fromId=(id,to=1e9)=>HIST.filter(f=>f.id>=id&&f.id<=to).slice(0,35);
// linea del fuorigioco: penultimo difensore (o palla, o metà campo)
function lineOf(t,ps,bxx){const dir=dirOf(t);const ds=ps.filter(q=>q.t!==t&&!q.out).map(q=>dir*q.x).sort((a,b)=>b-a);const sl=ds[1]??ds[0];return dir*Math.max(sl,dir*bxx,dir*52.5)}
const margin=(t,p)=>dirOf(t)*(p.x-lineOf(t,live(),ball.x));
function frameLine(f,t){const ps=f.p.map((q,i)=>({t:P[i].t,x:q[0],out:q[5]}));return lineOf(t,ps,f.b[0])}

// calcio d'inizio: tutti nella propria metà campo, fischio, il centravanti passa indietro
function kickoff(team,o={}){lastPass=null;handFlag=null;let k,k2;script([
 {enter(){live().forEach(p=>{p.pose=null;let x=p.bx+(p.t?6:-6)*(p.i?1:0);x=p.t?Math.max(x,55):Math.min(x,50);p.tx=x;p.ty=p.by});k=best(team);k2=mates(team).filter(q=>q.i>=5&&q.i<=8)[1]||mates(team).find(q=>q.i&&q!==k);k.tx=52.5+dirOf(team)*-.6;k.ty=34;k2.tx=52.5-dirOf(team)*6;k2.ty=37;
  if(d2(ball.x,ball.y,52.5,34)>2){ball.own=null;fly(52.5,34,1.6,3,null,'posa')}REF.tx=48;REF.ty=40;say(o.txt||'Si torna a centrocampo')},
  until:s=>s>7||(s>2&&!ball.fly&&live().every(p=>d2(p.x,p.y,p.tx,p.ty)<2.2))},
 {until:s=>!o.attendi||RES||s>150,enter(){RES=false}},
 {d:.9,enter(){REF.whistle=1;say("🟢 Fischio: calcio d'inizio")}},
 {d:9,enter(){ball.own=k;poss=team;say(`${k.name} batte il calcio d'inizio per ${k2.name}`);fly(k2.x,k2.y,.8,.3,()=>give(k2),'pass')}}])}
// punizione battuta dal punto del fallo: un compagno arriva sul pallone e la gioca corta
function freeRestart(t,x,y){let tk;script([
 {enter(){place(x,y);shape(t,x,y);tk=mates(t).filter(q=>q.i).sort((a,b)=>d2(a.x,a.y,x,y)-d2(b.x,b.y,x,y))[0];tk.tx=x-dirOf(t)*.8;tk.ty=y;const opp=mates(1-t).filter(q=>q.i&&d2(q.x,q.y,x,y)<9.15);opp.forEach(q=>{const a=Math.atan2(q.y-y,q.x-x);q.tx=x+Math.cos(a)*9.5;q.ty=y+Math.sin(a)*9.5})},until:s=>(s>1.2&&d2(tk.x,tk.y,x,y)<1.4)||s>3.5},
 {d:9,enter(){const to=mates(t).filter(q=>q!==tk&&q.i).sort((a,b)=>d2(a.x,a.y,x,y)-d2(b.x,b.y,x,y))[0];ball.own=tk;say(`${tk.name} batte la punizione`);fly(to.x,to.y,cl(d2(x,y,to.x,to.y)/16,.5,1.3),.4,()=>give(to),'pass')}}])}
function throwIn(t,x,side){x=cl(x,3,102);const ly=side?68.4:-.4;let th=null;script([
 {d:1.3,enter(){place(x,side?68:0);shape(t,x,side?60:8);th=mates(t).filter(p=>p.i).sort((a,b)=>d2(a.x,a.y,x,ly)-d2(b.x,b.y,x,ly))[0];th.tx=x;th.ty=ly;REF.tx=x+(t?6:-6);REF.ty=side?55:13;say(`↔️ Rimessa laterale per ${TEAM[t].n}`,true)}},
 {until:t2=>d2(th.x,th.y,x,ly)<.6||t2>3},
 {d:.8,enter(){th.pose='throw'},tick(){ball.x=th.x;ball.y=th.y;ball.z=2.2}},
 {d:8,enter(){th.pose=null;const to=mates(t).filter(p=>p!==th&&p.i).sort((a,b)=>d2(a.x,a.y,x,ly)-d2(b.x,b.y,x,ly))[0];say(`${th.name} rimette per ${to.name}`);fly(to.x,to.y,.8,1.2,()=>give(to))}}])}
function goalKick(t){const kp=gkOf(t),bx=gx(1-t)+dirOf(t)*5.5,by=29;script([
 {d:2,enter(){place(bx,by);shape(t,40+(t?25:0),34);kp.pose=null;kp.tx=bx-dirOf(t)*2;kp.ty=by;REF.tx=52;REF.ty=40;say(`Rimessa dal fondo per ${TEAM[t].n}`)}},
 {d:.6,enter(){kp.tx=bx;kp.ty=by}},
 {d:8,enter(){const to=mates(t).filter(p=>p.i>=5&&p.i<=8)[Math.floor(R()*4)]||best(t);fly(to.x+dirOf(t)*3,to.y,1.7,9,()=>contest(to))}}])}
function contest(to){const [o,od]=nearest(1-to.t,ball.x,ball.y);const tod=d2(to.x,to.y,ball.x,ball.y);if(od<tod&&R()<.5){say(`Di testa ${o.name}`);give(o)}else give(to)}
// ---- portiere ----
function dive(kp,tx,ty,tz,reach){kp.pose={k:'dive',t0:now(),tgt:[tx,ty,tz]};kp.tx=kp.x;kp.ty=kp.y+(ty-kp.y)*reach;kp.sp=11;setTimeout(()=>{if(kp.pose&&kp.pose.k==='dive')kp.pose=null;kp.sp=6},1500)}

function keeperSave(kp,t,mode){shown();
 if(mode==='presa'){say(`🧤 Parata in presa di ${kp.name}!`);script([{d:1.3,enter(){shape(kp.t,52.5,34);kp.tx=kp.x;kp.ty=kp.y}}],()=>{kp.pose=null;give(kp)})}
 else if(mode==='angolo'){say(`🧤 ${kp.name} devia in calcio d'angolo!`);fly(gx(t)+dirOf(t)*2,ball.y<34?R()*6:62+R()*6,.5,2,()=>corner(t,{res:'via'}),'out',{z1:0})}
 else{say(`🧤 ${kp.name} respinge!`);fly(gx(t)-dirOf(t)*(8+R()*7),20+R()*28,.7,1.2,()=>{SP=null;const [n]=nearest(1-t,ball.x,ball.y);give(n)})}}
// tiro con esito deciso dal server: gol, parata, palo, fuori, alto, murato
function shoot(p,res,o={}){const t=p.t,G=gx(t),dir=dirOf(t),kp=gkOf(1-t);say(`🎯 Tiro di ${p.name}!`);const corner2=R()<.5?31.3+R()*1.2:35.5+R()*1.2;
 const dist=d2(p.x,p.y,G,34),du=Math.max(.45,dist/27);
 if(res==='murato'){const mx=(p.x+G)/2,my=(p.y+34)/2;const [bd]=nearest(1-t,mx,my,kp);fly(bd.x,bd.y,.3,.4,()=>{bd.pose='block';setTimeout(()=>bd.pose=null,600);say(`Murato da ${bd.name}!`);fly(bd.x-dir*(5+R()*6),bd.y+R()*10-5,.6,.8,()=>{SP=null;const [n]=nearest(1-t,ball.x,ball.y);give(n)})},'shot');return}
 if(res==='gol'){const gy=corner2,gz=.3+R()*1.9;fly(G,gy,du,.4+R()*.8,()=>goalSeq(p,o),'shot',{z1:gz,kp,react:'manca'})}
 else if(res==='parata'){const gy=R()<.35?33+R()*2:corner2,gz=.3+R()*1.6;fly(G-dir*.8,gy,du,.4+R()*.8,()=>keeperSave(kp,t,o.parata||'presa'),'shot',{z1:gz,kp,react:'para'})}
 else if(res==='palo'){const gy=R()<.5?30.4:37.6;fly(G-dir*.1,gy,du,.5,()=>{say(`😱 Palo di ${p.name}!`);shown();fly(G-dir*(9+R()*6),gy<34?24+R()*8:36+R()*8,.7,1,()=>{SP=null;const [n]=nearest(null,ball.x,ball.y);give(n)})},'shot',{z1:1+R(),kp,react:'manca'})}
 else{const alto=res==='alto',gy=R()<.5?29.6-R()*3:38.4+R()*3;fly(G+dir*2,alto?34+R()*4-2:gy,du,.6,()=>{say(alto?'Alto sopra la traversa!':'Fuori di poco!');shown();goalKick(1-t)},'shot',{z1:alto?2.9+R():.4+R(),kp,react:R()<.4?'manca':'guarda'})}}
function corner(t,o={}){const res=o.res||'via',side=R()<.5?0:68,dir=dirOf(t),G=gx(t),bx=G-dir*.5,by=side?67.5:.5;let tk,att=[];const kp=gkOf(1-t);script([
 {d:2.8,enter(){place(bx,by);hold();tk=o.taker&&!o.taker.out&&o.taker!==o.scorer?o.taker:mates(t).find(p=>p.i===7&&p!==o.scorer)||mates(t).find(p=>p.i&&p!==o.scorer);tk.tx=G+dir*.7;tk.ty=side?68.8:-.8;att=mates(t).filter(p=>[2,3,9,10].includes(p.i)&&p!==tk);if(o.scorer&&!att.includes(o.scorer))att[0]=o.scorer;att.forEach(p=>{p.tx=G-dir*(5+R()*7);p.ty=27+R()*14});mates(t).filter(p=>p.i&&p!==tk&&!att.includes(p)).forEach(p=>{p.tx=G-dir*(19+R()*4);p.ty=22+R()*24});
  const df=mates(1-t).filter(p=>p.i);df.forEach((p,k)=>{const a=att[k%att.length];if(k<att.length){p.tx=a.tx+dir*.9;p.ty=a.ty+.6}else{p.tx=G-dir*(4+R()*8);p.ty=26+R()*16}});kp.tx=G-dir*.8;kp.ty=34+(side?2:-2);REF.tx=G-dir*15;REF.ty=side?50:18;say(`🚩 Calcio d'angolo per ${TEAM[t].n}`)}},
 {d:.8,enter(){tk.tx=bx;tk.ty=by}},
 {d:8,enter(){const a=res==='gol'&&o.scorer?o.scorer:att[Math.floor(R()*att.length)];const tx=a.tx,ty=a.ty;const [df]=nearest(1-t,tx,ty,kp);a.tx=tx;a.ty=ty;df.tx=tx+dir*.5;df.ty=ty;say(`${tk.name} crossa in mezzo…`);const esce=res!=='gol'&&R()<.35;if(esce){kp.tx=tx+dir*.3;kp.ty=ty;kp.sp=8}
  fly(tx,ty,1.25,6.5,()=>{kp.sp=6;if(esce){kp.pose='alto';setTimeout(()=>kp.pose=null,700);say(`🧤 Esce ${kp.name} e blocca in presa alta!`);script([{d:1,enter(){shape(kp.t,52.5,34)}}],()=>give(kp));return}
   if(res==='gol'){say(`${a.name} di testa!`);a.pose='jump';setTimeout(()=>a.pose=null,500);header(a,'gol',o)}else if(R()<.4){a.pose='jump';setTimeout(()=>a.pose=null,500);header(a,'fuori',o)}else{say(`Respinge di testa ${df.name}`);df.pose='jump';setTimeout(()=>df.pose=null,500);fly(G-dir*(28+R()*8),15+R()*38,1.1,4,()=>{SP=null;const [n]=nearest(1-t,ball.x,ball.y);give(n)})}},'cross',{z1:2.3})}}])}
function header(a,res,o={}){const t=a.t,G=gx(t),kp=gkOf(1-t);const gy=31+R()*6;if(res==='gol')fly(G,gy,.45,.3,()=>goalSeq(a,o),'shot',{z0:2.3,z1:.5+R()*1.5,kp,react:'manca'});else if(res==='parata')fly(G-dirOf(t)*.6,gy,.45,.3,()=>keeperSave(kp,t,o.parata||'presa'),'shot',{z0:2.3,z1:1+R(),kp,react:'para'});else fly(G+dirOf(t)*2,gy<34?28:40,.5,.5,()=>{say(`Di testa, fuori di poco!`);goalKick(1-t)},'shot',{z0:2.3,z1:1.5,kp,react:'guarda'})}
function freeKick(t,x,y,o={}){const res=o.res||'barriera',G=gx(t),dir=dirOf(t);let vx=G-x,vy=34-y;const L=Math.hypot(vx,vy);vx/=L;vy/=L;const wx=x+vx*9.15,wy=y+vy*9.15,px=-vy,py=vx;let tk,wall=[];const kp=gkOf(1-t);script([
 {d:3,enter(){place(x,y);hold();tk=o.taker&&!o.taker.out?o.taker:best(t);tk.tx=x-vx*2.6;tk.ty=y-vy*2.6+.8;wall=mates(1-t).filter(p=>p.i).sort((a,b)=>d2(a.x,a.y,wx,wy)-d2(b.x,b.y,wx,wy)).slice(0,4);wall.forEach((p,k)=>{p.tx=wx+px*(k-1.5)*.8;p.ty=wy+py*(k-1.5)*.8;p.pose='wall'});
  mates(t).filter(p=>p.i&&p!==tk).forEach(p=>{p.tx=G-dir*(7+R()*10);p.ty=24+R()*20});mates(1-t).filter(p=>p.i&&!wall.includes(p)).forEach(p=>{p.tx=G-dir*(5+R()*9);p.ty=25+R()*18});kp.tx=G-dir*.6;kp.ty=34+(y<34?2:-2);REF.tx=wx+px*4;REF.ty=wy+py*4;say(`🎯 Punizione per ${TEAM[t].n}: barriera a 4`)}},
 {d:.9,enter(){tk.tx=x-vx*.6;tk.ty=y-vy*.6}},
 {d:8,enter(){wall.forEach(p=>p.pose='jump');setTimeout(()=>wall.forEach(p=>p.pose=null),600);const gy=R()<.5?31.3:36.7;say(`Calcia ${tk.name}…`);
  if(res==='gol')fly(G,gy,1.05,2.6,()=>goalSeq(tk,o),'shot',{z1:1.9,kp,react:'manca'});
  else if(res==='barriera')fly(wx,wy,.45,1.2,()=>{say('Colpisce la barriera!');shown();fly(x-vx*8+R()*6-3,y-vy*8,0.9,3,()=>{SP=null;const [n]=nearest(1-t,ball.x,ball.y);give(n)})});
  else if(res==='parata')fly(G-dir*.6,gy,1.05,2.6,()=>keeperSave(kp,t,o.parata||'presa'),'shot',{z1:1.7,kp,react:'para'});
  else fly(G+dir*2,gy,1.05,2.8,()=>{say('Sopra la traversa!');goalKick(1-t)},'shot',{z1:3.2,kp,react:'guarda'})}}],()=>wall.forEach(p=>p.pose=null))}
function penalty(t,o={}){const G=gx(t),dir=dirOf(t),sx=G-dir*11;let tk;const v=o.var||{};script([
 {d:2,enter(){hold();place(sx,34);REF.pose='point';REF.tx=sx-dir*2;REF.ty=40;banner('RIGORE!','#e11d48',1.6);say(`🔴 Rigore per ${TEAM[t].n}!`);tk=o.taker&&!o.taker.out?o.taker:best(t);
  live().forEach(p=>{p.pose=null;if(p.i===0&&p.t!==t){p.tx=G-dir*.4;p.ty=34}else if(p!==tk&&p.i){p.tx=G-dir*(18.5+R()*5);p.ty=18+R()*32}});tk.tx=sx-dir*3.5;tk.ty=35}}],
 ()=>{REF.pose=null;if(v.tipo==='rigore'){varCheck({mode:'ofr',what:'rigore',fr:o.fr,focus:o.focus,result:v.esito==='revocato'},rev=>rev?freeKickDef(1-t):penKick(t,o))}else{if(v.tipo==='check')silent('📺 Check VAR… rigore confermato');penKick(t,o)}})}
function penKick(t,o={}){const res=o.res||'gol',G=gx(t),dir=dirOf(t),sx=G-dir*11,kp=gkOf(1-t);let tk;script([
 {d:1.6,enter(){place(sx,34);tk=o.taker&&!o.taker.out?o.taker:best(t);tk.tx=sx-dir*3.2;tk.ty=35;kp.tx=G-dir*.4;kp.ty=34;kp.pose=null;REF.tx=sx-dir*3;REF.ty=45;say(`Sul dischetto ${tk.name}… ${kp.name} sulla linea`)}},
 {d:.75,enter(){tk.tx=sx-dir*.5;tk.ty=34.3}},
 {d:8,enter(){const C=[31.6,34,36.4],aim=C[Math.floor(R()*3)],az=R()<.5?.3:1.4;let guess=C[Math.floor(R()*3)];if(res==='parata')guess=aim;else if(res==='gol'&&guess===aim)guess=C[(C.indexOf(aim)+1)%3];if(guess!==34)dive(kp,G,guess,az,1);
  if(res==='fuori')fly(G+dir*2,aim<34?29:39,.45,.3,()=>{say(`Fuori! ${tk.name} sbaglia il rigore`);shown();goalKick(1-t)},'pen',{z1:az});
  else if(res==='parata')fly(G-dir*.6,aim,.45,.3,()=>{say(`🧤 ${kp.name} para il rigore!`);keeperSave(kp,t,o.parata==='respinta'?'respinta':'presa')},'pen',{z1:az});
  else fly(G,aim,.42,.3,()=>goalSeq(tk,o),'pen',{z1:az})}}])}
function goalSeq(p,o={}){const t=p.t,G=gx(t);const gid=fc;if(CUR&&CUR.tipo==='gol')shown();banner('GOL!','#00985f',1.3);say(`⚽ GOL! ${p.name}`);
 const cid=o.cel||'braccia',v=o.var||{};
 script([{d:3.8,enter(){ball.fly=null;ball.own=null;ball.x=G+dirOf(t)*1;ball.z=0;p.pose={k:'cel',id:cid,t0:now()};celP=p;
  if(STAY.includes(cid)){p.tx=G-dirOf(t)*9;p.ty=p.y<34?8:60}else{p.tx=G-dirOf(t)*1.5;p.ty=p.y<34?1.5:66.5}if(cid==='aereo'){p.ty=p.y<34?6:62}
  const tm=mates(t).filter(m=>m!==p&&m.i).sort((a,b)=>d2(a.x,a.y,p.x,p.y)-d2(b.x,b.y,p.x,p.y)).slice(0,cid==='abbraccio'||cid==='statua'?5:3);
  tm.forEach((m,k)=>{if(cid==='abbraccio'){const a=k/5*6.28;m.tx=p.tx+Math.cos(a)*1.1;m.ty=p.ty+Math.sin(a)*1.1;m.pose='hug'}else if(cid==='statua'){const a=k/5*6.28;m.tx=p.tx+Math.cos(a)*2.6;m.ty=p.ty+Math.sin(a)*2.6;m.pose='clap'}else{m.tx=p.tx-dirOf(t)*(1.5+k);m.ty=p.ty+(p.ty<34?1+k:-1-k)}});setTimeout(()=>tm.forEach(m=>m.pose=null),3800);mates(1-t).forEach(m=>{m.tx=m.bx;m.ty=m.by});REF.tx=52.5;REF.ty=40}}],
 ()=>{p.pose=null;celP=null;
  if(o.fg){const fr=fromId(o.fg.fid-4,gid);const pid=Math.max(0,fr.findIndex(f=>f.id===o.fg.fid));varCheck({mode:'remote',what:'fuorigioco',fr,off:{pid,toIdx:o.fg.toIdx,t,m:o.fg.m},result:o.fg.esito==='annullato',name:p.name},rev=>rev?freeKickDef(1-t):kickoff(1-t))}
  else if(v.tipo==='mano_gol'){varCheck({mode:'ofr',what:'mano_gol',fr:fromId(gid-30,gid),focus:idx(p),result:v.esito==='annullato',name:p.name},rev=>rev?freeKickDef(1-t):kickoff(1-t))}
  else{if(v.tipo)silent('📺 Check VAR… gol valido');kickoff(1-t)}})}
function freeKickDef(t){const kp=gkOf(t);script([{d:1.5,enter(){shape(t,t?80:25,34);place(gx(1-t)+dirOf(t)*14,34);kp.tx=ball.x;kp.ty=34}}],()=>{give(kp)})}
function offside(t,to){const as=t===0?AS[1]:AS[0];script([{d:2.4,enter(){hold();as.pose='flag';shown();REF.whistle=1.1;say(`🚩 Fuorigioco di ${to.name}: il guardalinee alza la bandierina`,true)}}],()=>{as.pose=null;freeRestart(1-t,cl(to.x,3,102),cl(to.y,3,65))})}
function varCheck(o,then){const L={fuorigioco:'possibile fuorigioco di '+o.name,mano_gol:'possibile tocco di mano di '+o.name+' prima del gol',rigore:'il contatto in area era davvero fallo?',rigore_mancato:'possibile fallo in area non visto',mano_area:'possibile tocco di mano di '+o.name+' in area'}[o.what];
 const res=o.result;let dec;
 if(o.what==='fuorigioco'){const cm=Math.max(3,Math.round(Math.abs(o.off.m)*100));dec=res?['GOL ANNULLATO','#e11d48',`❌ Fuorigioco di ${o.name} di ${cm} cm: gol annullato`]:['GOL VALIDO','#00985f',`✅ ${o.name} in gioco di ${cm} cm: il gol è valido`]}
 else if(o.what==='mano_gol')dec=res?['GOL ANNULLATO','#e11d48',`❌ Tocco di mano di ${o.name}: gol annullato`]:['GOL VALIDO','#00985f','✅ Nessun tocco di mano: gol valido'];
 else if(o.what==='rigore')dec=res?['RIGORE REVOCATO','#e11d48','❌ Dopo il monitor: niente rigore']:['RIGORE CONFERMATO','#00985f','✅ Dopo il monitor: rigore confermato'];
 else if(o.what==='rigore_mancato')dec=res?['RIGORE!','#e11d48','🔴 Dopo il monitor l\'arbitro concede il rigore']:['NIENTE RIGORE','#00985f','Dopo il monitor: si continua'];
 else dec=res?['RIGORE!','#e11d48',`🔴 Tocco di mano di ${o.name}: rigore`]:['NIENTE RIGORE','#00985f','Il pallone colpisce il corpo: niente rigore'];
 const fr=o.fr&&o.fr.length?o.fr:[frame()];const play=Math.min(fr.length,35)*.1/.6;
 const steps=[{d:2,enter(){varOn=true;varMode=o.mode;hold();REF.tx=REF.x;REF.ty=REF.y;REF.pose='ear';say(o.mode==='ofr'?`📺 Il VAR richiama l'arbitro: ${L}`:`📺 Check VAR: ${L}`,true)}}];
 if(o.mode==='ofr')steps.push({enter(){REF.pose=null;REF.tx=52.5;REF.ty=70.3;say("🏃 On Field Review: l'arbitro va al monitor")},until:t2=>d2(REF.x,REF.y,52.5,70.3)<.6||t2>6});
 steps.push({enter(){REPLAY={fr,t:0,rate:.6,focus:o.focus,off:o.off,play};say(o.off?'🔁 Replay: si tracciano le linee del fuorigioco…':'🔁 Rivede l\'azione al rallentatore…')},until:t2=>t2>=play+(o.off?3:.5)});
 steps.push({d:o.mode==='ofr'?1.6:.6,enter(){REPLAY=null;REF.pose=o.mode==='ofr'?'tv':'ear'}});
 steps.push({d:2.4,enter(){REF.pose=null;banner(dec[0],dec[1],2.3);say(dec[2],true);if(CUR&&CUR.tipo!=='gol')shown()}});
 script(steps,()=>{varOn=false;REF.tx=52.5;REF.ty=36;then(res)})}

function foul(by,on,o={}){const c=o.card||null;script([
 {d:c?2.2:1.3,enter(){hold();ball.own=null;ball.fly=null;REF.whistle=1.1;REF.tx=by.x+(by.t?2:-2);REF.ty=by.y+3;if(c){REF.card={c};shown()}if(!(on.pose&&on.pose.k==='fall'))on.pose='down';say(c?`${c==='giallo'?'🟨':'🟥'} Fallo di ${by.name}: ${c==='giallo'?'ammonito':'espulso'}!`:`🟢 Fischio: fallo di ${by.name} su ${on.name}`)}},
 {d:c==='rosso'?2:.1,enter(){REF.card=null;on.pose=null;if(c==='rosso'){by.tx=by.x;by.ty=by.y<34?-5:73}}}],
 ()=>{if(c==='rosso')by.out=true;if(o.then)o.then();else freeRestart(on.t,on.x,on.y)})}
function pass(from,to,long){if(R()<.04){const side=R()<.5?0:1;fly(to.x,side?71:-3,1,long?3:.5,()=>{say(`Palla fuori, ${from.name} sbaglia`);throwIn(1-from.t,ball.x,side)},'out');return}
 const m=margin(from.t,to);const flag=false;
 lastPass=m>-.8&&!flag?{to,team:from.t,m,fid:fc,toIdx:idx(to)}:null;
 const lead=dirOf(to.t)*3;const tx=cl(to.x+lead,6,99),ty=cl(to.y,3,65);const dist=d2(from.x,from.y,tx,ty);to.tx=tx;to.ty=ty;to.wait=Math.max(.35,dist/(long?20:16));const h=long?dist*.18:dist*.03;
 fly(tx,ty,to.wait,h,()=>{if(flag){offside(from.t,to);return}const [o,od]=nearest(1-poss,ball.x,ball.y);const tod=d2(to.x,to.y,ball.x,ball.y);if(od<tod&&od<2){say(`Palla persa, la prende ${o.name}`);give(o)}else{to.wait=0;const lp=lastPass;give(to);lastPass=lp;
  if(long&&h>2.5&&d2(to.x,to.y,gx(to.t),34)<35&&R()<.08)handFlag={team:to.t,idx:idx(to),fid:fc-5,real:R()<.6}}},'pass')}

// gioco tra un evento e l'altro: niente tiri, falli o gol (li decide il server)
function playAI(dt){const bxs=ball.x;
 for(const p of live()){if(p.wait>0){p.wait-=dt;continue}const att=p.t===poss;if(p.i===0){if(ball.own!==p){p.tx=p.t?101:4;p.ty=34+(ball.y-34)*.35}continue}
  const sh=(bxs-52.5)*.6+(att?(p.t?-7:7):(p.t?4:-4));p.tx=cl(p.bx+sh+(att&&p.i>=9?dirOf(p.t)*4:0),2,103);p.ty=cl(p.by+(ball.y-34)*.28,2,66)}
 const h=ball.own;if(!h)return;
 if(h.i===0){h.tx=h.x;h.ty=h.y;dec-=dt;if(dec<=0){if(R()<.5){const to=mates(h.t).filter(m=>m.i>=1&&m.i<=4).sort(()=>R()-.5)[0];h.pose='lancio';setTimeout(()=>h.pose=null,450);fly(to.x,to.y,.9,.6,()=>give(to),'pass')}else{const to=mates(h.t).filter(m=>m.i>=6).sort(()=>R()-.5)[0];h.pose='calcio';setTimeout(()=>h.pose=null,400);fly(to.x,to.y,1.8,10,()=>contest(to),'pass')}}return}
 const def=1-poss;const so=mates(def).filter(p=>p.i).sort((a,b)=>d2(a.x,a.y,ball.x,ball.y)-d2(b.x,b.y,ball.x,ball.y));
 if(!ball.fly&&so[0]){so[0].tx=ball.x;so[0].ty=ball.y;if(so[1]){so[1].tx=(ball.x+gx(poss))/2;so[1].ty=ball.y+(so[1].y>ball.y?6:-6)}}
 const G=gx(h.t),dir=dirOf(h.t);const toLine=dir*(G-h.x);h.tx=cl(h.x+dir*Math.min(6,Math.max(0,toLine-17)),3,102);h.ty=h.y+(34-h.y)*.15+Math.sin(clock*3+h.i)*2;
 dec-=dt;const [opp,od]=nearest(1-h.t,h.x,h.y,gkOf(1-h.t));
 if(od<1.6&&tackleCd<=0){tackleCd=.8;if(R()<.4){give(opp);say(`${opp.name} ruba palla a ${h.name}`);opp.wait=.25;return}}
 if(dec<=0&&toLine<24){dec=.7+R()*.8;const r=R(),kp=gkOf(1-h.t);
  if(r<.3){// cross che non arriva: lo prende il portiere o lo respinge un difensore
   const lx=G-dir*(6+R()*5),ly=28+R()*12;say(`Cross di ${h.name}…`);fly(lx,ly,1.1,5,()=>{if(R()<.5){kp.pose='alto';setTimeout(()=>kp.pose=null,600);say(`🧤 ${kp.name} esce e blocca`);give(kp)}else{const [df]=nearest(1-h.t,ball.x,ball.y,kp);df.pose='jump';setTimeout(()=>df.pose=null,500);say(`Respinge di testa ${df.name}`);fly(G-dir*(28+R()*10),15+R()*38,1.1,4,()=>{const [n]=nearest(null,ball.x,ball.y);give(n)})}},'cross',{z1:2.2});kp.tx=lx;kp.ty=ly;return}
  if(r<.5&&od<4){give(opp);say(`${opp.name} chiude e riparte`);return}
  if(r<.6){say(`${h.name} sbaglia il passaggio: rimessa dal fondo`);fly(G+dir*2,20+R()*28,1,1,()=>goalKick(1-h.t),'out');return}}
 if(dec<=0){dec=.6+R()*.9;const near=toLine<26;
  const opts=mates(h.t).filter(m=>m!==h&&m.i&&(near?dir*(m.x-h.x)<4:dir*(m.x-h.x)>-8)).sort(()=>R()-.5);
  if(opts.length&&(R()<.7||od<3||near)){const to=opts[0];pass(h,to,d2(h.x,h.y,to.x,to.y)>25);say(`${h.name} passa a ${to.name}`)}else say(`${h.name} avanza palla al piede`)}}
function moveAll(dt){if(!SP){REF.tx=ball.x+(ball.x<52.5?7:-7);REF.ty=cl(ball.y+9,6,62)}REF.whistle=Math.max(0,REF.whistle-dt);
 AS[0].tx=cl(Math.min(...mates(0).filter(p=>p.i).map(p=>p.x)),3,52);AS[1].tx=cl(Math.max(...mates(1).filter(p=>p.i).map(p=>p.x)),53,102);
 const rc=ball.pend;if(rc&&!rc.out){rc.tx=ball.x;rc.ty=ball.y} // chi aspetta il passaggio va sulla palla
 for(const p of [...live(),REF,...AS]){const dx=p.tx-p.x,dy=p.ty-p.y,dd=Math.hypot(dx,dy);const top=(p===ball.own?p.sp*.82:p.sp)*(dd<3?dd/3:1);let wx=dd>.05?dx/dd*top:0,wy=dd>.05?dy/dd*top:0;p.vx=p.vx||0;p.vy=p.vy||0;const ax=wx-p.vx,ay=wy-p.vy,am=Math.hypot(ax,ay),A=14*dt;if(am>A){p.vx+=ax/am*A;p.vy+=ay/am*A}else{p.vx=wx;p.vy=wy}const m=Math.hypot(p.vx,p.vy);p.x+=p.vx*dt;p.y+=p.vy*dt;p.ph+=m*dt*1.9;if(Math.abs(p.vx)>.2)p.face=p.vx<0?-1:1;p.mv=m>.4}}
function moveBall(dt){const h=ball.own;if(h){const gk=h.i===0,tx=h.x+dirOf(h.t)*(gk?.35:.7),ty=h.y+(gk?.05:.3),tz=gk?1.05:0,k=Math.min(1,dt*10);ball.x+=(tx-ball.x)*k;ball.y+=(ty-ball.y)*k;ball.z+=(tz-ball.z)*k;return}
 const f=ball.fly;if(f){f.t+=dt;const k=Math.min(1,f.t/f.dur);ball.x=f.fx+(f.tx-f.fx)*k;ball.y=f.fy+(f.ty-f.fy)*k;ball.z=f.z0+(f.z1-f.z0)*k+4*f.h*k*(1-k);
  // il portiere reagisce poco prima che arrivi la palla
  if(f.kp&&f.react&&!f.dv&&f.dur-f.t<.4){f.dv=1;const kp=f.kp,far=Math.abs(f.ty-kp.y)>1.2||f.z1>1.9;
   if(f.react==='para'){if(far)dive(kp,f.tx,f.ty,f.z1,1);else{kp.ty=f.ty;kp.pose=f.z1>1.4?'alto':null}}
   else if(f.react==='manca'){if(far)dive(kp,f.tx,f.ty,f.z1,.55);else{kp.ty=kp.y+(f.ty-kp.y)*.4}}}
  if(!SP&&!EVB&&!AT&&f.kind==='pass'&&k>.45&&!f.chk){f.chk=1;const [o,od]=nearest(1-poss,ball.x,ball.y);if(od<1.8&&R()<.35){say(`Intercetta ${o.name}`);give(o);return}}
  if(k>=1){ball.fly=null;if(f.kind!=='shot'&&f.kind!=='pen')ball.z=0;f.cb&&f.cb()}return}
 if(ball.z>0)ball.z=Math.max(0,ball.z-dt*4);
 if(ball.pend){const q=ball.pend;if(q.out){ball.pend=null;return}q.tx=ball.x;q.ty=ball.y;if(d2(q.x,q.y,ball.x,ball.y)<1.1){ball.own=q;poss=q.t;ball.pend=null}return}
 if(!SP&&!AT){const [n,nd]=nearest(null,ball.x,ball.y);if(n){n.tx=ball.x;n.ty=ball.y;if(nd<1.1)give(n)}}}
function frame(){return {id:fc,p:P.map(p=>[p.x,p.y,p.ph,p.mv,p.pose&&p.pose.k?Object.assign({},p.pose,{e:(now()-p.pose.t0)/1000}):p.pose,p.out]),b:[ball.x,ball.y,ball.z],r:[REF.x,REF.y,REF.ph,REF.mv]}}

let _pb=null;window.__salti=0;function update(dt){if(_pb&&!REPLAY){const j=d2(_pb[0],_pb[1],ball.x,ball.y);if(j>dt*40+.6){window.__salti++;(window.__sj=window.__sj||[]).push([Math.round(j*10)/10,lastTxt,ball.own?'own':'',ball.fly?ball.fly.kind:'',SP?'SP':'',AT?'AT':''])}}_pb=[ball.x,ball.y];if(banT>0){banT-=dt;if(banT<=0&&banEl)banEl.style.display='none'}silT=Math.max(0,silT-dt);
 if(REPLAY){REPLAY.t+=dt;runSP(dt);return}
 clock+=dt;tackleCd=Math.max(0,tackleCd-dt);
 if(!varOn){histT+=dt;if(histT>=.1){histT=0;fc++;HIST.push(frame());if(HIST.length>90)HIST.shift()}}
 if(EVB){if(!SP&&!AT&&!ball.fly&&!REPLAY&&!celP){EVBt+=dt;if(EVBt>.8){EVB=false;shown()}}else EVBt=0}
 if(!EVB&&!SP&&!AT&&Q.length){const e=Q.shift();try{play(e)}catch(x){console.warn(x)}}
 if(SP)runSP(dt);else if(AT){if(AT.tick)AT.tick();runAT(dt)}else playAI(dt);moveAll(dt);moveBall(dt)}
let VV=0,GC=105;
function proj(x,y,z=0){const v=VV;
 if(v===7){// dalla panchina: telecamera bassa a bordo campo che gira verso la palla
  const C0=52.5,C1=75.5,C2=4.2;let fx=camx-C0,fy=30-C1;const L=Math.hypot(fx,fy);fx/=L;fy/=L;const dx=x-C0,dy=y-C1;let d=dx*fx+dy*fy;const lat=dx*-fy+dy*fx;d=Math.max(d,1.2);const F=CW*1.05,hz=CH*.2;return [CW/2+lat/d*F,hz-(z-C2)/d*F,F/d]}if(v===2){const k=CW/111,ox=(CW-105*k)/2,oy=(CH-68*k)/2;return [ox+x*k,oy+y*k-z*k,k*.9]}
 if(v===4){// dietro la porta: la telecamera guarda il campo da dietro la porta attaccata
  const d=Math.abs(x-GC),tt=1-d/50,s=Math.max(.25,0.55+0.45*tt),top=CH*.08,bot=CH*.98;const sy=top+(bot-top)*(tt*(0.7+0.3*tt));const zoom=CW/44;const lat=GC>52?34-y:y-34;return [CW/2+lat*zoom*s,sy-z*zoom*s*.9,zoom*s]}
 if(v===5){// tribuna alta: tutto il campo visto dall'alto in diagonale
  const t=y/68,s=0.78+0.22*t,top=CH*.06,bot=CH*.97;const sy=top+(bot-top)*t;const zoom=CW/112;return [CW/2+(x-52.5)*zoom*s,sy-z*zoom*s*.9,zoom*s*1.25]}
 const t=y/68,s=0.6+0.4*t;const top=v===0||v===3?CH*.12:CH*.1,bot=CH*.96;const sy=top+(bot-top)*(t*(0.75+0.25*t));let zoom,cxp;
 if(v===0){zoom=CW/zm;cxp=camx}else if(v===3){zoom=CW/17;cxp=camx}else{zoom=CW/110;cxp=52.5}
 const sx=CW/2+(x-cxp)*zoom*s;return [sx,sy-z*zoom*s*.9,zoom*s]}
function quad(a,b,c,d,col){cx.fillStyle=col;cx.beginPath();cx.moveTo(...a.slice(0,2));cx.lineTo(...b.slice(0,2));cx.lineTo(...c.slice(0,2));cx.lineTo(...d.slice(0,2));cx.fill()}
function drawPitch(){if(VV===7||VV===4){const g=cx.createLinearGradient(0,0,0,CH*.35);g.addColorStop(0,'#0d1016');g.addColorStop(1,'#1c222b');cx.fillStyle=g;cx.fillRect(0,0,CW,CH);quad(proj(-5,-5),proj(110,-5),proj(110,73),proj(-5,73),'#0b4a28')}else{cx.fillStyle='#0b4a28';cx.fillRect(0,0,CW,CH)}
 for(let i=0;i<14;i++){const x0=i*7.5,x1=x0+7.5;quad(proj(x0,0),proj(x1,0),proj(x1,68),proj(x0,68),i%2?'#157a43':'#12703d')}
 cx.strokeStyle='rgba(255,255,255,.28)';cx.lineWidth=1.5;const L=(pts)=>{cx.beginPath();pts.forEach((p,i)=>{const q=proj(...p);i?cx.lineTo(q[0],q[1]):cx.moveTo(q[0],q[1])});cx.stroke()};
 L([[0,0],[105,0],[105,68],[0,68],[0,0]]);L([[52.5,0],[52.5,68]]);
 const circ=[];for(let a=0;a<=32;a++){const t=a/32*Math.PI*2;circ.push([52.5+Math.cos(t)*9.15,34+Math.sin(t)*9.15])}L(circ);
 L([[0,13.8],[16.5,13.8],[16.5,54.2],[0,54.2]]);L([[105,13.8],[88.5,13.8],[88.5,54.2],[105,54.2]]);}
function drawGoal(x,front){const a=proj(x,30.3),b=proj(x,37.7),a2=proj(x,30.3,2.44),b2=proj(x,37.7,2.44),off=(x?1:-1)*1.8,c=proj(x+off,30.3),d=proj(x+off,37.7);
 cx.fillStyle='rgba(255,255,255,.12)';cx.beginPath();cx.moveTo(a2[0],a2[1]);cx.lineTo(b2[0],b2[1]);cx.lineTo(d[0],d[1]-(b[1]-b2[1])*.8);cx.lineTo(c[0],c[1]-(a[1]-a2[1])*.8);cx.fill();
 cx.strokeStyle='#fff';cx.lineWidth=Math.max(2,a[2]*.18);cx.beginPath();cx.moveTo(a[0],a[1]);cx.lineTo(a2[0],a2[1]);cx.lineTo(b2[0],b2[1]);cx.lineTo(b[0],b[1]);cx.stroke()}


function drawPlayer(p){const [sx,sy,sc]=proj(p.x,p.y);if(sx<-30||sx>CW+30||sy<-30||sy>CH+80)return;const u=sc*(VV===2?2.4:.95);const tm=p.ref?{c:'#111',c2:'#f5c518',sh:'#111'}:TEAM[p.t],gk=!p.ref&&p.i===0;const shirt=p.ref?'#facc15':gk?(p.t?'#a855f7':'#22c55e'):tm.c;
 let pose=p.pose;if(!pose&&gk){if(ball.own===p)pose='presa';else if(d2(ball.x,ball.y,gx(1-p.t),34)<30)pose='pronto'}
 const dv=pose&&pose.k==='dive'?pose:null;const e=dv?(dv.e!=null?dv.e+(REPLAY?0:0):(now()-dv.t0)/1000):0;
 cx.fillStyle='rgba(0,0,0,.35)';cx.beginPath();cx.ellipse(sx,sy,u*(dv?1.6:.9),u*.3,0,0,7);cx.fill();
 const glove=(x,y)=>{if(!gk)return;cx.fillStyle='#d9f99d';cx.beginPath();cx.arc(x,y,u*.19,0,7);cx.fill();cx.strokeStyle='#365314';cx.lineWidth=1;cx.stroke()};
 if(VV===2){cx.save();if(dv){const tg=proj(dv.tgt[0],dv.tgt[1]);const ang=Math.atan2(tg[1]-sy,tg[0]-sx);cx.translate(sx,sy);cx.rotate(ang);cx.fillStyle=shirt;cx.beginPath();cx.ellipse(u*.4,0,u*1.4,u*.5,0,0,7);cx.fill();glove(u*1.9,-u*.3);glove(u*1.9,u*.3);cx.restore();return}
  const sw=p.mv?Math.sin(p.ph)*u*.5:0;cx.fillStyle='#111';cx.beginPath();cx.ellipse(sx-u*.35+sw*.2,sy+sw,u*.22,u*.32,0,0,7);cx.ellipse(sx+u*.35-sw*.2,sy-sw,u*.22,u*.32,0,0,7);cx.fill();
  cx.fillStyle=shirt;cx.beginPath();cx.ellipse(sx,sy,u*.95,u*.55,0,0,7);cx.fill();cx.strokeStyle=tm.c2;cx.lineWidth=1;cx.stroke();if(gk){glove(sx-u*.95,sy+u*.3);glove(sx+u*.95,sy+u*.3)}cx.fillStyle='#2a1a0e';cx.beginPath();cx.arc(sx,sy,u*.42,0,7);cx.fill();
  if(!p.ref){cx.fillStyle='#fff';cx.font=`800 ${Math.max(7,u*.7)}px Inter,sans-serif`;cx.textAlign='center';cx.fillText(p.num,sx,sy+u*1.6)}if(p.ref===1&&p.card){cx.fillStyle=p.card.c==='giallo'?'#facc15':'#e11d48';cx.fillRect(sx+u,sy-u*1.6,u*.6,u*.8)}cx.restore();return}
 cx.save();let lift=0;
 if(dv){// tuffo: il corpo si stende verso la palla, si alza da terra e poi ricade
  const tg=proj(dv.tgt[0],dv.tgt[1],dv.tgt[2]);let a=Math.atan2(tg[1]-(sy-u*1.6),tg[0]-sx);let th=Math.atan2(Math.cos(a),-Math.sin(a));const sg=Math.sign(th)||1;th=sg*cl(Math.abs(th),1.05,1.5);
  const k=Math.min(1,e/.22);lift=e<.6?Math.sin(Math.min(1,e/.6)*Math.PI)*u*1.2+(e<.3?u*.3:0):0;cx.translate(sx,sy-lift);cx.rotate(th*k);cx.translate(-sx,-sy)}
 const cel=pose&&pose.k==='cel'?pose:null;const ce=cel?(cel.e!=null?cel.e:(now()-cel.t0)/1000):0;let ca=null;
 if(cel){const id=cel.id,f=p.face||1;
  if(id==='capriola'&&ce>1&&ce<1.7){const k=(ce-1)/.7,l=Math.sin(k*Math.PI)*u*1.4;cx.translate(0,-l);cx.translate(sx,sy-u*1.3);cx.rotate(k*Math.PI*2*f);cx.translate(-sx,-(sy-u*1.3))}
  if(id==='giravolta'&&ce>1&&ce<1.7){lift=Math.sin((ce-1)/.7*Math.PI)*u*1.5;p.face=Math.floor(ce*10)%2?1:-1}
  if(id==='inchino'&&ce>1.4){const k=Math.min(1,(ce-1.4)/.3);cx.translate(sx,sy-u*1.1);cx.rotate(.6*f*k);cx.translate(-sx,-(sy-u*1.1))}
  if(id==='aereo'){cx.translate(sx,sy);cx.rotate(Math.sin(ce*3)*.22);cx.translate(-sx,-sy)}
  if(id==='ballo'&&ce>1)cx.translate(Math.sin(ce*9)*u*.35,-Math.abs(Math.sin(ce*9))*u*.2);
  const up=[[.1,-1.15],[-.1,-1.15]],sw2=Math.sin(ce*6)>0;
  ca={braccia:up,capriola:up,giravolta:up,abbraccio:up,pugno:[[.12,-1.3],[-.1,.7]],aereo:[[1.25,-.05],[-1.25,-.05]],ballo:sw2?[[.15,-1.1],[-.55,.45]]:[[.55,.45],[-.15,-1.1]],
   stemma:ce<1.4?up:[[-.48,.12],[-.1,-1.15]],telefono:ce<1.4?up:[[-.25,-.78],[-.12,.7]],inchino:ce<1.4?up:[[-.35,.6],[.35,.6]],statua:ce<1.3?up:[[-.55,.55],[.55,.55]],ginocchio:[[.6,-.95],[-.6,-.95]]}[id]}
 if(pose==='down'){cx.translate(sx,sy);cx.rotate(1.4);cx.translate(-sx,-sy)}
 if(pose&&pose.k==='fall'){const e2=pose.e!=null?pose.e:(now()-pose.t0)/1000,k=Math.min(1,e2/.55);cx.translate(sx,sy);cx.rotate(pose.d*1.5*k*k);cx.translate(-sx,-sy)}
 if(pose&&pose.k==='slide'){const e2=pose.e!=null?pose.e:(now()-pose.t0)/1000,k=Math.min(1,e2/.25)*(e2>1.1?Math.max(0,1-(e2-1.1)/.3):1);cx.translate(sx,sy);cx.rotate(pose.d*1.2*k);cx.translate(-sx,-sy)}
 if(pose==='jump'||pose==='alto')lift=u*.9;
 const kneel=cel&&cel.id==='ginocchio'&&ce>1.2;const crouch=pose==='pronto'?u*.28:kneel?u*.7:0;const sw=p.mv&&(!pose||cel)?Math.sin(p.ph):0,leg=u*1.15-crouch,hip=sy-leg-(dv?0:lift);
 cx.lineCap='round';cx.strokeStyle=p.sk;cx.lineWidth=u*.32;
 for(const s of [1,-1]){const a=dv?s*.08:kneel?s*1.1:pose==='pronto'?s*.35:sw*s*.7;cx.beginPath();cx.moveTo(sx+s*u*.15,hip);const kx=sx+s*u*.15+Math.sin(a)*leg*.5,ky=hip+Math.cos(a)*leg*.5;const fx=kx+Math.sin(a*(pose==='pronto'?-1:.6))*leg*.5,fy=sy-u*.05-(dv?0:lift);cx.lineTo(kx,ky);cx.lineTo(fx,fy);cx.stroke();cx.fillStyle='#111';cx.beginPath();cx.ellipse(fx+(p.face||1)*u*.12,fy,u*.22,u*.12,0,0,7);cx.fill()}
 cx.fillStyle=gk?'#111':tm.sh;cx.fillRect(sx-u*.42,hip-u*.35,u*.84,u*.45);
 cx.strokeStyle=gk?shirt:p.sk;cx.lineWidth=u*.26;const sh=hip-u*1.05;const arm=(s,dx,dy)=>{cx.strokeStyle=gk?shirt:p.sk;cx.beginPath();cx.moveTo(sx+s*u*.48,sh);const ex=sx+s*u*.48+dx*u,ey=sh+dy*u;cx.lineTo(ex,ey);cx.stroke();glove(ex,ey)};
 if(ca){arm(1,...ca[0]);arm(-1,...ca[1])}
 else if(dv){arm(1,.1,-1.35);arm(-1,-.1,-1.35)}
 else if(pose==='hug'){arm(1,-.6,-.1);arm(-1,.6,-.1)}
 else if(pose==='clap'){const c=Math.sin(now()/90)*.15;arm(1,-.3+c,-.2);arm(-1,.3-c,-.2)}
 else if(pose==='alto'){arm(1,.12,-1.3);arm(-1,-.12,-1.3)}
 else if(pose==='pronto'){arm(1,.55,.15);arm(-1,-.55,.15)}
 else if(pose==='presa'){arm(1,-.32,.35);arm(-1,.32,.35)}
 else if(pose==='lancio'){arm(1,.25,-1.25);arm(-1,-.45,.35)}
 else if(pose==='throw'||pose==='cele'){arm(1,.1,-1.1);arm(-1,-.1,-1.1)}
 else if(pose==='wall'||pose==='block'){arm(1,-.55,.55);arm(-1,.55,.55)}
 else if(pose==='point'){arm(1,1.1,-.3);arm(-1,-.1,.7)}
 else if(pose==='ear'){arm(1,-.2,-.75);arm(-1,-.1,.7)}
 else if(pose==='tv'){arm(1,.5,-.9);arm(-1,-.5,-.9);cx.strokeStyle='#fff';cx.lineWidth=Math.max(1.5,u*.12);cx.strokeRect(sx-u*1.1,sh-u*2.5,u*2.2,u*1.4)}
 else if(pose==='flag'){arm(1,.15,-1.2);arm(-1,-.1,.7)}
 else for(const s of [1,-1])arm(s,s*.12-sw*s*.35,.7);
 cx.fillStyle=shirt;cx.beginPath();cx.roundRect(sx-u*.55,hip-u*1.25,u*1.1,u*.98,u*.25);cx.fill();
 if(p.ref){cx.fillStyle='#111';cx.fillRect(sx-u*.55,hip-u*1.25,u*1.1,u*.22)}else if(!gk&&p.t===1){cx.fillStyle=tm.c2;cx.fillRect(sx-u*.12,hip-u*1.25,u*.24,u*.98)}
 if(!p.ref){cx.fillStyle=gk?'#111':'#fff';cx.font=`800 ${Math.max(6,u*.55)}px Inter,sans-serif`;cx.textAlign='center';cx.fillText(p.num,sx,hip-u*.55)}
 cx.fillStyle=p.sk;cx.beginPath();cx.arc(sx,hip-u*1.62,u*.36,0,7);cx.fill();cx.fillStyle='#2a1a0e';cx.beginPath();cx.arc(sx,hip-u*1.72,u*.34,Math.PI,0);cx.fill();
 if(p.ref===2){const up=pose==='flag';const fx=up?sx+u*.6:sx+(p.side?-1:1)*u*.7,fy=up?sh-u*1.2:hip-u*.4;cx.strokeStyle='#ddd';cx.lineWidth=Math.max(1,u*.08);cx.beginPath();cx.moveTo(fx,fy);cx.lineTo(fx,fy-u*1.3);cx.stroke();cx.fillStyle='#f97316';cx.fillRect(fx,fy-u*1.3,u*(up?.7:(p.side?-.5:.5)),u*(up?.5:.35))}
 if(p.ref===1&&p.card){cx.strokeStyle=p.sk;cx.lineWidth=u*.24;cx.beginPath();cx.moveTo(sx+u*.48,sh);cx.lineTo(sx+u*.55,hip-u*2.2);cx.stroke();cx.fillStyle=p.card.c==='giallo'?'#facc15':'#e11d48';cx.fillRect(sx+u*.3,hip-u*2.9,u*.5,u*.7)}
 cx.restore();
 if(p.ref===1&&p.whistle>0){cx.font=`700 ${Math.max(9,u*.55)}px Inter,sans-serif`;cx.textAlign='center';cx.fillStyle='#fff';cx.fillText('FIIII!',sx,hip-u*3.2)}
 if(p===ball.own&&V===0&&!SP&&!REPLAY){cx.font=`700 ${Math.max(9,u*.5)}px Inter,sans-serif`;cx.textAlign='center';const tw=cx.measureText(p.name).width+8;cx.fillStyle='rgba(0,0,0,.65)';cx.beginPath();cx.roundRect(sx-tw/2,hip-u*2.65,tw,u*.65+4,4);cx.fill();cx.fillStyle='#fff';cx.fillText(p.name,sx,hip-u*2.18)}}
function drawBall(){const g=proj(ball.x,ball.y),b=proj(ball.x,ball.y,ball.z);const r=Math.max(2.5,g[2]*(VV===2?.35:.28));cx.fillStyle='rgba(0,0,0,.4)';cx.beginPath();cx.ellipse(g[0],g[1],r,r*.4,0,0,7);cx.fill();cx.fillStyle='#fff';cx.beginPath();cx.arc(b[0],b[1]-r,r,0,7);cx.fill();cx.fillStyle='#222';cx.beginPath();cx.arc(b[0]-r*.2,b[1]-r*1.1,r*.35,0,7);cx.fill()}

function drawMonitor(){if(VV===2)return;const g=proj(53.6,70.8),t=proj(53.6,70.8,1.9),u=g[2];cx.strokeStyle='#555';cx.lineWidth=Math.max(2,u*.12);cx.beginPath();cx.moveTo(g[0],g[1]);cx.lineTo(t[0],t[1]);cx.stroke();cx.fillStyle='#111';cx.fillRect(t[0]-u*1.1,t[1]-u*.9,u*2.2,u*1.3);cx.fillStyle='#3b82f6';cx.fillRect(t[0]-u*.95,t[1]-u*.78,u*1.9,u*1.05);cx.fillStyle='#fff';cx.font=`800 ${Math.max(8,u*.5)}px Inter,sans-serif`;cx.textAlign='center';cx.fillText('VAR',t[0],t[1]-u*.1)}

function scene(){drawPitch();const K=(x,y)=>proj(x,y)[1];const items=[...live(),REF,...AS].map(p=>({y:K(p.x,p.y),f:()=>drawPlayer(p)}));items.push({y:K(ball.x,ball.y)+.01,f:drawBall});if(VV!==2)items.push({y:K(0,30.2),f:()=>drawGoal(0)},{y:K(105,30.2),f:()=>drawGoal(105)});if(varOn&&varMode==='ofr')items.push({y:K(53.6,70.8),f:drawMonitor});
 items.sort((a,b)=>a.y-b.y).forEach(o=>o.f());if(VV===2){drawGoalTop(0);drawGoalTop(105)}
 if(VV===7){const h=CH*.15;cx.fillStyle='rgba(20,22,26,.92)';cx.fillRect(0,CH-h,CW,h);cx.fillStyle='rgba(180,200,220,.18)';cx.fillRect(0,CH-h-6,CW,6);
  for(let k=0;k<6;k++){const x=CW*.12+k*CW*.15;cx.fillStyle=TEAM[0].c;cx.beginPath();cx.roundRect(x-13,CH-h*.55,26,h*.55,6);cx.fill();cx.fillStyle=SKIN[k%5];cx.beginPath();cx.arc(x,CH-h*.62,8,0,7);cx.fill();cx.fillStyle='#2a1a0e';cx.beginPath();cx.arc(x,CH-h*.67,7.5,Math.PI,0);cx.fill()}
  cx.fillStyle='#fff';cx.font='700 11px Inter,sans-serif';cx.textAlign='left';cx.fillText('🪑 Panchina',8,CH-h+14)}}
function apply(f){f.p.forEach((q,i)=>{const p=P[i];[p.x,p.y,p.ph,p.mv,p.pose,p.out]=q});[ball.x,ball.y,ball.z]=f.b;[REF.x,REF.y,REF.ph,REF.mv]=f.r}
function vline(x,col,lab){const a=proj(x,0),b=proj(x,68);cx.strokeStyle=col;cx.lineWidth=2.5;cx.beginPath();cx.moveTo(a[0],a[1]);cx.lineTo(b[0],b[1]);cx.stroke();if(lab){cx.font='800 11px Inter,sans-serif';cx.fillStyle=col;cx.textAlign='center';cx.fillText(lab,a[0],a[1]+14)}}
function draw(){if(V===6){const f=ball.fly,nG=ball.x>52.5?105:0,nearG=Math.abs(ball.x-nG)<30;VV=celP?3:(REPLAY?0:((f&&(f.kind==='shot'||f.kind==='pen'||f.kind==='cross'))||(SP&&nearG))&&nearG?4:0);if(VV===4)GC=nG}else{VV=V;if(V===4){const tg=poss===0?105:0;GC=tg}}
 if(REPLAY){const RP=REPLAY;const save=frame(),own=ball.own,sp=REF.pose;ball.own=null;REF.pose=null;const n=RP.fr.length;let k=Math.min(n-1,Math.floor(RP.t*RP.rate/.1));const frz=RP.off&&RP.t>=RP.play;if(frz)k=RP.off.pid;apply(RP.fr[k]);const fcx=frz?(frameLine(RP.fr[k],RP.off.t)):ball.x;camx+=(cl(fcx,15,90)-camx)*(frz?.15:.1);scene();
  if(RP.focus!=null){const q=proj(P[RP.focus].x,P[RP.focus].y);cx.strokeStyle='#facc15';cx.lineWidth=3;cx.beginPath();cx.ellipse(q[0],q[1]-q[2]*1.2,q[2]*1.8,q[2]*2.2,0,0,7);cx.stroke()}
  if(frz){const f=RP.fr[RP.off.pid],L=frameLine(f,RP.off.t),ax=L+dirOf(RP.off.t)*RP.off.m;vline(L,'#3b82f6','DIFENSORE');vline(ax,'#ef4444','ATTACCANTE');const cm=Math.max(3,Math.round(Math.abs(RP.off.m)*100));cx.fillStyle=RP.off.m>0?'#e11d48':'#00985f';cx.fillRect(CW/2-80,46,160,26);cx.fillStyle='#fff';cx.font='800 13px Inter,sans-serif';cx.textAlign='center';cx.fillText(RP.off.m>0?`FUORIGIOCO · ${cm} cm`:`IN GIOCO · ${cm} cm`,CW/2,64)}
  cx.strokeStyle='#3b82f6';cx.lineWidth=6;cx.strokeRect(3,3,CW-6,CH-6);cx.fillStyle='#000c';cx.fillRect(10,CH-36,frz?150:170,26);cx.fillStyle='#fff';cx.font='800 13px Inter,sans-serif';cx.textAlign='left';cx.fillText(frz?'📺 VAR · FERMO IMMAGINE':'📺 VAR · REPLAY 0,5x',18,CH-18);
  apply(save);ball.own=own;REF.pose=sp}
 else{zm+=((celP?19:30)-zm)*.05;camx+=(cl(celP?celP.x-dirOf(celP.t)*4:varOn&&varMode==='ofr'?REF.x:ball.x,12,93)-camx)*.08;scene()}
 if(varOn&&!REPLAY||silT>0){const t=silT>0&&!varOn?silTxt:'📺 VAR';cx.font='800 12px Inter,sans-serif';const w=cx.measureText(t).width+16;cx.fillStyle='#1e40af';cx.fillRect(CW-w-10,48,w,24);cx.fillStyle='#fff';cx.textAlign='center';cx.fillText(t,CW-10-w/2,64)}
 }
function drawGoalTop(x){const a=proj(x,30.3),b=proj(x,37.7);cx.strokeStyle='#fff';cx.lineWidth=3;cx.beginPath();cx.moveTo(a[0],a[1]);cx.lineTo(a[0]+(x?6:-6),a[1]);cx.lineTo(b[0]+(x?6:-6),b[1]);cx.lineTo(b[0],b[1]);cx.stroke()}



// ===== regia: ogni evento del server diventa un'azione disegnata =====
function setup(p,x,y){p.x=x;p.y=y;p.tx=x;p.ty=y}
function byId(id){return id?P.find(p=>p.id===id&&!p.out):null}
function toPl(a){if(ball.own===a)return;const dd=d2(ball.x,ball.y,a.x,a.y);fly(a.x,a.y,cl(dd/18,.4,1.6),dd>25?dd*.12:.4,()=>take(a),'pass')}
function mid(t,ex){return mates(t).filter(p=>p.i>=5&&p.i<=8&&p!==ex)[Math.floor(R()*3)]||mates(t).find(p=>p.i&&p!==ex)}
// azione d'attacco: il compagno porta palla e serve chi tira, poi then()
// AT = azione guidata: la squadra t riconquista palla e avanza con passaggi veri verso una zona
let AT=null;
function buildUp(t,zx,zy,o){AT=Object.assign({t,zx,zy,r:6,age:0,dk:.5,p:null,run:null,then:null},o)}
function runAT(dt){const A=AT,G=gx(A.t),dir=dirOf(A.t);A.age+=dt;const h=ball.own;
 // forma delle squadre intorno alla palla
 for(const q of live()){if(q.wait>0){q.wait-=dt;continue}if(q.i===0){if(ball.own!==q){q.tx=q.t?101:4;q.ty=34+(ball.y-34)*.35}continue}const at=q.t===A.t;const sh=(ball.x-52.5)*.6+(at?dir*7:dir*4);q.tx=cl(q.bx+sh+(at&&q.i>=9?dir*4:0),2,103);q.ty=cl(q.by+(ball.y-34)*.28,2,66)}
 if(A.run){const [q,x,y]=A.run;q.tx=x;q.ty=y}
 if(A.p&&A.p!==h){A.p.tx=A.zx-dir*4;A.p.ty=A.zy}
 if(ball.fly)return;
 if(!h){const [n]=nearest(A.t,ball.x,ball.y);if(n){n.tx=ball.x;n.ty=ball.y;if(d2(n.x,n.y,ball.x,ball.y)<1.2)give(n)}return}
 if(h.t!==A.t){// pressing e recupero palla
  const [c,cd]=nearest(A.t,h.x,h.y,gkOf(A.t));if(c){c.tx=h.x;c.ty=h.y;if(cd<1.5){say(`${c.name} recupera palla`);give(c);AT=A}else if(A.age>3.5&&!A.ic){A.ic=1;const tx=c.x,ty=c.y;say(`Passaggio sbagliato, intercetta ${c.name}`);fly(tx,ty,cl(d2(h.x,h.y,tx,ty)/18,.4,1.4),.4,()=>take(c),'pass')}}
  if(h.i!==0){h.tx=h.x-dir*2;h.ty=h.y}return}
 const dz=d2(h.x,h.y,A.zx,A.zy);
 // chi deve inserirsi (o ricevere l'ultimo passaggio) non porta palla: la passa subito a un compagno
 const runner=A.run?A.run[0]:null;if(runner&&h===runner&&!ball.fly){const to=mates(A.t).filter(m=>m!==h&&m.i&&m!==A.p).sort((x,y)=>d2(x.x,x.y,h.x,h.y)-d2(y.x,y.y,h.x,h.y))[0];if(to){say(`${h.name} scarica su ${to.name}`);fly(to.x,to.y,cl(d2(h.x,h.y,to.x,to.y)/17,.4,1.2),.3,()=>take(to),'pass');return}}
 // passaggio finale a chi deve concludere
 if(A.p&&h!==A.p&&(dz<A.r+14||A.age>8)){const q=A.p,tx=A.zx,ty=A.zy;AT=null;q.tx=tx;q.ty=ty;say(`${h.name} serve ${q.name}`);fly(tx,ty,cl(d2(h.x,h.y,tx,ty)/17,.6,1.5),.5,()=>{take(q);A.then&&A.then(q)},'pass');return}
 if((!A.p||h===A.p)&&(dz<A.r||A.age>10)){AT=null;A.then&&A.then(h);return}
 // avanza palla al piede, ogni tanto passa a un compagno più vicino alla zona
 const ang=Math.atan2(A.zy-h.y,A.zx-h.x);h.tx=h.x+Math.cos(ang)*5;h.ty=h.y+Math.sin(ang)*5;
 A.dk-=dt;if(A.dk<=0){A.dk=.8+R()*.6;const opts=mates(A.t).filter(m=>m!==h&&m.i&&m!==A.p&&d2(m.x,m.y,A.zx,A.zy)<dz-6&&d2(m.x,m.y,h.x,h.y)<28);
  if(opts.length&&R()<.7){const to=opts.sort((a,b)=>d2(a.x,a.y,A.zx,A.zy)-d2(b.x,b.y,A.zx,A.zy))[Math.floor(R()*Math.min(2,opts.length))];say(`${h.name} passa a ${to.name}`);const tx=to.x+(A.zx-to.x)*.12,ty=to.y;to.tx=tx;to.ty=ty;fly(tx,ty,cl(d2(h.x,h.y,tx,ty)/17,.4,1.4),.4,()=>take(to),'pass')}
  else say(`${h.name} avanza palla al piede`)}}
// azione d'attacco: costruzione, ultimo passaggio, controllo e then()
function attack(t,a,p,then,o={}){const G=gx(t),dir=dirOf(t);const py=o.py??(24+R()*20),px=G-dir*(o.dist??(15+R()*4));
 buildUp(t,px,py,{p,then:q=>script([{until:s=>ball.own===q||s>2.5},{d:.7,enter(){q.tx=G-dir*(o.dist2??12);q.ty=34+(q.y-34)*.5}},{d:9,enter(){then()}}])})}
function cross(t,a,p,then){const G=gx(t),dir=dirOf(t);a=a&&a!==p&&!a.out?a:mates(t).filter(q=>[5,8,1,4].includes(q.i)&&q!==p).sort((x,y)=>d2(x.x,x.y,ball.x,ball.y)-d2(y.x,y.y,ball.x,ball.y))[0]||mid(t,p);const wy=a.by<34?7:61;
 buildUp(t,G-dir*15,wy,{p:a,run:[p,G-dir*12,34],then:()=>script([
 {enter(){say(`Cross di ${a.name}…`);const lx=G-dir*7.5,ly=33+R()*3;p.tx=lx;p.ty=ly;fly(lx,ly,1.1,5,null,'cross',{z1:2.2})},until:()=>!ball.fly},
 {d:9,enter(){p.pose='jump';setTimeout(()=>p.pose=null,500);then()}}])})}
function fgFlow(t,a,p,m,esito,cel){const G=gx(t),dir=dirOf(t),D=mates(1-t);const Lx=G-dir*(22+R()*6);
 const line=()=>{D.forEach(q=>{if(q.i===0){q.tx=G-dir*4;q.ty=34}else if(q.i<=4){q.tx=Lx;q.ty=[0,14,28,40,54][q.i]}})};
 buildUp(t,Lx-dir*16,32,{run:[p,Lx+dir*m,38],r:5,then:h=>script([
 {enter(){say(`${h.name} alza la testa… ${p.name} sul filo del fuorigioco`);p.tx=Lx+dir*m;p.ty=38;h.tx=h.x;h.ty=h.y},tick(){line()},until:s=>s>1.4},
 {d:1.25,enter(){fc++;HIST.push(frame());const fid=fc;p.fg={fid,toIdx:idx(p)};say(`Filtrante di ${h.name} per ${p.name}!`);ball.own=null;fly(Lx+dir*11,37,1.2,.8,null,'pass');p.tx=Lx+dir*11;p.ty=37;p.sp=7.6;D.filter(q=>q.i>=1&&q.i<=4).forEach(q=>{q.tx=Lx+dir*8;q.ty=q.y+(36-q.y)*.5});gkOf(1-t).tx=G-dir*6;gkOf(1-t).ty=35}},
 {until:s=>{if(!ball.fly&&ball.own!==p&&!ball.pend)take(p);return ball.own===p||s>2.5}},{d:.9,enter(){p.tx=Lx+dir*15;p.ty=36;say(`${p.name} controlla e punta la porta…`)}},
 {d:9,enter(){p.sp=6;shoot(p,'gol',{cel,fg:{fid:p.fg.fid,toIdx:p.fg.toIdx,m,esito}})}}]),tick:line})}
function fallInArea(t,p,then){const G=gx(t),dir=dirOf(t),[d]=nearest(1-t,p.x,p.y,gkOf(1-t));let hit=false;
 p.sp=4.2;d.sp=8.8;script([{tick(){if(hit)return;p.tx=G-dir*8.5;p.ty=p.y+(34-p.y)*.2;const ax=p.x+dir*1.2,ay=p.y+(d.y<p.y?-.5:.5);d.tx=ax;d.ty=ay},
  until:s=>{if(!hit&&d2(d.x,d.y,p.x,p.y)<1.7){hit=true;const f=(proj(p.x+dir,p.y)[0]>proj(p.x,p.y)[0])?1:-1;d.pose={k:'slide',t0:now(),d:-f};p.pose={k:'fall',t0:now(),d:f};p.tx=p.x+dir*2.5;d.tx=d.x+dir*1.6;d.ty=p.y;setTimeout(()=>{d.pose=null;d.sp=6;p.sp=6},1400);setTimeout(()=>{if(p.pose&&p.pose.k==='fall')p.pose=null},2600)}return (hit&&s>.2)||s>4}},
  {d:.7},{d:.1,enter(){then(d)}}])}
function shown(){if(CUR&&!CUR._s){CUR._s=1;try{ONSHOW&&ONSHOW(CUR)}catch(x){}}}
function play(e){CUR=e;const home=TEAM[0].id,t=e.club_id===home?0:1,d=e.dati||{};let p=byId(e.giocatore_id),a=byId(e.assist_id);if(!p&&e.club_id)p=best(t);
 EVB=true;EVBt=0;const fid0=fc;
 if(e.tipo==='gol'||e.tipo==='var'&&(d.tipo==='fuorigioco'||d.tipo==='mano_gol')){const v=e.tipo==='var'?{tipo:d.tipo,esito:'annullato',cm:d.cm}:(d.var||{});const cel=d.esultanza||'braccia',o={cel,var:v};
  if(v.tipo==='fuorigioco'){const m=Math.max(.03,(v.cm||10)/100)*(v.esito==='annullato'?1:-1);fgFlow(t,a,p,m,v.esito,cel);return}
  if(d.come==='rigore'){penFlow(t,p,'gol',v,o);return}
  if(d.come==='punizione'){fkFlow(t,p,'gol',o);return}
  if(d.come==='angolo'){const G=gx(t),dir=dirOf(t),wy=R()<.5?8:60;buildUp(t,G-dir*16,wy,{then:h=>{say(`Cross di ${h.name}… deviato in angolo`);fly(G+dir*1.5,wy<34?2:66,.8,2,()=>corner(t,Object.assign({res:'gol',taker:a,scorer:p},o)),'out')}});return}
  if(d.come==='testa'){cross(t,a,p,()=>header(p,'gol',o));return}
  if(d.come==='mischia'){attack(t,a,p,()=>shoot(p,'gol',o),{dist:9,dist2:7});return}
  attack(t,a,p,()=>shoot(p,'gol',o));return}
 if(e.tipo==='var'){if(d.tipo==='rigore'){penFlow(t,p,'gol',{tipo:'rigore',esito:'revocato'},{});return}}
 if(e.tipo==='occasione'){const res=d.esito||'parata';
  if(d.come==='rigore'){penFlow(t,p,res,d.var||{},{parata:d.parata});return}
  if(d.come==='punizione'){fkFlow(t,p,res,{parata:d.parata});return}
  attack(t,a,p,()=>shoot(p,res,{parata:d.parata}));return}
 if(e.tipo==='giallo'||e.tipo==='rosso'){if(!p){EVB=false;return}// l'avversario attacca verso la zona di chi farà fallo
  buildUp(1-t,cl(p.x,10,95),cl(p.y,8,60),{r:7,then:h=>{p.tx=h.x;p.ty=h.y;script([{tick(){p.tx=h.x;p.ty=h.y;h.tx=h.x+dirOf(h.t)*2},until:s=>d2(p.x,p.y,h.x,h.y)<1.5||s>2.5},{d:.1,enter(){foul(p,h,{card:e.tipo})}}])}});return}
 if(e.tipo==='fuorigioco'){if(!p){EVB=false;return}const G=gx(t),dir=dirOf(t);buildUp(t,G-dir*40,34,{r:8,run:[p,G-dir*24,30+R()*8],then:h=>{script([{tick(){const L=lineOf(t,live(),ball.x);p.tx=cl(L+dir*3.2,8,97);h.tx=h.x;h.ty=h.y},until:s=>margin(t,p)>1.6||s>4},{d:9,enter(){say(`${h.name} lancia ${p.name}…`);fly(p.x+dir*4,p.y,1,.6,()=>offside(t,p),'pass');p.tx=p.x+dir*4}}])}});return}
 if(e.tipo==='cambio'){shown();const q=byId(e.assist_id);if(q){q.id=e.giocatore_id;q.name=e._nome||q.name}say(e.testo);EVB=false;return}
 if(e.tipo==='fischio'){shown();say(e.testo);if(e.minuto===45){banner('INTERVALLO','#333333',2.5);kickoff(1,{attendi:true,txt:'Fine primo tempo: si va negli spogliatoi'})}else if(e.minuto>=90){banner('FINE','#333333',3);script([{enter(){hold();REF.whistle=1.5}},{until:()=>false}])}else EVB=false;return}
 shown();say(e.testo);EVB=false}
function penFlow(t,p,res,v,o){const G=gx(t),dir=dirOf(t);const base=Object.assign({taker:p,res},o);
 if(v.tipo==='rigore_mancato'){attack(t,null,p,()=>fallInArea(t,p,d=>{say(`${p.name} va giù in area… l'arbitro lascia correre`);give(d);const f0=fc-10;script([{d:1.6}],()=>{hold();varCheck({mode:'ofr',what:'rigore_mancato',fr:fromId(f0,f0+22),focus:idx(p),result:true},()=>penalty(t,Object.assign(base,{var:{}})))})}),{dist:13,dist2:10});return}
 if(v.tipo==='mano_area'){attack(t,null,p,()=>{const [bd]=nearest(1-t,(p.x+G)/2,(p.y+34)/2,gkOf(1-t));const f0=fc;fly(bd.x,bd.y,.3,.4,()=>{bd.pose='block';setTimeout(()=>bd.pose=null,600);script([{d:1.4,enter(){hold();say(`✋ Proteste: tocco di mano di ${bd.name}?`)}}],()=>varCheck({mode:'ofr',what:'mano_area',fr:fromId(f0-10,f0+12),focus:idx(bd),result:true,name:bd.name},()=>penalty(t,Object.assign(base,{var:{}}))))},'shot')},{dist:20});return}
 attack(t,null,p,()=>fallInArea(t,p,d=>{const f0=fc-8;foul(d,p,{then:()=>penalty(t,Object.assign(base,{var:v,fr:fromId(f0,f0+20),focus:idx(p)}))})}),{dist:13,dist2:10})}
function fkFlow(t,p,res,o){const G=gx(t),dir=dirOf(t),y=22+R()*24;buildUp(t,G-dir*(22+R()*4),y,{r:4,then:h=>{const [d]=nearest(1-t,h.x,h.y,gkOf(1-t));d.tx=h.x;d.ty=h.y;script([{until:s=>d2(d.x,d.y,h.x,h.y)<1.5||s>1.2},{d:.1,enter(){foul(d,h,{then:()=>freeKick(t,h.x,h.y,Object.assign({taker:p,res},o))})}}])}})}
// ===== interfaccia =====
function loop(t0){let last=performance.now();const L=t=>{if(!running)return;const dt=Math.min(.05,(t-last)/1000);last=t;if(!paused)update(dt);if(!HEADLESS)try{draw()}catch(x){}raf=requestAnimationFrame(L)};raf=requestAnimationFrame(L)}
function kit(c,c2){const n=parseInt(c.slice(1),16);const r=(n>>16)&255,g=(n>>8)&255,b=n&255;const k=.55;return '#'+[r,g,b].map(v=>Math.round(v*k).toString(16).padStart(2,'0')).join('')}
function dist(c1,c2){const a=parseInt(c1.slice(1),16),b=parseInt(c2.slice(1),16);return Math.abs((a>>16)-(b>>16))+Math.abs(((a>>8)&255)-((b>>8)&255))+Math.abs((a&255)-(b&255))}
function start(el,cfg){stop();wrap=document.createElement('div');wrap.style.cssText='position:relative;border-radius:12px;overflow:hidden;background:#0b3d22';
 wrap.innerHTML='<canvas style="display:block;width:100%"></canvas><div style="position:absolute;left:8px;right:8px;top:8px;background:#000b;border-radius:8px;padding:5px 9px;font-size:12px;font-weight:700;color:#fff"></div><div style="position:absolute;left:0;right:0;top:36%;padding:6px 0;display:none;place-items:center;font-size:38px;font-weight:900;color:#fff;pointer-events:none"></div>';
 el.appendChild(wrap);cv=wrap.children[0];cx=cv.getContext('2d');tickEl=wrap.children[1];banEl=wrap.children[2];
 TEAM=cfg.teams.map((T,k)=>({id:T.id,n:T.name,c:T.c,c2:T.c2,sh:kit(T.c)}));
 if(dist(TEAM[0].c,TEAM[1].c)<150){const x=TEAM[1];[x.c,x.c2]=[x.c2,x.c];x.sh=kit(x.c)}
 P=[];cfg.teams.forEach((T,t)=>T.players.forEach((q,i)=>{const bx=t?W0-q.pos[0]:q.pos[0],by=t?H0-q.pos[1]:q.pos[1];P.push({id:q.id,t,i,bx,by,x:bx,y:by,tx:bx,ty:by,ph:R()*6,sk:SKIN[Math.floor(R()*5)],num:q.num||i+1,name:q.name,sp:5.5+R()*1.5,pose:null,out:!!q.out})}));
 HEADLESS=!!cfg.headless;Q=[];EVB=false;SP=null;REPLAY=null;varOn=false;celP=null;HIST=[];V=cfg.view||0;resize();say('In campo');kickoff(cfg.palla||0);running=true;loop()}
function stop(){running=false;cancelAnimationFrame(raf);if(wrap&&wrap.parentNode)wrap.parentNode.removeChild(wrap);wrap=null;cv=null}
return {onShow(f){ONSHOW=f},state:()=>({P,ball,REF,AS,TEAM,celP,REPLAY,varOn,camx,poss,banT,SP:!!SP}),busy:()=>EVB||!!SP||!!AT||Q.length>0||!!REPLAY,start,stop,el:()=>wrap,view(v){V=v;resize()},pause(b){if(paused&&!b)RES=true;paused=!!b},event(e){Q.push(e);if(Q.length>4){Q=Q.filter((x,k)=>k>=Q.length-4||x.tipo==='gol'||x.tipo==='var'||x.tipo==='rosso')}},resize,running:()=>running};
})();
