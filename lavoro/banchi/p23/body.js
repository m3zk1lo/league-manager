const $=h=>document.getElementById('app').innerHTML=h;let T='cal',AR=true;
const ORE=['10:30','14:00','18:00','21:30'];
const L=c=>({t:'Campionato · giornata '+c,c:'#39ff9a'}),CI=t=>({t:'🇮🇹 Coppa Italia · '+t,c:'#2e9e4f'}),EU=t=>({t:'🇪🇺 Champions · Europa · Conference · '+t,c:'#3d8bff'}),CC=t=>({t:'🥉 Coppa Italia Serie C · '+t,c:'#8fb4ff'}),PO=t=>({t:'⚔️ '+t,c:'#f5c518'}),X=t=>({t,c:'#8aa0c2'});
function piano(){const D=[];const g=n=>D[n-1]||(D[n-1]=[null,null,null,null]);
 let k=1;for(let d=1;d<=13;d++){for(const s of [0,1,3]){if(k<=38)g(d)[s]=L(k++)}}
 const ci={1:'Turno preliminare',3:'Trentaduesimi',5:'Sedicesimi',8:'Ottavi',11:'Quarti'};for(const d in ci)g(+d)[2]=CI(ci[d]);
 const eu={2:'Fase campionato · 1ª',4:'Fase campionato · 2ª',6:'Fase campionato · 3ª',7:'Fase campionato · 4ª',9:'Fase campionato · 5ª',10:'Fase campionato · 6ª',12:'Fase campionato · 7ª',13:'Fase campionato · 8ª'};
 const cc={2:'Primo turno',4:'Secondo turno',6:'Ottavi',7:'Quarti',9:'Semifinali · andata',10:'Semifinali · ritorno',12:'Finale · andata',13:'Finale · ritorno'};
 for(const d in eu){g(+d)[2]={...EU(eu[d]),x:'🥉 Coppa Italia Serie C · '+cc[d]}}
 const ko=AR?['Spareggi (9ª-24ª) · andata','Spareggi · ritorno','Ottavi · andata','Ottavi · ritorno','Quarti · andata','Quarti · ritorno','Semifinali · andata','Semifinali · ritorno','Finali (campo neutro)']:['Spareggi (9ª-24ª)','Ottavi','Quarti','Semifinali','Finali (campo neutro)'];
 ko.forEach((t,i)=>{g(14+i)[3]=EU(t)});
 g(14)[2]=CI('Semifinali · andata');g(16)[2]=CI('Semifinali · ritorno');g(18)[2]=CI('Finale (campo neutro)');
 const po=[['Playoff B preliminare · Playoff C gironi 1° turno · Spareggi A','Playout B andata · Playoff C gironi 2° turno'],['Playout B ritorno · Playoff B semifinali andata','Playoff B semifinali ritorno · Playoff C nazionale 1 andata'],['Playoff C nazionale 1 ritorno · Playoff B finale andata','Playoff B finale ritorno · Playoff C nazionale 2 andata'],['Playoff C nazionale 2 ritorno','Playoff C Final Four semifinali andata'],['Playoff C semifinali ritorno','Playoff C finale andata'],['Playoff C finale ritorno',null]];
 po.forEach((p,i)=>{g(14+i)[0]=PO(p[0]);if(p[1])g(14+i)[1]=PO(p[1])});
 const last=D.length;g(last+1)[0]=X('🏁 Fine stagione di notte: promozioni, retrocessioni, ritiri, contratti, qualificate alle coppe');g(last+2)[0]=X('🏖️ Pausa: mercato aperto, poi riparte la stagione nuova');
 return D}
function cal(){const D=piano();const n=D.length-2;return `<div class="card sub" style="font-size:12.5px">Quattro orari per tutti: <b style="color:#fff">10:30</b>, <b style="color:#fff">14:00</b> e <b style="color:#fff">21:30</b> campionato (3 giornate al giorno, tutte le 38 in 13 giorni), <b style="color:#fff">18:00</b> coppe. Quando il campionato finisce: mattina e primo pomeriggio playoff e playout, sera coppe. Una squadra non gioca mai due partite nello stesso orario. Stagione intera: <b style="color:#fff">${n} giorni</b> + 2 di pausa.</div>
<div class="card" style="font-size:13px"><b>Coppe europee, eliminazione diretta:</b><div class="tabs" style="margin-top:6px"><button class="${AR?'on':''}" onclick="AR=true;draw()">Andata e ritorno (come nella realtà)</button><button class="${!AR?'on':''}" onclick="AR=false;draw()">Gara secca (più corta)</button></div><div class="sub" style="font-size:12px">Con la gara secca la stagione dura 3 giorni in meno.</div></div>`+
D.map((s,i)=>`<div class="card" style="padding:8px 12px"><b style="font:600 13px Oswald;text-transform:uppercase">Giorno ${i+1}</b>${s.map((x,k)=>x?`<div style="display:flex;gap:8px;margin-top:5px;font-size:12.5px"><span style="flex:none;width:42px;color:#8aa0c2">${ORE[k]}</span><span style="border-left:3px solid ${x.c};padding-left:7px">${x.t}${x.x?'<br>'+x.x:''}</span></div>`:'').join('')}</div>`).join('')}
const P=[['🇮🇹','Italia','Serie A, B e C (già caricate)','Inter, Napoli, Roma, Como','Juventus, Milan','Atalanta'],
['🏴','Inghilterra','Premier League','Liverpool, Arsenal, Man City, Aston Villa, Man United','Bournemouth, Sunderland, Crystal Palace','Brighton'],
['🇪🇸','Spagna','LaLiga','Real Madrid, Barcellona, Betis, Atlético, Villarreal','Real Sociedad, Celta','Getafe'],
['🇩🇪','Germania','Bundesliga','Dortmund, Bayern, Stoccarda, Lipsia','Leverkusen, Hoffenheim','Friburgo'],
['🇫🇷','Francia','Ligue 1','PSG, Lille, Lens','Lione, Rennes, Marsiglia','Monaco'],
['🇵🇹','Portogallo','Primeira Liga','Sporting, Porto','Benfica, Torreense','Braga'],
['🇳🇱','Olanda','Eredivisie','PSV, Feyenoord','AZ, NEC','Twente, Ajax'],
['🇧🇪','Belgio','Pro League','Club Brugge','Union SG, Anderlecht','Sint-Truiden, Gent'],
['🇹🇷','Turchia','Süper Lig','Galatasaray, Fenerbahçe','Beşiktaş','Trabzonspor'],
['🇳🇴','Norvegia','Eliteserien','Bodø/Glimt, Viking','Lillestrøm','Brann'],
['🇦🇹','Austria','Bundesliga austriaca','LASK','Salisburgo, Sturm Graz',''],
['🇬🇷','Grecia','Super League','AEK Atene','Olympiacos, OFI','Panathinaikos'],
['🇨🇿','Rep. Ceca','Prima Lega','Slavia Praga','Sparta Praga, Viktoria Plzeň','Jablonec'],
['🇺🇦','Ucraina','Premier League ucraina','Shakhtar','',''],['🇦🇿','Azerbaigian','Premier League','Sabah','',''],['🇸🇰','Slovacchia','Niké Liga','Slovan Bratislava','',''],
['🏴','Scozia','Premiership','','Celtic','Hearts'],['🇩🇰','Danimarca','Superliga','','','Copenaghen, Midtjylland, Nordsjælland, AGF'],
['🇵🇱','Polonia','Ekstraklasa','','Jagiellonia, Lech Poznań',''],['🇨🇾','Cipro','First Division','','Omonia','Pafos'],['🇭🇷','Croazia','HNL','','Dinamo Zagabria','Hajduk Spalato'],
['🇧🇬','Bulgaria','First League','','Levski Sofia','CSKA Sofia'],['🇨🇭','Svizzera','Super League','','','Lugano, Thun'],['🇭🇺','Ungheria','NB I','','Ferencváros',''],
['🇮🇱','Israele','Premier League','',"Hapoel Be'er Sheva",''],['🇦🇲','Armenia','Premier League','','Ararat-Armenia',''],['🇸🇮','Slovenia','PrvaLiga','','Celje',''],
['🇸🇪','Svezia','Allsvenskan','','','Mjällby'],['🇰🇿','Kazakistan','Premier League','','','Kairat'],['🇦🇱','Albania','Kategoria Superiore','','','Egnatia'],
['🇱🇻','Lettonia','Virslīga','','','Riga'],['🇷🇴','Romania','Liga I','','','Universitatea Craiova'],['🇷🇸','Serbia','SuperLiga','','','Stella Rossa'],
['🇧🇦','Bosnia','Premijer Liga','','','Borac Banja Luka'],['🇬🇮','Gibilterra','National League','','',"Lincoln Red Imps"],['🇫🇮','Finlandia','Veikkausliiga','','','KuPS'],
['🇬🇪','Georgia','Erovnuli Liga','','','Iberia 1999'],['🇦🇩','Andorra','Primera Divisió','','',"Inter d'Escaldes"],['🇱🇹','Lituania','A Lyga','','','Kauno Žalgiris']];
function pae(){return `<div class="card sub" style="font-size:12.5px">Nelle coppe europee di quest'anno ci sono club di <b style="color:#fff">${P.length} paesi</b>. Per ognuno carichiamo la <b style="color:#fff">prima serie</b> (l'Italia resta con A, B e C). Così dalla seconda stagione le qualificate escono dalle classifiche del gioco. Rose, club e stadi arrivano da API-Football.</div>
<div class="card" style="padding:4px 10px"><table><tr><th></th><th>Paese · campionato</th><th style="text-align:left">Champions · Europa · Conference</th></tr>${P.map(p=>`<tr><td>${p[0]}</td><td style="text-align:left"><b>${p[1]}</b><div class="sub" style="font-size:11px">${p[2]}</div></td><td style="text-align:left;font-size:11.5px">${[p[3]&&'⭐ '+p[3],p[4]&&'🟠 '+p[4],p[5]&&'🟢 '+p[5]].filter(Boolean).join('<br>')}</td></tr>`).join('')}</table></div>
<div class="note">Le altre serie di Inghilterra, Spagna, Germania e Francia (come avevamo detto) si possono aggiungere dopo con lo stesso tasto, senza rifare niente.</div>`}
function eu(){return `<div class="card"><h3>Coppe europee come nella realtà</h3><ul>
<li><b>Champions League</b>, <b>Europa League</b>, <b>Conference League</b>: 36 squadre ciascuna, quelle vere qualificate quest'anno.</li>
<li><b>Fase campionato</b>: una classifica unica da 36. Champions ed Europa 8 partite (4 in casa, 4 fuori) contro 8 avversarie diverse; Conference 6 partite. Mai contro squadre dello stesso paese.</li>
<li>Dalla 1ª all'8ª: dirette agli <b>ottavi</b>. Dalla 9ª alla 24ª: <b>spareggi</b>. Dalla 25ª: fuori.</li>
<li>Ottavi, quarti, semifinali (andata e ritorno o gara secca, a scelta), <b>finale</b> secca in campo neutro con supplementari e rigori.</li>
<li>Seconda stagione: si qualificano dalle classifiche del gioco, con lo stesso numero di posti per paese di quest'anno (più chi vince le coppe).</li></ul></div>`}
function draw(){$(`<div class="top"><div class="t">Stagione corta con le coppe europee</div><div class="sub">Proposta · 4 orari al giorno</div></div>
<div class="tabs">${[['cal','📅 Giorno per giorno'],['pae','🌍 Paesi e campionati'],['eu','🇪🇺 Coppe europee']].map(([k,n])=>`<button class="${T===k?'on':''}" onclick="T='${k}';draw()">${n}</button>`).join('')}</div>${T==='cal'?cal():T==='pae'?pae():eu()}`)}
draw();
