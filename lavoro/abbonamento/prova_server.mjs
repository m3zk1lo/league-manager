// Prova di sql/84 (abbonamenti e salvataggio sul server) con tutti i file sql caricati.  node prova_server.mjs
import {PGlite} from '../solo/node_modules/@electric-sql/pglite/dist/index.js';
import fs from 'fs';
const vivo=setInterval(()=>{},1000),QUI=new URL('.',import.meta.url).pathname,R=QUI+'../../sql/';
const db=new PGlite();await db.waitReady;await db.exec(fs.readFileSync(QUI+'../solo/shim.sql','utf8'));
const carica=async f=>{let s=fs.readFileSync(R+f,'utf8').replace(/\r/g,'').replace(/create extension[^;]*;/gi,'').replace(/^\s*vacuum[^;]*;/gim,'');
 if(/^14_/.test(f))s=s.replace(/select public\.lm_crea_coppe\(\(select[^;]*;/,'');
 try{await db.exec(s);return true}catch(e){console.log('ERR',f,e.message.slice(0,160));try{await db.exec('rollback')}catch{}return false}};
for(const f of fs.readdirSync(R).filter(f=>f.endsWith('.sql')&&!/^25_/.test(f)).sort((a,b)=>parseInt(a)-parseInt(b)||a.localeCompare(b)))await carica(f);
console.log('84 eseguito la seconda volta:',await carica('84_abbonamenti.sql'));
console.log('85 rieseguito:',await carica('85_come_pago_privato.sql'));
await db.exec('grant usage on schema storage, auth to authenticated, anon; grant select,insert,update on storage.objects to authenticated');

const q=async(s,p)=>(await db.query(s,p)).rows,uno=async(s,p)=>Object.values((await q(s,p))[0]||{})[0];
let ok=0,no=0;const vale=(nome,c)=>{if(c)ok++;else{no++;console.log('NO:',nome)}};
const come=async(u)=>{await db.exec('reset role');await db.query(`select set_config('app.uid',$1,false)`,[u||''])};
const rpc=async(u,s,p)=>{await come(u);await db.exec('set role authenticated');try{return{v:await uno(s,p)}}catch(e){return{err:e.message}}finally{await db.exec('reset role')}};
const [ADM,U1,U2,U3]=['1','2','3','4'].map(n=>n.repeat(8)+'-1111-1111-1111-111111111111');
for(const[u,n]of[[ADM,'Capo'],[U1,'Uno'],[U2,'Due']]){await q('insert into auth.users(id,email) values($1,$2)',[u,n+'@x']);await q(`insert into manager(id,nick,paese,approvato,bloccato) values($1,$2,'it',true,false)`,[u,n])}
await q('update manager set admin=true where id=$1',[ADM]);
const liberi=(await q(`select c.id from club c join gironi g on g.id=c.girone_id join categorie k on k.id=g.categoria_id where k.paese='it' and k.livello=3 and c.manager_id is null order by c.id limit 4`)).map(r=>r.id);
await come(ADM);for(const[u,c]of[[ADM,liberi[0]],[U1,liberi[1]],[U2,liberi[2]]])await q('select lm_prendi_club($1,$2,0,$3)',[u,c,'Prova']);
const clubDi=u=>uno('select id from club where manager_id=$1',[u]);
const stagione=n=>db.exec(`update stagioni set stato='finita'; insert into stagioni(numero,inizio,stato,nome) values(${n},current_date+4,'attiva','S${n}') on conflict(numero) do update set stato='attiva'`);
const stato=async u=>(await rpc(u,'select lm_mio_abbonamento()')).v;
const giro=()=>db.exec('reset role; select lm_abbonamenti_giro()');
const giorni=(t,col,u,n)=>q(`update ${t} set ${col}=${col}-interval '${n} days' where manager_id=$1`,[u]);
const file=async(u,di=u)=>{await come(u);await db.exec('set role authenticated');try{await q(`insert into storage.objects(bucket_id,name) values('salvataggi',$1)`,[di+'/carriera.gz']);return true}catch{return false}finally{await db.exec('reset role')}};
const leggo=async(u,di=u)=>{await come(u);await db.exec('set role authenticated');try{return (await q(`select 1 from storage.objects where bucket_id='salvataggi' and name=$1`,[di+'/carriera.gz'])).length>0}finally{await db.exec('reset role')}};
const salva=(u,n)=>rpc(u,'select lm_carriera_salva($1,1000000)',[n]);

// spento: tutto come prima
await stagione(3);await giro();
vale('spento: nessuno perde il club',await clubDi(U1));
vale('spento: coperto',(await stato(U1)).coperto);
await stagione(1);
vale('solo admin accende',(await rpc(U1,'select lm_admin_abbonamenti(true,1)')).err);
vale('admin accende',!(await rpc(ADM,'select lm_admin_abbonamenti(true,1)')).err);
let s=await stato(U1);vale('stagione gratis',s.attivo&&s.coperto&&s.online);
vale('senza permesso niente file',!(await file(U1)));
vale('salva stagione 1',!(await salva(U1,1)).err);
vale('carico il mio file',await file(U1));
vale('non carico nella cartella di un altro',!(await file(U1,U2)));
vale('leggo il mio',await leggo(U1));vale('un altro non lo legge',!(await leggo(U2,U1)));
vale('vedo solo il mio abbonamento',(await rpc(U2,'select count(*)::int from abbonamenti')).v===1);
vale('non mi do il pagato da solo',(await rpc(U1,`update abbonamenti set pagato_fino=now()+interval '9 years' returning 1`)).err);
vale('non mi segno pagato',(await rpc(U1,'select lm_admin_ha_pagato($1)',[U1])).err);
vale('il giro non si chiama dal telefono',(await rpc(U1,'select lm_abbonamenti_giro()')).err);

// finisce la prima stagione
await stagione(2);await giro();
s=await stato(U1);vale('3 giorni: ancora online',!s.coperto&&s.online&&s.online_scade);
vale('ha ancora il club',await clubDi(U1));
vale('offline: salvo la fine stagione una volta',!(await salva(U1,2)).err);
vale('offline: poi si blocca',(await salva(U1,2)).err);
s=await stato(U1);vale('offline bloccata con data',s.offline==='bloccata'&&s.offline_cancella_il);
await q(`update carriere_salvate set salvata_il=now()-interval '1 hour' where manager_id=$1`,[U1]);
vale('bloccata: non leggo il file',!(await leggo(U1)));
vale('admin segna Uno pagato',!(await rpc(ADM,'select lm_admin_ha_pagato($1)',[U2])).err);
s=await stato(U2);vale('Due pagato: coperto',s.coperto&&s.pagato_fino);
await giorni('abbonamenti','scaduto_dal',U1,4);const club1=await clubDi(U1);
const rosa=await uno('select count(*)::int from giocatori where club_id=$1',[club1]),soldi=await uno('select soldi::text from club where id=$1',[club1]);
await giro();
vale('dopo 3 giorni il club passa al computer',!(await clubDi(U1)));
vale('rosa e soldi restano',rosa===await uno('select count(*)::int from giocatori where club_id=$1',[club1])&&soldi===await uno('select soldi::text from club where id=$1',[club1]));
vale('Due e admin tengono il club',await clubDi(U2)&&await clubDi(ADM));
s=await stato(U1);vale('non più online',!s.online);
vale('non riprende senza pagare',(await rpc(U1,'select lm_riprendi_club()')).err);
vale('non si candida',(await rpc(U1,'select lm_candidati($1)',[liberi[3]])).err);
vale('paga tardi',!(await rpc(ADM,'select lm_admin_ha_pagato($1)',[U1])).err);
s=await stato(U1);vale('torna online e offline si sblocca',s.online&&s.offline==='si_gioca'&&s.vecchio_club_libero===club1);
vale('leggo di nuovo il file',await leggo(U1));
vale('riprende il vecchio club',(await rpc(U1,'select lm_riprendi_club()')).v===club1);

// nuovo iscritto nella stagione 2: ha la sua stagione gratis
await q('insert into auth.users(id,email) values($1,$2)',[U3,'Tre@x']);await q(`insert into manager(id,nick,paese,approvato,bloccato) values($1,'Tre','it',true,false)`,[U3]);
vale('nuovo: coperto',(await stato(U3)).coperto);
await stagione(3);await giro();vale('nuovo: scade alla stagione dopo',!(await stato(U3)).coperto);
// 10 giorni senza pagare
vale('Tre salva',!(await salva(U3,2)).err);
await giorni('carriere_salvate','finita_il',U3,9);await giro();vale('9 giorni: c\'è ancora',(await stato(U3)).offline==='bloccata');
await giorni('carriere_salvate','finita_il',U3,2);await giro();vale('11 giorni: cancellata',(await stato(U3)).offline==='vuota');
vale('ricomincia da zero',!(await salva(U3,1)).err);
vale('ricomincia subito a comando',!(await rpc(U3,'select lm_carriera_ricomincia()')).err&&(await stato(U3)).offline==='vuota');
// scade l'anno pagato
await q(`update abbonamenti set pagato_fino=now()-interval '1 day' where manager_id=$1`,[U2]);await giro();
s=await stato(U2);vale('anno scaduto: 3 giorni anche per lui',!s.coperto&&s.online&&s.online_scade);
vale('senza accesso niente',(await rpc('99999999-1111-1111-1111-111111111111','select lm_mio_abbonamento()')).err);
vale('fine stagione: parte dopo 4 giorni se acceso',(await uno(`select pg_get_functiondef('public.lm_fine_stagione()'::regprocedure)`)).includes('lm_abbonamenti_on() then 4'));
vale('come pago: di serie è vuoto',(await stato(U2)).come_pago===null);
vale('come pago: chi non è admin non lo cambia',(await rpc(U2,`select lm_admin_come_pago('x')`)).err);
await db.exec(`update public.manager set admin=true where id='${U2}'`);
vale('come pago: l admin lo scrive',!(await rpc(U2,`select lm_admin_come_pago('Chiama il 000')`)).err);
vale('come pago: l iscritto lo vede',(await stato(U2)).come_pago==='Chiama il 000');
vale('come pago: non sta nelle impostazioni',Number(await uno(`select count(*) from public.impostazioni where chiave='come_pago'`))===0);
vale('come pago: tabella chiusa',!(await uno(`select has_table_privilege('anon','public.come_pago','select') or has_table_privilege('authenticated','public.come_pago','select')`)));
console.log(`prove riuscite ${ok}, fallite ${no}`);
await db.close();clearInterval(vivo);
