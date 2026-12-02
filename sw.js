// Mermoz Gbairai News — l'appli s'ouvre même sans réseau (le fil, lui, a besoin d'Internet)
const CACHE = 'mgn-v2';
const SHELL = ['./', './index.html', './config.js', './manifest.webmanifest', './favicon.svg', './icon-192.png', './icon-512.png', './apple-touch-icon.png', './cover.png'];
self.addEventListener('install', e => e.waitUntil(caches.open(CACHE).then(c => c.addAll(SHELL)).then(() => self.skipWaiting())));
self.addEventListener('activate', e => e.waitUntil(caches.keys().then(k => Promise.all(k.filter(x => x !== CACHE).map(x => caches.delete(x)))).then(() => self.clients.claim())));
self.addEventListener('fetch', e => {
  const req = e.request, url = new URL(req.url);
  if (req.method !== 'GET' || url.hostname.endsWith('supabase.co')) return;   // jamais de cache pour les données
  if (req.mode === 'navigate' || url.pathname.endsWith('config.js')) {
    e.respondWith(fetch(req).then(r => { const c = r.clone(); caches.open(CACHE).then(x => x.put(req, c)); return r; }).catch(() => caches.match(req).then(h => h || caches.match('./index.html'))));
    return;
  }
  e.respondWith(caches.match(req).then(h => h || fetch(req).then(r => {
    if (r.ok && (url.origin === location.origin || /gstatic|googleapis|jsdelivr/.test(url.hostname))) { const c = r.clone(); caches.open(CACHE).then(x => x.put(req, c)); }
    return r;
  })));
});

// Notifications : afficher le message reçu
self.addEventListener('push', e => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (err) { d = { body: e.data && e.data.text() }; }
  e.waitUntil(self.registration.showNotification(d.title || 'Mermoz Gbairai News', {
    body: d.body || 'Du nouveau au lycée !',
    icon: './icon-192.png',
    badge: './icon-192.png',
    tag: d.tag || 'gbairai',
    renotify: true,
    data: { url: d.url || './' }
  }));
});

// Toucher la notification ouvre l'appli (ou la remet devant si elle est déjà ouverte)
self.addEventListener('notificationclick', e => {
  e.notification.close();
  const url = new URL(e.notification.data && e.notification.data.url || './', self.registration.scope).href;
  e.waitUntil(clients.matchAll({ type: 'window', includeUncontrolled: true }).then(list => {
    for (const c of list) if (c.url.startsWith(self.registration.scope) && 'focus' in c) { c.navigate(url).catch(() => {}); return c.focus(); }
    return clients.openWindow(url);
  }));
});
