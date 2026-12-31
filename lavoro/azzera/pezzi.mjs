// Divide i 4 file dell'azzeramento in pezzi piccoli da incollare dal telefono.
export function istruzioni(s){const out=[];let i=0,da=0;const n=s.length;
 while(i<n){const c=s[i];
  if(c==='-'&&s[i+1]==='-'){const j=s.indexOf('\n',i);i=j<0?n:j+1}
  else if(c==='/'&&s[i+1]==='*'){const j=s.indexOf('*/',i+2);i=j<0?n:j+2}
  else if(c==="'"){const e=/[eE]/.test(s[i-1]||'');i++;while(i<n){if(e&&s[i]==='\\'){i+=2;continue}if(s[i]==="'"){if(s[i+1]==="'"){i+=2;continue}i++;break}i++}}
  else if(c==='"'){i=s.indexOf('"',i+1)+1||n}
  else if(c==='$'){const m=/^\$[A-Za-z_]*\$/.exec(s.slice(i,i+40));if(m){const j=s.indexOf(m[0],i+m[0].length);i=j<0?n:j+m[0].length}else i++}
  else if(c===';'){i++;out.push(s.slice(da,i).trim());da=i}
  else i++}
 if(s.slice(da).replace(/--[^\n]*/g,'').trim())out.push(s.slice(da).trim());
 return out}
// un insert lungo diventa più insert uguali con meno righe
export function spezza(x,righe=150){
 const m=/^([\s\S]*?\n\s*from \(values\n)([\s\S]*?)(\n\) v\([\s\S]*)$/.exec(x);
 if(!m||!/\ninsert into|^insert into/.test(x))return [x];
 const r=m[2].split('\n');if(r.length<=righe||!r.every(l=>l.startsWith('(')))return [x];
 const out=[];for(let i=0;i<r.length;i+=righe)out.push(m[1]+r.slice(i,i+righe).join('\n').replace(/,$/,'')+m[3]);
 return out}
export function pezzi(files,max=50000){
 const st=files.flatMap(istruzioni).flatMap(x=>spezza(x)),gr=[];let cur=[],peso=0;
 for(const x of st){const b=Buffer.byteLength(x);if(cur.length&&peso+b>max){gr.push(cur);cur=[];peso=0}cur.push(x);peso+=b}
 gr.push(cur);const N=gr.length;
 return gr.map((g,k)=>{const n=k+1;
  const prima=n===1?'':`do $p$ begin if (select max(n) from public.lm_azzera_passo) is distinct from ${n-1} then raise exception 'Fermo: ora tocca al pezzo %, non al ${n}', (select max(n)+1 from public.lm_azzera_passo); end if; end $p$;\n`;
  const dopo=n===1?`drop table if exists public.lm_azzera_passo;\ncreate table public.lm_azzera_passo(n int);\nalter table public.lm_azzera_passo enable row level security;\ninsert into public.lm_azzera_passo values (1);`
   :n<N?`insert into public.lm_azzera_passo values (${n});`:`drop table public.lm_azzera_passo;`;
  const fine=n<N?`select 'Pezzo ${n} di ${N} fatto' as esito;`:g.pop();
  return `-- La Scalata · azzeramento, pezzo ${n} di ${N}\n${prima}${g.join('\n')}\n${dopo}\n${fine}\n`})}
