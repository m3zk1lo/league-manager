// Prepara i file per azzerare tutto (resta solo l'admin, senza squadra) e li prova.  node crea.mjs
// I file con i giocatori vanno in /tmp/out: non si salvano nel repository.
import {PGlite} from '../solo/node_modules/@electric-sql/pglite/dist/index.js';
import fs from 'fs';
import {pezzi} from './pezzi.mjs';
const vivo=setInterval(()=>{},1000),QUI=new URL('.',import.meta.url).pathname,R=QUI+'../../sql/',OUT='/tmp/out/';
const db=new PGlite();await db.waitReady;await db.exec(fs.readFileSync(QUI+'../solo/shim.sql','utf8'));
const pulisci=s=>s.replace(/\r/g,'').replace(/create extension[^;]*;/gi,'').replace(/^\s*vacuum[^;]*;/gim,'');
const esegui=async(n,s)=>{try{await db.exec(s);return true}catch(e){console.log('ERR',n,e.message.slice(0,200));try{await db.exec('rollback')}catch{}return false}};
for(const f of fs.readdirSync(R).filter(f=>f.endsWith('.sql')&&!/^(25|89)_/.test(f)).sort((a,b)=>parseInt(a)-parseInt(b)||a.localeCompare(b))){
 let s=pulisci(fs.readFileSync(R+f,'utf8'));if(/^14_/.test(f))s=s.replace(/select public\.lm_crea_coppe\(\(select[^;]*;/,'');await esegui(f,s)}
const q=async(s,p)=>(await db.query(s,p)).rows;
const foto=async()=>({
 g:(await q(`select c.paese||'|'||c.nome squadra,to_jsonb(g)-'id'-'club_id' j from giocatori g join club c on c.id=g.club_id`)).map(r=>({k:r.squadra+'|'+r.j.nome+'|'+r.j.cognome+'|'+r.j.eta+'|'+r.j.ruolo,j:r.j})),
 c:(await q(`select to_jsonb(c) j from club c order by id`)).map(r=>r.j)});
const prima=await foto();
const lit=v=>v==null?'null':typeof v==='number'?String(v):"'"+String(v).replace(/'/g,"''")+"'";
const COL=['nome','citta','stadio_nome','colore1','colore2','stemma_forma','stemma_disegno','posti','capienza','tifosi'];
const clubVal=prima.c.map(c=>'('+[c.paese,c.nome,...COL.slice(1).map(k=>c[k])].map(lit).join(',')+')').join(',\n');

const AZZERA=fs.readFileSync(QUI+'azzera.sql','utf8');
const leggi=f=>fs.readFileSync(R+f,'utf8').replace(/\r/g,'');
const europee=leggi('40_europee.sql').split('\n'),da=europee.findIndex(l=>l.startsWith("select public.lm_carica_rose('xx'")),a=europee.findIndex((l,i)=>i>da&&l.startsWith('$r$'));
const xx=europee.slice(da,a+1).join('\n');
const soldiXx=europee.slice(a+1).join('\n').match(/update public\.club set soldi = greatest\(3000000[\s\S]*?;/)?.[0]||'';
const club=`
-- i club tornano come all'inizio
update public.club c set citta=v.citta, stadio_nome=v.stadio, colore1=v.c1, colore2=v.c2, stemma_forma=v.forma, stemma_disegno=v.disegno,
  posti=v.posti::int, capienza=v.cap::int, tifosi=v.tifosi::int
from (values
${clubVal}
) v(paese,nome,citta,stadio,c1,c2,forma,disegno,posti,cap,tifosi) where c.paese=v.paese and c.nome=v.nome;
`;
const testa=n=>`-- La Scalata · AZZERAMENTO, parte ${n} di 4\n`;
const file=[
 testa(1)+AZZERA+'\n'+['34b_giocatori_ita3a.sql','34c_giocatori_ita3b.sql','34d_giocatori_ita3c.sql','34e_serie_c_finale.sql'].map(leggi).join('\n'),
 testa(2)+leggi('38_rose_fc27.sql')+'\n'+leggi('39b_estero_giocatori.sql')+"\nselect 'Parte 2 fatta: ora la parte 3' as esito;",
 testa(3)+leggi('39c_estero_giocatori.sql')+'\n'+leggi('39d_estero_giocatori.sql').replaceAll("k.paese <> 'it'","k.paese not in ('it','xx')")+"\nselect 'Parte 3 fatta: ora la parte 4' as esito;",
 testa(4)+xx+'\n'+soldiXx+'\n'+leggi('42_doppioni.sql')+'\n'+club+fs.readFileSync(QUI+'fine.sql','utf8')];
file.forEach((s,i)=>fs.writeFileSync(OUT+`azzera_${i+1}_di_4.sql`,s));
console.log('pesi KB',file.map(s=>Math.round(Buffer.byteLength(s)/1000)));

// PROVA: due account, giocatori spostati e cambiati, poi i 4 file
const U='1'.repeat(8)+'-1111-1111-1111-111111111111',V='2'.repeat(8)+'-1111-1111-1111-111111111111';
for(const[u,n]of[[U,'Luca'],[V,'Prova']]){await q('insert into auth.users(id,email) values($1,$2)',[u,n+'@x']);await q(`insert into manager(id,nick,paese,approvato,bloccato) values($1,$2,'it',true,false)`,[u,n])}
await db.exec(`update manager set admin=true,tester=true,reputazione=500,patentino=2 where id='${U}'`);
const cl=(await q(`select c.id from club c join gironi g on g.id=c.girone_id join categorie k on k.id=g.categoria_id where k.paese='it' and k.livello=3 order by c.id limit 2`)).map(r=>r.id);
for(const[u,c]of[[U,cl[0]],[V,cl[1]]]){await q(`select set_config('app.uid',$1,false)`,[u]);await q('select lm_prendi_club($1,$2,0,$3)',[u,c,'P'])}
await db.exec(`update giocatori set club_id=${cl[0]},fiato=40,gen=gen+1 where id in (select id from giocatori order by id desc limit 5);
 update club set soldi=1,strutture=jsonb_set(strutture,'{stadio}','5'),posti=posti+100,tifosi=tifosi+500,punti_all=9,fiducia=10 where id=${cl[0]};`);
const P=pezzi(file);P.forEach((s,i)=>fs.writeFileSync(OUT+`pezzi/pezzo_${i+1}.sql`,s));
console.log('pezzi',P.length,'KB',P.map(s=>Math.round(Buffer.byteLength(s)/1000)).join(' '));
// un pezzo fuori ordine deve fermarsi senza fare niente
await esegui('pezzo 1',pulisci(P[0]));
console.log('fuori ordine fermato:',!(await esegui('salto (atteso errore)',pulisci(P[2]))));
for(let i=0;i<P.length;i++)if(!await esegui('pezzo '+(i+1),pulisci(P[i])))process.exit(1);
console.log('tabella di controllo rimasta:',(await q(`select to_regclass('public.lm_azzera_passo') is not null x`))[0].x);
const dopo=await foto();
const diff=(x,y,ignora=[])=>Object.keys({...x,...y}).filter(k=>!ignora.includes(k)&&JSON.stringify(x[k])!==JSON.stringify(y[k]));
const m=new Map(prima.g.map(r=>[r.k,r.j]));const conta={};let manca=0;
for(const r of dopo.g){const p=m.get(r.k);if(!p){manca++;continue}for(const k of diff(p,r.j))conta[k]=(conta[k]||0)+1}
console.log('giocatori prima',prima.g.length,'dopo',dopo.g.length,'non ritrovati',manca,'campi diversi',conta);
const cc={};prima.c.forEach((c,i)=>diff(c,dopo.c[i]).forEach(k=>cc[k]=(cc[k]||0)+1));console.log('club diversi',cc);
console.log((await q(`select (select count(*) from auth.users)::int account,(select count(*) from manager)::int manager,(select count(*) from club where manager_id is not null)::int con_manager,
 (select count(*) from partite)::int partite,(select min(inizio) from partite)::text prima_partita,(select count(*) from coppe)::int coppe,(select admin from manager limit 1) admin,(select count(*) from classifica)::int classifica`))[0]);
console.log('numeri doppi',(await q(`select count(*)::int n from (select 1 from giocatori where numero is not null group by club_id,numero having count(*)>1) x`))[0].n,'senza numero',(await q(`select count(*)::int n from giocatori where numero is null`))[0].n);
const k=new Map();prima.g.forEach(r=>k.set(r.k,(k.get(r.k)||0)+1));for(const r of dopo.g){const p=m.get(r.k);if(p&&p.gen!==r.j.gen)console.log('diverso',r.k,p.gen,r.j.gen,'omonimi',k.get(r.k))}
clearInterval(vivo);process.exit(0);
