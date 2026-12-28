import 'telegram_login.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'call_screen.dart';
import 'frosted_glass.dart';
import 'incoming_call_screen.dart';
import 'theme.dart';

/// Навигатор приложения: нужен, чтобы показывать баннер поверх любого экрана.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// Есть непрочитанное (уведомления или сообщения) — для красной точки на вкладке.
final ValueNotifier<bool> hasUnread = ValueNotifier<bool>(false);

/// Меняется при каждом новом уведомлении: открытый экран уведомлений перечитывает список сам.
final ValueNotifier<int> notesRevision = ValueNotifier<int>(0);

/// Переписки, где есть непрочитанные сообщения — для точки у переписки.
final ValueNotifier<Set<String>> unreadChats = ValueNotifier<Set<String>>(<String>{});

/// Время последнего непрочитанного сообщения в переписке: по нему новые сверху.
final Map<String, DateTime> unreadSentAt = <String, DateTime>{};

/// Время последнего сообщения (своего или чужого) в каждой переписке: по нему список сортируется.
final Map<String, DateTime> lastActivityAt = <String, DateTime>{};

RealtimeChannel? _channel;
StreamSubscription<AuthState>? _authSub;

/// Возврат из фона: переподключаем канал и догружаем то, что пришло, пока приложение было свёрнуто.
class _ResumeWatcher with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (Supabase.instance.client.auth.currentSession == null) {
      // Вернулись из Telegram или WhatsApp без входа: продолжаем ждать подтверждение.
      final ctx = appNavigatorKey.currentState?.overlay?.context;
      if (ctx != null) unawaited(resumeTelegramLogin(ctx));
      return;
    }
    _onSession(Supabase.instance.client.auth.currentSession);
    refreshUnread();
    notesRevision.value++;
  }
}

final _ResumeWatcher _resumeWatcher = _ResumeWatcher();

/// Запускаем один раз при старте приложения: следим за входом и выходом.
void startNotifications() {
  _authSub ??= Supabase.instance.client.auth.onAuthStateChange.listen((state) {
    _onSession(state.session);
  });
  WidgetsBinding.instance.addObserver(_resumeWatcher);
  _onSession(Supabase.instance.client.auth.currentSession);
}

/// Какой чат сейчас открыт на экране: о новых сообщениях в нём баннер не показываем.
String? openConversationId;

void _onSession(Session? session) {
  _channel?.unsubscribe();
  _channel = null;
  if (session == null) {
    hasUnread.value = false;
    unreadChats.value = <String>{};
    unreadSentAt.clear();
    lastActivityAt.clear();
    return;
  }
  final db = Supabase.instance.client;
  final me = session.user.id;
  _channel = db.channel('user-$me')
    ..onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'notifications',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'user_id',
        value: me,
      ),
      callback: (payload) {
        final row = payload.newRecord;
        notesRevision.value++;
        if (row['kind'] == 'incoming_call') {
          _shownCalls.add(row['id'] as String);
          _showIncomingCall(row);
        } else {
          // Приложение открыто: показываем баннер внутри него, системный push не дублируется.
          showTopBanner(
            (row['title'] as String?) ?? 'Уведомление',
            (row['body'] as String?) ?? '',
          );
        }
        refreshUnread();
      },
    )
    ..onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'messages',
      callback: (payload) {
        final row = payload.newRecord;
        if (row['sender_id'] != me && row['conversation_id'] != openConversationId) {
          showTopBanner('Новое сообщение', (row['body'] as String?) ?? '');
        }
        refreshUnread();
      },
    )
    // Для админа: новые жалобы, объявления на проверке и обращения тоже обновляют точку.
    ..onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'listing_reports',
      callback: (_) => refreshUnread(),
    )
    ..onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'listings',
      callback: (_) => refreshUnread(),
    )
    ..subscribe();
  refreshUnread();
  _checkRecentCall(me);
}

final Set<String> _shownCalls = <String>{};

/// Если звонок пришёл, пока приложение было закрыто (нажали на push), показываем его при открытии.
Future<void> _checkRecentCall(String me) async {
  try {
    final since = DateTime.now().toUtc().subtract(const Duration(seconds: 60)).toIso8601String();
    final rows = await Supabase.instance.client
        .from('notifications')
        .select('id, kind, data')
        .eq('user_id', me)
        .eq('kind', 'incoming_call')
        .gte('created_at', since)
        .order('created_at', ascending: false)
        .limit(1);
    if (rows.isEmpty) return;
    final row = Map<String, dynamic>.from(rows.first);
    final id = row['id'] as String;
    if (_shownCalls.contains(id)) return;
    _shownCalls.add(id);
    // Небольшая пауза: навигатор приложения может быть ещё не готов сразу после запуска.
    Future.delayed(const Duration(seconds: 1), () => _showIncomingCall(row));
  } catch (_) {
    // Без этой проверки звонок всё равно придёт через realtime.
  }
}

/// Входящий звонок: баннер сверху поверх любого экрана, с мелодией и вибрацией.
void _showIncomingCall(Map<String, dynamic> row) {
  final data = row['data'];
  if (data is! Map) return;
  final channel = data['channel'] as String?;
  final callerName = (data['caller_name'] as String?) ?? 'Звонит пользователь';
  if (channel == null || channel.isEmpty) return;
  // Уже в другом звонке: второй входящий не открываем, иначе звонки перемешаются.
  if (activeCallChannel != null && activeCallChannel != channel) return;
  if (appNavigatorKey.currentState == null) return;
  showIncomingCallBanner(channel: channel, callerName: callerName);
}

/// Пересчитываем непрочитанное: уведомления и переписки.
Future<void> refreshUnread() async {
  final db = Supabase.instance.client;
  final me = db.auth.currentUser?.id;
  if (me == null) return;
  try {
    final notes = await db
        .from('notifications')
        .select('id')
        .eq('user_id', me)
        .eq('is_read', false);
    final convs = List<Map<String, dynamic>>.from(
        await db.from('conversations').select('id, kind, status, buyer_id'));
    final prefs = await SharedPreferences.getInstance();
    final unread = <String>{};
    lastActivityAt.clear();
    for (final c in convs) {
      final id = c['id'] as String;
      // Обращения сотрудника: завершённые не считаются, ожидающие считаются новыми всегда
      if (c['kind'] == 'support' && c['buyer_id'] != me) {
        if (c['status'] == 'answered') continue;
        if (c['status'] == 'waiting') {
          unread.add(id);
          unreadSentAt.putIfAbsent(id, DateTime.now);
          continue;
        }
      }
      final last = List<Map<String, dynamic>>.from(await db
          .from('messages')
          .select('sender_id, created_at')
          .eq('conversation_id', id)
          .order('created_at', ascending: false)
          .limit(1));
      if (last.isEmpty) continue;
      final m = last.first;
      lastActivityAt[id] = DateTime.parse(m['created_at'] as String);
      if (m['sender_id'] == me) continue;
      final readAt = prefs.getString('read_$id');
      final sentAt = DateTime.parse(m['created_at'] as String);
      if (readAt == null || sentAt.isAfter(DateTime.parse(readAt))) {
        unread.add(id);
        unreadSentAt[id] = sentAt;
      }
    }
    unreadSentAt.removeWhere((k, _) => !unread.contains(k));
    unreadChats.value = unread;
    // Админу точка горит и при новых жалобах, объявлениях на проверке или обращениях.
    var staffNew = false;
    final prof = await db.from('profiles').select('is_admin').eq('id', me).maybeSingle();
    if (prof?['is_admin'] == true) {
      final mod = await db.from('listings').select('id').eq('status', 'moderation').limit(1);
      final rep = await db.from('listing_reports').select('id').eq('status', 'open').limit(1);
      final sup = await db.from('conversations').select('id').eq('kind', 'support').eq('status', 'waiting').limit(1);
      staffNew = mod.isNotEmpty || rep.isNotEmpty || sup.isNotEmpty;
    }
    hasUnread.value = notes.isNotEmpty || unread.isNotEmpty || staffNew;
  } catch (_) {
    // Без подсчёта точка просто не изменится.
  }
}

/// Отмечаем переписку прочитанной, когда её открыли.
Future<void> markChatRead(String conversationId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('read_$conversationId', DateTime.now().toUtc().toIso8601String());
  } catch (_) {
    // Не критично.
  }
  await refreshUnread();
}

/// Баннер сверху экрана на 5 секунд; нажатие закрывает его.
void showTopBanner(
  String title,
  String body, {
  VoidCallback? onTap,
  String? secondaryLabel,
  VoidCallback? onSecondary,
}) {
  final overlay = appNavigatorKey.currentState?.overlay;
  if (overlay == null) return;
  late OverlayEntry entry;
  final shown = ValueNotifier<bool>(true);
  // Плавно уезжает вверх и гаснет, потом убирается из оверлея.
  void close() {
    if (!shown.value) return;
    shown.value = false;
    Future.delayed(const Duration(milliseconds: 400), () {
      if (entry.mounted) entry.remove();
    });
  }

  entry = OverlayEntry(
    builder: (_) => Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: _TopBannerMotion(shown: shown, child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                close();
                onTap?.call();
              },
              borderRadius: BorderRadius.circular(26),
              child: GlassWindow(
                radius: 26,
                padding: const EdgeInsets.fromLTRB(12, 11, 14, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1F5A4A),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.workspace_premium_rounded, color: Color(0xFFE8C36A), size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'TAJ Bozor',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                              Text('сейчас', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                            ],
                          ),
                          const SizedBox(height: 1),
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                          if (body.isNotEmpty)
                            Text(
                              body,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: AppColors.ink, fontSize: 14, height: 1.3),
                            ),
                          if (secondaryLabel != null)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: () {
                                  close();
                                  onSecondary?.call();
                                },
                                child: Text(secondaryLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      )),
    ),
  );
  overlay.insert(entry);
  Future.delayed(const Duration(seconds: 5), close);
}

/// Плавное появление сверху и уход вверх с затуханием.
class _TopBannerMotion extends StatefulWidget {
  const _TopBannerMotion({required this.shown, required this.child});

  final ValueNotifier<bool> shown;
  final Widget child;

  @override
  State<_TopBannerMotion> createState() => _TopBannerMotionState();
}

class _TopBannerMotionState extends State<_TopBannerMotion> {
  bool _entered = false;

  @override
  void initState() {
    super.initState();
    // Сначала баннер построен за экраном, на следующем кадре выезжает.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _entered = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: widget.shown,
      builder: (_, on, child) {
        final visible = _entered && on;
        return AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, -1.4),
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}
