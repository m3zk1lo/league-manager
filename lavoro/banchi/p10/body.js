// ===== Banco: contratti, ritiri, giovanili =====
const NO=['Dario','Elio','Mirko','Tiziano','Sandro','Ivo','Nevio','Leandro','Ottavio','Ruben','Silvano','Ermes','Brando','Teo','Aldo','Cesco','Gino','Nico','Pietro','Raoul'],CO=['Marvelli','Torsani','Brenca','Galdino','Ferulli','Castrovi','Penzo','Lombrisi','Avanzi','Morleo','Quaranti','Selvetti','Dorati','Fiorese','Rizzaldo','Tessaro','Vianelli','Corradi','Sbarra','Lucchin'];
const RUOLI=['POR','DC','DC','TD','TS','CDC','CC','CC','COC','ED','ES','AD','AS','ATT','ATT'];
const GRP=r=>r==='POR'?'POR':['DC','TD','TS'].includes(r)?'DIF':['CDC','CC','COC','ED','ES'].includes(r)?'CEN':'ATT';
const GC={POR:'#4fb3ff',DIF:'#00c46a',CEN:'#f5c518',ATT:'#ff6b6b'};
const rb=r=>`<span class="rl" style="background:${GC[GRP(r)]}">${r}</span>`;
const STAG=1; // stagione in corso
const stip=g=>Math.round(Math.exp((g-30)*0.09)*60/10)*10;
const stelle=g=>Math.max(.5,Math.round(((g-25)/13)*2)/2);
function starsSVG(v,w=12){let h='';for(let i=1;i<=5;i++){const f=v>=i?1:v>=i-.5?.5:0,id='s'+(_b++);h+=`<svg width="${w}" height="${w}" viewBox="0 0 24 24" style="flex:none"><defs><linearGradient id="${id}"><stop offset="${f*100}%" stop-color="#f5c518"/><stop offset="${f*100}%" stop-color="#3a3a3a"/></linearGradient></defs><path d="M12 2l3 6.6 7.2.8-5.4 4.9 1.5 7.1L12 17.8 5.7 21.4l1.5-7.1L1.8 9.4 9 8.6z" fill="url(#${id})"/></svg>`}return `<span style="display:inline-flex;gap:1px;vertical-align:-2px">${h}</span>`}
let pid=0;const mk=(o={})=>{const g=o.g??ri(32,46),ro=o.ro??pk(RUOLI);return Object.assign({id:++pid,nm:pk(NO)+' '+pk(CO),ro,g,eta:ri(19,33),fino:STAG+ri(0,3),st:stip(g)},o)};
const ROSA=[mk({eta:36,fino:1,g:44}),mk({eta:35,fino:2,g:40}),mk({eta:37,fino:1,g:38,ro:'POR'}),mk({fino:1}),mk({fino:1}),mk({fino:1,eta:24,g:47}),...Array.from({length:14},()=>mk({fino:STAG+ri(1,3)}))];
ROSA.forEach(p=>p.st=stip(p.g));
const S={tab:'con',cash:500000,tal:30,giov:3,log:[],kid:null,next:Date.now()+(2*86400+5*3600)*1000,taken:0};
// ritiro: probabilità a fine stagione
const pRit=e=>e<34?0:e===34?0.1:e===35?0.25:e===36?0.45:e===37?0.7:0.9;
// richiesta di rinnovo: stipendio più alto a seconda di età e durata
function richiesta(p,anni){const base=p.st*(1.10+Math.max(0,p.g-40)*0.01);const f=p.eta>=31?(1+anni*0.05):(1+(4-anni)*0.03);return Math.round(base*f/10)*10}
function maxAnni(p){return p.eta>=34?1:p.eta>=32?2:4}
function stTxt(v){return String(v).replace('.5','½').replace(/^0½$/,'½')}
// giovanili: il ragazzo della settimana
function nuovoKid(){const lv=S.giov,g=Math.round(26+lv*2.6+ri(-3,4)),pot=Math.min(95,g+ri(14,22)+lv*2);S.kid={id:++pid,nm:pk(NO)+' '+pk(CO),ro:pk(RUOLI),eta:ri(16,18),g,pot,st:Math.round(stip(g)*0.5/10)*10,fino:STAG+3}}
nuovoKid();
// ===== disegno =====
function topBar(){return `<div class="cb"><span class="cu">${coin(20)} ${S.tal} <b>+</b></span><span class="cu">${CI.fit(20)} 3</span><span class="cu">${CI.mor(20)} 3</span><span class="cu">${CI.inj(20)} 1</span><span class="cu">${CI.cash(20)} ${eur(S.cash)}</span></div>`}
function navBar(){return `<div class="nav">${[['home','Home'],['sq','Squadra'],['auc','Aste'],['cup','Gare'],['lg','Leghe']].map(n=>`<div class="${n[0]==='sq'?'on':''}">${ic(n[0])}${n[1]}</div>`).join('')}</div>`}
function badgeC(p){const r=p.fino-STAG;if(p.ritiro)return '<span style="color:#9a9a9a;font-size:11px">si ritira a fine stagione</span>';if(r<=0)return '<span style="background:#c0392b;border-radius:6px;padding:1px 6px;font-size:11px;font-weight:700">SCADE QUEST\'ANNO</span>';if(r===1)return '<span style="color:#f5c518;font-size:11px">scade la prossima</span>';return `<span class="sub" style="font-size:11px">fino alla stagione ${p.fino}</span>`}
function pageCon(){const L=[...ROSA].sort((a,b)=>a.fino-b.fino||b.g-a.g);const sc=L.filter(p=>p.fino<=STAG&&!p.ritiro).length;
 return `<div class="card" style="font-size:13px"><b>Contratti</b><div class="sub" style="margin-top:4px">Chi ha il contratto che scade in questa stagione se ne va gratis a fine stagione, se non lo rinnovi prima. Per rinnovare chiede uno stipendio più alto.</div></div>
 ${sc?`<div class="card" style="border:1.5px solid #c0392b;font-size:13px">⚠️ <b>${sc} contratti scadono quest'anno.</b> Il gioco te lo ricorda in Home negli ultimi 5 giorni della stagione.</div>`:''}
 <div class="card" style="padding:2px 12px">${L.map(p=>`<div class="row" style="cursor:pointer" onclick="apriRin(${p.id})"><span style="display:flex;gap:8px;align-items:center">${rb(p.ro)}<span><b style="font-size:14px">${p.nm}</b><br>${starsSVG(stelle(p.g))} <small class="sub">${p.eta} a. · GEN ${p.g} · ${eur(p.st)}/giornata</small><br>${badgeC(p)}</span></span><span class="sub">›</span></div>`).join('')}</div>`}
function pageRit(){const L=ROSA.filter(p=>p.eta>=34).sort((a,b)=>b.eta-a.eta);
 return `<div class="card" style="font-size:13px"><b>Ritiri</b><div class="sub" style="margin-top:4px">Dai 34 anni un giocatore può ritirarsi a fine stagione. Più è vecchio, più è probabile. Lo decide il server a inizio dell'ultima giornata e te lo dice subito, così hai tempo per cercare un sostituto alle aste.</div></div>
 <div class="card" style="padding:2px 12px">${[['34 anni','10%'],['35 anni','25%'],['36 anni','45%'],['37 anni','70%'],['38 e più','90%']].map(([a,b])=>`<div class="row" style="font-size:13px"><span>${a}</span><b>${b}</b></div>`).join('')}</div>
 <div class="sub" style="font-weight:600;margin:10px 0 6px">I TUOI GIOCATORI DA 34 ANNI IN SU</div>
 <div class="card" style="padding:2px 12px">${L.map(p=>`<div class="row"><span style="display:flex;gap:8px;align-items:center">${rb(p.ro)}<span><b>${p.nm}</b><br><small class="sub">${p.eta} anni · GEN ${p.g}</small></span></span>${p.ritiro?'<span style="color:#ff8a8a;font-size:12px;font-weight:700">🧓 si ritira</span>':`<span class="sub" style="font-size:12px">${Math.round(pRit(p.eta)*100)}% di ritiro</span>`}</div>`).join('')||'<div class="sub" style="padding:12px">Nessuno.</div>'}</div>
 <button class="btn g" onclick="decidiRitiri()">Prova: decidi i ritiri come farà il server</button>
 <div class="sub" style="font-size:12px">Chi si ritira non si può più rinnovare né vendere all'asta per tanto: gioca fino all'ultima partita e poi esce dalla rosa.</div>`}
function pageGio(){const k=S.kid,ms=S.next-Date.now(),d=Math.floor(ms/86400e3),h=Math.floor(ms%86400e3/3600e3);const posti=ROSA.length+S.taken;
 return `<div class="card" style="font-size:13px"><b>Giovanili · livello ${S.giov}</b><div class="sub" style="margin-top:4px">Ogni lunedì arriva il «ragazzo della settimana» (16-18 anni). Più alto è il livello delle Giovanili, più è bravo oggi e più può crescere. Lo prendi gratis se hai un posto in rosa (massimo 25); se non lo prendi entro la settimana, va via.</div>
 <div style="display:flex;align-items:center;gap:8px;margin-top:10px"><span class="sub" style="font-size:12px">Prova un livello:</span><input type="range" min="1" max="10" value="${S.giov}" oninput="S.giov=+this.value;nuovoKid();render()" style="flex:1;accent-color:#00985f"><b>${S.giov}</b></div></div>
 ${k?`<div class="card" style="border:1.5px solid #00985f"><div style="display:flex;justify-content:space-between;align-items:center"><span class="sub" style="font-size:12px">🌱 RAGAZZO DELLA SETTIMANA</span><span class="sub" style="font-size:12px">va via tra ${d} g ${h} h</span></div>
  <div style="display:flex;gap:12px;align-items:center;margin-top:8px"><div style="width:56px;height:56px;border-radius:14px;background:#262626;display:grid;place-items:center;font-size:22px;font-weight:800">${k.g}</div><div style="flex:1"><b style="font-size:17px">${k.nm}</b><div>${rb(k.ro)} <span class="sub">${k.eta} anni · ${stTxt(stelle(k.g))} stelle</span></div><div style="margin-top:3px">${starsSVG(stelle(k.g),14)}</div></div></div>
  <div style="display:grid;grid-template-columns:1fr 1fr 1fr;gap:6px;margin-top:10px;text-align:center"><div class="card" style="margin:0;background:#262626;padding:8px"><div class="sub" style="font-size:11px">Oggi</div><b>GEN ${k.g}</b></div><div class="card" style="margin:0;background:#262626;padding:8px"><div class="sub" style="font-size:11px">Può arrivare a</div><b style="color:#00c46a">GEN ${k.pot-4}-${k.pot}</b></div><div class="card" style="margin:0;background:#262626;padding:8px"><div class="sub" style="font-size:11px">Stipendio</div><b>${eur(k.st)}</b></div></div>
  <div class="sub" style="font-size:12px;margin-top:8px">Contratto di 3 stagioni. Cresce più in fretta degli altri quando lo alleni (fino a 21 anni ogni punto vale doppio).</div>
  <button class="btn" onclick="prendi()" ${posti>=25?'disabled style="opacity:.5"':''}>${posti>=25?'Rosa piena (25)':'Prendilo in rosa · gratis'}</button><button class="btn g" onclick="S.kid=null;toast('Lasciato andare: il prossimo arriva lunedì');render()">Lascialo andare</button></div>`
 :`<div class="card sub" style="text-align:center;font-size:13px">Il prossimo ragazzo arriva lunedì.<br><span style="text-decoration:underline;cursor:pointer" onclick="nuovoKid();render()">(prova: fallo arrivare ora)</span></div>`}
 ${S.log.length?`<div class="card">${S.log.map(l=>`<div class="row" style="font-size:13px">${l}</div>`).join('')}</div>`:''}`}
function render(){_b=0;const T=[['con','Contratti'],['rit','Ritiri'],['gio','Giovanili']];
 morph(document.getElementById('app'),topBar()+`<div class="pg"><div class="hd"><h1>Squadra</h1></div><div class="tabs">${T.map(t=>`<button class="${S.tab===t[0]?'on':''}" onclick="S.tab='${t[0]}';render()">${t[1]}</button>`).join('')}</div>${S.tab==='con'?pageCon():S.tab==='rit'?pageRit():pageGio()}<div class="sub" style="text-align:center;margin:10px 0;font-size:12px">Banco di prova: dati finti, niente viene salvato. Nel gioco queste schede si aggiungono a Rosa, Allenamento e Individuale.</div></div>`+navBar())}
// ===== azioni =====
let RIN=null;
function apriRin(id){const p=ROSA.find(x=>x.id===id);if(p.ritiro)return toast('Si ritira a fine stagione: non si può rinnovare');RIN={p,anni:Math.min(2,maxAnni(p))};drawRin();document.getElementById('ov').style.display='flex'}
function drawRin(){const {p,anni}=RIN,ma=maxAnni(p),req=richiesta(p,anni);
 document.getElementById('sh').innerHTML=`<div style="display:flex;justify-content:space-between"><div><div class="sub">Rinnova il contratto</div><b style="font-size:17px">${p.nm}</b><div>${rb(p.ro)} <span class="sub">${p.eta} anni · GEN ${p.g}</span></div></div><span style="font-size:22px;color:#9a9a9a;cursor:pointer" onclick="closeSh()">✕</span></div>
 <div class="card" style="background:#262626;margin-top:12px"><div class="row"><span class="sub">Contratto attuale</span><b>fino alla stagione ${p.fino}</b></div><div class="row"><span class="sub">Stipendio attuale</span><b>${eur(p.st)} a giornata</b></div></div>
 <div class="sub" style="margin:8px 0 6px">Per quante stagioni in più? ${p.eta>=32?`<span style="font-size:11px">(a ${p.eta} anni firma al massimo per ${ma})</span>`:''}</div>
 <div class="seg">${[1,2,3,4].map(a=>`<button class="${anni===a?'on':''}" ${a>ma?'disabled style="opacity:.35"':''} onclick="RIN.anni=${a};drawRin()">${a}</button>`).join('')}</div>
 <div class="card" style="background:#262626;margin-top:10px"><div class="row"><span class="sub">Chiede</span><b style="font-size:18px;color:#f5c518">${eur(req)} a giornata</b></div><div class="row"><span class="sub">Nuovo contratto</span><b>fino alla stagione ${p.fino+anni}</b></div><div class="sub" style="font-size:12px;margin-top:4px">+${eur(req-p.st)} a giornata rispetto a ora · ${p.eta>=31?'i più vecchi vogliono di più per firmare a lungo':'i giovani chiedono un po\' di più se firmano per poco'}</div></div>
 <button class="btn" onclick="firma()">Firma · ${eur(req)} a giornata</button><button class="btn g" onclick="closeSh()">Non ora</button>
 <div class="sub" style="font-size:12px">Si rinnova in qualsiasi momento. Se il contratto finisce e non hai rinnovato, il giocatore va via gratis e torna tra i liberi delle aste.</div>`}
function firma(){const {p,anni}=RIN;p.st=richiesta(p,anni);p.fino+=anni;closeSh();toast(`✍️ ${p.nm} ha firmato fino alla stagione ${p.fino}`);render()}
function closeSh(){document.getElementById('ov').style.display='none'}
function decidiRitiri(){let n=0;ROSA.forEach(p=>{if(p.eta>=34&&!p.ritiro&&R()<pRit(p.eta)){p.ritiro=true;n++}});toast(n?`🧓 ${n} giocatori si ritireranno a fine stagione`:'Nessuno si ritira quest\'anno');render()}
function prendi(){const k=S.kid;ROSA.push(k);S.log.unshift(`✅ ${k.nm} è in rosa (contratto fino alla stagione ${k.fino})`);S.kid=null;toast('Benvenuto in prima squadra, '+k.nm.split(' ')[0]+'!');render()}
