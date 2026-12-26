const {chromium}=require('/home/claude/.npm-global/lib/node_modules/playwright');const L=require('./logos.js');const fs=require('fs');
(async()=>{const b=await chromium.launch({executablePath:'/usr/bin/google-chrome'});const p=await b.newPage({viewport:{width:512,height:512}});
for(const k of ['A','B','C']){fs.writeFileSync(`logo${k}.svg`,L[k]);await p.setContent(`<html><body style="margin:0;background:transparent">${L[k].replace('<svg ','<svg width="512" height="512" ')}</body></html>`);await p.screenshot({path:`logo${k}.png`,omitBackground:true,clip:{x:0,y:0,width:512,height:512}})}
await b.close()})();
