// ===== aggiorna solo i pezzi cambiati =====
function morph(el,html){const t=document.createElement(el.tagName);t.innerHTML=html;pc(el,t)}
function pc(a,b){const X=[...a.childNodes],Y=[...b.childNodes];if(X.length!==Y.length||!Y.length){if(a.innerHTML!==b.innerHTML)a.innerHTML=b.innerHTML;return}
 for(let i=0;i<Y.length;i++){const x=X[i],y=Y[i];if(x.nodeType!==y.nodeType||x.nodeType!==1){if(x.nodeType===y.nodeType&&x.nodeType===3){if(x.nodeValue!==y.nodeValue)x.nodeValue=y.nodeValue}else if(!x.isEqualNode(y))x.replaceWith(y.cloneNode(true));continue}
  if(x.outerHTML===y.outerHTML)continue;if(x.tagName!==y.tagName||x.attributes.length!==y.attributes.length||[...y.attributes].some(at=>x.getAttribute(at.name)!==at.value)){x.replaceWith(y.cloneNode(true));continue}pc(x,y)}}
document.body.insertAdjacentHTML('beforeend','<div class="ov" id="ov" style="display:none" onclick="if(event.target===this)closeSh()"><div class="sheet" id="sh"></div></div>');
render();setInterval(()=>{rivals();finish();render()},1000);
