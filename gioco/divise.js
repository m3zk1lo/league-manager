// Divise: prima, seconda, terza e portiere (modelli e colori; niente immagini né marchi)
(function(){
document.head.insertAdjacentHTML('beforeend',"<style>@font-face{font-family:KitNum;font-weight:800;src:url(font/numeri.woff2) format(\'woff2\');unicode-range:U+0000-00FF;font-display:swap}@font-face{font-family:KitNum;font-weight:800;src:url(font/numeri-ext.woff2) format(\'woff2\');unicode-range:U+0100-024F,U+1E00-1EFF;font-display:swap}@font-face{font-family:KitNome;font-weight:400;src:url(font/nomi.woff2) format(\'woff2\');unicode-range:U+0000-00FF;font-display:swap}@font-face{font-family:KitNome;font-weight:400;src:url(font/nomi-ext.woff2) format(\'woff2\');unicode-range:U+0100-024F,U+1E00-1EFF;font-display:swap}</style>");
const MOD=[['unita','Tinta unita'],['strisce','Strisce'],['fini','Righe fini'],['larghe','Due strisce'],['cerchi','Cerchi'],['meta','Metà'],['quarti','Quarti'],['centrale','Banda al centro'],['petto','Fascia petto'],['diagonale','Diagonale'],['vu','Scollo a V'],['spalle','Spalle'],['fianchi','Fianchi'],['sfumata','Sfumata'],['scacchi','Scacchi'],['gessato','Gessato']];
const MAN=[['base','Colore maglia'],['secondo','Secondo colore'],['modello','Come il modello']];
const COLL=[['giro','Girocollo'],['vu','A V'],['polo','Polo']];
const PAL=['#ffffff','#111111','#c8102e','#7a1f3d','#f26522','#ffd200','#c9a227','#1b7a3e','#7ed321','#6cabdd','#1d4f9c','#0b2a5c','#5b2c83','#e6449a','#8a8f98','#00a3a1'];
const RIGHE=new Set(['Atalanta','Inter','Juventus','Milan','Udinese','Sassuolo','Monza','Athletic Club','Atlético de Madrid','Newcastle United','Sunderland','Brentford','Southampton','Brighton & Hove Albion']);
const KIT=['1ª','2ª','3ª','Portiere'];
const near=(a,b)=>{const p=h=>[1,3,5].map(i=>parseInt(h.slice(i,i+2),16));const x=p(a),y=p(b);return Math.hypot(x[0]-y[0],x[1]-y[1],x[2]-y[2])<140};
function partenza([n,c1,c2]){
 const gk=['#7ed321','#ffd200','#f26522','#5b2c83','#00a3a1'].find(c=>!near(c,c1)&&!near(c,c2))||'#8a8f98';
 const chiaro=near(c1,'#ffffff')?c2:'#ffffff';
 const terzo=['#111111','#c9a227','#6cabdd','#5b2c83'].find(c=>!near(c,c1)&&!near(c,chiaro))||'#8a8f98';
 const k=(d,a,b,t,s,z,mn='base',co='giro')=>({d,a,b,t,s,z,mn,co});
 const prima=RIGHE.has(n)?k('strisce',c1,c2,c2,c2,c2,'modello'):k('unita',c1,c2,c2,near(c2,'#ffffff')?c1:c2,c1);
 return [prima,k('petto',chiaro,c1,c1,chiaro,chiaro,'base','vu'),k('fianchi',terzo,chiaro===terzo?c1:chiaro,c1,terzo,terzo,'base','vu'),k('unita',gk,'#111111','#111111',gk,gk)];
}
// ---------- disegno ----------
const TORSO='M74 34 C86 30 92 29 100 29 H100 C108 29 114 30 126 34 L150 43 C147 62 143 76 143 88 C142 120 140 150 145 196 C130 203 115 205 100 205 C85 205 70 203 55 196 C60 150 58 120 57 88 C57 76 53 62 50 43 Z';
const ML='M76 33 L50 43 C38 52 26 74 14 101 L41 114 C47 101 53 93 58 87 C58 70 62 48 76 33Z';
const MR='M124 33 L150 43 C162 52 174 74 186 101 L159 114 C153 101 147 93 142 87 C142 70 138 48 124 33Z';
function disegno(k){const b=k.b;let s='';
 const R=(x,y,w,h,f=b)=>`<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${f}"/>`;
 switch(k.d){
  case'strisce':for(const x of [62,87,112,137])s+=R(x-6,0,12.5,230);s+=R(12,0,12.5,230)+R(37,0,12.5,230)+R(162,0,12.5,230);break;
  case'fini':for(let x=15;x<200;x+=10)s+=R(x,0,3,230);break;
  case'larghe':s+=R(72,0,18,230)+R(110,0,18,230);break;
  case'cerchi':for(let y=40;y<210;y+=34)s+=R(0,y,200,17);break;
  case'meta':s+=R(100,0,100,230);break;
  case'quarti':s+=R(100,0,100,112)+R(0,112,100,118);break;
  case'centrale':s+=R(80,0,40,230);break;
  case'petto':s+=R(0,88,200,30);break;
  case'diagonale':s+=`<path d="M45 190 L130 25 L162 25 L77 190 L62 215 L32 215Z" fill="${b}"/>`;break;
  case'vu':s+=`<path d="M45 45 L100 112 L155 45 V70 L100 138 L45 70Z" fill="${b}"/>`;break;
  case'spalle':s+=`<path d="M0 0H200V58 Q150 74 100 56 Q50 74 0 58Z" fill="${b}"/>`;break;
  case'fianchi':s+=`<path d="M55 80 C66 110 66 160 58 210 L40 210 L40 80Z M145 80 C134 110 134 160 142 210 L160 210 L160 80Z" fill="${b}"/>`;break;
  case'sfumata':s+=`<rect width="200" height="230" fill="url(#sf)"/>`;break;
  case'scacchi':for(let y=0;y<230;y+=22)for(let x=(y/22%2)*22-10;x<200;x+=44)s+=R(x+2,y,22,22);break;
  case'gessato':for(let x=18;x<200;x+=12)s+=R(x,0,1.1,230);break;
 }return s}
let U=0;
function sfondi(u,p){return `<linearGradient id="lato${u}" x1="0" x2="1"><stop offset="0" stop-color="#000" stop-opacity=".42"/><stop offset=".17" stop-color="#000" stop-opacity=".08"/><stop offset=".38" stop-color="#fff" stop-opacity=".12"/><stop offset=".55" stop-color="#fff" stop-opacity="0"/><stop offset=".84" stop-color="#000" stop-opacity=".12"/><stop offset="1" stop-color="#000" stop-opacity=".45"/></linearGradient>
<linearGradient id="giu${u}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".1"/><stop offset=".6" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".22"/></linearGradient>
<pattern id="tes${u}" width="3" height="3" patternUnits="userSpaceOnUse"><circle cx="1" cy="1" r=".65" fill="#000" opacity=".16"/><circle cx="2.4" cy="2.4" r=".45" fill="#fff" opacity=".12"/></pattern>
<filter id="bl${u}" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="2.4"/></filter>`}
function maglia(k,club,dietro,u,P){
 const pezzo=(d,id,dentro,col)=>`<clipPath id="${id}"><path d="${d}"/></clipPath><path d="${d}" fill="${col}"/><g clip-path="url(#${id})">${dentro}<rect width="200" height="230" fill="url(#tes${u})"/><rect x="${id.startsWith('ml')?12:id.startsWith('mr')?124:50}" width="${id.startsWith('t')?100:64}" height="230" fill="url(#lato${u})"/><rect width="200" height="230" fill="url(#giu${u})"/></g><path d="${d}" fill="none" stroke="#000" stroke-opacity=".45" stroke-width=".9"/>`;
 const dm=k.mn==='modello'?disegno(k):'',cm=k.mn==='secondo'?k.b:k.a;
 let s=pezzo(ML,'ml'+u,dm,cm)+pezzo(MR,'mr'+u,dm,cm);
 s+=`<path d="M14 101 L41 114 L45 107 L18 93Z M186 101 L159 114 L155 107 L182 93Z" fill="${k.t}" stroke="#0007" stroke-width=".7"/>`;
 s+=pezzo(TORSO,'t'+u,disegno(k)+(dietro?stampa(k,u,P):''),k.a);
 // pieghe e cuciture
 s+=`<g clip-path="url(#t${u})"><g filter="url(#bl${u})" fill="none" stroke-linecap="round"><path d="M59 90 Q74 108 79 142 M141 90 Q127 105 123 134 M66 182 Q88 172 102 184 M112 191 Q128 180 140 184" stroke="#000" stroke-opacity=".28" stroke-width="5"/><path d="M66 90 Q80 110 83 138 M135 92 Q122 108 120 130 M72 188 Q90 179 100 189" stroke="#fff" stroke-opacity=".2" stroke-width="4"/></g></g>
 <path d="M76 33 C62 48 58 70 58 87 M124 33 C138 48 142 70 142 87" fill="none" stroke="#000" stroke-opacity=".35" stroke-width="1"/>
 <path d="M57 191 C72 198 86 200 100 200 C114 200 128 198 143 191" fill="none" stroke="#000" stroke-opacity=".3" stroke-width=".8" stroke-dasharray="2 1.6"/>`;
 if(dietro){
  s+=`<path d="M82 30 Q100 40 118 30" fill="none" stroke="${k.t}" stroke-width="6"/>`;
 }else{
  if(k.co==='vu')s+=`<path d="M82 30 L100 57 L118 30 Q100 40 82 30Z" fill="#0b1220"/><path d="M82 30 L100 57 L118 30" fill="none" stroke="${k.t}" stroke-width="6" stroke-linejoin="round"/>`;
  else if(k.co==='polo')s+=`<path d="M83 31 Q100 44 117 31 Q100 24 83 31Z" fill="#0b1220"/><path d="M100 46 V72" stroke="#000" stroke-opacity=".4" stroke-width="7"/><path d="M100 46 V72" stroke="${k.t}" stroke-width="4.5"/><circle cx="100" cy="55" r="1.4" fill="#0007"/><circle cx="100" cy="65" r="1.4" fill="#0007"/><path d="M84 29 L100 46 L86 53 L74 35Z M116 29 L100 46 L114 53 L126 35Z" fill="${k.t}" stroke="#0008" stroke-width=".9"/>`;
  else s+=`<path d="M82 30 Q100 52 118 30 Q100 40 82 30Z" fill="#0b1220"/><path d="M82 30 Q100 52 118 30" fill="none" stroke="${k.t}" stroke-width="6"/><path d="M84 33 Q100 50 116 33" fill="none" stroke="#000" stroke-opacity=".3" stroke-width=".8"/>`;
  s+=`<svg x="112" y="62" width="21" height="24" viewBox="0 0 21 24">${crest(club[1],club[2],'pieno',21,'classico',club[0])}</svg>`;
 }
 return s}
const stLum2=h=>{const n=parseInt(h.slice(1),16);return (.299*(n>>16)+.587*(n>>8&255)+.114*(n&255))/255};
// colore della stampa: bianco, nero o il secondo colore, sempre leggibile
function inchiostro(k){const l=stLum2,fondo=k.d==='meta'||k.d==='quarti'||k.d==='strisce'||k.d==='larghe'||k.d==='cerchi'||k.d==='scacchi'?(l(k.a)+l(k.b))/2:l(k.a);
 const t=fondo>.58?'#14161c':'#ffffff';
 const bordo=[k.b,k.a,k.t].find(c=>Math.abs(l(c)-l(t))>.3)||(t==='#ffffff'?'#14161c':'#ffffff');return[t,bordo]}
function stampa(k,u,P){const[t,o]=inchiostro(k),n=+P.num||10,nome=String(P.nome||'ROSSI').toUpperCase().slice(0,14).replace(/[<>&]/g,'');
 const w=Math.min(68,nome.length*9);
 return `<path id="arco${u}" d="M58 75 Q100 63 142 75" fill="none"/><g text-anchor="middle" fill="${t}" stroke="${o}" paint-order="stroke" stroke-linejoin="round"><text font-family="KitNome,sans-serif" font-size="17" letter-spacing=".8" stroke-width="1.6"><textPath href="#arco${u}" startOffset="50%" ${nome.length*9>68?`textLength="${w}" lengthAdjust="spacingAndGlyphs"`:''}>${nome}</textPath></text><text x="100" y="140" font-family="KitNum,sans-serif" font-weight="800" font-size="76" stroke-width="3.2">${n}</text></g>`}
function pant(k,u,dietro,P){const d='M62 0 H138 L151 68 Q130 76 108 72 L100 34 L92 72 Q70 76 49 68Z';
 return `<g transform="translate(0 208)"><clipPath id="p${u}"><path d="${d}"/></clipPath><path d="${d}" fill="${k.s}"/><g clip-path="url(#p${u})"><path d="M57 8 L50 70 M143 8 L150 70" stroke="${k.t}" stroke-width="5"/><rect width="200" height="90" fill="url(#tes${u})"/><rect x="49" width="102" height="90" fill="url(#lato${u})"/><g filter="url(#bl${u})" fill="none" stroke="#000" stroke-opacity=".35" stroke-width="4"><path d="M100 30 Q96 48 84 60 M100 30 Q105 46 117 58 M66 20 Q72 40 68 62 M134 20 Q128 42 133 62"/></g></g>${dietro?'':`<text x="70" y="58" font-family="KitNum,sans-serif" font-weight="800" font-size="19" text-anchor="middle" fill="${stLum2(k.s)>.58?'#14161c':'#ffffff'}">${+P.num||10}</text>`}<rect x="62" y="0" width="76" height="8" fill="#000" opacity=".22"/>${dietro?'':`<path d="M96 7 Q93 18 90 22 M104 7 Q107 18 111 21" stroke="#fff" stroke-opacity=".8" stroke-width="1.4" fill="none"/>`}<path d="M100 8 V34" stroke="#000" stroke-opacity=".35"/><path d="${d}" fill="none" stroke="#000" stroke-opacity=".45" stroke-width=".9"/></g>`}
function calze(k,u){const uno=(x,id)=>{const d=`M${x} 0 h28 C${x+32} 22 ${x+25} 44 ${x+22} 66 L${x+22} 74 Q${x+22} 82 ${x+10} 83 H${x+2} Q${x-4} 82 ${x+2} 76 L${x+7} 66 C${x+3} 44 ${x-4} 22 ${x} 0Z`;
  return `<clipPath id="${id}"><path d="${d}"/></clipPath><path d="${d}" fill="${k.z}"/><g clip-path="url(#${id})"><rect x="${x-6}" y="0" width="42" height="13" fill="${k.t}"/><path d="${[18,23,28].map(y=>`M${x-4} ${y}h38`).join(' ')}" stroke="#000" stroke-opacity=".14" stroke-width="1.2"/><rect width="200" height="90" fill="url(#tes${u})"/><rect x="${x-3}" width="34" height="90" fill="url(#lato${u})"/></g><path d="M${x} 13h28" stroke="#000" stroke-opacity=".35"/><path d="${d}" fill="none" stroke="#000" stroke-opacity=".45" stroke-width=".9"/>`};
 return `<g transform="translate(0 290)">${uno(57,'za'+u)}${uno(115,'zb'+u)}</g>`}
function svg(k,club,dietro,soloMaglia,P={}){const u=++U;
 return `<svg class="kit" viewBox="${soloMaglia?'8 20 184 192':'6 20 188 362'}" aria-hidden="true" width="100%"><defs>${sfondi(u)}<linearGradient id="sf" x1="0" y1="0" x2="0" y2="1"><stop offset=".25" stop-color="${k.b}" stop-opacity="0"/><stop offset=".85" stop-color="${k.b}"/></linearGradient></defs>${soloMaglia?'':`<ellipse cx="100" cy="378" rx="72" ry="4" fill="#000" opacity=".35"/>`}${maglia(k,club,dietro,u,P).replaceAll('url(#sf)','url(#sf'+u+')')}${soloMaglia?'':pant(k,u,dietro,P)+calze(k,u)}</svg>`.replace('id="sf"',`id="sf${u}"`)}

const elenco=c=>[c.nome,String(c.colore1||'#1f4fd6'),String(c.colore2||'#ffffff')];
// le quattro divise di un club: quelle salvate, se no quelle di partenza
function di(c){return partenza(elenco(c)).map((k,i)=>c.divise?.[i+1]||k)}
// ---- la divisa di ogni partita ----
const rgb=h=>[1,3,5].map(i=>parseInt(h.slice(i,i+2),16));
const dist=(a,b)=>{const x=rgb(a),y=rgb(b);return Math.hypot(x[0]-y[0],x[1]-y[1],x[2]-y[2])};
const DUE=['strisce','larghe','cerchi','meta','quarti','scacchi'];
const tinte=k=>DUE.includes(k.d)?[k.a,k.b]:[k.a];
const stacco=(a,b)=>Math.min(...tinte(a).flatMap(x=>tinte(b).map(y=>dist(x,y))));
const simili=(a,b)=>stacco(a,b)<110;
// A, B = le 4 divise di casa e ospiti; sc, so = scelte (1..3) o niente. In casa la 1ª; se si confondono cambiano gli ospiti
function usate(A,B,sc,so){const h=(sc||1)-1;let a=so?so-1:[0,1,2].find(i=>!simili(A[h],B[i]));
 if(a==null)a=[0,1,2].sort((x,y)=>stacco(A[h],B[y])-stacco(A[h],B[x]))[0];
 let cambiata=false;if(simili(A[h],B[a])){const alt=[0,1,2].find(i=>!simili(A[h],B[i]));if(alt!=null){a=alt;cambiata=!!so}}
 const gk=L=>[L[3]].concat([['#ffd200','#111111'],['#f26522'],['#e6449a']].map(([c,b])=>({...L[3],a:c,b:b||L[3].b,s:c,z:c}))).find(k=>[A[h],B[a]].every(m=>!simili(k,m)))||L[3];
 const g0=gk(A);let g1=gk(B);if(simili(g0,g1))g1={...g1,a:'#8a8f98',s:'#8a8f98',z:'#8a8f98'};
 return{n:[h,a],k:[A[h],B[a]],gk:[g0,g1],cambiata}}
const fondo=k=>DUE.includes(k.d)?`repeating-linear-gradient(90deg,${k.a} 0 10px,${k.b} 10px 20px)`:k.a;
// maglietta piccola con il numero, per gli elenchi della partita (sempre lo stesso testo: la pagina non si ridisegna)
const MINI={};
function mini(k,n,w=22){const key=JSON.stringify(k)+'|'+n+'|'+w;if(MINI[key])return MINI[key];const u='mi'+(++U),d=TORSO+ML+MR;
 return MINI[key]=`<svg viewBox="12 26 176 182" width="${w}" height="${w}" style="flex:none"><defs><clipPath id="${u}"><path d="${d}"/></clipPath><linearGradient id="sf${u}" x1="0" y1="0" x2="0" y2="1"><stop offset=".25" stop-color="${k.b}" stop-opacity="0"/><stop offset=".85" stop-color="${k.b}"/></linearGradient></defs><path d="${d}" fill="${k.a}"/><g clip-path="url(#${u})">${disegno(k).replace('url(#sf)',`url(#sf${u})`)}</g><path d="${d}" fill="none" stroke="#ffffff66" stroke-width="6"/><text x="100" y="152" text-anchor="middle" font-family="KitNum,sans-serif" font-weight="800" font-size="100" fill="#fff" stroke="#000" stroke-width="12" paint-order="stroke">${n}</text></svg>`}
window.DIV={usate,simili,fondo,mini,MOD,MAN,COLL,PAL,di,base:c=>partenza(elenco(c)),svg:(k,c,o={})=>svg(k,elenco(c),o.dietro,o.solo,o)};
document.fonts?.load('800 20px KitNum');document.fonts?.load('20px KitNome');
})();
