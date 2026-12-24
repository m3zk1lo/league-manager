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
- TUTTI I 9 PEZZI DECISI (24/12). Prossimo: Luca sceglie da cosa iniziare a costruire il gioco vero.
