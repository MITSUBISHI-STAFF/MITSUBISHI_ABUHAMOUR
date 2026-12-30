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

// Messages never contain staff names, dates or announcement text.
const alerts = {
  announcement: ['New announcement', 'Open Fleet Master to read the notice.'],
  leave: ['Leave approved', 'Open your leave plan to review the dates.'],
  shift: ['Shift changed', 'Check your updated schedule in Fleet Master.'],
  'lube-tomorrow-open': ['Morning lube duty tomorrow', 'Check your assignment in Fleet Master.'],
  'lube-tomorrow-close': ['Evening lube duty tomorrow', 'Check your assignment in Fleet Master.'],
  'lube-today-open': ['Morning lube duty today', 'Open Fleet Master for your duty hours.'],
  'lube-today-close': ['Evening lube duty today', 'Open Fleet Master for your duty hours.'],
  test: ['Notifications enabled', 'Fleet Master can now send alerts to this device.']
};
self.addEventListener('push', event => {
  let kind;
  try { kind = event.data.json().kind; } catch {}
  if (!Object.hasOwn(alerts,kind)) return;
  const [title,body] = alerts[kind];
  event.waitUntil(self.registration.showNotification(title,{
    body,icon:new URL('fleet-192.png',root).href,tag:'fleet-'+kind,data:{kind}
  }));
});
self.addEventListener('notificationclick',event=>{
  event.notification.close();
  const kind = event.notification.data?.kind;
  if (!Object.hasOwn(alerts,kind)) return;
  event.waitUntil((async()=>{
    const windows = await self.clients.matchAll({type:'window',includeUncontrolled:true});
    const app = windows.find(w=>[root.href,new URL('index.html',root).href].includes(w.url.split(/[?#]/)[0]));
    if (app) {
      await app.focus();
      app.postMessage({fleetAlert:kind});
    } else await self.clients.openWindow(root.href+'#fleet-'+kind);
  })());
});
