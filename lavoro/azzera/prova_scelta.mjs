// Prova sql/91 sul database ricostruito.  node prova_scelta.mjs
import {PGlite} from '../solo/node_modules/@electric-sql/pglite/dist/index.js';
import fs from 'fs';
const vivo=setInterval(()=>{},1000),QUI=new URL('.',import.meta.url).pathname,R=QUI+'../../sql/';
const db=new PGlite();await db.waitReady;await db.exec(fs.readFileSync(QUI+'../solo/shim.sql','utf8'));
const pulisci=s=>s.replace(/\r/g,'').replace(/create extension[^;]*;/gi,'').replace(/^\s*vacuum[^;]*;/gim,'');
for(const f of fs.readdirSync(R).filter(f=>f.endsWith('.sql')&&!/^(25|89)_/.test(f)).sort((a,b)=>parseInt(a)-parseInt(b)||a.localeCompare(b))){
 let s=pulisci(fs.readFileSync(R+f,'utf8'));if(/^14_/.test(f))s=s.replace(/select public\.lm_crea_coppe\(\(select[^;]*;/,'');
 try{await db.exec(s)}catch(e){console.log('ERR',f,e.message.slice(0,150));try{await db.exec('rollback')}catch{}}}
const q=async(s,p)=>(await db.query(s,p)).rows;
const U='1'.repeat(8)+'-1111-1111-1111-111111111111';
await q('insert into auth.users(id,email) values($1,$2)',[U,'a@x']);await q(`insert into manager(id,nick,paese,approvato,bloccato) values($1,'Luca','it',true,false)`,[U]);
await q(`select set_config('app.uid',$1,false)`,[U]);
const L=(await q('select lm_club_iniziali() j'))[0].j,n={};L.forEach(c=>n[c.paese+' '+c.categoria]=(n[c.paese+' '+c.categoria]||0)+1);console.log(n);
await q(`update club set manager_id=$1 where id=$2`,[U,L.find(c=>c.paese==='it'&&c.girone===1).id]);const L2=(await q('select lm_club_iniziali() j'))[0].j;console.log('totale',L2.length,'prese',L2.filter(c=>c.allenatore).map(c=>c.nome+' '+c.allenatore));fs.writeFileSync('/tmp/scelte.json',JSON.stringify(L2));await q('update club set manager_id=null where manager_id=$1',[U]);
const c=L.find(c=>c.paese==='en');await q('select lm_scegli_iniziale($1)',[c.id]);
console.log(c.nome,(await q(`select m.paese,c.nome,c.paese cp,c.obiettivo->>'testo' ob from manager m join club c on c.manager_id=m.id`))[0]);
clearInterval(vivo);process.exit(0);
