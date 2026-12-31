import {PGlite} from '@electric-sql/pglite';import fs from 'fs';
const db=new PGlite('/home/claude/offline/dati');await db.waitReady;const v=setInterval(()=>{},1000);
fs.mkdirSync('/tmp/finto',{recursive:true});
for(const t of ['nazioni','paesi','categorie','gironi','club','giocatori']){const j=(await db.query(`select coalesce(json_agg(x),'[]') j from public.${t} x`)).rows[0].j;fs.writeFileSync(`/tmp/finto/${t}.json`,JSON.stringify(j));console.log(t,j.length)}
clearInterval(v);await db.close();
