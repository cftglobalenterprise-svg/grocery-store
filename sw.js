// POS 离线快取（service worker）
// 目的：店里 WiFi 断了，也能打开 POS 页面（页面本身和几个外部程式库存在手机里）。
// · 页面（index.html 等同网站的档案）：先上网抓最新版，4 秒抓不到才用手机里存的那份 → 有网时一样是最新版。
// · 外部程式库（supabase-js、条码、Excel、字体）：先用手机里的，背景再更新。
// · Supabase 的资料请求完全不经过这里，不会被快取。
// 关掉：在 POS 的 console 执行 localStorage.setItem('posSW','0')，再重新整理两次。
const CACHE = 'pos-offline-v1';
const CDN_PRECACHE = [
  'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2',
  'https://unpkg.com/@zxing/library@0.21.3/umd/index.min.js',
  'https://cdn.jsdelivr.net/npm/xlsx@0.18.5/dist/xlsx.full.min.js'
];
const CDN_HOSTS = ['cdn.jsdelivr.net', 'unpkg.com', 'fonts.googleapis.com', 'fonts.gstatic.com'];

function scopeUrl() { return new URL(self.registration.scope); }
// index.html、目录本身（/xxx/）、带 ?参数 的都存成同一份
function pageKey(url) {
  const scope = scopeUrl();
  if(url.pathname === scope.pathname || url.pathname === scope.pathname + 'index.html') return scope.href;
  return url.origin + url.pathname;
}

self.addEventListener('install', (ev) => {
  ev.waitUntil((async () => {
    const c = await caches.open(CACHE);
    const scope = scopeUrl().href;
    const jobs = [
      fetch(scope, { cache: 'no-cache' }).then(r => (r.ok && r.type === 'basic') ? c.put(scope, r) : null),
      fetch(new URL('apple-touch-icon.png', scope).href).then(r => r.ok ? c.put(new URL('apple-touch-icon.png', scope).href, r) : null)
    ].concat(CDN_PRECACHE.map(u => fetch(u, { mode: 'cors' }).then(r => r.ok ? c.put(u, r) : null)));
    await Promise.all(jobs.map(p => p.catch(() => null)));
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (ev) => {
  ev.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.filter(k => k.indexOf('pos-offline-') === 0 && k !== CACHE).map(k => caches.delete(k)));
    await self.clients.claim();
  })());
});

function timeout(p, ms) {
  return new Promise((resolve, reject) => {
    const t = setTimeout(() => reject(new Error('timeout')), ms);
    p.then(v => { clearTimeout(t); resolve(v); }, e => { clearTimeout(t); reject(e); });
  });
}

async function networkFirst(ev, url) {
  const req = ev.request;
  const key = pageKey(url);
  const c = await caches.open(CACHE);
  const net = fetch(req).then(r => {
    if(r && r.ok && r.type === 'basic') ev.waitUntil(c.put(key, r.clone()).catch(() => {}));
    return r;
  });
  try {
    return await timeout(net, req.mode === 'navigate' ? 4000 : 8000);
  } catch(e) {
    const hit = await c.match(key, { ignoreSearch: true });
    if(hit) return hit;
    return net; // 手机里没有存过 → 继续等网络
  }
}

async function staleWhileRevalidate(ev) {
  const req = ev.request;
  const c = await caches.open(CACHE);
  const hit = await c.match(req.url, { ignoreVary: true, ignoreSearch: false });
  const net = fetch(req).then(r => {
    if(r && (r.ok || r.type === 'opaque')) return c.put(req.url, r.clone()).then(() => r, () => r);
    return r;
  }).catch(() => null);
  if(hit) { ev.waitUntil(net); return hit; }
  const r = await net;
  return r || Response.error();
}

self.addEventListener('fetch', (ev) => {
  const req = ev.request;
  if(req.method !== 'GET') return;
  let url;
  try { url = new URL(req.url); } catch(e) { return; }
  if(url.origin === self.location.origin) {
    if(url.pathname.endsWith('/sw.js')) return;
    ev.respondWith(networkFirst(ev, url));
    return;
  }
  if(CDN_HOSTS.indexOf(url.hostname) >= 0) ev.respondWith(staleWhileRevalidate(ev));
  // 其它（Supabase 资料等）不拦截
});
