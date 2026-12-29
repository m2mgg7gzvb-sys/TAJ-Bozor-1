import 'dart:async';
import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_screen.dart';
import 'notify_store.dart';
import 'platform_bridge.dart';

/// Публичный VAPID-ключ. Его можно хранить в приложении.
/// Приватный ключ хранится только в секретах Supabase и сюда не попадает.
const vapidPublicKey =
    'BNxovT-PVIMCZO6K6AjLO2SG6Im11hb2YDaoAsjwGYPI_Z2Y0f-y_FepIWeRpp55j0aUPQJskyjciXdyKWD2hUw';

/// Текущее разрешение: 'default', 'granted', 'denied' или 'unsupported'.
String pushPermission() {
  try {
    return tajPushPermission();
  } catch (_) {
    return 'unsupported';
  }
}

/// Включает уведомления на этом устройстве. Возвращает null при успехе или текст причины.
/// Вызывать только по нажатию кнопки пользователя.
Future<String?> enablePush() async {
  final me = Supabase.instance.client.auth.currentUser?.id;
  if (me == null) return 'Сначала войдите в аккаунт';

  if (!kIsWeb) return _enableAndroidPush(me);

  final raw = await tajPushSubscribe(vapidPublicKey);
  final data = jsonDecode(raw) as Map<String, dynamic>;
  final error = data['error'];
  if (error == 'denied') return 'Разрешите уведомления в настройках браузера';
  if (error == 'unsupported') {
    return 'Этот браузер не поддерживает уведомления. Откройте сайт в Chrome или Samsung Internet. На iPhone сначала добавьте сайт на экран «Домой»';
  }
  if (error != null) return 'Не удалось включить уведомления: $error';

  final keys = data['keys'] as Map<String, dynamic>;
  await Supabase.instance.client.from('push_subscriptions').upsert({
    'user_id': me,
    'endpoint': data['endpoint'],
    'p256dh': keys['p256dh'],
    'auth': keys['auth'],
  }, onConflict: 'endpoint');
  return null;
}

/// Android: получаем токен Firebase (FCM) и сохраняем его как подписку.
/// Токен хранится в поле endpoint с префиксом 'fcm:', ключи шифрования не нужны.
Future<String?> _enableAndroidPush(String me) async {
  try {
    await Firebase.initializeApp();
    final messaging = FirebaseMessaging.instance;
    final settings = await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      return 'Разрешите уведомления в настройках телефона';
    }
    final token = await messaging.getToken();
    if (token == null) return 'Не удалось получить токен уведомлений';
    await _saveAndroidToken(me, token);
    // Если Firebase сменит токен, сохраняем новый, иначе уведомления перестанут приходить.
    _listenTokenRefresh();
    await _ensureOpenHandler();
    return null;
  } catch (e) {
    return 'Не удалось включить уведомления: $e';
  }
}

Future<void> _saveAndroidToken(String me, String token) async {
  await Supabase.instance.client.from('push_subscriptions').upsert({
    'user_id': me,
    'endpoint': 'fcm:$token',
    'p256dh': '',
    'auth': '',
  }, onConflict: 'endpoint');
}

bool _refreshListening = false;
void _listenTokenRefresh() {
  if (_refreshListening) return;
  _refreshListening = true;
  FirebaseMessaging.instance.onTokenRefresh.listen((token) {
    final me = Supabase.instance.client.auth.currentUser?.id;
    if (me != null) _saveAndroidToken(me, token);
  });
}

/// Android: включены ли уведомления на этом телефоне (есть ли строка с текущим токеном).
Future<bool> androidPushOn() async {
  if (kIsWeb) return false;
  try {
    await Firebase.initializeApp();
    final token = await FirebaseMessaging.instance.getToken();
    if (token == null) return false;
    final row = await Supabase.instance.client
        .from('push_subscriptions')
        .select('id')
        .eq('endpoint', 'fcm:$token')
        .maybeSingle();
    return row != null;
  } catch (_) {
    return false;
  }
}

/// Android: выключает уведомления на этом телефоне. Возвращает null при успехе или текст причины.
Future<String?> disableAndroidPush() async {
  try {
    await Firebase.initializeApp();
    final messaging = FirebaseMessaging.instance;
    final token = await messaging.getToken();
    if (token != null) {
      await Supabase.instance.client
          .from('push_subscriptions')
          .delete()
          .eq('endpoint', 'fcm:$token');
    }
    await messaging.deleteToken();
    return null;
  } catch (e) {
    return 'Не удалось выключить уведомления: $e';
  }
}

/// Android: при запуске приложения подхватываем переход по уведомлению (открыть чат).
Future<void> initPushOpen() async {
  if (kIsWeb) return;
  try {
    await Firebase.initializeApp();
    await _ensureOpenHandler();
  } catch (_) {}
}

bool _openHandlerReady = false;
Future<void> _ensureOpenHandler() async {
  if (_openHandlerReady) return;
  _openHandlerReady = true;
  FirebaseMessaging.onMessageOpenedApp.listen(_openFromPush);
  final initial = await FirebaseMessaging.instance.getInitialMessage();
  if (initial != null) _openFromPush(initial);
}

void _openFromPush(RemoteMessage message) {
  final convId = message.data['conversation_id'];
  if (convId is! String || convId.isEmpty) return;
  // Небольшая пауза: после холодного старта навигатор появляется не сразу.
  Future.delayed(const Duration(milliseconds: 600), () {
    appNavigatorKey.currentState?.push(MaterialPageRoute(
      builder: (_) => ChatScreen(conversationId: convId, title: 'Чат'),
    ));
  });
}
