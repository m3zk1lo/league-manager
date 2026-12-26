// tre proposte di logo per La Scalata, tutte quadrate (512x512)
const A=`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
<defs><linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#14241b"/><stop offset="1" stop-color="#0a0f0c"/></linearGradient>
<linearGradient id="sh" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#00d877"/><stop offset="1" stop-color="#00804f"/></linearGradient>
<linearGradient id="mt" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#cfe9db"/></linearGradient></defs>
<rect width="512" height="512" rx="112" fill="url(#bg)"/>
<g transform="translate(256 40) scale(.84) translate(-256 0)"><path d="M256 52 L420 104 L420 250 Q420 384 256 460 Q92 384 92 250 L92 104 Z" fill="url(#sh)"/>
<path d="M256 74 L400 120 L400 250 Q400 368 256 436 Q112 368 112 250 L112 120 Z" fill="#0d1a13"/>
<path d="M128 352 L206 240 L240 284 L300 178 L392 352 Z" fill="url(#mt)"/>
<path d="M300 178 L326 226 L310 220 L298 240 L284 214 Z" fill="#9fdcbc"/>
<path d="M150 352 Q210 330 236 300 Q262 270 300 196" stroke="#00c46a" stroke-width="9" fill="none" stroke-linecap="round" stroke-dasharray="2 18"/>
<g transform="translate(300 150)"><circle r="30" fill="#fff" stroke="#0d1a13" stroke-width="4"/><path d="M0 -12 L11 -4 L7 9 L-7 9 L-11 -4 Z" fill="#0d1a13"/><path d="M0 -12 L0 -29 M11 -4 L27 -10 M7 9 L17 23 M-7 9 L-17 23 M-11 -4 L-27 -10" stroke="#0d1a13" stroke-width="4"/></g>
</g><text x="256" y="468" text-anchor="middle" font-family="Inter,Arial" font-weight="900" font-size="46" fill="#ffffff" letter-spacing="6">LA SCALATA</text>
</svg>`;
const B=`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
<defs><linearGradient id="g" x1="0" y1="1" x2="1" y2="0"><stop offset="0" stop-color="#00804f"/><stop offset="1" stop-color="#00e080"/></linearGradient></defs>
<rect width="512" height="512" rx="112" fill="#0f0f0f"/>
<g fill="url(#g)"><rect x="96" y="318" width="76" height="98" rx="12"/><rect x="190" y="248" width="76" height="168" rx="12"/><rect x="284" y="176" width="76" height="240" rx="12"/></g>
<path d="M120 300 L230 220 L318 150 L400 96" stroke="#ffffff" stroke-width="14" fill="none" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M368 88 L412 86 L404 128" stroke="#ffffff" stroke-width="14" fill="none" stroke-linecap="round" stroke-linejoin="round"/>
<g transform="translate(400 300)"><circle r="54" fill="#fff"/><path d="M0 -22 L21 -7 L13 17 L-13 17 L-21 -7 Z" fill="#0f0f0f"/><path d="M0 -22 L0 -52 M21 -7 L50 -16 M13 17 L31 43 M-13 17 L-31 43 M-21 -7 L-50 -16" stroke="#0f0f0f" stroke-width="6"/></g>
<text x="256" y="474" text-anchor="middle" font-family="Inter,Arial" font-weight="900" font-size="40" fill="#00c46a" letter-spacing="8">LA SCALATA</text>
</svg>`;
const C=`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
<defs><radialGradient id="r" cx=".5" cy=".35" r=".8"><stop offset="0" stop-color="#1b3b2a"/><stop offset="1" stop-color="#070b09"/></radialGradient>
<linearGradient id="gd" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe27a"/><stop offset="1" stop-color="#d49b12"/></linearGradient></defs>
<rect width="512" height="512" rx="112" fill="url(#r)"/>
<circle cx="256" cy="214" r="170" fill="none" stroke="#00c46a" stroke-width="10"/>
<circle cx="256" cy="214" r="154" fill="none" stroke="#00c46a" stroke-width="3" opacity=".5"/>
<g transform="translate(-8 -46)"><path d="M150 330 L210 330 L210 290 L270 290 L270 250 L330 250 L330 210 L362 210" stroke="#ffffff" stroke-width="18" fill="none" stroke-linejoin="round" stroke-linecap="round"/>
<path d="M330 128 h64 v18 q0 40 -32 52 q-32 -12 -32 -52 z" fill="url(#gd)"/><rect x="352" y="196" width="20" height="18" fill="url(#gd)"/><rect x="340" y="212" width="44" height="10" rx="3" fill="url(#gd)"/>
<path d="M330 140 q-22 0 -22 22 q0 20 26 26" stroke="url(#gd)" stroke-width="7" fill="none"/><path d="M394 140 q22 0 22 22 q0 20 -26 26" stroke="url(#gd)" stroke-width="7" fill="none"/>
<g transform="translate(160 300)"><circle r="26" fill="#fff"/><path d="M0 -10 L10 -3 L6 8 L-6 8 L-10 -3 Z" fill="#0f0f0f"/></g>
</g><text x="256" y="440" text-anchor="middle" font-family="Inter,Arial" font-weight="900" font-size="46" fill="#ffffff" letter-spacing="5">LA SCALATA</text>
<text x="256" y="474" text-anchor="middle" font-family="Inter,Arial" font-weight="700" font-size="20" fill="#00c46a" letter-spacing="6">LEAGUE MANAGER</text>
</svg>`;
module.exports={A,B,C};
