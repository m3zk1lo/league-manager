/* League Manager · Arena: azioni giocabili viste da dietro il giocatore (tiro, rigore, punizione, parata, contrasto) */
(function(){
'use strict';
const W = 720, H = 405, F = 655, CH = 1.7, HOR = 140; let ZC = 18, CX = 0; /* camera dietro al pallone */
const clamp = (v, a, b) => Math.max(a, Math.min(b, v)), rnd = (a, b) => a + Math.random() * (b - a), L = (a, b, u) => a + (b - a) * u;
let CROWD = null;
const HZ = 160; function crowd(){ if (CROWD) return CROWD; const c = document.createElement('canvas'); c.width = W; c.height = HZ; const x = c.getContext('2d');
  const g = x.createLinearGradient(0, 0, 0, HZ); g.addColorStop(0, '#0b1324'); g.addColorStop(1, '#25324a'); x.fillStyle = g; x.fillRect(0, 0, W, HZ);
  let s = 11; const r = () => (s = (s * 16807) % 2147483647) / 2147483647; const cols = ['#cbd5e1', '#94a3b8', '#e2e8f0', '#1d4f91', '#c8102e', '#f5d400', '#ffffff', '#0b8a3e'];
  for (let y = 18; y < HZ - 26; y += 4) for (let xx = 0; xx < W; xx += 4){ if (r() < .75){ x.globalAlpha = .25 + r() * .6; x.fillStyle = cols[Math.floor(r() * cols.length)]; x.fillRect(xx, y, 2.5, 2.5); } }
  x.globalAlpha = 1; [[90, 10], [630, 10], [360, 4]].forEach(([lx, ly]) => { const rg = x.createRadialGradient(lx, ly, 2, lx, ly, 90); rg.addColorStop(0, '#ffffffcc'); rg.addColorStop(1, '#ffffff00'); x.fillStyle = rg; x.fillRect(lx - 90, 0, 180, 100); });
  x.fillStyle = '#0e1726'; x.fillRect(0, HZ - 24, W, 18); x.fillStyle = '#00c389'; x.font = '800 11px Inter,sans-serif'; for (let xx = 14; xx < W; xx += 150) x.fillText('LEAGUE MANAGER', xx, HZ - 11);
  CROWD = c; return c; }
/* proiezione: profondità z (metri dalla porta) -> y e scala */
const P = (xm, z) => { const d = Math.max(.6, ZC - z); return {x: W / 2 + F * (xm - CX) / d, y: HOR + F * CH / d, k: 1 / d, d}; }, SC = d => F * 1.85 / d / 125, BR = d => F * .11 / d;
function pitch(x, dist){ const gy = P(0, 0).y, gl = P(0, -2).y; x.drawImage(crowd(), 0, 0, W, gl); const g = x.createLinearGradient(0, gl, 0, H); g.addColorStop(0, '#3a9c47'); g.addColorStop(1, '#5cc35a'); x.fillStyle = g; x.fillRect(0, gl, W, H - gl);
  for (let z = -2; z < ZC; z += 3){ const a = P(0, z), b = P(0, z + 1.5); if (a.y > H) break; x.fillStyle = '#ffffff0d'; x.fillRect(0, a.y, W, Math.min(H, b.y) - a.y); }
  x.strokeStyle = '#ffffffcc'; x.lineWidth = 2; const ln = pts => { x.beginPath(); pts.forEach(([xm, z], i) => { const q = P(xm, z); i ? x.lineTo(q.x, q.y) : x.moveTo(q.x, q.y); }); x.stroke(); };
  ln([[-40, 0], [40, 0]]); ln([[-20.15, 0], [-20.15, 16.5], [20.15, 16.5], [20.15, 0]]); ln([[-9.16, 0], [-9.16, 5.5], [9.16, 5.5], [9.16, 0]]);
  const sp = P(0, 11); x.fillStyle = '#fff'; x.beginPath(); x.ellipse(sp.x, sp.y, 4 * sp.k * 2, 2 * sp.k * 2, 0, 0, 7); x.fill(); }
const GOAL = () => { const a = P(-3.66, 0), b = P(3.66, 0), h = F * 2.44 / a.d; return {x0: a.x, x1: b.x, y0: a.y - h, y1: a.y, w: b.x - a.x, h}; };
function goalDraw(x){ const g = GOAL(); x.fillStyle = '#ffffff10'; x.fillRect(g.x0, g.y0, g.w, g.h); x.strokeStyle = '#ffffff30'; x.lineWidth = 1; for (let i = g.x0; i <= g.x1; i += 7){ x.beginPath(); x.moveTo(i, g.y0); x.lineTo(i, g.y1); x.stroke(); } for (let j = g.y0; j <= g.y1; j += 7){ x.beginPath(); x.moveTo(g.x0, j); x.lineTo(g.x1, j); x.stroke(); }
  x.strokeStyle = '#fff'; x.lineWidth = 5; x.beginPath(); x.moveTo(g.x0, g.y1); x.lineTo(g.x0, g.y0); x.lineTo(g.x1, g.y0); x.lineTo(g.x1, g.y1); x.stroke(); }
/* omino: dietro (spalle) o davanti, con maglia, numero e nome */
function man(x, cx, by, s, o){ const sh = o.col || '#1d4f91', sk = '#f0c19a', kick = o.kick || 0; x.save(); x.translate(cx, by); x.rotate(o.rot || 0); x.scale(s, s);
  x.fillStyle = '#0006'; x.beginPath(); x.ellipse(0, 0, 26, 7, 0, 0, 7); x.fill();
  x.strokeStyle = o.sock || '#111'; x.lineWidth = 9; x.lineCap = 'round'; x.beginPath(); x.moveTo(-7, -44); x.lineTo(-9, -4); x.moveTo(7, -44); x.lineTo(7 + kick * 22, -6 - kick * 18); x.stroke();
  x.fillStyle = '#111'; x.beginPath(); x.ellipse(-9, -2, 7, 4, 0, 0, 7); x.ellipse(7 + kick * 22, -4 - kick * 18, 7, 4, 0, 0, 7); x.fill();
  x.fillStyle = o.shorts || '#0e1726'; x.fillRect(-15, -60, 30, 18);
  x.fillStyle = sh; x.beginPath(); x.roundRect ? x.roundRect(-18, -104, 36, 48, 8) : x.rect(-18, -104, 36, 48); x.fill();
  x.strokeStyle = sh; x.lineWidth = 9; const ar = o.arms || 0; x.beginPath(); x.moveTo(-17, -98); x.lineTo(-28 - ar * 16, -66 - ar * 40); x.moveTo(17, -98); x.lineTo(28 + ar * 16, -66 - ar * 40); x.stroke();
  x.fillStyle = sk; x.beginPath(); x.arc(-28 - ar * 16, -64 - ar * 40, 4.5, 0, 7); x.arc(28 + ar * 16, -64 - ar * 40, 4.5, 0, 7); x.fill();
  x.fillStyle = sk; x.beginPath(); x.arc(0, -114, 11, 0, 7); x.fill(); x.fillStyle = o.hair || '#2a1d14'; x.beginPath(); o.back ? x.arc(0, -115, 11, 0, 7) : x.arc(0, -119, 10, Math.PI, 0); x.fill();
  if (o.back && o.num != null){ x.fillStyle = o.ink || '#fff'; x.font = '800 22px Inter,sans-serif'; x.textAlign = 'center'; x.fillText(o.num, 0, -66); if (o.name){ x.font = '800 8px Inter,sans-serif'; x.fillText(String(o.name).toUpperCase().slice(0, 12), 0, -92); } }
  x.restore(); }
function ball(x, bx, by, r){ x.fillStyle = '#0004'; x.beginPath(); x.ellipse(bx, by + r * .9, r * 1.1, r * .35, 0, 0, 7); x.fill(); const g = x.createRadialGradient(bx - r * .3, by - r * .3, 1, bx, by, r); g.addColorStop(0, '#fff'); g.addColorStop(1, '#cfd6e0'); x.fillStyle = g; x.beginPath(); x.arc(bx, by, r, 0, 7); x.fill(); x.fillStyle = '#111'; x.beginPath(); x.arc(bx + r * .2, by, r * .3, 0, 7); x.fill(); }
const ink = c => /^#(?:[0-6]|[89ab][0-9a-f]{0,1}[0-4])/i.test(c) ? '#fff' : '#0e1726';
/* ================= gioco ================= */
function play(cv, o){ return new Promise(resolve => {
  const dpr = Math.min(2, window.devicePixelRatio || 1); cv.width = W * dpr; cv.height = H * dpr; const x = cv.getContext('2d'); x.setTransform(dpr, 0, 0, dpr, 0, 0);
  const mode = o.mode, skill = clamp(o.skill ?? 60, 20, 99), opp = clamp(o.opp ?? 60, 20, 99), lim = o.lim || 10, me = o.me || '#1d4f91', op = o.op || '#c8102e';
  const dist = mode === 'rigore' ? 11 : mode === 'punizione' ? rnd(19, 24) : mode === 'uno' ? 8 : mode === 'tiro' ? rnd(13, 20) : 11, side = mode === 'rigore' ? 0 : mode === 'punizione' ? rnd(-6, 6) : mode === 'parata' || mode === 'uno' ? rnd(-3, 3) : rnd(-7, 7);
  ZC = (mode === 'contrasto' ? 9 : dist) + 7; CX = mode === 'contrasto' || mode === 'parata' ? 0 : side;
  const S = {t: 0, ph: 'aim', drag: null, aim: null, fly: null, res: null, kx: 0, kdive: 0, kdy: 0, wall: mode === 'punizione', tack: null, att: null};
  const hint = t => o.onHint && o.onHint(t);
  hint({tiro: 'Tocca uno dei 6 bersagli nella porta: il pallone va lì. Gli angoli sono più difficili da parare.', uno: 'Sei solo davanti al portiere: tocca il bersaglio lontano da lui.', rigore: 'Tocca il bersaglio dove calciare: il portiere prova a indovinare.', punizione: 'Tocca un bersaglio: quelli in alto scavalcano la barriera.', parata: 'Sei il portiere: appena parte il tiro tocca il bersaglio dove tuffarti.', contrasto: 'Quando l’attaccante entra nel cerchio verde, tocca il pulsante del lato dove scarta (la freccia gialla).'}[mode]);
  let last = performance.now(), stop = false;
  const G = () => GOAL(), B0 = () => { const q = P(side, dist); return {x: q.x, y: q.y - BR(q.d) * .8, r: BR(q.d), k: q.k, d: q.d}; };
  /* il tiratore (attacco) o l'avversario (parata) */
  function shoot(tx, ty, curve, who){ const g = G(), b = B0(); const err = who === 'cpu' ? rnd(-1, 1) * 18 : (1 - skill / 100) * 34 + 4; const ex = tx + rnd(-err, err), ey = ty + rnd(-err * .7, err * .7);
    S.fly = {u: 0, d: clamp(.55 + dist / 60, .5, 1.1) * (who === 'cpu' ? (1.15 - opp / 400) * 1.3 : 1), x0: b.x, y0: b.y, r0: b.r, x1: ex, y1: ey, cv: curve, who}; S.ph = 'fly';
    /* il portiere (CPU) decide dove tuffarsi */
    if (who !== 'cpu'){ const react = .22 + (100 - opp) / 300, tc = ex < g.x0 + g.w / 3 ? 0 : ex > g.x0 + g.w * 2 / 3 ? 2 : 1, oc = [0, 1, 2].filter(c => c !== tc), guess = Math.random() < (mode === 'rigore' ? .12 : mode === 'uno' ? .2 : .26) + opp / 500 ? ex + rnd(-12, 12) : g.x0 + g.w * [.16, .5, .84][Math.random() < .2 ? tc : oc[Math.floor(Math.random() * 2)]];
      S.kplan = {at: react * S.fly.d * 1.4, x: clamp(guess, g.x0, g.x1), y: clamp(ey, g.y0 + 10, g.y1)}; } }
  const ZONES = () => { const g = G(), o2 = []; for (let r2 = 0; r2 < 2; r2++) for (let c2 = 0; c2 < 3; c2++) o2.push({x: g.x0 + g.w * [.16, .5, .84][c2], y: g.y0 + g.h * [.3, .74][r2], top: r2 === 0}); return o2; };
  const nearZ = p => { let b = null, bd = 1e9; ZONES().forEach(z => { const d = Math.hypot(z.x - p.x, z.y - p.y); if (d < bd){ bd = d; b = z; } }); return b; };
  function finish(res){ if (S.res) return; S.res = res; S.ph = 'done'; setTimeout(() => { stop = true; resolve({res}); }, 1100); }
  function judge(){ const g = G(), f = S.fly, bx = f.x1 + f.cv, by = f.y1; const inG = bx > g.x0 + 3 && bx < g.x1 - 3 && by > g.y0 + 3 && by < g.y1, post = !inG && (Math.abs(bx - g.x0) < 7 || Math.abs(bx - g.x1) < 7 || Math.abs(by - g.y0) < 6) && by < g.y1 + 4 && by > g.y0 - 8 && bx > g.x0 - 8 && bx < g.x1 + 8;
    if (f.who === 'cpu'){ const kx = g.x0 + g.w / 2 + S.kx, ky = g.y1 - 24 - S.kdy, reach = 42 + skill * .35; const saved = S.dived && Math.hypot(bx - kx, by - ky) < reach; return finish(!inG ? (post ? 'palo_c' : 'fuori_c') : saved ? 'salvo' : 'subito'); }
    if (f.wallHit) return finish('barriera'); if (!inG) return finish(post ? 'palo' : 'fuori');
    const kx = g.x0 + g.w / 2 + S.kx, ky = g.y1 - 24 - S.kdy, reach = g.w * (.12 + opp / 1000), corner = Math.min(bx - g.x0, g.x1 - bx) < g.w * .24 && by < g.y0 + g.h * .5; finish(Math.hypot(bx - kx, by - ky) < reach * (corner ? .55 : 1) ? 'parata' : 'gol'); }
  /* input */
  const pt = e => { const r = cv.getBoundingClientRect(); return {x: (e.clientX - r.left) / r.width * W, y: (e.clientY - r.top) / r.height * H}; };
  cv.onpointerdown = e => { if (S.ph === 'done') return; const p = pt(e); cv.setPointerCapture && cv.setPointerCapture(e.pointerId);
    if (mode === 'parata'){ if (S.fly && !S.dived){ const g = G(), z = nearZ(p); S.dived = true; S.pick = z; S.dtx = z.x - (g.x0 + g.w / 2); S.dty = clamp(g.y1 - z.y - 24, 0, g.h); } return; }
    if (mode === 'contrasto'){ if (S.tack || !S.att) return; const sd = p.x < W / 2 ? -1 : 1, inR = S.att.z > 4.2 && S.att.z < 8.2, okSide = sd === S.att.dir; S.tack = {u: 0, side: sd}; finish(inR && okSide ? (Math.random() < .12 ? 'fallo' : 'recupero') : S.att.z <= 4.2 ? 'saltato' : !okSide ? 'saltato' : Math.random() < .5 ? 'fallo' : 'saltato'); return; }
    if (S.ph !== 'aim') return; const z = nearZ(p); S.pick = z; kick(z.x, z.y, 0); };
  cv.onpointermove = e => { if (!S.drag) return; S.drag.pts.push(pt(e)); };
  cv.onpointerup = e => { if (!S.drag || S.ph !== 'aim') return; const p = pt(e), d = S.drag; S.drag = null; const g = G();
    if (p.y > d.y0 - 12 && Math.abs(p.x - d.x0) < 12){ /* tocco semplice: mira dove hai toccato */ if (p.y > g.y1 + 40) return; return kick(p.x, p.y, 0); }
    /* swipe: direzione dal punto di partenza, curva dallo scarto del percorso */ const mid = d.pts[Math.floor(d.pts.length / 2)] || p, lineX = (d.x0 + p.x) / 2, curve = clamp((mid.x - lineX) * -1.2, -70, 70);
    const tx = L(d.x0, p.x, 1) + (p.x - d.x0) * .4, ty = p.y - (d.y0 - p.y) * .25; kick(tx, ty, curve); };
  function kick(tx, ty, curve){ S.ph = 'kick'; S.kickT = 0; S.pend = {tx, ty, curve}; }
  function loop(now){ if (stop) return; const dt = Math.min(.05, (now - last) / 1000); last = now; S.t += dt; const g = G(), b = B0();
    pitch(x, dist); goalDraw(x);
    /* portiere */ const kcol = mode === 'parata' ? (o.gk || '#22c55e') : '#f5b301';
    if (S.kplan && S.fly && S.fly.u * S.fly.d > S.kplan.at && !S.kgo){ S.kgo = 1; S.ktx = S.kplan.x - (g.x0 + g.w / 2); S.kty = clamp(g.y1 - S.kplan.y - 24, 0, g.h); }
    if (S.kgo){ S.kx += (S.ktx - S.kx) * Math.min(1, dt * 9); S.kdy += (S.kty - S.kdy) * Math.min(1, dt * 9); }
    if (mode === 'parata' && S.dived){ S.kx += (S.dtx - S.kx) * Math.min(1, dt * (6 + skill / 20)); S.kdy += (S.dty - S.kdy) * Math.min(1, dt * (6 + skill / 20)); }
    if (mode !== 'contrasto'){ const kx = g.x0 + g.w / 2 + S.kx, rot = clamp(S.kx / (g.w * .5), -1, 1) * 1.1; man(x, kx, g.y1 - S.kdy * .7 + 2, SC(ZC - .4), {col: kcol, arms: .3 + Math.min(1, Math.abs(S.kx) / 40), rot, back: false}); }
    /* barriera */ if (S.wall){ const wq = P(side * (1 - 9.15 / dist), dist - 9.15), sc = SC(wq.d), pw = F * .55 / wq.d; S.wallBox = {x0: wq.x - pw * 2, x1: wq.x + pw * 2, top: wq.y - 125 * sc * .92}; for (let i = 0; i < 4; i++) man(x, wq.x + (i - 1.5) * pw, wq.y, sc, {col: op, arms: 0, back: false}); }
    if (mode === 'contrasto'){ if (!S.att) S.att = {z: 0, dir: Math.random() < .5 ? -1 : 1, v: 2.2 + opp / 60}; const a = S.att; if (S.ph !== 'done') a.z += a.v * dt; const inW = a.z > 4.2 && a.z < 8.2, q = P(a.dir * Math.max(0, a.z - 5) * .7, a.z), sc = SC(q.d);
      const cq = P(0, 6.2); x.strokeStyle = inW ? '#00c389' : '#ffffff66'; x.lineWidth = 5; x.beginPath(); x.ellipse(cq.x, cq.y, F * 2.2 / cq.d, F * .5 / cq.d, 0, 0, 7); x.stroke();
      if (a.z > 3.2 && S.ph !== 'done'){ x.fillStyle = '#ffd34d'; x.font = '900 30px Inter,sans-serif'; x.textAlign = 'center'; x.fillText(a.dir < 0 ? '◀' : '▶', q.x + a.dir * 70, q.y - 125 * sc - 10); }
      man(x, q.x, q.y, sc, {col: op, arms: .2, back: false, kick: Math.abs(Math.sin(S.t * 9)) * .35}); ball(x, q.x + 18 * sc, q.y - BR(q.d) * .8, BR(q.d));
      const mq = P(-1.7 + (S.tack ? S.tack.side * 1.2 : 0), 9.8); man(x, mq.x, mq.y, SC(mq.d), {col: me, num: o.num, name: o.name, back: true, ink: ink(me), kick: S.tack ? .9 : 0, rot: S.tack ? S.tack.side * .5 : 0});
      if (a.z >= 9 && S.ph !== 'done') finish('saltato'); }
    else {
      /* pallone e tiratore */ if (S.ph === 'kick'){ S.kickT += dt * 3.2; if (S.kickT >= 1){ const pd = S.pend; shoot(pd.tx, pd.ty, pd.curve, 'me'); } }
      if (mode === 'parata' && !S.fly && S.t > 1.1 + Math.random() * .02){ if (!S.cpuAt) S.cpuAt = S.t + rnd(.2, 1); if (S.t > S.cpuAt){ const tz = [g.x0 + g.w * rnd(.08, .3), g.x0 + g.w * rnd(.4, .6), g.x0 + g.w * rnd(.7, .92)][Math.floor(Math.random() * 3)]; shoot(tz, g.y0 + g.h * rnd(.15, .85), rnd(-25, 25), 'cpu'); } }
      const shooterBack = mode !== 'parata', sq = P(side + (side > 0 ? 1.4 : -1.4), dist + .7); const kk = S.ph === 'kick' ? Math.sin(Math.min(1, S.kickT) * Math.PI) : S.fly && S.fly.u < .25 ? .8 : 0;
      if (shooterBack) man(x, sq.x + kk * 60, sq.y, SC(sq.d), {col: me, num: o.num, name: o.name, back: true, ink: ink(me), kick: kk}); else { const oq = P(side - .5, dist - .6); man(x, oq.x, oq.y, SC(oq.d), {col: op, back: false, kick: S.fly && S.fly.u < .3 ? .8 : 0}); }
      if (S.fly){ const f = S.fly; f.u = Math.min(1, f.u + dt / f.d); const e = f.u, bx = L(f.x0, f.x1, e) + Math.sin(e * Math.PI) * f.cv * .9 + f.cv * e * e, by = L(f.y0, f.y1, e) - Math.sin(e * Math.PI) * (30 + (f.y0 - f.y1) * .2), r = L(f.r0, BR(ZC), Math.pow(e, .6));
        if (S.wall && !f.wallChk && e > .45){ f.wallChk = 1; const wb = S.wallBox; if (bx > wb.x0 && bx < wb.x1 && by > wb.top) f.wallHit = true; }
        ball(x, bx, by, r); if (f.u >= 1 && !S.res){ f.x1 = f.x1; f.cv = f.cv * 2 * 0 + (bx - f.x1); judge(); } }
      else ball(x, b.x, b.y, b.r);
      if (S.drag && S.drag.pts.length > 1){ x.strokeStyle = '#7ef0c6'; x.lineWidth = 4; x.beginPath(); S.drag.pts.forEach((q, i) => i ? x.lineTo(q.x, q.y) : x.moveTo(q.x, q.y)); x.stroke(); const q = S.drag.pts[S.drag.pts.length - 1]; x.strokeStyle = '#38bdf8'; x.lineWidth = 3; x.beginPath(); x.arc(q.x, q.y, 14, 0, 7); x.stroke(); x.fillStyle = '#f97316'; x.beginPath(); x.arc(q.x, q.y, 6, 0, 7); x.fill(); } }
    if ((S.ph === 'aim' && mode !== 'contrasto' && mode !== 'parata') || (mode === 'parata' && S.fly && !S.dived)){ ZONES().forEach(z => { const pul = 1 + Math.sin(S.t * 6) * .08, r = Math.max(14, g.w * .07) * pul; x.strokeStyle = '#38bdf8'; x.lineWidth = 4; x.beginPath(); x.arc(z.x, z.y, r, 0, 7); x.stroke(); x.fillStyle = '#f9731699'; x.beginPath(); x.arc(z.x, z.y, r * .45, 0, 7); x.fill(); }); }
    if (S.pick && (S.ph === 'kick' || S.ph === 'fly' || mode === 'parata')){ x.strokeStyle = '#ffd34d'; x.lineWidth = 4; x.beginPath(); x.arc(S.pick.x, S.pick.y, Math.max(14, g.w * .07), 0, 7); x.stroke(); }
    if (mode === 'contrasto' && !S.res){ [[-1, 'SINISTRA'], [1, 'DESTRA']].forEach(([sd, t]) => { const bx = sd < 0 ? 20 : W - 200; x.fillStyle = S.att && S.att.z > 4.2 && S.att.z < 8.2 ? '#00c389dd' : '#0e1726bb'; x.beginPath(); x.roundRect ? x.roundRect(bx, H - 74, 180, 56, 14) : x.rect(bx, H - 74, 180, 56); x.fill(); x.fillStyle = '#fff'; x.font = '900 20px Inter,sans-serif'; x.textAlign = 'center'; x.fillText((sd < 0 ? '◀ ' : '') + t + (sd > 0 ? ' ▶' : ''), bx + 90, H - 39); }); }
    /* tempo */ if (S.ph === 'aim' && mode !== 'parata' && mode !== 'contrasto'){ const left = lim - S.t; x.fillStyle = '#0e1726cc'; x.fillRect(W - 76, 10, 66, 26); x.fillStyle = left < 3 ? '#f87171' : '#fff'; x.font = '800 15px Inter,sans-serif'; x.textAlign = 'center'; x.fillText('⏱ ' + Math.max(0, Math.ceil(left)), W - 43, 28); if (left <= 0) kick(g.x0 + g.w * rnd(.2, .8), g.y0 + g.h * rnd(.3, .8), 0); }
    if (S.res){ const T2 = {gol: '⚽ GOOOL!', parata: '🧤 PARATA!', fuori: '↗️ FUORI!', palo: '🥅 PALO!', barriera: '🧱 BARRIERA!', salvo: '🧤 PARATA!', subito: '😞 GOL SUBITO', fuori_c: '😮‍💨 FUORI!', palo_c: '😮‍💨 PALO!', recupero: '🛡️ PALLA RECUPERATA!', saltato: '💨 TI HA SALTATO', fallo: '🟨 FALLO!'}[S.res];
      x.fillStyle = '#0e1726b8'; x.fillRect(0, H / 2 - 36, W, 64); x.fillStyle = '#fff'; x.font = '900 italic 34px Inter,sans-serif'; x.textAlign = 'center'; x.fillText(T2, W / 2, H / 2 + 8); }
    requestAnimationFrame(loop); }
  requestAnimationFrame(loop);
  o.skip && (o.skip.onclick = () => { if (S.res) return; if (mode === 'parata'){ S.dived = true; S.dtx = 0; S.dty = 20; if (!S.fly){ const g = G(); shoot(g.x0 + g.w * rnd(.1, .9), g.y0 + g.h * .5, 0, 'cpu'); } return; } if (mode === 'contrasto') return finish('saltato'); const g = G(); if (S.ph === 'aim') kick(g.x0 + g.w * rnd(.2, .8), g.y0 + g.h * rnd(.3, .8), 0); }); }); }
window.Arena = {play};
})();
