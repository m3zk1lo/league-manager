# League Manager — note di lavoro per Claude

Sito: https://manager.ivpl.it (GitHub Pages da questo repo, ramo `main`). Admin/commissario: Luca (M3ZK1LO).
Rispondi sempre in **italiano**, frasi semplici. Luca lavora dal telefono.

## Come lavorare
- Il sito è quasi tutto in `index.html` (un file unico, ~1,1 MB). `diretta.html` = motore 3D/offline/Europa.
- Ogni modifica: aumenta `const BUILD = '...'` in index.html **e** scrivi lo stesso valore in `version.json` (`{"b":"<BUILD>"}`): i telefoni lo leggono ogni 30 s e mostrano "Nuova versione del gioco".
- Aggiorna sempre la sezione **Regolamento** (array di voci `['🔹 Titolo', 'testo']`, cerca `['🚑 Infortunati e squalificati',`).
- Controllo sintassi prima di pubblicare: estrai gli `<script>` e `node --check`.
- Pubblica con commit + push su `main` (dopo ~1 min è online). Poi manda a Luca il link `https://manager.ivpl.it/?v=<BUILD>`.
- Procedure su Supabase/GitHub: **un passo alla volta**, link diretti, aspetta il suo "fatto".
  SQL editor: https://supabase.com/dashboard/project/kqltgtdnuklvvlacqbka/sql/new · Tabelle: https://supabase.com/dashboard/project/kqltgtdnuklvvlacqbka/editor
- La chiave API-Football resta solo nel localStorage dell'admin (`lm_apikey`): mai nel codice o nei docs.

## Dati sul server (Supabase)
- Tabella generica `docs(col,id,data)`: salvataggi (`gioco_save`), offerte/trattative (`gioco_off`: `pr-*` proposte tra manager, `<stagione>-<wid>` offerte su club CPU, `mv-*` movimenti), risultati (`gioco_res`), calendari (`hvfix`), partite live (`gioco_hvh`/`gioco_hvo`), formazioni (`gioco_prep`).
- Server ufficiale (fasi 1-2 della migrazione, fatte):
  - `lm_players`, `lm_transfers` + rpc `lm_transfer` → rose e trasferimenti (lm_players ha l'ultima parola in `ownedUnion`).
  - `lm_wallet`, `lm_ledger` + rpc `lm_wallet_set` → budget ufficiale e registro soldi (admin: 👥 Giocatori → 📒 Soldi).
  - `lm_fixtures` + rpc `lm_fixture_post` → calendario bloccato per campionato/stagione.
  - `lm_results` + rpc `lm_result_post` → risultato ufficiale (vince il primo), realtime.
- Fase 3 (pubblicazione automatica via push + version.json): fatta.

## Da ricordare
- PRIMA DEL VIA UFFICIALE (Luca lo ha chiesto il 19/12): fare con lui, un passo alla volta, (1) un controllo completo su una giornata di prova con 2 manager veri (classifiche, calendario, mercato, risultati), (2) il comando SQL unico di azzeramento, (3) l'azzeramento dal pannello admin.
- Prima del via ufficiale Luca azzererà le rose: vanno svuotate anche lm_players, lm_transfers, lm_wallet, lm_ledger, lm_fixtures, lm_results (preparagli un unico comando SQL).
- Idee ancora aperte: offerte più prestigiose dopo le dimissioni in base alla reputazione; richiesta di rientro anticipato dei prestiti tra manager; controllo anti-trucco sul budget; crescita dei giocatori in prestito a un manager; statistiche stagionali nella scheda giocatore.

## Ultime correzioni
- b20261221c: infortunati/squalificati non schierabili (anche trascinandoli); titolare infortunato esce da solo (`xiFix`).
- b20261221d: trattativa con club CPU passato a un manager → annullata senza togliere soldi; rimborso automatico a chi li aveva persi.
- b20261221e: valore di mercato scalato sulla ricchezza del club (`vmf`, `valueB` = formula base).
- b20261221f→i: struttura "A": Centrale a riquadri (`hubHTML`, wrapper di VIEWS.home), niente barra in basso sul telefono (🏠 e ☰ in alto), sezioni `SECS` con `secTabs`, Mercato a 3 gruppi (`MG`), scelta rapida campionati (`lgQuick`). Banner mercato solo in Centrale e Mercato.
- b20261221j: menu ☰ a riquadri (`.sgrid`, account in `<details>`), marcatori/manager/valore rose per ogni campionato (`lgStat`, `lgScorers` = gol assegnati in modo deterministico dai risultati di S.lr).
- b20261221m: regola under Serie D (`isSD`, `underOk`: ≥1 di ≤18 anni, ≥2 ≤19, ≥3 ≤20 in campo; controllo in `hvSim` → 0-3 a tavolino `st.forfeit`; vice e CPU la rispettano; Primavera: per il manager `sdYouth`, per i club CPU giocatori aggiunti a FCW.p con wid 990000000+ci*10+k).
- b20261221o: la partita non si azzera più se cambia solo il nome del campionato (`lm_lega`); `prefSave/prefRestore` salvano anche `S.biz` (sponsor, botteghino, store, stadio); ridisegno iniziale per applicare i wrapper caricati in fondo.
- b20261221p: patentini (`LICN`, soglie forza club `LICT` 62/68/75, tabella `lm_licenses` con trigger anti-trucco, esame `LICQ`, tesi approvata in admin `admLic`), wrapper su clubClaimSafe/sackSign/sackOffers/resignAsk/sackDo/sackCheck/applyResult/newSeason; tolto "Cambia club" online.
- b20261221q: meno carico su Supabase (Disk IO): cloudSave ogni 2 min + quando si nasconde la pagina, siteLoad 15s, offSync 20s, propSync 25s, evApply 30s, fixCheck 60s, tutti fermi con la pagina nascosta.
- b20261221s: diretta: simulazione in cache (`hvSimC`), campo animato a 30 fps (wrapper `hvPitch`), intervallo 3 min, telecronaca varia (`hvTxt`) e parlata (`ttsSay`, `lm_tts`), effetto gol (`golFx`), decisioni lampo (`HVDEC`, `hvDecAt`, ordini k=dec), CPU che reagisce, tattica/campo/morale pesano di più, rigori, pali, VAR, autogol.
- b20261221t/u: partita 3+3 min (MATCH_MIN 6) con intervallo 3 min; nuova grafica diretta: `hvPitch2` (maglie numerate, azioni vere passaggio→tiro, reti che si muovono), `hvPro` (barra momento, possesso/tiri/xG/migliore, tifo con ordini k=cheer), `hvPlayerSheet` (tocco su giocatore: voto, fiato, cambio, ordine).
- b20261221v: nomi e voti live sul campo (wrapper `hvPitch2`, `HV.rv`), scheda "🏆 Live" con classifica live e risultati della giornata (`hvLiveTable`, `hvOtherLoad`, `hvClTab`); cpuLive usa HV.HT.
- b20261221w: pagina campionato stile FotMob (`lgPage`: Classifica, Incontri, Notizie generate solo per quel campionato, Stat giocatore, Stat squadra, Trasferimenti da lm_transfers, TOTW, Manager); dati da `lgRounds`/`lgTable`/`lgStats` (marcatori, assist, voti generati in modo deterministico dai risultati).
- b20261221x: eliminate modalità calciatore e arbitro (online e offline): chi le usava torna alla scelta della modalità; tolta la scheda "Calciatori veri" dal mercato e fermato `realPlSync`; voci del Regolamento su calciatore/arbitro nascoste.
- b20261221y: mercato in 4 schede (`MKT4`: Cerca `mktCerca` con filtri, Trattative, Vendi, Movimenti `mktMov` con filtro campionato da lm_transfers) + testata conti `mktHead`; le vecchie pagine sono riusate con `mktOld` (render in div temporaneo, SUB.t vecchie mappate su SUB.m4).
- b20261221z: trattative tra manager visibili e superabili da subito (TC.rows include le proposte `pend` per 48h); più rigide con la CPU: rate con anticipo minimo 30% (50% big), rate totali ≤ 1,5× budget, i campioni rifiutano club troppo deboli (gap di forza).
- b20261222a: crescita CPU deterministica (CG con seedR invece di rnd) e per età (`cgA`: ≤20 ×1.7 … ≥33 ×0); offerte CPU per i giocatori dei manager solo da club che possono permetterselo (clubWage*0.5 ≥ offerta, forza adatta), 0.75-1.05× valore, probabilità 35%.
- b20261222b: mercato tra club CPU (`cpuMarket`, lock `_cpumk` ogni 10 min, max `CMK_MAX`=60 per finestra `cmkWin`, 2 acquisti/2 cessioni per club): rinforzo del reparto più debole da club di livello ≤ +3, 80% stesso paese (`countryOf`), prezzo ×1.8 per il migliore, ×1.4 top 3; offerta aperta 2h in gioco_off (superabile dai manager), coda `crq-k<wid>` mode k, chiusura `mv-cr-x<wid>` (cmk:1) applicata da crSync + lmXfer. Admin: il bottone CPU lancia anche cpuMarket(true).
- b20261222c: cpuMarket punto 3: la CPU chiede giocatori dei manager (coda `crq-km<wid>` mode m, lost `km<wid>`, 24h, gestita da crSync → S.inOff come le richieste di rimpiazzo); club adatto (forza club tra ovr-7 e ovr+1, soldi), 80% stesso paese, 0.85-1.1× valore; 1 richiesta aperta per manager, max 3 per finestra, stesso giocatore non richiesto per 7 giorni.
- b20261222d: Formazione stile FotMob (wrapper di VIEWS.form, classe `.fm2`, `fmBadge`): pallini con iniziali nel colore del club, forza, barra fiato, faccina morale, 🚑/🟥 con bordo rosso; panchina sotto in fila orizzontale. Classi CSS con prefisso `fm*` (attenzione: `.pc`, `.ov`, `.fb` esistono già).
- b20261222e: cartellini realistici (`cardsApply`, dedupe `S.cardDone['r'+giornata]`): gialli dagli eventi della partita, squalifica alla 5ª/10ª/14ª/17ª e poi a ogni giallo (`ycBan`), diffidati 🟨 (`ycDiff`); rosso per doppio giallo 1 giornata (gialli annullati), rosso diretto 1/2/3 (seedR). Chiamato da evApply (risultati condivisi) e da applyResult (r.ev); tolto il giallo casuale online.
- b20261222f: crescita CPU calcolata da stagione+giornata (`cgCalc(done)`, 38 giornate per le stagioni passate), ricalcolata all'avvio e a ogni giornata: uguale su tutti i telefoni anche per chi entra dopo. Panchina Formazione: scorrimento orizzontale libero (il trascinamento parte solo muovendo verso l'alto).
- b20261222g: proposte tra manager che sparivano (e soldi anticipati persi): `propLoad` e `tcLoad` superavano il limite di 1000 righe di Supabase → ora filtro sul server (`.or(data->>from/to)`, `.in(data->>st)`, ordine id desc, limit 400) con ripiego alla vecchia query; le proposte riapparse vengono gestite (scadenza 48h = rimborso). Richiesta della società calcolata sul valore vero (`v0`), non sulle offerte degli altri (prima 11M → 147M); rivale CPU in trattativa con tetto realistico (≈ valore/richiesta ×0,95-1,25 e soldi del club).
- b20261222h: interruttore admin «🌙 Pausa notturna del mercato» (Sito, sotto Mercato) → `SITE.nightOff` spegne `mktNight`.
- b20261222i: 🎮 Partita di prova (solo ISADMIN, bottone in Formazione): `hvTest` crea un D locale `test-…` (D.test, hvSettle saltato) contro una CPU del campionato.
- b20261222j: Incontri della pagina campionato: risultato toccabile → `matchModal` (key 'm'+r con indici TEAMS per il mio campionato, 'w'+li+'_'+r per gli altri); CSS TOTW (`.twpitch` max 440px, righe del campo, nomi in pillola, voto migliore giallo).
- b20261222k: «In diretta» rifatta: `lvRow`/`lvTime`, classi `.lv*` (orario/LIVE/Finale, stemmi, punteggio, bottone 📺/👁️), campionati in `<details class=lvdet>`.
- b20261222l: i wrapper di VIEWS.form (under Serie D, fm2, partita di prova) chiamano la vista precedente dentro try/catch: se la vista vecchia lancia un errore con i dati veri, la nuova grafica e il bottone 🎮 si applicano lo stesso (sul PC di Luca si vedeva ancora la Formazione vecchia).
- b20261222m: pagina bianca sull'account di Luca: alla riga «if (S.club !== myCi){ … same = true» `same` era dichiarata `const` → «Assignment to constant variable» fermava tutto lo script (e poi `nNorm` non inizializzato in prepPublish). Ora `let`.
- b20261222n: recupero partita persa: 5 s dopo l'avvio, se `lm_osm_bak` (scritta da newGame) è dello stesso club e più avanti (acquisti, xp, allenamenti, giornata) chiede «🧩 Ripristina»; prima salva l'attuale in `lm_osm_bak2`. Segnalato da un utente il 20/12 01:28 (giocatori comprati e allenamenti spariti), causa non ancora certa.
- b20261222o: `dupFix` toglie i doppioni dalla rosa (stesso wid, o nome+età), tiene la copia migliore; all'avvio e ogni minuto.
- b20261222p: Rosa: bottone in cima «🔁 Giocatori in prestito (N) ↓» (wrapper di VIEWS.rosa) che scorre a `loanView`/`moutView`; in `moutView` bottone «↩️ Richiama (penale)» → `propRecall` quando il prestito ha `rc`.
- b20261222q: Trattative calde: una sola scheda per giocatore (proposte `pend` dello stesso venditore per lo stesso giocatore unite come offerte, raggruppate in `tcLoad`); mostrata l'ora della prima proposta. Demo dei 4 stili per la nuova diretta: artifact https://claude.ai/artifact/XtXWb83z5Z2PCTd3e5YjHg (attesa scelta di Luca).
- b20261222r: proposte tra manager aperte solo 10 minuti (`PROPT`): scadenza + rimborso in propSync, `propIn`/proView/propAgree/propCtrAnswer controllano il tempo, Trattative calde mostrano le `pend` solo per 10 min. Allenamenti sul server: docs `gioco_prep` id `train_<uid>` (le regole RLS non permettono col nuove;  `p[tsKey]` = att/ovr/pot/xp/tratti), `trainSave` ogni 2 min e quando si nasconde la pagina, `trainRestore` all'avvio rimette i valori più alti.
- b20261222t: diretta «a carte» (scelta di Luca): `hvCardsPaint` (wrapper di hvPaint) nasconde #hvC/#hvMo, mostra in #hvK le carte dei miei 11 (voto HV.rv, fiato, icone), panchina `[data-hb]` per i cambi (tocca chi esce poi chi entra → ordine k:'sub'), sposta #hvCtl (urla, modulo, pausa) sotto le mie carte, poi carte avversarie e classifica live compatta (hvLiveTable). Doppio tocco sulla carta = hvPlayerSheet.
- b20261222u: controproposta su un prestito: il venditore può scegliere «solo a titolo definitivo» (`cKind:'buy'` sul doc); se il compratore accetta, la proposta diventa kind 'buy' (rest/obb/cond azzerati).
- b20261222v: in modalità admin, se l'account ha un club (REALD.hum), realBoot imposta lm_lega/lm_clubn su quel club (prima ME cadeva sulla Lazio di default) senza cambiare lm_mode.
- b20261222w: cambio club vero (S.cn salvato ≠ MYN): la partita si rifà per il nuovo club; l'eccezione «partita già iniziata non si azzera» ora vale solo se S.cn è sconosciuto (prima, dopo il fix di b20261222m, l'admin passato al Monza restava con la rosa della Lazio).
- b20261222x: correzione della rosa sbagliata: se nella partita del mio club ≥11 giocatori vengono tutti da UN altro club e ≤2 dal mio (esclusi acquisti/prestiti), newGame per il club giusto (backup in lm_osm_bak). hvNotify: `HVSCH` poteva essere undefined all'avvio → errore in VIEWS.home.
- b20261222y: «il giocatore non è più in rosa» sbagliato nelle proposte tra manager: l'id locale (`pid`) cambia se la partita del venditore si ricarica; ora `propP(r)` cerca per id+nome, poi per `pwid` (nuovo campo nella proposta), poi per nome/età.
- b20261222z: tester: `SITE.testers` (lista di uid, salvata con siteSave in gioco_cfg/site), bottone «🎮 Rendi tester» in Admin → Giocatori; `isTester()` abilita il bottone 🎮 Partita di prova (hvTest) anche ai non admin. Admin completi: `profiles.is_admin` (si cambia solo da SQL).
- b20261223a: permessi per utente al posto dei tester: `SITE.perms = {uid: [chiavi]}`, elenco `PERMS` (per ora solo 'test' = Partita di prova), `permsOf(uid)`, `canDo(k)`; in Admin → Giocatori bottone «🔑 Permessi» con le caselle. Per aggiungere un permesso nuovo: una riga in PERMS + controllo `canDo('chiave')` nel punto giusto. Chi ha permessi NON vede il pannello admin.
