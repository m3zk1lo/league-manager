const $=h=>document.getElementById('app').innerHTML=h;const esc=s=>String(s).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'})[c]);
let T='ci',SIM={};
const pois=l=>{let L=Math.exp(-l),k=0,p=1;do{k++;p*=Math.random()}while(p>L);return k-1};
const gol=(a,b,casa)=>pois(1.3*Math.exp((a.f-b.f)/22)*(casa?1.1:.92));
const rig=(a,b)=>{let x=0,y=0,i=0;for(;;){i++;x+=Math.random()<.75;y+=Math.random()<.75;if(i>=5&&x!==y)break;if(i>30){x++;break}}return [x,y]};
// gara secca: in casa la meglio piazzata (a); pari → rigori, o supplementari e rigori
function secca(a,b,neutro,supp){let x=gol(a,b,!neutro),y=gol(b,a,false),n='';
 if(x===y&&supp){const s=Math.random()<.35;if(s){Math.random()<.5+(a.f-b.f)/60?x++:y++;n='dopo i supplementari'}}
 if(x===y){const [r1,r2]=rig(a,b);n=(supp?'supplementari senza gol, ':'')+'rigori '+r1+'-'+r2;return {a,b,s:x+'-'+y,w:r1>r2?a:b,n}}
 return {a,b,s:x+'-'+y,w:x>y?a:b,n}}
function ar(a,b,supp){const x1=gol(b,a,true),y1=gol(a,b,false),x2=gol(a,b,true),y2=gol(b,a,false);const ta=y1+x2,tb=x1+y2;let n='andata '+esc(b.n)+'-'+esc(a.n)+' '+x1+'-'+y1+' · ritorno '+x2+'-'+y2;
 if(ta!==tb)return {a,b,s:ta+'-'+tb,w:ta>tb?a:b,n:n+' · totale '+ta+'-'+tb};
 if(supp){if(Math.random()<.35){const w=Math.random()<.5+(a.f-b.f)/60?a:b;return {a,b,s:ta+'-'+tb,w,n:n+' · gol ai supplementari'}}const [r1,r2]=rig(a,b);return {a,b,s:ta+'-'+tb,w:r1>r2?a:b,n:n+' · rigori '+r1+'-'+r2}}
 const [r1,r2]=rig(a,b);return {a,b,s:ta+'-'+tb,w:r1>r2?a:b,n:n+' · rigori '+r1+'-'+r2}}
// classifica dell'anno prima (finta): forza + un po' di sorte
const anno=lg=>CL[lg].map(([n,f])=>({n,f,lg,r:f+Math.random()*8})).sort((x,y)=>y.r-x.r).map((s,i)=>({...s,pos:i+1}));
const coppie=(L)=>{const o=[];for(let i=0;i<L.length/2;i++)o.push([L[i],L[L.length-1-i]]);return o};
function turno(nome,L,fn){const M=coppie(L).map(([a,b])=>fn(a,b));return {nome,M,W:M.map(m=>m.w)}}
function simCI(){const A=anno('ita1'),B=anno('ita2'),C=['ita3a','ita3b','ita3c'].flatMap(anno).sort((x,y)=>y.r-x.r);
 const R=[...A,...B,...C.slice(0,4)];R.forEach((s,i)=>s.rk=i+1);const T=[];
 const byRk=L=>L.sort((x,y)=>x.rk-y.rk);
 let t=turno('Turno preliminare · 8 squadre',byRk(R.slice(36)),(a,b)=>secca(a,b,false,false));T.push(t);
 t=turno('Trentaduesimi · 28 + 4 dal preliminare',byRk([...R.slice(8,36),...t.W]),(a,b)=>secca(a,b,false,false));T.push(t);
 t=turno('Sedicesimi',byRk(t.W),(a,b)=>secca(a,b,false,false));T.push(t);
 t=turno('Ottavi · entrano le 8 teste di serie',byRk([...R.slice(0,8),...t.W]),(a,b)=>secca(a,b,false,false));T.push(t);
 t=turno('Quarti di finale',byRk(t.W),(a,b)=>secca(a,b,false,false));T.push(t);
 t=turno('Semifinali · andata e ritorno',byRk(t.W),(a,b)=>ar(a,b,false));T.push(t);
 t=turno('Finale · campo neutro',byRk(t.W),(a,b)=>secca(a,b,true,true));T.push(t);
 return {T,teste:R.slice(0,8),C4:R.slice(40),vince:t.W[0]}}
function simCIC(){const G=['ita3a','ita3b','ita3c'].map(anno);const all=G.flat().sort((x,y)=>y.r-x.r);all.forEach((s,i)=>s.rk=i+1);
 const teste=all.slice(0,4);const byRk=L=>L.sort((x,y)=>x.rk-y.rk);const T=[];
 let t=turno('Primo turno · 56 squadre, gara secca',byRk(all.slice(4)),(a,b)=>secca(a,b,false,false));T.push(t);
 t=turno('Secondo turno · 28 + 4 teste di serie',byRk([...teste,...t.W]),(a,b)=>secca(a,b,false,false));T.push(t);
 t=turno('Ottavi',byRk(t.W),(a,b)=>secca(a,b,false,false));T.push(t);
 t=turno('Quarti',byRk(t.W),(a,b)=>secca(a,b,false,false));T.push(t);
 t=turno('Semifinali · andata e ritorno',byRk(t.W),(a,b)=>ar(a,b,false));T.push(t);
 t=turno('Finale · andata e ritorno',byRk(t.W),(a,b)=>ar(a,b,true));T.push(t);
 return {T,teste,vince:t.W[0]}}
const nmL={ita1:'A',ita2:'B',ita3a:'C',ita3b:'C',ita3c:'C'};
const tag=s=>`<span class="sub" style="font-size:11px">(${nmL[s.lg]})</span>`;
const tab=T=>T.map(t=>`<div class="fase">${t.nome}</div><div class="card" style="padding:6px 12px">${t.M.map(m=>`<div class="m"><span style="flex:1">${m.w===m.a?'<b class="w">':''}${esc(m.a.n)}${m.w===m.a?'</b>':''} ${tag(m.a)}</span><span class="sc">${m.s}</span><span style="flex:1;text-align:right">${m.w===m.b?'<b class="w">':''}${esc(m.b.n)}${m.w===m.b?'</b>':''} ${tag(m.b)}</span></div>${m.n?`<div class="nt" style="text-align:center">${m.n}</div>`:''}`).join('')}</div>`).join('');
const REG={
ci:`<div class="card"><h3>Coppa Italia</h3><ul>
<li><b>44 squadre</b>: le 20 di Serie A, le 20 di Serie B e 4 di Serie C (la vincitrice della Coppa Italia di Serie C e le 3 meglio piazzate della C).</li>
<li>Una classifica dice chi è più in alto (l'anno prima: prima la Serie A, poi la B, poi la C). Le più in alto entrano più tardi:</li>
<li style="margin-left:12px"><b>Turno preliminare</b>: le ultime 8 (4 di B e le 4 di C).</li>
<li style="margin-left:12px"><b>Trentaduesimi</b>: 28 squadre (dalla 9ª alla 36ª) + le 4 vincenti del preliminare.</li>
<li style="margin-left:12px"><b>Sedicesimi</b>, poi <b>ottavi</b>: entrano le 8 teste di serie (le prime 8 della Serie A dell'anno prima; la vincitrice della coppa ha il posto n. 1).</li>
<li>Fino ai quarti: gara secca <b>in casa della meglio piazzata</b>; se è pari, <b>subito i rigori</b>.</li>
<li><b>Semifinali</b> andata e ritorno (pari nel totale: rigori).</li>
<li><b>Finale</b> secca in campo neutro, con supplementari e rigori.</li>
<li>Chi vince: trofeo e posto n. 1 l'anno dopo.</li></ul></div>`,
cic:`<div class="card"><h3>Coppa Italia Serie C</h3><ul>
<li>Tutte le <b>60 squadre di Serie C</b>.</li>
<li>Le 4 che giocano la Coppa Italia «grande» sono teste di serie ed entrano dal <b>secondo turno</b>.</li>
<li><b>Primo turno</b>: le altre 56, gara secca in casa della meglio piazzata; pari = subito i rigori.</li>
<li><b>Secondo turno</b>, <b>ottavi</b> e <b>quarti</b>: gare secche, pari = rigori.</li>
<li><b>Semifinali</b> e <b>finale</b> andata e ritorno; nella finale, se è pari nel totale, supplementari e rigori.</li>
<li><b>Premio</b>: la vincitrice va direttamente al <b>1° turno della fase nazionale dei playoff di Serie C</b> (il posto che oggi nel gioco diamo alla migliore quarta). Se è già promossa o già qualificata, il posto passa alla finalista; se anche lei lo è, alla 4ª del girone della vincitrice.</li>
<li>Gioca anche la Coppa Italia «grande» l'anno dopo.</li></ul></div>`};
function draw(){let b='';
 if(T==='ci'){b=REG.ci+`<button class="btn" onclick="SIM.ci=simCI();draw()">🎲 Simula una Coppa Italia</button>`;
  if(SIM.ci){const s=SIM.ci;b+=`<div class="v su" style="margin-top:12px">🏆 Vince la Coppa Italia: <b>${esc(s.vince.n)}</b> ${tag(s.vince)}</div><div class="card sub" style="font-size:12px">Teste di serie: ${s.teste.map(x=>esc(x.n)).join(', ')} · Dalla Serie C: ${s.C4.filter(x=>nmL[x.lg]==='C').map(x=>esc(x.n)).join(', ')}</div>`+tab(s.T)}}
 else if(T==='cic'){b=REG.cic+`<button class="btn" onclick="SIM.cic=simCIC();draw()">🎲 Simula una Coppa Italia Serie C</button>`;
  if(SIM.cic){const s=SIM.cic;b+=`<div class="v su" style="margin-top:12px">🏆 Vince la Coppa Italia Serie C: <b>${esc(s.vince.n)}</b> → va ai playoff, fase nazionale</div><div class="card sub" style="font-size:12px">Teste di serie (giocano anche la Coppa Italia grande): ${s.teste.map(x=>esc(x.n)).join(', ')}</div>`+tab(s.T)}}
 else b=`<div class="card"><h3>Nel gioco</h3><ul>
<li>Le partite le crea e le gioca il <b>server</b>, come le altre: diretta, cambi, pause, cronaca, incassi.</li>
<li>Prima stagione: non c'è un «anno prima», quindi la classifica per entrare nei turni si fa con la <b>forza delle rose</b>. Dalla seconda stagione con i piazzamenti veri.</li>
<li>Soldi: biglietti al prezzo delle coppe (in casa, non in finale), premio per ogni vittoria e per ogni turno passato, premio grande a chi vince.</li>
<li>Coppa Italia Serie C: la vincitrice prende il posto nei playoff della C (oggi dato alla migliore quarta).</li>
<li>In Gare › Coppe: tabellone, calendario e premi.</li>
<li>Le <b>date</b> dei turni si decidono insieme al calendario (una partita al giorno), così non si accavallano con il campionato.</li></ul></div>`;
 $(`<div class="top"><div class="t">Coppa Italia e Coppa Italia Serie C</div><div class="sub">Regole vere · prova con le rose vere</div></div>
 <div class="tabs">${[['ci','🏆 Coppa Italia'],['cic','🥉 Coppa Italia Serie C'],['gioco','Nel gioco']].map(([k,n])=>`<button class="${T===k?'on':''}" onclick="T='${k}';draw()">${n}</button>`).join('')}</div>${b}`)}
draw();
