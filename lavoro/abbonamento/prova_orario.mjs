// Prova di sql/88 (orario a scelta contro la CPU) con tutti i file sql caricati.  node prova_orario.mjs
import {PGlite} from '../solo/node_modules/@electric-sql/pglite/dist/index.js';
import fs from 'fs';
const vivo=setInterval(()=>{},1000),QUI=new URL('.',import.meta.url).pathname,R=QUI+'../../sql/';
const db=new PGlite();await db.waitReady;await db.exec(fs.readFileSync(QUI+'../solo/shim.sql','utf8'));
const carica=async f=>{let s=fs.readFileSync(R+f,'utf8').replace(/\r/g,'').replace(/create extension[^;]*;/gi,'').replace(/^\s*vacuum[^;]*;/gim,'');
 if(/^14_/.test(f))s=s.replace(/select public\.lm_crea_coppe\(\(select[^;]*;/,'');
 try{await db.exec(s);return true}catch(e){console.log('ERR',f,e.message.slice(0,160));try{await db.exec('rollback')}catch{}return false}};
for(const f of fs.readdirSync(R).filter(f=>f.endsWith('.sql')&&!/^25_/.test(f)).sort((a,b)=>parseInt(a)-parseInt(b)||a.localeCompare(b)))await carica(f);
console.log('88 la seconda volta:',await carica('88_orario_cpu.sql'));
const q=async(s,p)=>(await db.query(s,p)).rows,uno=async(s,p)=>Object.values((await q(s,p))[0]||{})[0];
let ok=0,no=0;const vale=(n,c)=>{if(c)ok++;else{no++;console.log('NO:',n)}};
const come=async u=>{await db.exec('reset role');await db.query(`select set_config('app.uid',$1,false)`,[u||''])};
const rpc=async(u,s,p)=>{await come(u);await db.exec('set role authenticated');try{return{v:await uno(s,p)}}catch(e){return{err:e.message}}finally{await db.exec('reset role')}};
const [U1,U2]=['2','3'].map(n=>n.repeat(8)+'-1111-1111-1111-111111111111');
for(const[u,n]of[[U1,'Uno'],[U2,'Due']]){await q('insert into auth.users(id,email) values($1,$2)',[u,n+'@x']);await q(`insert into manager(id,nick,paese,approvato,bloccato) values($1,$2,'it',true,false)`,[u,n])}
const g=await uno(`select g.id from gironi g join categorie k on k.id=g.categoria_id where k.paese='it' and k.livello=3 order by g.id limit 1`);
const cl=(await q('select id from club where girone_id=$1 order by id limit 2',[g])).map(r=>r.id);
await come(U1);await q('select lm_prendi_club($1,$2,0,$3)',[U1,cl[0],'P']);await q('select lm_prendi_club($1,$2,0,$3)',[U2,cl[1],'P']);
await db.exec(`update stagioni set stato='finita'; insert into stagioni(numero,inizio,stato,nome) values(9,(now() at time zone 'Europe/Rome')::date+1,'attiva','S9') on conflict(numero) do update set stato='attiva',inizio=excluded.inizio`);
await q('select lm_crea_calendario((select id from stagioni where numero=9))');
// porta il primo giorno a oggi
await db.exec(`update partite set inizio=inizio-interval '1 day' where stagione_id=(select id from stagioni where numero=9); update stagioni set inizio=inizio-1 where numero=9`);
const mie=async()=>q(`select p.*,(select manager_id from club where id=case when p.casa=$1 then p.trasferta else p.casa end) om from partite p where (casa=$1 or trasferta=$1) and stagione_id=(select id from stagioni where numero=9) order by coalesce(inizio_base,inizio) limit 8`,[cl[0]]);
let M=await mie();
const futura=M.find(m=>!m.om&&new Date(m.inizio)>Date.now()+864e5*.6);
const info=async(m,u=U1)=>(await rpc(u,'select lm_orario_partita($1)',[m.id]));
let i=(await info(futura)).v;console.log('info',JSON.stringify(i));
vale('può',i&&i.puo);vale('adesso no per domani o dopo',!i.adesso);
const scegli=(m,modo,t,u=U1)=>rpc(u,'select lm_scegli_orario($1,$2,$3)',[m.id,modo,t||null]);
vale('fuori orario rifiutato',!!(await scegli(futura,'ora',new Date(+new Date(i.a)+6e4).toISOString())).err);
const nuovo=new Date(Math.ceil(+new Date(i.da)/9e5)*9e5).toISOString();
let r=await scegli(futura,'ora',nuovo);vale('sposta '+r.err,!r.err);
i=(await info(futura)).v;vale('spostata',+new Date(i.inizio)===+new Date(nuovo));vale('torna',i.torna);
const fase=await uno('select lm_mercato_fase()');vale('fase',!!fase);
vale('torna ok',!(await scegli(futura,'normale')).err);vale('di nuovo normale',+new Date((await info(futura)).v.inizio)===+new Date(futura.inizio));
vale('altro manager non può',!!(await scegli(futura,'ora',nuovo,U2)).err||(await info(futura,U2)).v===null);
const uomo=(await mie(),await q(`select id from partite where (casa=$1 and trasferta=$2) or (casa=$2 and trasferta=$1) order by inizio limit 1`,[cl[0],cl[1]]))[0];
vale('contro manager fisso',(await info(uomo)).v.puo===false);vale('contro manager rifiuta',!!(await scegli(uomo,'adesso')).err);
// lo spostamento generale porta con sé l'orario normale
await scegli(futura,'ora',nuovo);await db.exec(`update partite set inizio=inizio-interval '1 hour' where id=${futura.id}`);
vale('base spostata col resto',+new Date(await uno('select inizio_base from partite where id=$1',[futura.id]))===+new Date(futura.inizio)-36e5);
// gioca adesso: la prossima contro la CPU, con le precedenti finite
M=await mie();const k=M.findIndex(m=>!m.om&&new Date(m.inizio)>Date.now()+6e5);
await db.exec('reset role');for(const m of M.slice(0,k))await q(`update partite set inizio=now()-interval '2 hours',stato='finita' where id=$1`,[m.id]);
await q(`update partite set inizio=now()+interval '2 hours' where id=$1`,[M[k].id]);
await q(`update partite set inizio=now()+interval '5 hours' where stato='programmata' and id<>$1 and inizio<now()+interval '5 hours'`,[M[k].id]);
i=(await info(M[k])).v;console.log('adesso',i.adesso,i.da,i.a);
if(i.adesso){r=await scegli(M[k],'adesso');vale('adesso '+r.err,!r.err);await db.exec('reset role');console.log(await uno('select lm_tick()'));vale('partita partita',await uno('select stato from partite where id=$1',[M[k].id])!=='programmata')}
else console.log('adesso non provato: troppo vicino a mezzanotte');
console.log('riuscite',ok,'fallite',no);clearInterval(vivo);process.exit(0);
