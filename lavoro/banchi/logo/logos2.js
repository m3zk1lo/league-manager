const ball=(x,y,r,c='#0d1a13')=>`<g transform="translate(${x} ${y})"><circle r="${r}" fill="#fff" stroke="${c}" stroke-width="${r*.12}"/><path d="M0 ${-r*.42} L${r*.4} ${-r*.13} L${r*.25} ${r*.34} L${-r*.25} ${r*.34} L${-r*.4} ${-r*.13} Z" fill="${c}"/><path d="M0 ${-r*.42} L0 ${-r*.95} M${r*.4} ${-r*.13} L${r*.9} ${-r*.32} M${r*.25} ${r*.34} L${r*.56} ${r*.78} M${-r*.25} ${r*.34} L${-r*.56} ${r*.78} M${-r*.4} ${-r*.13} L${-r*.9} ${-r*.32}" stroke="${c}" stroke-width="${r*.12}"/><circle r="${r}" fill="url(#bs)" opacity=".5"/></g>`;
const star=(x,y,r,f)=>{let p='';for(let i=0;i<10;i++){const a=-Math.PI/2+i*Math.PI/5,rr=i%2?r*.45:r;p+=(i?'L':'M')+(x+rr*Math.cos(a)).toFixed(1)+' '+(y+rr*Math.sin(a)).toFixed(1)}return `<path d="${p}Z" fill="${f}"/>`};
const defs=`<defs>
<linearGradient id="gold" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff2b0"/><stop offset=".45" stop-color="#f1c232"/><stop offset="1" stop-color="#a8740a"/></linearGradient>
<linearGradient id="grn" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#00e083"/><stop offset="1" stop-color="#006b42"/></linearGradient>
<linearGradient id="dk" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#173426"/><stop offset="1" stop-color="#07100b"/></linearGradient>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#0f5a3a"/><stop offset="1" stop-color="#062418"/></linearGradient>
<linearGradient id="snow" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#b9e5cf"/></linearGradient>
<linearGradient id="rock" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#3f6b55"/><stop offset="1" stop-color="#17352a"/></linearGradient>
<radialGradient id="bs" cx=".35" cy=".3" r=".8"><stop offset="0" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".45"/></radialGradient>
<radialGradient id="glow" cx=".5" cy=".4" r=".6"><stop offset="0" stop-color="#00c46a" stop-opacity=".35"/><stop offset="1" stop-color="#00c46a" stop-opacity="0"/></radialGradient>
<filter id="ds"><feDropShadow dx="0" dy="6" stdDeviation="6" flood-opacity=".55"/></filter>
<path id="rtop" d="M80 256 A176 176 0 0 1 432 256"/><path id="rbot" d="M62 256 A194 194 0 0 0 450 256"/>
<path id="arcb" d="M120 300 Q256 380 392 300"/>
</defs>`;
const mount=(dx=0,dy=0,s=1)=>`<g transform="translate(${dx} ${dy}) scale(${s})">
<path d="M70 300 L150 190 L190 235 L256 120 L340 260 L372 222 L442 300 Z" fill="url(#rock)"/>
<path d="M256 120 L292 182 L276 176 L262 196 L248 172 L232 186 Z" fill="url(#snow)"/><path d="M150 190 L170 218 L160 214 L150 226 L140 214 Z" fill="url(#snow)"/><path d="M372 222 L388 244 L376 240 L366 248 Z" fill="url(#snow)"/>
<path d="M256 120 L340 260 L300 260 Z" fill="#000" opacity=".22"/>
<path d="M96 300 Q170 286 208 254 Q238 228 250 196 Q256 176 262 150" stroke="#00e083" stroke-width="6" fill="none" stroke-linecap="round" stroke-dasharray="1 13"/>
<path d="M256 120 L256 78" stroke="#e5e7eb" stroke-width="5"/><path d="M258 80 L300 92 L258 106 Z" fill="#00c46a"/></g>`;
// D: stemma classico con alloro e nastro
let laur='';for(let i=0;i<9;i++){const t=i/8,a=(200+t*120)*Math.PI/180,x=256+190*Math.cos(a)*0.95,y=300+150*Math.sin(a)*-1;}
const leaves=side=>{let s='';for(let i=0;i<8;i++){const t=i/7,ang=Math.PI*(0.62+t*0.62),cx=256+(side*178)*Math.cos(ang-Math.PI/2)*-1,cy=286-178*Math.sin(ang-Math.PI/2)*-1;const x=256+side*(150+20*Math.sin(t*3.1))*Math.sin(Math.PI*(0.15+t*0.7)),y=410-t*300;const rot=side*(20+t*40);s+=`<ellipse cx="${x.toFixed(1)}" cy="${y.toFixed(1)}" rx="11" ry="25" fill="url(#gold)" transform="rotate(${rot.toFixed(0)} ${x.toFixed(1)} ${y.toFixed(1)})"/>`}return s};
const D=`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">${defs}
<rect width="512" height="512" rx="112" fill="url(#dk)"/><rect width="512" height="512" rx="112" fill="url(#glow)"/>
<g filter="url(#ds)">${leaves(-1)}${leaves(1)}
<path d="M256 60 L398 104 L398 240 Q398 360 256 432 Q114 360 114 240 L114 104 Z" fill="url(#gold)"/>
<path d="M256 76 L384 115 L384 240 Q384 350 256 416 Q128 350 128 240 L128 115 Z" fill="url(#sky)"/>
<clipPath id="cpD"><path d="M256 76 L384 115 L384 240 Q384 350 256 416 Q128 350 128 240 L128 115 Z"/></clipPath>
<g clip-path="url(#cpD)">${[0,1,2,3,4].map(i=>`<rect x="${128+i*52}" y="300" width="26" height="140" fill="#00985f" opacity=".55"/>`).join('')}<rect x="128" y="300" width="256" height="140" fill="#0a7a4c" opacity=".5"/>${mount(-6,24,1.03)}</g>
${star(206,96,11,'url(#gold)')}${star(256,88,14,'url(#gold)')}${star(306,96,11,'url(#gold)')}
${ball(256,340,34)}
<path d="M92 382 L140 370 L140 412 L92 424 L110 403 Z" fill="#00804f"/><path d="M420 382 L372 370 L372 412 L420 424 L402 403 Z" fill="#00804f"/>
<path d="M132 366 Q256 404 380 366 L380 412 Q256 450 132 412 Z" fill="url(#grn)" stroke="url(#gold)" stroke-width="3"/>
<text font-family="Inter,Arial" font-weight="900" font-size="31" fill="#fff" letter-spacing="3"><textPath href="#arcb" startOffset="50%" text-anchor="middle" dy="0">LA SCALATA</textPath></text></g>
</svg>`.replace('<path id="arcb" d="M120 300 Q256 380 392 300"/>','<path id="arcb" d="M140 396 Q256 430 372 396"/>');
// E: sigillo rotondo con scritta sul bordo
const E=`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">${defs}
<rect width="512" height="512" rx="112" fill="#0b0f0d"/><rect width="512" height="512" rx="112" fill="url(#glow)"/>
<g filter="url(#ds)"><circle cx="256" cy="256" r="216" fill="url(#gold)"/><circle cx="256" cy="256" r="206" fill="#0d1a13"/>
<circle cx="256" cy="256" r="152" fill="url(#sky)" stroke="url(#gold)" stroke-width="6"/>
<text font-family="Inter,Arial" font-weight="900" font-size="34" fill="url(#gold)" letter-spacing="5"><textPath href="#rtop" startOffset="50%" text-anchor="middle">LA SCALATA</textPath></text>
<text font-family="Inter,Arial" font-weight="800" font-size="24" fill="#00c46a" letter-spacing="6"><textPath href="#rbot" startOffset="50%" text-anchor="middle">LEAGUE MANAGER</textPath></text>
${star(96,262,12,'url(#gold)')}${star(416,262,12,'url(#gold)')}
<clipPath id="cpE"><circle cx="256" cy="256" r="149"/></clipPath><g clip-path="url(#cpE)">${mount(0,40,1)}<rect x="100" y="338" width="312" height="80" fill="#0a7a4c"/>${[0,1,2,3,4,5].map(i=>`<rect x="${100+i*52}" y="338" width="26" height="80" fill="#00985f"/>`).join('')}<path d="M100 338 L412 338" stroke="#fff" stroke-width="4" opacity=".8"/></g>
${ball(256,330,30)}</g>
</svg>`;
// F: monogramma LS nello scudo moderno
const F=`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">${defs}
<rect width="512" height="512" rx="112" fill="url(#dk)"/>
<g filter="url(#ds)"><path d="M256 46 L428 96 Q436 300 256 466 Q76 300 84 96 Z" fill="url(#grn)"/>
<path d="M256 66 L410 110 Q414 292 256 442 Q98 292 102 110 Z" fill="#0b1711"/>
<path d="M256 66 L410 110 Q414 292 256 442 Z" fill="#ffffff" opacity=".04"/>
<path d="M102 150 L410 150" stroke="url(#gold)" stroke-width="4"/>
<text x="256" y="132" text-anchor="middle" font-family="Inter,Arial" font-weight="900" font-size="19" fill="url(#gold)" letter-spacing="5">LEAGUE MANAGER</text>
<text x="208" y="330" text-anchor="middle" font-family="Inter,Arial" font-weight="900" font-size="190" fill="#ffffff" font-style="italic">L</text>
<text x="300" y="352" text-anchor="middle" font-family="Inter,Arial" font-weight="900" font-size="190" fill="url(#grn)" stroke="#0b1711" stroke-width="6" font-style="italic">S</text>
${ball(344,206,26)}
<path d="M150 380 L196 380 L196 362 L242 362 L242 344 L288 344" stroke="url(#gold)" stroke-width="8" fill="none" stroke-linejoin="round"/>
<text x="256" y="414" text-anchor="middle" font-family="Inter,Arial" font-weight="900" font-size="26" fill="#ffffff" letter-spacing="6">LA SCALATA</text></g>
</svg>`;
// G: coppa con la montagna incisa e raggi
let rays='';for(let i=0;i<16;i++){const a=i*Math.PI/8;rays+=`<path d="M256 210 L${256+300*Math.cos(a-.08)} ${210+300*Math.sin(a-.08)} L${256+300*Math.cos(a+.08)} ${210+300*Math.sin(a+.08)} Z" fill="#00c46a" opacity=".07"/>`}
const G=`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">${defs}
<clipPath id="cpR"><rect width="512" height="512" rx="112"/></clipPath><rect width="512" height="512" rx="112" fill="#0a0f0c"/><g clip-path="url(#cpR)">${rays}</g><rect width="512" height="512" rx="112" fill="url(#glow)"/>
<g filter="url(#ds)">
<path d="M150 92 L362 92 L362 150 Q362 270 256 300 Q150 270 150 150 Z" fill="url(#gold)"/>
<path d="M150 112 Q92 112 96 170 Q102 232 172 246" stroke="url(#gold)" stroke-width="18" fill="none"/><path d="M362 112 Q420 112 416 170 Q410 232 340 246" stroke="url(#gold)" stroke-width="18" fill="none"/>
<clipPath id="cpG"><path d="M164 104 L348 104 L348 150 Q348 258 256 286 Q164 258 164 150 Z"/></clipPath>
<g clip-path="url(#cpG)"><rect x="150" y="92" width="212" height="210" fill="#0d3a26"/>${mount(76,-20,.72)}</g>
<path d="M170 100 L190 100 L180 250 Z" fill="#fff" opacity=".25"/>
<rect x="236" y="298" width="40" height="44" fill="url(#gold)"/><path d="M200 342 L312 342 L326 372 L186 372 Z" fill="url(#gold)"/>
<rect x="150" y="372" width="212" height="28" rx="6" fill="#0d1a13" stroke="url(#gold)" stroke-width="4"/>
${star(256,66,16,'url(#gold)')}${star(214,72,10,'url(#gold)')}${star(298,72,10,'url(#gold)')}
${ball(256,240,24)}
<text x="256" y="390" text-anchor="middle" font-family="Inter,Arial" font-weight="900" font-size="15" fill="#00c46a" letter-spacing="4">LEAGUE MANAGER</text>
<text x="256" y="456" text-anchor="middle" font-family="Inter,Arial" font-weight="900" font-size="50" fill="#ffffff" letter-spacing="5">LA SCALATA</text></g>
</svg>`;
module.exports={D,E,F,G};
