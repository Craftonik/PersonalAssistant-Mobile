// Cache only public app files. Authentication, Firestore, and user data never enter the HTTP cache.
const CACHE='pa-shell-0.7.0-v1';
const ASSETS=['./','./index.html','./app.css','./app.mjs','./protocol.mjs','./storage.mjs','./sync.mjs','./device-registry.mjs','./runtime-policy.mjs','./manifest.webmanifest','./assets/icon-180.png','./assets/icon-192.png','./assets/icon-512.png','./assets/icon-maskable.png'];
const allowed=new Set(ASSETS.map(p=>new URL(p,self.registration.scope).href));
self.addEventListener('install',event=>event.waitUntil(caches.open(CACHE).then(async cache=>{
  for(const path of ASSETS){const request=new Request(new URL(path,self.registration.scope),{cache:'reload'});const response=await fetch(request);if(!response.ok)throw Error('Missing app resource');await cache.put(request,response);}
})));
self.addEventListener('activate',event=>event.waitUntil((async()=>{for(const key of await caches.keys())if(key.startsWith('pa-shell-')&&key!==CACHE)await caches.delete(key);await self.clients.claim();})()));
// New code activates only when requested from the update banner, or when previous clients close.
self.addEventListener('message',event=>{if(event.data==='ACTIVATE_UPDATE')self.skipWaiting();});
self.addEventListener('fetch',event=>{
  if(event.request.method!=='GET'||!allowed.has(event.request.url))return;
  event.respondWith(caches.open(CACHE).then(async cache=>(await cache.match(event.request))||fetch(event.request)));
});
