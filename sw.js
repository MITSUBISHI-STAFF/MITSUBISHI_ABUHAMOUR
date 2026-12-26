// Only the public connection notice is stored. Always load Fleet Master from the network.
const root = new URL(self.registration.scope);
const notice = new URL('offline.html', root).href;
const cacheName = 'fleet-notice-' + root.pathname;

self.addEventListener('install', event => {
  event.waitUntil((async () => {
    const cache = await caches.open(cacheName);
    await cache.add(new Request(notice, {cache: 'reload', credentials: 'omit'}));
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', event => event.waitUntil(self.clients.claim()));

self.addEventListener('fetch', event => {
  const request = event.request;
  if (request.method !== 'GET' || request.mode !== 'navigate') return;
  const url = new URL(request.url);
  if (url.origin !== root.origin ||
      ![root.pathname, root.pathname + 'index.html'].includes(url.pathname)) return;
  event.respondWith(fetch(request, {cache: 'no-cache'}).catch(async () =>
    (await caches.match(notice, {cacheName})) || Response.error()
  ));
});
