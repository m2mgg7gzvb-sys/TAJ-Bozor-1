
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_intent.dart';
import 'call_widgets.dart';
import 'config.dart';
import 'connection_screens.dart';
import 'lang_store.dart';
import 'theme.dart';
import 'theme_store.dart';
import 'field_glow.dart';
import 'notify_store.dart';
import 'platform_bridge.dart';
import 'presence.dart';
import 'splash_screen.dart';
import 'theme.dart';
import 'viewed_store.dart';

/// Подключение к серверу и настройки приложения. Бросает ошибку, если не получилось.
Future<void> bootstrap() async {
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseKey,
  );
  Supabase.instance.client.auth.onAuthStateChange.listen((state) {
    final session = state.session;
    if (state.event == AuthChangeEvent.signedIn && session != null) {
      checkAuthIntent(session.user);
      // Если аккаунт был помечен на удаление менее 14 дней назад, он восстанавливается при входе.
      Supabase.instance.client.rpc('restore_account').then((_) {}).catchError((_) {});
    }
    if (state.event == AuthChangeEvent.signedIn || state.event == AuthChangeEvent.signedOut) {
      loadThemeMode();
    }
  });
  await ViewedStore.load();
  await loadLang();
  await loadThemeMode();
  startNotifications();
  startPresence();
}

/// Похоже ли, что ошибка из-за сети (нет интернета или сервер не ответил).
bool _looksOffline(Object e) {
  final msg = e.toString();
  return !isOnline() ||
      msg.contains('Failed to fetch') ||
      msg.contains('ClientException') ||
      msg.contains('SocketException') ||
      msg.contains('XMLHttpRequest');
}

enum _BootState { loading, offline, error, ready }

/// Первый экран: пока приложение подключается, показывает загрузку, а при проблеме —
/// экран без интернета или экран ошибки с кнопкой «Повторить».
class BootApp extends StatefulWidget {
  const BootApp({super.key});

  @override
  State<BootApp> createState() => _BootAppState();
}

class _BootAppState extends State<BootApp> {
  _BootState _state = _BootState.loading;
  bool _starting = false;
  void Function()? _stopOnline;

  @override
  void initState() {
    super.initState();
    // Как только интернет вернулся, пробуем подключиться сами.
    _stopOnline = listenOnline(_onOnlineEvent);
    _start();
  }

  @override
  void dispose() {
    _stopOnline?.call();
    super.dispose();
  }

  void _onOnlineEvent() {
    if (_state == _BootState.offline) _start();
  }

  Future<void> _start() async {
    if (_starting) return;
    _starting = true;
    if (mounted && _state != _BootState.loading) setState(() => _state = _BootState.loading);
    if (!isOnline()) {
      _starting = false;
      if (mounted) setState(() => _state = _BootState.offline);
      return;
    }
    try {
      await bootstrap();
      if (mounted) setState(() => _state = _BootState.ready);
    } catch (e) {
      if (mounted) {
        setState(() => _state = _looksOffline(e) ? _BootState.offline : _BootState.error);
      }
    } finally {
      _starting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_state == _BootState.ready) return const TajBozorApp();
    final Widget home = switch (_state) {
      _BootState.offline => ConnectionScreen(problem: ConnectionProblem.offline, onRetry: _start),
      _BootState.error => ConnectionScreen(problem: ConnectionProblem.error, onRetry: _start),
      _ => const _LoadingScreen(),
    };
    return MaterialApp(
      title: 'TAJ Bozor',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: home,
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.transparent,
      body: CallBackground(
        child: Center(child: CircularProgressIndicator(color: kCallGold)),
      ),
    );
  }
}

class TajBozorApp extends StatelessWidget {
  const TajBozorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: tajikLang,
      builder: (_, __, ___) => ValueListenableBuilder<bool>(
        valueListenable: darkMode,
        builder: (_, dark, __) => MaterialApp(
          navigatorKey: appNavigatorKey,
          title: 'TAJ Bozor',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(dark: dark),
          // При смене темы весь экран пересоздаётся, чтобы все цвета обновились сразу.
          builder: (context, child) {
            // Общая зелёная подсветка полей ввода (ставится один раз)
            FieldGlow.install();
            // На широком экране (планшет, компьютер) приложение остаётся в колонке телефона по центру.
            final size = MediaQuery.sizeOf(context);
            final width = size.width < 520 ? size.width : 480.0;
            return KeyedSubtree(
              key: ValueKey<bool>(dark),
              child: ColoredBox(
                color: AppColors.background,
                child: Center(
                  child: SizedBox(
                    width: width,
                    height: size.height,
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
              ),
            );
          },
          home: const SplashScreen(),
        ),
      ),
    );
  }
}
