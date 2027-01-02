// Crea gioco/solo/motore.tar.gz: il database del gioco VUOTO (solo tabelle e regole), per la carriera da solo.
// Da rilanciare ogni volta che cambia un file in sql/.  Uso: node costruisci.mjs
import {PGlite} from '@electric-sql/pglite';
import fs from 'fs';
const QUI=new URL('.',import.meta.url).pathname,R=QUI+'../../sql/';
const db=new PGlite(); await db.waitReady; const vivo=setInterval(()=>{},1000);
await db.exec(fs.readFileSync(QUI+'shim.sql','utf8'));
// fuori i file che contengono solo giocatori e club
const DATI=/^(25_|33_mondo|33b|33c|34a|34b|34c|34d|38_|39|40_|42_|82_|83_|84_|85_|88_|89_|93_|94_)/;
const files=fs.readdirSync(R).filter(f=>f.endsWith('.sql')&&!DATI.test(f)).map(f=>[f,R+f]);
files.push(['39_motore.sql',QUI+'39_motore.sql'],['40_motore.sql',QUI+'40_motore.sql'],['90_solo.sql',QUI+'90_solo.sql']);
files.sort((a,b)=>parseInt(a[0])-parseInt(b[0])||a[0].localeCompare(b[0]));
let errori=0;
for(const [f,p] of files){
 let s=fs.readFileSync(p,'utf8').replace(/\r/g,'').replace(/create extension[^;]*;/gi,'').replace(/^\s*vacuum[^;]*;/gim,'');
 if(/^14_/.test(f))s=s.replace(/select public\.lm_crea_coppe\(\(select[^;]*;/,'');
 try{await db.exec(s)}catch(e){errori++;console.log('ERR',f,e.message.slice(0,160));try{await db.exec('rollback')}catch{}}
}
const n=async t=>(await db.query(`select count(*)::int n from ${t}`)).rows[0].n;
console.log('errori',errori,'file',files.length,'| club',await n('club'),'giocatori',await n('giocatori'),'categorie',await n('categorie'),'stagioni',await n('stagioni'));
await db.exec('truncate public.club, public.categorie, public.stagioni, public.paesi, public.nazioni restart identity cascade');
await db.exec('vacuum full');
await db.exec('checkpoint');
const b=await db.dumpDataDir('gzip');
fs.writeFileSync(QUI+'../../gioco/solo/motore.tar.gz',Buffer.from(await b.arrayBuffer()));
console.log('peso',(fs.statSync(QUI+'../../gioco/solo/motore.tar.gz').size/1e6).toFixed(1),'MB');
clearInterval(vivo); await db.close();
