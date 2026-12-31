// Salvataggio della carriera da solo: solo i dati (non il database intero), da mettere sul server.
// Vale in Node e nel browser: db = PGlite con il motore già caricato.
const elenco=async(db)=>(await db.query(`select n.nspname||'.'||c.relname t,
    (select string_agg(quote_ident(a.attname),',' order by a.attnum) from pg_attribute a where a.attrelid=c.oid and a.attnum>0 and not a.attisdropped and a.attgenerated='') col
  from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where c.relkind='r' and (n.nspname='public' or (n.nspname='auth' and c.relname='users')) order by 1`)).rows;

export async function esporta(db){
 const tabelle={};
 for(const {t,col} of await elenco(db)){
  const j=(await db.query(`select coalesce(json_agg(x),'[]')::text j from (select ${col} from ${t}) x`)).rows[0].j;
  if(j!=='[]')tabelle[t]=j}
 const sequenze=(await db.query(`select quote_ident(schemaname)||'.'||quote_ident(sequencename) s, last_value::text v from pg_sequences where last_value is not null`)).rows;
 return {formato:1,tabelle,sequenze}}

export async function ripristina(db,salva){
 if(salva.formato!==1)throw new Error('Salvataggio non riconosciuto');
 const T=await elenco(db),mancano=Object.keys(salva.tabelle).filter(t=>!T.some(x=>x.t===t));
 if(mancano.length)throw new Error('Tabelle che il motore non ha: '+mancano.join(', '));
 await db.exec('begin; set local session_replication_role = replica');
 try{
  await db.exec('truncate '+T.map(x=>x.t).join(', ')+' cascade');
  for(const {t,col} of T){const j=salva.tabelle[t];if(!j)continue;
   // solo le colonne presenti nel salvataggio: quelle aggiunte dopo tengono il valore di partenza
   const ha=Object.keys(JSON.parse(j)[0]),c=col.split(',').filter(n=>ha.includes(n.replace(/^"|"$/g,''))).join(',');
   await db.query(`insert into ${t} (${c}) overriding system value select ${c} from json_populate_recordset(null::${t}, $1::json)`,[j])}
  for(const {s,v} of salva.sequenze)await db.query('select setval($1::regclass, $2::bigint)',[s,v]);
  await db.exec('commit');
 }catch(e){await db.exec('rollback');throw e}}
