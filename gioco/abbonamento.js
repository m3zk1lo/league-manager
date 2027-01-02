// Prova gratuita, abbonamento e salvataggio della carriera da solo sul server (sql/84).
// Se sql/84 non è stato eseguito, o è spento, il gioco resta com'era.
(()=>{
let A=null,uid=null,me=null,timer=null,occupato=false,fresco=false;
const K='lm_abb',SRV='lm_solo_server';   // ultimo stato visto; data dell'ultimo salvataggio di questo telefono
const leggiK=k=>{try{return localStorage.getItem(k)}catch(e){return null}};
const scriviK=(k,v)=>{try{v==null?localStorage.removeItem(k):localStorage.setItem(k,v)}catch(e){}};
const data=d=>new Date(d).toLocaleDateString('it-IT',{day:'2-digit',month:'2-digit',year:'numeric'});
function manca(d){const h=Math.max(0,Math.floor((new Date(d)-Date.now())/36e5)),g=Math.floor(h/24),o=h%24;
 if(!h)return 'meno di un\'ora';return [g?(g===1?'1 giorno':g+' giorni'):'',o?(o===1?'1 ora':o+' ore'):''].filter(Boolean).join(' e ')}
async function leggi(client){
 const r=await client.rpc('lm_mio_abbonamento');
 fresco=!r.error;
 if(!r.error){A=r.data;scriviK(K,JSON.stringify(A))}
 else{try{A=JSON.parse(leggiK(K))}catch(e){A=null}}
 return A}
const acceso=()=>!!(A&&A.attivo);
const senzaDiritto=()=>acceso()&&!A.online;
const bloccata=()=>acceso()&&A.offline==='bloccata';
const come=()=>sheet(`<b style="font-size:17px">Come continuare il campionato</b><div class="sub" style="margin:6px 0 12px;white-space:pre-wrap">${esc(A&&A.come_pago?'Per continuare il campionato contatta:\n'+A.come_pago:'Per continuare il campionato contatta Luca.')}</div><button class="btn" onclick="ricarica()">Ho pagato: controlla</button><button class="btn g" onclick="closeSh()">Chiudi</button>`);
const tasto='<button class="btn" onclick="ABB.come()">Come continuare il campionato</button>';
const ban=(c,t,x)=>`<div class="card" style="border:1.5px solid ${c}"><b>${t}</b><div class="sub" style="font-size:13px;margin:4px 0 8px">${x}</div>`;
function banner(){
 if(!acceso())return '';
 if(!A.coperto&&A.online_scade)return ban('#ffd166','⏳ Hai 3 giorni per pagare',`Restano ${manca(A.online_scade)}. Poi la tua squadra passa al computer. Rosa e soldi restano com'erano.`)+tasto+'</div>';
 if(A.pagato_fino&&new Date(A.pagato_fino)>Date.now())return `<div class="sub" style="font-size:12px;margin-bottom:8px">✅ Abbonamento attivo fino al ${data(A.pagato_fino)}</div>`;
 if(A.coperto)return ban('#1d3359','🎁 Stagione gratis','Giochi online e offline senza pagare. Dalla prossima: 10 € all\'anno.')+'</div>';
 return ''}
function paginaFuori(){$(`<div class="pg"><div class="hd"><div><h1>La Scalata</h1></div></div>${ban('#ff7b7b','La tua squadra è passata al computer','Sono finiti i 3 giorni. Con l\'abbonamento puoi riprendere il tuo club, se è ancora libero, o sceglierne un altro.')}${tasto}</div>
 <button class="btn g" onclick="passaA('solo')">👤 Gioca offline</button><button class="btn g" onclick="esci()">Esci</button></div>`)}
// chi ha pagato tardi: in cima ai club liberi c'è il suo vecchio club
const riprendiCarta=()=>acceso()&&A.coperto&&A.vecchio_club_libero?`<div class="card" style="border:1.5px solid #39ff9a"><b>Il tuo vecchio club è ancora libero</b><button class="btn" onclick="ABB.riprendiClub()">Riprendi il mio club</button></div>`:'';
async function riprendiClub(){const{error}=await sb.rpc('lm_riprendi_club');if(error)return toast(errMsg(error),1);toast('Bentornato!');ricarica()}

// ---------- carriera da solo ----------
function paginaBloccata(){clearInterval(timer);$(`<div class="pg"><div class="hd"><div><h1>La Scalata</h1></div></div>${ban('#ff7b7b','🔒 Stagione gratis finita',`La tua carriera offline è ferma. ${A.offline_cancella_il?'Restano '+manca(A.offline_cancella_il)+': poi si cancella.':''}`)}${tasto}</div>
 <button class="btn g" onclick="ricominciaSolo()">Ricomincia da zero</button><button class="btn g" onclick="passaA('online')">🌍 Torna al gioco online</button></div>`)}
// prima di aprire la carriera: può giocare? c'è un salvataggio più nuovo sul server? Falso = non aprire
async function primaDiAprire(chi,dici){
 me=chi;uid=chi.id;
 const{data:{session}}=await sbOnline.auth.getSession();
 if(!session||session.user.id!==uid){try{A=JSON.parse(leggiK(K))}catch(e){A=null}}else await leggi(sbOnline);
 if(!A)return true;
 if(bloccata()){paginaBloccata();return false}
 if(!session)return true;
 const r=await sbOnline.from('carriere_salvate').select('salvata_il').eq('manager_id',uid).maybeSingle();
 if(r.error)return true;
 const mio=leggiK(SRV);
 if(!r.data){ // cancellata (10 giorni passati, o ricominciata da un altro telefono): solo se il server lo dice chiaro
  if(mio&&fresco&&A.offline==='vuota'){await SOLO.cancella();scriviK(SRV,null)}else if(SOLO.pronto())SOLO.segna(true);
  return true}
 if(r.data.salvata_il!==mio||!SOLO.pronto()){
  dici('Scarico la tua carriera…');
  const f=await sbOnline.storage.from('salvataggi').download(uid+'/carriera.gz');
  if(f.error){if(SOLO.pronto()||/not.?found|non trovato/i.test(f.error.message))return true;throw new Error('Non riesco a scaricare la tua carriera: riprova con la rete accesa')}
  await SOLO.riprendi(me,f.data,dici);scriviK(SRV,r.data.salvata_il)}
 return true}
async function salva(){
 if(!A||!SOLOON||occupato||!SOLO.cambiato())return;
 if(!S.club&&!(await SOLO.sql('select 1 from public.club where manager_id=$1',[uid])).rows.length)return;
 occupato=true;SOLO.segna(false);
 try{
  const{file,stagione}=await SOLO.esporta();
  let r=await sbOnline.rpc('lm_carriera_salva',{p_stagione:stagione,p_bytes:file.size});if(r.error)throw r.error;
  // la data si segna subito: se il caricamento si interrompe, questo telefono tiene la sua carriera (più nuova del file)
  r=await sbOnline.from('carriere_salvate').select('salvata_il').eq('manager_id',uid).maybeSingle();if(r.data)scriviK(SRV,r.data.salvata_il);
  r=await sbOnline.storage.from('salvataggi').upload(uid+'/carriera.gz',file,{upsert:true,contentType:'application/gzip'});if(r.error)throw r.error;
 }catch(e){console.warn('salvataggio',e);SOLO.segna(true)}
 await leggi(sbOnline);occupato=false}
function avvia(){clearInterval(timer);timer=setInterval(()=>{if(!document.hidden)salva().then(()=>{if(bloccata())paginaBloccata()})},45000)}
document.addEventListener('visibilitychange',()=>{if(document.hidden)salva()});
async function ricomincia(){
 if(A){const r=await sbOnline.rpc('lm_carriera_ricomincia');if(r.error)return toast(errMsg(r.error),1)}
 scriviK(SRV,null);scriviK(K,null);await SOLO.cancella();ricarica()}

// ---------- pannello admin ----------
let L=null,err='';
async function adCarica(){err='';L=null;await leggi(sb);
 const r=await sb.rpc('lm_admin_abbonati');if(r.error){err=errMsg(r.error);return}L=r.data}
function adPagina(){
 if(!L)return `<div class="card sub">Gli abbonamenti non sono ancora attivi sul server (file 84).<br>${esc(err)}</div>`;
 const g=((S.g||{}).imp||{}).abbonamenti||{},on=acceso();
 const tag=u=>{if(u.pagato_fino&&new Date(u.pagato_fino)>Date.now())return['#39ff9a','Pagato fino al '+data(u.pagato_fino)];
  if(u.coperto)return['#39ff9a','Gratis'];if(u.online)return['#ffd166',u.scaduto_dal?'Restano '+manca(+new Date(u.scaduto_dal)+3*864e5):'Restano 3 giorni'];return['#ff7b7b',u.club?'In scadenza':'Squadra al computer']};
 let h=`<div class="card"><b>${on?'Accesi':'Spenti'}</b><div class="sub" style="font-size:12.5px;margin:4px 0 8px">${on?(g.gratis_fino?'Gratis fino alla fine della Stagione '+g.gratis_fino:''):'È tutto gratis per tutti'}</div><button class="btn${on?' g':''}" onclick="ABB.adAccendi(${!on})">${on?'Spegni':'Accendi'}</button></div>`;
 h+=`<div class="card"><b>Come continuare il campionato</b><div class="sub" style="font-size:12px;margin:4px 0 8px">Scrivi qui il tuo numero. I giocatori leggono «Per continuare il campionato contatta:» e sotto il numero. Lo vedono solo gli iscritti.</div><textarea id="abbcome" data-keep="abbcome" rows="4" maxlength="500" placeholder="Il tuo numero" style="width:100%;box-sizing:border-box;background:#142849;border:1px solid #24406b;color:#fff;border-radius:10px;padding:10px;font:500 14px Inter,sans-serif">${esc((A&&A.come_pago)||'')}</textarea><button class="btn" onclick="ABB.adCome()">Salva il numero</button></div>`;
 if(!on)return h;
 return h+'<div class="card">'+L.map((u,i)=>{const[c,t]=tag(u),p=u.pagato_fino&&new Date(u.pagato_fino)>Date.now();
  return `<div class="row" style="align-items:center"><span><b>${esc(u.nick)}</b><div class="sub" style="font-size:12px">${esc(u.club||'senza squadra')}</div><span style="font-size:12px;color:${c}">${t}</span></span><button class="btn s${p?' g':''}" onclick="ABB.adPaga(${i},${!p})">${p?'Annulla':'Ha pagato'}</button></div>`}).join('')+'</div>'}
async function adCome(){const r=await sb.rpc('lm_admin_come_pago',{p_testo:document.getElementById('abbcome').value});if(r.error)return toast(errMsg(r.error),1);toast('Salvato');admin('abb')}
async function adAccendi(on){if(!confirm(on?'Accendi gli abbonamenti? La stagione di adesso resta gratis per tutti.':'Spegni gli abbonamenti? Torna tutto gratis.'))return;
 const r=await sb.rpc('lm_admin_abbonamenti',{p_on:on});if(r.error)return toast(errMsg(r.error),1);await caricaStato();admin('abb')}
async function adPaga(i,si){const u=L[i];if(!confirm(si?`Segni che ${u.nick} ha pagato 10 €?`:`Togli il pagamento di ${u.nick}?`))return;
 const r=await sb.rpc('lm_admin_ha_pagato',{p_mgr:u.manager,p_pagato:si});if(r.error)return toast(errMsg(r.error),1);toast('Fatto');admin('abb')}
window.ABB={leggi,acceso,senzaDiritto,bloccata,banner,come,paginaFuori,paginaBloccata,riprendiCarta,riprendiClub,primaDiAprire,salva,avvia,ricomincia,adCarica,adPagina,adAccendi,adPaga,adCome};
})();
