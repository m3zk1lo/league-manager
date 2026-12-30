const lum=h=>{const[r,g,b]=[1,3,5].map(i=>parseInt(h.slice(i,i+2),16));return .3*r+.59*g+.11*b};
const hexDi=c=>'#'+c.map(v=>v.toString(16).padStart(2,'0')).join('');
function tingiKit(img,kit,quale){const c=document.createElement('canvas');c.width=img.width;c.height=img.height;const q=c.getContext('2d');q.drawImage(img,0,0);
 const d=q.getImageData(0,0,c.width,c.height),p=d.data,n=p.length/4,M=new Float32Array(n),L=new Float32Array(n),xs=[],ys=[];
 for(let i=0,j=0;j<n;j++,i+=4){const R=p[i],G=p[i+1],B=p[i+2];let m,l;
  if(quale==='dif'){if(!(B>30&&B-R>14&&B>=G))continue;m=lim(((B-R)/B-.25)/.25)*lim((B-R-14)/10);l=(.3*R+.5*G+.2*B)/105}
  else{if(!(R>50&&R-G>25&&B>G+4))continue;m=lim((B-G-4)/18)*lim((R-G-25)/20);l=(.3*R+.5*G+.2*B)/100}
  M[j]=m;L[j]=l;if(m>.5&&j%7===0){xs.push(j%c.width);ys.push(j/c.width|0)}}
 // il disegno si adatta alla maglia di quella foto
 const s=a=>a.slice().sort((x,y)=>x-y),X=s(xs),Y=s(ys),x0=X[X.length*.03|0]||0,x1=X[X.length*.97|0]||c.width,y0=Y[Y.length*.02|0]||0,y1=Y[Y.length*.98|0]||c.height;
 const cx=(x0+x1)/2,cy=(y0+y1)/2,w=x1-x0,h=y1-y0,passo=Math.min(w,h)/6.5;
 const rgb=h=>[1,3,5].map(i=>parseInt(h.slice(i,i+2),16)),A=rgb(kit.a),B=rgb(kit.b);
 const due={unita:()=>0,strisce:(x,y)=>Math.floor((x-cx)/passo+.5)&1,cerchi:(x,y)=>Math.floor((y-cy)/passo+.5)&1,meta:x=>x>cx?1:0,
  diagonale:(x,y)=>Math.abs((x-cx)+(y-cy))<passo*.9?1:0,petto:(x,y)=>Math.abs(y-(y0+h*.4))<passo*.6?1:0}[kit.d];
 for(let i=0,j=0;j<n;j++,i+=4){const m=M[j];if(!m)continue;const col=due(j%c.width,j/c.width|0)?B:A;for(let k=0;k<3;k++)p[i+k]=p[i+k]*(1-m)+Math.min(255,col[k]*Math.min(1.25,L[j]))*m}
 q.putImageData(d,0,0);return c}
const DISEGNI=[['','Foto originale'],['unita','Tinta unita'],['strisce','Strisce'],['cerchi','Cerchi'],['meta','Metà'],['diagonale','Diagonale'],['petto','Fascia petto']];
const DIVISE=[{d:'',a:'#c8102e',b:'#ffffff'},{d:'',a:'#0b2a5c',b:'#ffffff'}]; // [squadra che attacca, squadra che difende]
function vestiTutti(){coppia=0;const k=i=>DIVISE[i].d?{...DIVISE[i]}:null;COPPIE[0]=[k(1),k(0)];vesti();vestiEsu();vestiFallo();vestiDuro();vestiInf();vestiRig()}
function scegliDivise(){const box=document.getElementById('dv');if(!box)return;['Squadra che attacca','Squadra che difende'].forEach((t,i)=>{const r=document.createElement('div');r.className='r';r.style.alignItems='center';
 r.innerHTML=`<p style="width:100%;margin:4px 0">${t}</p><select style="font:inherit;padding:8px;border-radius:8px;background:#0f1d36;color:#fff;border:1px solid #1d3359">${DISEGNI.map(x=>`<option value="${x[0]}">${x[1]}</option>`).join('')}</select><input type="color" value="${DIVISE[i].a}" style="width:52px;height:40px;border:0;background:none"><input type="color" value="${DIVISE[i].b}" style="width:52px;height:40px;border:0;background:none">`;
 const[sel,c1,c2]=r.querySelectorAll('select,input');const cambia=e=>{if(e.target!==sel&&!sel.value)sel.value=i?'unita':'strisce';DIVISE[i]={d:sel.value,a:c1.value,b:c2.value};vestiTutti();parti()};sel.onchange=c1.oninput=c2.oninput=cambia;box.appendChild(r)})}
