// يخلي Walletak يفتح من غير نت بعد أول مرة. tool/build_web.sh بيملا النسخة وقايمة الملفات وقت البناء.
const CACHE = 'wallit-__VERSION__';
// محرك الرسم ليه نسختين: نسخة لكروم ونسخة لباقي المتصفحات (سفاري). بننزّل اللي المتصفح ده بيستعملها بس.
const isChromium = typeof Intl.v8BreakIterator !== 'undefined';
const FILES = [/*__FILES__*/].filter(
  (f) => !f.startsWith('canvaskit/') || f.startsWith('canvaskit/chromium/') === isChromium,
);

self.addEventListener('install', (e) => {
  // cache: 'reload' عشان ميخزنش نسخة قديمة من كاش المتصفح مع ملفات جديدة.
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(FILES.map((f) => new Request(f, { cache: 'reload' })))));
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((k) => k.startsWith('wallit-') && k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});

// index.html بيبعتها أول ما التطبيق يفتح ويلاقي نسخة جديدة جاهزة، قبل ما Flutter يبدأ.
self.addEventListener('message', (e) => {
  if (e.data === 'activate') self.skipWaiting();
});

self.addEventListener('fetch', (e) => {
  const url = new URL(e.request.url);
  if (e.request.method !== 'GET' || url.origin !== location.origin) return;
  e.respondWith(
    caches.open(CACHE).then(async (c) => {
      const key = e.request.mode === 'navigate' ? './' : e.request;
      const hit = await c.match(key, { ignoreSearch: true });
      if (hit) return hit;
      const res = await fetch(e.request);
      if (res.ok) c.put(e.request, res.clone());
      return res;
    }),
  );
});
