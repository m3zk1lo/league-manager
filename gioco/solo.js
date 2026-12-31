// Carriera da solo: lo stesso gioco, con il «server» dentro il telefono (PGlite = Postgres nel browser).
// window.SOLO.apri() prepara il database e restituisce un oggetto che risponde come supabase-js.
// ATTENZIONE: cambiare VER cancella le carriere già salvate nei telefoni.
(()=>{
const PG='https://cdn.jsdelivr.net/npm/@electric-sql/pglite@0.6.4/dist/index.js',NOME='lascalata-solo',VER=1;
let db=null,coda=Promise.resolve(),uid=null;
const inCoda=f=>{const r=coda.then(f);coda=r.catch(()=>{});return r};
const uno=async(s,p)=>(await db.query(s,p)).rows[0];
const ident=n=>{if(!/^[a-z_][a-z0-9_]*$/i.test(n))throw new Error('Nome non valido: '+n);return '"'+n+'"'};
const dividi=s=>{const out=[];let d=0,x='';for(const c of s){if(c==='(')d++;if(c===')')d--;if(c===','&&!d){out.push(x.trim());x=''}else x+=c}if(x.trim())out.push(x.trim());return out};

// ---------- letture, come PostgREST ----------
const fks={};
async function legami(t){if(fks[t])return fks[t];
 const r=await db.query(`select c.conrelid::regclass::text da, c.confrelid::regclass::text a, x.attname col, y.attname rif from pg_constraint c
   join pg_attribute x on x.attrelid=c.conrelid and x.attnum=c.conkey[1] join pg_attribute y on y.attrelid=c.confrelid and y.attnum=c.confkey[1]
   where c.contype='f' and array_length(c.conkey,1)=1`);
 const p=n=>n.replace(/^public\./,'');for(const f of r.rows){const da=p(f.da),a=p(f.a);(fks[da+'>'+a]=fks[da+'>'+a]||{col:f.col,rif:f.rif})}fks[t]=1;return fks}
let nAlias=0;
async function colonne(t,alias,sel){
 const out=[];for(const c of dividi(sel)){
  const m=c.match(/^([a-z_0-9]+)\((.*)\)$/is);
  if(!m){out.push(c==='*'?`${alias}.*`:`${alias}.${ident(c)}`);continue}
  const rel=m[1],a='e'+(++nAlias);await legami(t);await legami(rel);
  const su=fks[t+'>'+rel],giu=fks[rel+'>'+t],dentro=await colonne(rel,a,m[2]);
  if(su)out.push(`(select row_to_json(z) from (select ${dentro} from public.${ident(rel)} ${a} where ${a}.${ident(su.rif)}=${alias}.${ident(su.col)}) z) as ${ident(rel)}`);
  else if(giu)out.push(`(select coalesce(json_agg(z),'[]') from (select ${dentro} from public.${ident(rel)} ${a} where ${a}.${ident(giu.col)}=${alias}.${ident(giu.rif)}) z) as ${ident(rel)}`);
  else throw new Error('Legame sconosciuto '+t+' '+rel);
 }
 return out.join(', ')}
function lettura(tab){
 const q={sel:'*',w:[],ord:[],lim:null,uno:0},P=[];
 const par=v=>{P.push(v===null?null:String(v));return '$'+P.length};
 const col=c=>'t.'+ident(c);
 const cond=(c,op,v)=>{if(op==='is')return `${col(c)} is ${v===null||v==='null'?'null':v===true||v==='true'?'true':'false'}`;
  if(op==='in'){const L=Array.isArray(v)?v:String(v).replace(/^\(|\)$/g,'').split(',');return L.length?`${col(c)} in (${L.map(par).join(',')})`:'false'}
  const o={eq:'=',neq:'<>',gt:'>',gte:'>=',lt:'<',lte:'<='}[op];if(!o)throw new Error('Filtro non gestito: '+op);return `${col(c)} ${o} ${par(v)}`};
 const api={
  select(s){if(s)q.sel=s;return api},
  eq(c,v){q.w.push(()=>cond(c,'eq',v));return api},neq(c,v){q.w.push(()=>cond(c,'neq',v));return api},
  gt(c,v){q.w.push(()=>cond(c,'gt',v));return api},gte(c,v){q.w.push(()=>cond(c,'gte',v));return api},
  lt(c,v){q.w.push(()=>cond(c,'lt',v));return api},lte(c,v){q.w.push(()=>cond(c,'lte',v));return api},
  is(c,v){q.w.push(()=>cond(c,'is',v));return api},in(c,v){q.w.push(()=>cond(c,'in',v));return api},
  not(c,op,v){q.w.push(()=>'not ('+cond(c,op,v)+')');return api},
  or(s){q.w.push(()=>'('+dividi(s).map(x=>{const[c,op,...v]=x.split('.');return cond(c,op,v.join('.'))}).join(' or ')+')');return api},
  order(c,o){q.ord.push(`${col(c)} ${o&&o.ascending===false?'desc nulls first':'asc nulls last'}`);return api},
  limit(n){q.lim=+n;return api},range(a,b){q.off=+a;q.lim=b-a+1;return api},
  single(){q.uno=1;return api},maybeSingle(){q.uno=2;return api},
  then(ok,ko){return inCoda(async()=>{
    const cols=await colonne(tab,'t',q.sel),w=q.w.map(f=>f());
    const s=`select coalesce(json_agg(r),'[]') j from (select ${cols} from public.${ident(tab)} t${w.length?' where '+w.join(' and '):''}${q.ord.length?' order by '+q.ord.join(', '):''}${q.lim!=null?' limit '+q.lim:''}${q.off?' offset '+q.off:''}) r`;
    const L=await comeUtente(async()=>(await uno(s,P)).j);
    if(!q.uno)return{data:L,error:null};
    if(q.uno===1&&L.length!==1)return{data:null,error:{message:'Riga non trovata'}};
    return{data:L[0]||null,error:null}}).catch(e=>({data:null,error:{message:e.message}})).then(ok,ko)}
 };
 return api}
// gira con i permessi di un allenatore (stesse regole di visibilità del gioco online)
async function comeUtente(f){await db.exec('set role authenticated');try{return await f()}finally{await db.exec('reset role')}}

// ---------- funzioni lm_* ----------
const firme={};
async function firma(n){if(firme[n])return firme[n];
 const r=await db.query(`select p.proretset, t.typtype, p.prorettype::regtype::text ret, coalesce(p.proargnames,'{}') nomi,
   array(select format_type(x,null) from unnest(p.proargtypes::oid[]) with ordinality u(x,o) order by o) tipi
   from pg_proc p join pg_type t on t.oid=p.prorettype where p.proname=$1 and p.pronamespace='public'::regnamespace`,[n]);
 if(!r.rows.length)throw new Error('Funzione non disponibile da solo');return firme[n]=r.rows}
async function chiama(n,arg={},mio){
 const F=await firma(n),k=Object.keys(arg).filter(x=>arg[x]!==undefined),f=F.find(f=>k.every(x=>f.nomi.includes(x)))||F[0],P=[];
 const a=k.map(x=>{const t=f.tipi[f.nomi.indexOf(x)];let v=arg[x];
  if(v===null){P.push(null);return `${ident(x)} => $${P.length}::${t}`}
  if(t.endsWith('[]')){P.push(JSON.stringify(v));return `${ident(x)} => array(select e::${t.slice(0,-2)} from json_array_elements_text($${P.length}::json) with ordinality z(e,o) order by o)`}
  P.push(/^jsonb?$/.test(t)?JSON.stringify(v):String(v));return `${ident(x)} => $${P.length}::${t}`}).join(', ');
 const call=`public.${ident(n)}(${a})`;
 const run=async()=>{
  if(f.ret==='void'){await db.query(`select ${call}`,P);return null}
  if(f.proretset)return (await uno(`select coalesce(json_agg(r),'[]') j from ${call} r`,P)).j;
  if(f.typtype==='c'||f.ret==='record')return (await uno(`select to_json(r) j from ${call} r`,P)).j;
  return (await uno(`select to_json(${call}) j`,P)).j};
 return mio?run():comeUtente(run)}
// «cambiato» = c'è qualcosa da salvare sul server
let cambiato=false;
const LEGGE=/^lm_(mio|mia|miei|mie|stato|ping|guardo)|_(info|lista|cerca|pubbliche|domande|sfide|catalogo)$/;
const rpc=(n,a)=>({then(ok,ko){return inCoda(async()=>{if(!LEGGE.test(n))cambiato=true;return{data:await chiama(n,a),error:null}}).catch(e=>({data:null,error:{message:e.message}})).then(ok,ko)}});

// ---------- preparazione ----------
const DATI=[['nazioni','code'],['paesi','code'],['categorie','id'],['gironi','id'],['club','id'],['giocatori','id']];
async function scarica(online,dici){
 const tutto={};
 for(const[t,k]of DATI){let a=0,L=[];for(;;){const r=await online.from(t).select('*').order(k).range(a,a+999);if(r.error)throw new Error(r.error.message);L=L.concat(r.data);
   dici(`Scarico ${t==='giocatori'?'i giocatori':t==='club'?'i club':'il mondo'}… ${t==='giocatori'?L.length:''}`);if(r.data.length<1000)break;a+=1000}tutto[t]=L}
 return tutto}
async function importa(tutto,dici){
 dici('Preparo il mondo…');
 await db.exec('set session_replication_role = replica');
 try{for(const[t]of DATI){const L=tutto[t];if(!L.length)continue;
   // solo le colonne che il server manda davvero: le altre tengono il valore di partenza
   const mie=(await db.query(`select column_name n from information_schema.columns where table_schema='public' and table_name=$1`,[t])).rows.map(r=>r.n);
   const col=mie.filter(c=>c in L[0]).map(ident).join(',');
   for(let a=0;a<L.length;a+=500)await db.query(`insert into public.${t} (${col}) select ${col} from json_populate_recordset(null::public.${t}, $1::json) on conflict do nothing`,[JSON.stringify(L.slice(a,a+500))]);}}
 finally{await db.exec('set session_replication_role = origin')}
 for(const t of['categorie','gironi','club','giocatori'])await db.query(`select setval(pg_get_serial_sequence('public.${t}','id'), coalesce((select max(id) from public.${t}),1))`);
 await db.exec('select public.solo_reset()');
 const e=await fetch('solo/europee.sql?v='+VER);if(!e.ok)throw new Error('File delle coppe non trovato');await db.exec(await e.text());
}
// ---------- salvataggio per il server: solo i dati, circa 1 MB ----------
const elenco=async()=>(await db.query(`select n.nspname||'.'||c.relname t,
  (select string_agg(quote_ident(a.attname),',' order by a.attnum) from pg_attribute a where a.attrelid=c.oid and a.attnum>0 and not a.attisdropped and a.attgenerated='') col
  from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where c.relkind='r' and (n.nspname='public' or (n.nspname='auth' and c.relname='users')) order by 1`)).rows;
async function esporta(){
 const tabelle={};
 for(const{t,col}of await elenco()){const j=(await uno(`select coalesce(json_agg(x),'[]')::text j from (select ${col} from ${t}) x`)).j;if(j!=='[]')tabelle[t]=j}
 const sequenze=(await db.query(`select quote_ident(schemaname)||'.'||quote_ident(sequencename) s, last_value::text v from pg_sequences where last_value is not null`)).rows;
 const st=(await uno(`select coalesce(max(numero),1) n from public.stagioni where stato='attiva'`)).n;
 const testo=JSON.stringify({formato:1,tabelle,sequenze});
 const file=await new Response(new Blob([testo]).stream().pipeThrough(new CompressionStream('gzip'))).blob();
 return{file,stagione:+st}}
async function ripristina(blob){
 const salva=JSON.parse(await new Response(blob.stream().pipeThrough(new DecompressionStream('gzip'))).text());
 if(salva.formato!==1)throw new Error('Salvataggio non riconosciuto');
 const T=await elenco();
 if(Object.keys(salva.tabelle).some(t=>!T.some(x=>x.t===t)))throw new Error('Questo salvataggio è di una versione più nuova del gioco');
 await db.exec('begin; set local session_replication_role = replica');
 try{
  await db.exec('truncate '+T.map(x=>x.t).join(', ')+' cascade');
  for(const{t,col}of T){const j=salva.tabelle[t];if(!j)continue;
   const ha=Object.keys(JSON.parse(j)[0]),c=col.split(',').filter(n=>ha.includes(n.replace(/^"|"$/g,''))).join(',');
   await db.query(`insert into ${t} (${c}) overriding system value select ${c} from json_populate_recordset(null::${t}, $1::json)`,[j])}
  for(const{s,v}of salva.sequenze)await db.query('select setval($1::regclass, $2::bigint)',[s,v]);
  await db.exec('commit');
 }catch(e){await db.exec('rollback');throw e}}
// riprende sul telefono la carriera scaricata dal server
async function riprendi(me,blob,dici=()=>{}){
 uid=me.id;const{PGlite}=await import(PG);
 if(db){await db.close();db=null}await cancella();
 dici('Scarico il motore del gioco…');const r=await fetch('solo/motore.tar.gz?v='+VER);if(!r.ok)throw new Error('Motore non trovato');
 db=new PGlite('idb://'+NOME,{loadDataDir:await r.blob()});await db.waitReady;
 await db.query(`select set_config('app.uid',$1,false)`,[uid]);
 dici('Rimetto la tua carriera…');await ripristina(blob);
 localStorage.setItem('lm_solo_pronto',String(VER))}
const pronto=()=>{try{return localStorage.getItem('lm_solo_pronto')===String(VER)}catch(e){return false}};
const cancella=()=>new Promise(ok=>{try{localStorage.removeItem('lm_solo_pronto')}catch(e){}const r=indexedDB.deleteDatabase('/pglite/'+NOME);r.onsuccess=r.onerror=r.onblocked=()=>ok()});
// me = {id,nick,paese}; online serve solo la prima volta
async function apri(me,online,dici=()=>{}){
 uid=me.id;dici('Apro la carriera…');
 const {PGlite}=await import(PG),nuovo=!pronto();
 const opz={};let tutto=null;
 if(nuovo){await cancella();
  tutto=await scarica(online,dici);
  dici('Scarico il motore del gioco…');const r=await fetch('solo/motore.tar.gz?v='+VER);if(!r.ok)throw new Error('Motore non trovato');opz.loadDataDir=await r.blob()}
 db=new PGlite('idb://'+NOME,opz);await db.waitReady;
 await db.query(`select set_config('app.uid',$1,false)`,[uid]);
 if(nuovo){
  await importa(tutto,dici);
  await db.query('insert into auth.users(id,email) values($1,$2) on conflict do nothing',[uid,'solo@solo']);
  await db.exec('set session_replication_role = replica');
  await db.query('insert into public.manager(id,nick,paese,approvato,bloccato) values($1,$2,$3,true,false) on conflict do nothing',[uid,me.nick,me.paese||'it']);
  await db.exec('set session_replication_role = origin');
  localStorage.setItem('lm_solo_pronto',String(VER));
 }
}
// niente parte da sola: se una partita si avvicina all'ora vera, tutto il calendario va avanti di 60 giorni
const RIMANDA=`with v as (select 1 where (select min(inizio) from public.partite where stato='programmata' and not amichevole) < now()+interval '2 days'),
 p as (update public.partite set inizio=inizio+interval '60 days' where stato='programmata' and not amichevole and exists(select 1 from v) returning 1),
 s as (update public.stagioni set inizio=inizio+60 where stato='attiva' and exists(select 1 from v) returning 1)
 update public.prova_tempo set ultimo=ultimo+interval '60 days', giorno=giorno+60 where id=1 and exists(select 1 from v)`;
window.SOLO={apri,cancella,pronto,riprendi,
 esporta:()=>inCoda(esporta),cambiato:()=>cambiato,segna:v=>{cambiato=v},
 client:{from:lettura,rpc,
  auth:{getSession:async()=>({data:{session:{user:{id:uid,email:''}}}}),onAuthStateChange(){},signOut:async()=>{}},
  functions:{invoke:async()=>({data:null,error:{message:'Non disponibile nella carriera da solo'}})},
  storage:{from(){return{upload:async()=>({error:{message:'Non disponibile nella carriera da solo'}}),getPublicUrl:()=>({data:{publicUrl:''}})}}}},
 // chiamate interne (senza i limiti di un allenatore)
 avanti:()=>inCoda(async()=>{cambiato=true;await db.exec(RIMANDA);return chiama('solo_avanti',{},true)}),
 scegli:c=>inCoda(()=>{cambiato=true;return chiama('solo_scegli',{p_club:c},true)}),
 giro:()=>inCoda(async()=>{const q=`select concat((select count(*) from public.partite where stato='finita'),'/',(select count(*) from public.posta),'/',(select sum(soldi) from public.club where manager_id=$1)) x`,
   prima=(await uno(q,[uid])).x;await db.exec(RIMANDA);await chiama('solo_giro',{},true);if((await uno(q,[uid])).x!==prima)cambiato=true}),
 sql:(s,p)=>inCoda(()=>db.query(s,p))};
})();
