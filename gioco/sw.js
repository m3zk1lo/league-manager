// La Scalata: service worker minimo per installare l'app.
// Non salva niente in cache: il gioco si scarica sempre aggiornato dal sito.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', () => {});
