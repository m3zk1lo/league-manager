const $=h=>document.getElementById('app').innerHTML=h;let T='cal';
const ORE=['13:00','18:00','21:30'];
// giorno → [slot13, slot18, slot21]
const D=[];for(let d=1;d<=25;d++)D.push([null,null,null]);
for(let d=1;d<=19;d++){D[d-1][0]={t:'Campionato · giornata '+(2*d-1),c:'#39ff9a'};D[d-1][2]={t:'Campionato · giornata '+(2*d),c:'#39ff9a'}}
const I={1:'Turno preliminare',3:'Trentaduesimi',5:'Sedicesimi',8:'Ottavi',11:'Quarti',14:'Semifinali · andata',16:'Semifinali · ritorno',18:'Finale (campo neutro)'};
const E={2:'Fase a gironi · 1ª',4:'Fase a gironi · 2ª',6:'Fase a gironi · 3ª',7:'Fase a gironi · 4ª',9:'Fase a gironi · 5ª',10:'Fase a gironi · 6ª',12:'Quarti · andata',13:'Quarti · ritorno',15:'Semifinali · andata',17:'Semifinali · ritorno',19:'Finali (campo neutro)'};
const C={2:'Primo turno',4:'Secondo turno',6:'Ottavi',9:'Quarti',12:'Semifinali · andata',13:'Semifinali · ritorno',15:'Finale · andata',17:'Finale · ritorno'};
for(const d in I)D[d-1][1]={t:'🇮🇹 Coppa Italia · '+I[d],c:'#2e9e4f'};
for(const d in E)D[d-1][1]={t:'🇪🇺 Coppe europee · '+E[d],c:'#3d8bff',x:C[d]?'🥉 Coppa Italia Serie C · '+C[d]:''};
D[19]=[{t:'⚔️ Playoff B (preliminare) · Playoff C (gironi, 1° turno) · Spareggi A',c:'#f5c518'},{t:'⚔️ Playout B (andata) · Playoff C (gironi, 2° turno)',c:'#ff9f43'},{t:'⚔️ Playout B (ritorno)',c:'#ff9f43'}];
D[20]=[{t:'⚔️ Playoff B (semifinali, andata) · Playoff C (nazionale 1, andata)',c:'#f5c518'},{t:'⚔️ Playoff B (semifinali, ritorno) · Playoff C (nazionale 1, ritorno)',c:'#f5c518'},{t:'⚔️ Playoff C (nazionale 2, andata)',c:'#f5c518'}];
D[21]=[{t:'⚔️ Playoff B (finale, andata) · Playoff C (nazionale 2, ritorno)',c:'#f5c518'},{t:'⚔️ Playoff C (Final Four, semifinali andata)',c:'#f5c518'},{t:'⚔️ Playoff B (finale, ritorno) · Playoff C (semifinali, ritorno)',c:'#f5c518'}];
D[22]=[{t:'⚔️ Playoff C (finale, andata)',c:'#f5c518'},null,{t:'⚔️ Playoff C (finale, ritorno)',c:'#f5c518'}];
D[23]=[{t:'🏁 Fine stagione di notte: promozioni, retrocessioni, ritiri, contratti, giovani',c:'#8aa0c2'},null,null];
D[24]=[{t:'🏖️ Pausa: mercato aperto (pre-stagione), poi riparte la stagione nuova',c:'#8aa0c2'},null,null];
const giorno=d=>{const x=new Date(2027,0,4+d);return x.toLocaleDateString('it-IT',{weekday:'short',day:'numeric',month:'short'})};
function cal(){return `<div class="card sub" style="font-size:12.5px">Tre orari al giorno uguali per tutti: <b style="color:#fff">13:00</b> e <b style="color:#fff">21:30</b> campionato, <b style="color:#fff">18:00</b> coppe. Le coppe nazionali e quelle europee non sono mai nello stesso giorno, così nessuna squadra gioca due coppe insieme. Tutta la stagione dura <b style="color:#fff">24 giorni</b>, poi 2 giorni di pausa.</div>
<div class="leg"><span style="background:#39ff9a22">Campionato</span><span style="background:#2e9e4f33">Coppa Italia</span><span style="background:#3d8bff33">Europa + Coppa Italia C</span><span style="background:#f5c51833">Playoff / playout</span></div>`+
D.map((s,i)=>`<div class="card" style="padding:8px 12px"><b style="font:600 13px Oswald;text-transform:uppercase">Giorno ${i+1}</b> <span class="sub" style="font-size:11.5px">· es. ${giorno(i)}</span>${s.map((x,k)=>x?`<div style="display:flex;gap:8px;align-items:flex-start;margin-top:5px;font-size:12.5px"><span style="flex:none;width:42px;color:#8aa0c2">${ORE[k]}</span><span style="border-left:3px solid ${x.c};padding-left:7px">${x.t}${x.x?'<br>'+x.x:''}</span></div>`:'').join('')}</div>`).join('')}
function eu(){return `<div class="card"><h3>Coppe europee</h3><ul>
<li>Tre coppe: <b>Champions League</b>, <b>Europa League</b>, <b>Conference League</b>.</li>
<li>Nella realtà sono 36 squadre per coppa da più di 50 paesi. Noi avremo 5 paesi (Italia, Inghilterra, Germania, Spagna, Francia), quindi propongo <b>16 squadre per coppa</b>.</li>
<li><b>Fase a gironi</b>: 4 gironi da 4, andata e ritorno (6 partite). Passano le prime 2.</li>
<li><b>Quarti</b> e <b>semifinali</b> andata e ritorno, <b>finale</b> secca in campo neutro con supplementari e rigori.</li>
<li>Al massimo 11 partite per squadra, tutte alle 18:00.</li></ul></div>
<div class="card"><h3>Chi si qualifica (stagione dopo)</h3><table><tr><th></th><th>Paese</th><th>Champions</th><th>Europa</th><th>Conference</th></tr>
<tr><td>🇮🇹</td><td>Italia</td><td>1ª-4ª</td><td>5ª + Coppa Italia</td><td>6ª</td></tr>
<tr><td>🏴</td><td>Inghilterra</td><td>1ª-4ª</td><td>5ª + FA Cup</td><td>6ª</td></tr>
<tr><td>🇪🇸</td><td>Spagna</td><td>1ª-3ª</td><td>4ª-5ª</td><td>6ª-7ª</td></tr>
<tr><td>🇩🇪</td><td>Germania</td><td>1ª-3ª</td><td>4ª-5ª</td><td>6ª-7ª</td></tr>
<tr><td>🇫🇷</td><td>Francia</td><td>1ª-2ª</td><td>3ª-4ª</td><td>5ª-7ª</td></tr></table>
<div class="sub" style="font-size:12px;margin-top:6px">Se la vincitrice della coppa nazionale è già qualificata, il posto passa alla classifica. Prima stagione: si va per forza della rosa.</div></div>
<div class="note">⚠️ Le coppe europee si possono giocare solo quando ci sono anche gli altri paesi. Finché c'è solo l'Italia, quelle giornate delle 18:00 restano libere (o le usiamo per la Coppa Italia Serie C).</div>`}
function fia(){return `<div class="card"><h3>Più partite al giorno: cosa cambia</h3><ul>
<li>Una squadra di Serie A con coppa e Europa gioca fino a <b>3 partite in un giorno</b> (13:00, 18:00, 21:30).</li>
<li>Ogni partita toglie circa il 20% di fiato; tra una partita e l'altra il fiato torna del 4% all'ora (di più con i Fisioterapisti): conviene <b>far girare la rosa</b>, come nella realtà.</li>
<li>Il prepartita si può salvare prima, così vale anche se non sei collegato; il vice fa i cambi da solo.</li>
<li>Squalifiche e infortuni contano in giorni: con più partite al giorno saltano più partite (da decidere se contarli in partite).</li>
<li>Il mercato segue le giornate: estivo giornate 1-3, invernale giornate 18-20 (con 38 giornate).</li></ul></div>`}
function draw(){$(`<div class="top"><div class="t">Calendario della stagione</div><div class="sub">Tutto in meno di un mese · proposta</div></div>
<div class="tabs">${[['cal','📅 Giorno per giorno'],['eu','🇪🇺 Coppe europee'],['fia','🔋 Fiato e regole']].map(([k,n])=>`<button class="${T===k?'on':''}" onclick="T='${k}';draw()">${n}</button>`).join('')}</div>${T==='cal'?cal():T==='eu'?eu():fia()}`)}
draw();
