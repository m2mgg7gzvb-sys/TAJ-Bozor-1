// Service worker для push-уведомлений. Регистрируется из push.js.

// Новая версия сразу берёт управление: иначе телефон продолжает работать со старым воркером,
// который показывает системный push даже при открытом приложении.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));
self.addEventListener('push', (event) => {
  let data = {};
  try {
    data = event.data ? event.data.json() : {};
  } catch (_) {
    data = { body: event.data ? event.data.text() : '' };
  }
  const title = data.title || 'TAJ Bozor';
  const isCall = title === 'Входящий звонок' || /звонит вам/.test(data.body || '');
  const options = {
    body: data.body || '',
    icon: 'icons/Icon-192.png',
    badge: 'icons/Icon-192.png',
    data: { url: data.url || '/' },
  };
  if (isCall) {
    // Звонок: не исчезает, пока его не нажмут, и вибрирует (Android).
    options.requireInteraction = true;
    options.vibrate = [400, 200, 400, 200, 400, 200, 400];
    options.tag = 'incoming-call';
    options.renotify = true;
  }
  event.waitUntil((async () => {
    // Приложение открыто и видно: обычное уведомление покажет сама страница баннером.
    // Звонки всё равно уходят системным push.
    if (!isCall) {
      const list = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
      if (list.some((c) => c.visibilityState === 'visible')) return;
    }
    await self.registration.showNotification(title, options);
  })());
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const isCall = event.notification.tag === 'incoming-call';
  // Для звонка открываем приложение заново: при запуске оно покажет входящий звонок.
  const url = isCall ? '/?incoming=1' : (event.notification.data && event.notification.data.url) || '/';
  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(async (list) => {
      for (const client of list) {
        if (isCall && 'navigate' in client) {
          await client.navigate(url);
        }
        if ('focus' in client) return client.focus();
      }
      return self.clients.openWindow(url);
    })
  );
});
