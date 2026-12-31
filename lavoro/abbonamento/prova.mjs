// Prova: carriera su un «telefono», salvataggio, ripresa su un motore nuovo, confronto e si continua a giocare.
// Uso: node prova.mjs   (serve ../solo/node_modules)
import {PGlite} from '../solo/node_modules/@electric-sql/pglite/dist/index.js';
import fs from 'fs';import zlib from 'zlib';import {esporta,ripristina} from './salvataggio.js';
const vivo=setInterval(()=>{},1000),QUI=new URL('.',import.meta.url).pathname,R=QUI+'../../sql/',S=QUI+'../solo/',G=QUI+'../../gioco/solo/';
const q=async(db,s,p)=>(await db.query(s,p)).rows;
// il «server»: tutti i file sql, per avere il mondo da copiare
const server=new PGlite();await server.waitReady;await server.exec(fs.readFileSync(S+'shim.sql','utf8'));
const files=fs.readdirSync(R).filter(f=>f.endsWith('.sql')&&!/^(25_|82_|83_|84_)/.test(f)).sort((a,b)=>parseInt(a)-parseInt(b)||a.localeCompare(b));
for(const f of files){let s=fs.readFileSync(R+f,'utf8').replace(/\r/g,'').replace(/create extension[^;]*;/gi,'').replace(/^\s*vacuum[^;]*;/gim,'');
 if(/^14_/.test(f))s=s.replace(/select public\.lm_crea_coppe\(\(select[^;]*;/,'');
 try{await server.exec(s)}catch(e){console.log('ERR',f,e.message.slice(0,120));try{await server.exec('rollback')}catch{}}}
const motore=async()=>{const db=new PGlite({loadDataDir:new Blob([fs.readFileSync(G+'motore.tar.gz')])});await db.waitReady;return db};

// telefono 1: come fa solo.js la prima volta
const uid='11111111-1111-1111-1111-111111111111';
const A=await motore();await A.query(`select set_config('app.uid',$1,false)`,[uid]);
await A.exec('set session_replication_role = replica');
for(const[t,k]of[['nazioni','code'],['paesi','code'],['categorie','id'],['gironi','id'],['club','id'],['giocatori','id']]){
 const L=(await q(server,`select coalesce(json_agg(x order by ${k}),'[]') j from public.${t} x`))[0].j;
 const mie=(await q(A,`select column_name n from information_schema.columns where table_schema='public' and table_name=$1`,[t])).map(r=>r.n);
 const col=mie.filter(c=>c in L[0]).map(c=>'"'+c+'"').join(',');
 await A.query(`insert into public.${t} (${col}) select ${col} from json_populate_recordset(null::public.${t}, $1::json) on conflict do nothing`,[JSON.stringify(L)])}
await A.exec('set session_replication_role = origin');
for(const t of['categorie','gironi','club','giocatori'])await A.query(`select setval(pg_get_serial_sequence('public.${t}','id'), coalesce((select max(id) from public.${t}),1))`);
await A.exec('select public.solo_reset()');await A.exec(fs.readFileSync(G+'europee.sql','utf8'));
await A.query('insert into auth.users(id,email) values($1,$2) on conflict do nothing',[uid,'solo@solo']);
await A.exec('set session_replication_role = replica');
await A.query(`insert into public.manager(id,nick,paese,approvato,bloccato) values($1,'Solo','it',true,false)`,[uid]);
await A.exec('set session_replication_role = origin');
const c=(await q(A,"select c.id from club c join gironi g on g.id=c.girone_id join categorie k on k.id=g.categoria_id where k.paese='it' and k.livello=3 order by c.id limit 1"))[0].id;
await A.query('select solo_scegli($1)',[c]);

async function gioca(db,passi){let mie=0,i=0;
 for(;i<passi;i++){const r=(await q(db,'select solo_avanti() j'))[0].j;
  if(r.fine_stagione)return{fine:true,i,mie};
  if(r.partita){await db.exec(`update partite set inizio=now()-interval '30 minutes', fine=now()-interval '1 minute' where id=${r.partita}; select lm_tick();`);mie++}}
 return{fine:false,i,mie}}
const foto=async db=>{const s=await esporta(db);return{s,t:Object.fromEntries(Object.entries(s.tabelle).map(([k,v])=>[k,JSON.stringify(JSON.parse(v).map(r=>JSON.stringify(r)).sort())]))}};
async function riprendi(da,nome){
 const F=await foto(da),file=zlib.gzipSync(JSON.stringify(F.s));
 const B=await motore();await B.query(`select set_config('app.uid',$1,false)`,[uid]);
 const t0=Date.now();await ripristina(B,JSON.parse(zlib.gunzipSync(file)));const ms=Date.now()-t0;
 const G2=await foto(B),nomi=new Set([...Object.keys(F.t),...Object.keys(G2.t)]),diverse=[...nomi].filter(n=>F.t[n]!==G2.t[n]);
 const seq=JSON.stringify(F.s.sequenze)===JSON.stringify(G2.s.sequenze);
 console.log(`${nome}: file ${(file.length/1e6).toFixed(2)} MB, ripresa ${ms} ms, tabelle ${nomi.size}, diverse: ${diverse.join(', ')||'nessuna'}, contatori ${seq?'uguali':'DIVERSI'}`);
 return B}

await gioca(A,10);
const B=await riprendi(A,'dopo 10 passi');await A.close();
let r=await gioca(B,200);console.log('dal secondo telefono: stagione',r.fine?'finita':'NON finita','dopo',r.i,'passi,',r.mie,'mie partite');
const C=await riprendi(B,'a fine stagione');await B.close();
r=await gioca(C,10);console.log('dal terzo telefono: stagione nuova,',r.i,'passi,',r.mie,'mie partite');
console.log((await q(C,"select numero,stato from stagioni order by numero")));
await C.close();await server.close();clearInterval(vivo);
