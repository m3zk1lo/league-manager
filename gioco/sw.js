// La Scalata: service worker minimo per installare l'app.
// Non salva niente in cache: il gioco si scarica sempre aggiornato dal sito.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', () => {});
// notifiche: arrivano anche a gioco chiuso
self.addEventListener('push', e => {
  let d = {}; try { d = e.data.json(); } catch (_) {}
  e.waitUntil(self.registration.showNotification(d.titolo || 'La Scalata', { body: d.testo || '', icon: 'icona-192.png' }));
});
self.addEventListener('notificationclick', e => {
  e.notification.close();
  e.waitUntil(self.clients.matchAll({ type: 'window' }).then(l => {
    const c = l.find(w => w.url.includes('/gioco/'));
    return c ? c.focus() : self.clients.openWindow('/gioco/');
  }));
});
