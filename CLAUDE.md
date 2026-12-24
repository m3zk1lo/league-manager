# League Manager: La Scalata — note di lavoro per Claude

Sito: https://manager.ivpl.it (GitHub Pages da questo repo, ramo `main`, file CNAME da non toccare). Admin: Luca (M3ZK1LO).
Rispondi sempre in **italiano**, frasi semplici. Luca lavora dal telefono.

## Stato (23/12/2026)
- Il vecchio League Manager è stato CANCELLATO su richiesta di Luca (codice tolto dal repo, resta solo nella storia git; dati (tabelle, viste, funzioni dello schema public) e tutti gli account auth.users cancellati il 23/12 sera, senza copia: Supabase è vuoto).
- index.html = pagina «in arrivo» che toglie service worker, cache e chiavi lm_* vecchie dai telefoni. sw.js = service worker che si auto-disattiva.
- Il gioco nuovo si costruisce da zero. Decisioni del progetto (29 passi): doc https://claude.ai/artifact/Hzoor8hQ67AayBtmMa3rKz

## Regole di lavoro
- Un passo alla volta, una domanda alla volta; niente codice finché Luca non dice da cosa partire.
- Ogni novità va mostrata PRIMA in un banco di prova (artifact demo); nel gioco solo dopo il suo ok.
- Procedure su Supabase/GitHub: un passo alla volta, link diretti, aspetta il suo «fatto».
  SQL editor: https://supabase.com/dashboard/project/kqltgtdnuklvvlacqbka/sql/new
- Cifre in euro per intero (es. 1.470.000 €).
- Chiavi segrete (Stripe, API) mai nel codice o nei docs.
- Il server decide partite, aste, soldi e Talenti; i telefoni mostrano e basta.

## Avanzamento (24/12 notte, 01:45)
- Pezzo 1 (account e club) e Pezzo 2 (il mondo) decisi e approvati nel banco di prova; riassunto nel doc delle decisioni.
- Banchi di prova: Pezzo 1 https://claude.ai/artifact/L1nUSb5yZxemm8QW1MA6HE · Pezzo 2 https://claude.ai/artifact/Kk6eYdCT3pVvBZLs95b8D6 · stili https://claude.ai/artifact/U26cxZsqNsUk7R5zyxkWxe · simboli https://claude.ai/artifact/GxWDyXDsvXSsg6PPVHWfft
- Grafica scelta: stile FotMob (nero #0f0f0f, card #1d1d1d, verde #00985f/#00c46a, Inter) con i menu di Top Eleven; Talenti = moneta d'oro con la T; fiato batteria, morale cuore, guarigione croce, soldi banconota.
- Pezzo 3 (la partita del giorno) approvato: orari a fasce, prepartita, diretta «campo con azioni disegnate + squadre a specchio per reparto», 5 cambi toccando il giocatore, 3 pause da 90 s, dopo-partita. Banchi: Pezzo 3 https://claude.ai/artifact/3CgJvmoaE2AYFti1VSZPSJ · diretta https://claude.ai/artifact/4DCUA3dW7SfYmb443WB7iT
- Nota tecnica: la diretta NON deve rifare tutto l'HTML ogni tick (i tocchi si perdono sul telefono): aggiornare solo i pezzi cambiati (funzione morph).
- Prepartita: carte piccole in campo e panchina a griglia (https://claude.ai/artifact/LowYkWCfxm8wLMY7No24Pg).
- Pezzo 4 (le aste) approvato: +5% e 1 Talento a rilancio, se perdi torna metà Talenti (per difetto), soldi messi da parte, posti = rosa + in vendita + aste da primo ≤ 25, gioca dalla partita dopo, limite stelle categoria sopra +½, tassa 10%, partenza 50-200% del valore, «Vendi subito» a metà valore. Banco: https://claude.ai/artifact/LLQAYdRJzye9FYNCzKit5J
- Pezzo 5 (allenamento) approvato: 4 esercizi di squadra (affiatamento + barra progresso), intensità Riposo/Normale/Forte, limite = fiato (sotto 60% rischio infortuni), punto a barra piena da mettere in qualità (+1) o abilità (5/10/15), fiato +4%/h (Riposo 8%), partita -20% circa, ricariche a Talenti max 3/giorno. Banco: https://claude.ai/artifact/RvbmW7Ss2L1NyMkcw6Gdjz
- Regola Talenti (prezzi da fare nella parte Talenti): chi paga va più veloce e comodo, non più in alto; tetti giornalieri; estetica; pass stagione.
- Pezzo 6 (club e strutture) approvato: 6 strutture ×10 livelli, un lavoro alla volta (Talenti = finisci subito), biglietti liberi campionato/coppe con stima, tifosi da risultati e prezzi, sponsor 3 offerte (una con 5 Talenti), TV Sicura/Presenza, stipendi a giornata e regole del rosso (7 giorni poi vendite dal più pagato), shop estetico a Talenti, maglia/stemma propri caricati a Talenti con approvazione admin (rimborso se rifiutati, mai squadre vere). Banco: https://claude.ai/artifact/2Azg8uVXQMjhZwQ4vooAcn
- Pezzo 7 (coppe) approvato: nomi Serie 1 (Coppa dei Campioni d'Europa, Coppa delle Nazioni, Coppa del Continente, Supercoppa Continentale, Coppa Tricolore, Coppa del Campanile, Supercoppa Tricolore; controllare marchi), nazionali partita secca + rigori con casa alla categoria più bassa, europee gironi A/R + KO secco e finale neutra, premi soldi per vittoria/turno + Talenti e trofeo al vincitore. Banco: https://claude.ai/artifact/5QyiUuQoj9krgdMj8QRkif
- Pezzo 8 (social) approvato: chat girone con Segnala/filtro/5 msg al minuto/Silenzia, privati aperti con opzione solo amici e Blocca, amici con richiesta, amichevoli subito o a orario (metà fatica, niente infortuni gravi/cartellini, max 2/giorno), associazioni 20 membri con capo, chat, classifica e torneo interno. Banco: https://claude.ai/artifact/5Eu2ryGuDwAfo72HGxmCPw
- Pezzo 9 (Talenti) approvato: lista usi con prezzi e tetti, gratis (1/giorno accesso…), pacchetti 60/130/280/600/1.600 a 2,99/4,99/9,99/19,99/49,99 € con primo acquisto doppio, Pass 4,99 € 30 gradini, carte premio Bronzo/Argento/Oro (solo giocando, mai in vendita, probabilità pubbliche). Banchi: https://claude.ai/artifact/2BSNjJ5FeXf2FH9disFcuu · carte https://claude.ai/artifact/1sHcXUWnGQmfD8dyQGqgZ1
- Nei banchi: eur() con punto delle migliaia via regex (toLocaleString it-IT non mette il punto a 4 cifre).
- TUTTI I 9 PEZZI DECISI (24/12).

## Costruzione del gioco vero (dal 24/12)
- Ordine: 1 fondamenta (Pezzi 1-2) → 2 partita del giorno (Pezzo 3) → 3 allenamento e club → 4 aste → 5 coppe e social → 6 Talenti e pagamenti.
- Passo 1 FATTO su Supabase (24/12 sera): URL di accesso (Site URL https://manager.ivpl.it, redirect /**), sql/01_fondamenta.sql eseguito, mondo generato (it 1.778 club, en/es/de/fr 210 ciascuno). Pagina guida con tasti Copia: https://claude.ai/artifact/5pzvdA8EVyS5ZRs77kg8Hz
- Sicurezza: RLS ovunque, i ruoli anon/authenticated hanno solo SELECT; si scrive solo con funzioni lm_* security definer (lm_crea_manager, lm_offerte_star, lm_crea_club, lm_premio_giorno). lm_genera_paese e le funzioni interne non sono chiamabili dai telefoni.
- Gioco su https://manager.ivpl.it/gioco/ (gioco/index.html, supabase-js 2.49.4 da jsdelivr, chiave publishable). La pagina principale resta «in arrivo».
- Test in locale: Postgres 16 + PostgREST 12 (/tmp/postgrest, conf in /home/claude/sqltest) + Playwright con le chiamate a Supabase dirottate (sqltest/e2e.js). Il sandbox non raggiunge supabase.co né manager.ivpl.it.
- Passo 2a FATTO su Supabase (24/12 18:15): sql/02_partite.sql (partite, formazioni, eventi visibili solo dal loro minuto via RLS su visibile_dal, risultati_segreti illeggibili, tabellino, motore lm_simula, lm_chiudi, lm_tick) + sql/03_sveglia.sql (pg_cron: lm-tick ogni minuto, lm-recupero ogni ora +4% fiato). Stagione di prova (numero 0) dal 25/12, 34.034 partite; Stagione 1 (numero 1, 'programmata') dal 4/1/2027: prima del 4/1 serve una funzione che azzeri classifiche e crei il calendario vero. Pagina guida: https://claude.ai/artifact/1KmesGronEEjgmuqgNoFqJ
- Motore tarato su 1.200 partite: 2,5 gol, 3,2 gialli, 0,18 rossi, casa vince 43%, pari 25%. Formazione automatica 4-4-2 (lm_formazione_auto) finché non c'è il prepartita.
- Client: Home con partita di oggi, Gare (calendario + risultati per giornata), diretta con campo azioni + specchio + cronaca + statistiche + pagelle (polling eventi ogni 4 s, morph).
- 24/12 18:20: calendario corretto (sql/04, Berger: casa/trasferta alternate) e PROVA VELOCE (sql/05): 26 giornate una ogni 20 minuti dalle 18:39 del 24/12 fino a notte, categorie a 2 minuti, lm_tick fino a 1000 partite, cron temporaneo 'lm-prova-fiato' (+20 fiato a :05 :25 :45) da togliere dopo la prova.
- Passo 2b (sql/06_prepartita.sql, pagina https://claude.ai/artifact/4JuMiiKMpwVLCpWkpL6Hfh): tabella prepartita privata (RLS solo il proprio club), lm_salva_prepartita con controlli, lm_sblocca_marcature (livello 5 o 20 Talenti), lm_schieramento (salvato o auto), lm_simula nuovo (12 moduli, resa fuori ruolo 96/80/50%, morale, capitano +1%, tattica contro tattica, rigori/punizioni/angoli, marcature 0,55, cambi del vice a 46/60/65/80, eventi 'cambio' con assist_id = chi esce e 'tattica'), lm_chiudi (pressing alto −5 fiato, subentrati nel tabellino). Client: pagina Prepartita con 5 schede.
- Passo 2c (sql/07_diretta.sql, pagina https://claude.ai/artifact/YDSq4MJNEjVByC7BLt6WnD): partite.fine/pause/ritardo, partite_stato (istantanea per minuto solo nelle partite con manager veri), lm_avanza(partita, stato, dal) = motore a stati, lm_simula prepara lo stato, lm_minuto_ora (con pause), lm_comando(cambio|modulo|tattica|urla|pausa): riprende l'istantanea del minuto dopo, cancella gli eventi futuri e ricalcola; la pausa sposta di 90 s gli eventi futuri e la fine. lm_tick chiude a 'fine'. Client: barra Pausa/Cambi/Modulo/Urla, tocco sul proprio giocatore nello specchio = cambio, conto alla rovescia della pausa, numero per reparto nello specchio.
- Vista del campo SCELTA (25/12): giocatori veri che corrono (canvas, omini con maglia/numero, arbitro con cartellini e 2 guardalinee), inquadrature Telecamera TV / Campo intero / Dall'alto. Banco: https://claude.ai/artifact/ELtHjnQFecP2tRL1esoHtb (bocciati i 25 modi di https://claude.ai/artifact/FwLyQFqrmuJMDdazG2mhhC). Nel gioco i movimenti dovranno seguire gli eventi veri del server.
- Banco «Giocatori che corrono» APPROVATO (25/12 00:50): portiere con guanti, tuffi, presa/deviazione/respinta, uscite alte, rilanci con le mani; punizioni con barriera, rigori, angoli, rimesse laterali e dal fondo, falli con cartellini, fuorigioco del guardalinee; VAR realistico solo nei dubbi (fuorigioco sul filo = sala VAR con linee e cm, senza monitor; rigore dubbio/mano in area/rigore non visto = On Field Review al monitor; gol normali = check veloce); esultanze: 4 gratis + 8 a Talenti (15-35), telecamera sul marcatore. Per il gioco vero servono eventi nuovi dal server (angolo, punizione, rigore, parata tipo, fuorigioco, var con esito) e le esultanze comprate salvate sul server.
- Prossimi: azzeramento per la Stagione 1 + togliere cron prova, accesso Google, SMTP proprio, poi Passo 3 allenamento e club.
