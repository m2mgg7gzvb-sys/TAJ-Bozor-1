import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_appeals_screen.dart';
import 'admin_broadcast_screen.dart';
import 'admin_listings_screen.dart';
import 'admin_log.dart';
import 'admin_managers_screen.dart';
import 'admin_mfa.dart';
import 'admin_threads.dart';
import 'lang_store.dart';
import 'listing_reports.dart';
import 'nav_state.dart';
import 'moderation_screen.dart';
import 'support_tickets_screen.dart';
import 'theme.dart';
import 'user_complaints.dart';
import 'green_button.dart';

const _kBlue = Color(0xFF2F80ED);
const _kPurple = Color(0xFF8E5CF6);
const _kOrange = Color(0xFFF59E0B);

/// Вкладка «Панель» для админов: сводка, аналитика за период и все админские разделы.
class AdminPanelTab extends StatefulWidget {
  const AdminPanelTab({super.key});

  @override
  State<AdminPanelTab> createState() => _AdminPanelTabState();
}

class _AdminPanelTabState extends State<AdminPanelTab> {
  static const _periods = [
    ('7 дней', '7 рӯз'),
    ('30 дней', '30 рӯз'),
    ('Этот месяц', 'Ин моҳ'),
    ('Всё время', 'Ҳама вақт'),
  ];

  int _period = 2;
  bool _loading = false;
  String? _error;
  Map<String, dynamic>? _stats;
  String? _adminName;
  bool _isSuper = false;
  List<Map<String, dynamic>> _events = [];
  Map<String, dynamic>? _work;
  String? _adminAvatar;
  int? _online;
  Timer? _onlineTimer;
  /// Сколько ждут внимания админа в каждом разделе (красная точка на плитке).
  Map<String, int> _counts = {};
  final List<StreamSubscription<dynamic>> _subs = [];
  /// Когда в разделе последний раз прибавилось ожидающее — такой раздел выводим первым.
  final Map<String, DateTime> _bumpedAt = {};
  Timer? _statsDebounce;
  int _tick = 0;

  bool _active = false;
  /// Права текущего админа (null — ещё не загружены: показываем всё, сервер всё равно проверит).
  Set<String>? _perms;

  bool _can(String perm) => _perms == null || _perms!.contains(perm);

  @override
  void initState() {
    super.initState();
    // Код не запрашиваем сами при входе на вкладку: показываем экран «Панель защищена»,
    // окно кода открывается только по кнопке «Ввести код». Если код уже введён в этом запуске — сразу открываем.
    tabIndex.addListener(_onTabChanged);
    if (tabIndex.value == panelTabIndex && adminPanelUnlocked) _activate();
  }

  @override
  void dispose() {
    tabIndex.removeListener(_onTabChanged);
    _onlineTimer?.cancel();
    _statsDebounce?.cancel();
    for (final sub in _subs) {
      sub.cancel();
    }
    super.dispose();
  }

  void _onTabChanged() {
    if (tabIndex.value == panelTabIndex && !_active && adminPanelUnlocked) _activate();
  }

  Future<void> _tryUnlock() async {
    if (!mounted) return;
    final ok = await unlockAdminPanel(context);
    if (ok && mounted) _activate();
  }

  /// Запускаем данные и обновления — только после успешного кода.
  void _activate() {
    if (_active) return;
    _active = true;
    setState(() {});
    _load();
    _loadOnline();
    _startLive();
    _loadProfile();
    // Онлайн — каждые 30 секунд, статистика — каждую минуту, пока открыта панель
    _onlineTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _loadOnline();
      _tick++;
      if (_tick % 2 == 0) _load();
    });
  }

  /// Живые счётчики «что ждёт внимания»: обновляются сразу, без перезахода в приложение.
  void _startLive() {
    final db = Supabase.instance.client;
    _watch('support', db.from('conversations').stream(primaryKey: ['id']).eq('kind', 'support'),
        (rows) => rows.where((r) => r['status'] == 'waiting').length);
    _watch('moder', db.from('listings').stream(primaryKey: ['id']).eq('status', 'moderation'));
    _watch('reports', db.from('listing_reports').stream(primaryKey: ['id']).eq('status', 'open'));
    _watch('appeals', db.from('review_appeals').stream(primaryKey: ['id']).eq('status', 'pending'));
    _watch('complaints', db.from('complaints').stream(primaryKey: ['id']).eq('status', 'open'));
  }

  void _watch(
    String key,
    Stream<List<Map<String, dynamic>>> stream, [
    int Function(List<Map<String, dynamic>>)? count,
  ]) {
    _subs.add(stream.listen((rows) {
      if (!mounted) return;
      final n = count != null ? count(rows) : rows.length;
      final first = !_counts.containsKey(key);
      if (!first && n > (_counts[key] ?? 0)) _bumpedAt[key] = DateTime.now();
      setState(() => _counts = {..._counts, key: n});
      _scheduleStats();
    }, onError: (_) {}));
  }

  /// Когда что-то изменилось в очередях, статистика тоже пересчитывается (с паузой 2 секунды).
  void _scheduleStats() {
    _statsDebounce?.cancel();
    _statsDebounce = Timer(const Duration(seconds: 2), () {
      if (mounted) _load();
    });
  }

  /// Последние события и статистика чатов за выбранный период.
  Future<void> _loadFeed(DateTime from, DateTime to) async {
    if (_can('reports.view')) try {
      final res = await Supabase.instance.client.rpc('admin_feed_and_chats', params: {
        'p_from': from.toIso8601String(),
        'p_to': to.toIso8601String(),
      });
      if (!mounted) return;
      final m = Map<String, dynamic>.from(res as Map);
      setState(() {
        _events = [for (final e in (m['events'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
      });
    } catch (_) {
      // Без блока событий панель работает как раньше
    }
    if (_can('admins.view')) try {
      // Скорость работы всегда за неделю, независимо от выбранного периода
      final weekTo = DateTime.now();
      final weekFrom = weekTo.subtract(const Duration(days: 7));
      final res = await Supabase.instance.client.rpc('admin_work_stats', params: {
        'p_from': weekFrom.toIso8601String(),
        'p_to': weekTo.toIso8601String(),
      });
      if (!mounted) return;
      setState(() => _work = Map<String, dynamic>.from(res as Map));
    } catch (_) {
      // Без блока скорости работы панель работает как раньше
    }
  }

  /// Имя и аватарка админа для шапки.
  Future<void> _loadProfile() async {
    final db = Supabase.instance.client;
    final me = db.auth.currentUser?.id;
    if (me == null) return;
    try {
      final p = await db.from('profiles').select('name, avatar_url, is_super_admin').eq('id', me).maybeSingle();
      if (!mounted || p == null) return;
      setState(() {
        _adminName = (p['name'] as String?)?.trim();
        _adminAvatar = p['avatar_url'] as String?;
        _isSuper = p['is_super_admin'] == true;
      });
    } catch (_) {
      // Без имени в шапке останется подпись по умолчанию
    }
    try {
      final res = await db.rpc('admin_my_perms');
      if (!mounted) return;
      final m = Map<String, dynamic>.from(res as Map);
      setState(() => _perms = {for (final p in (m['perms'] as List? ?? const [])) p.toString()});
    } catch (_) {
      // Без списка прав показываем все разделы; сервер всё равно проверит доступ
    }
  }

  /// Сколько людей сейчас в приложении (отметка «был в сети» за последние 3 минуты).
  Future<void> _loadOnline() async {
    if (!_can('users.view')) return;
    try {
      final res = await Supabase.instance.client.rpc('admin_online_now');
      if (!mounted) return;
      setState(() => _online = (res as num?)?.toInt() ?? 0);
    } catch (_) {
      // Без числа карточка покажет прочерк
    }
  }

  /// Границы периода в UTC: [от, до).
  (DateTime, DateTime) _range(int p, DateTime now) {
    final end = now.add(const Duration(days: 1));
    switch (p) {
      case 0:
        return (now.subtract(const Duration(days: 7)), end);
      case 1:
        return (now.subtract(const Duration(days: 30)), end);
      case 2:
        return (DateTime.utc(now.year, now.month, 1), end);
      default:
        return (DateTime.utc(2020, 1, 1), end);
    }
  }

  Future<void> _load() async {
    if (!_can('users.view')) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final (from, to) = _range(_period, DateTime.now().toUtc());
    try {
      final res = await Supabase.instance.client.rpc('admin_stats', params: {
        'p_from': from.toIso8601String(),
        'p_to': to.toIso8601String(),
      });
      if (!mounted) return;
      setState(() {
        _stats = Map<String, dynamic>.from(res as Map);
        _loading = false;
      });
      _loadFeed(from, to);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = tr('Не удалось загрузить статистику', 'Оморӣ омор нашуд');
        _loading = false;
      });
    }
  }

  void _open(Widget screen, {bool direct = false}) {
    if (direct) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen)).then((_) => _load());
    } else {
      openAdminScreen(context, screen).then((_) => _load());
    }
  }

  /// Экран до ввода кода.
  Widget _lockedView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline_rounded, size: 56, color: AppColors.primary),
            const SizedBox(height: 16),
            Text(
              tr('Панель защищена', 'Панел муҳофизат шудааст'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'Введите код из приложения-аутентификатора. До выхода из приложения повторно не спросим.',
                'Рамзро аз барномаи аутентификатор ворид кунед. То баромадан аз барнома дубора напурсем.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 20),
            GreenButton(
              onPressed: _tryUnlock,
              child: Text(tr('Ввести код', 'Рамзро ворид кунед')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_active) return SafeArea(child: _lockedView());
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 12, 16, 120 + MediaQuery.paddingOf(context).bottom),
          children: [
            _header(),
            const SizedBox(height: 16),
            if (_can('users.view')) ...[
              _onlineCard(),
              const SizedBox(height: 16),
            ],
            if (!_can('users.view'))
              const SizedBox.shrink()
            else if (_loading && _stats == null)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(_error!, style: TextStyle(color: AppColors.muted)),
              )
            else if (_stats != null) ...[
              _metricsGrid(_stats!),
              const SizedBox(height: 16),
              _analytics(_stats!),
            ],
            const SizedBox(height: 24),
            _sectionTitle(tr('Быстрые действия', 'Амалҳои зуд')),
            const SizedBox(height: 12),
            _actionsGrid(),
            const SizedBox(height: 24),
            if (_can('reports.view')) ...[
              _eventsCard(),
              const SizedBox(height: 16),
            ],
            if (_can('admins.view')) _workStatsCard(),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final name = (_adminName?.isNotEmpty ?? false) ? _adminName! : tr('Администратор', 'Администратор');
    final url = (_adminAvatar?.isNotEmpty ?? false) ? _adminAvatar : null;
    return Row(
      children: [
        CircleAvatar(
          radius: 26,
          backgroundColor: AppColors.primary.withValues(alpha: 0.14),
          backgroundImage: url != null ? NetworkImage(url) : null,
          child: url != null
              ? null
              : Text(
                  name.characters.first.toUpperCase(),
                  style: TextStyle(color: AppColors.primary, fontSize: 20, fontWeight: FontWeight.w800),
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              Text(
                tr('Управление площадкой', 'Идоракунии майдон'),
                style: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Карточка «Сейчас на сайте»: сколько пользователей в приложении прямо сейчас.
  Widget _onlineCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(radius: 20),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: const Color(0xFF24B36B).withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.wifi_tethering_rounded, color: Color(0xFF24B36B), size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Сейчас на сайте', 'Ҳоло дар сайт'),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                Text(
                  tr('в приложении за последние 3 минуты', 'дар барнома дар 3 дақиқаи охир'),
                  style: TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
          Text(
            _online?.toString() ?? '—',
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Color(0xFF24B36B)),
          ),
        ],
      ),
    );
  }

  String _ago(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return tr('${math.max(d.inMinutes, 1)} мин назад', '${math.max(d.inMinutes, 1)} дақ. пеш');
    if (d.inHours < 24) return tr('${d.inHours} ч назад', '${d.inHours} соат пеш');
    return tr('${d.inDays} дн назад', '${d.inDays} рӯз пеш');
  }

  Widget _eventsCard() {
    final kinds = {
      'listing': (Icons.add_rounded, AppColors.primary),
      'user': (Icons.person_rounded, _kBlue),
      'report': (Icons.flag_rounded, _kOrange),
      'complaint': (Icons.report_gmailerrorred_rounded, Colors.red),
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Последние события', 'Рӯйдодҳои охирин'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              if (_active)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFF24B36B), shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text(tr('Онлайн', 'Онлайн'), style: const TextStyle(color: Color(0xFF24B36B), fontWeight: FontWeight.w700)),
                ]),
            ],
          ),
          const SizedBox(height: 10),
          if (_events.isEmpty)
            Text(tr('Пока нет событий', 'Ҳоло рӯйдод нест'), style: TextStyle(color: AppColors.muted))
          else
            for (final e in _events) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: (kinds[e['kind']]?.$2 ?? AppColors.primary).withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(kinds[e['kind']]?.$1 ?? Icons.circle, size: 18, color: kinds[e['kind']]?.$2 ?? AppColors.primary),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${e['title'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                          if ((e['sub'] ?? '').toString().isNotEmpty)
                            Text('${e['sub']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: AppColors.muted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(_ago('${e['at'] ?? ''}'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }

  /// Скорость работы админов за период: сколько в среднем занимает каждая задача.
  Widget _workStatsCard() {
    Map<String, dynamic> part(String k) => Map<String, dynamic>.from((_work?[k] as Map?) ?? const {});
    final rows = [
      (Icons.fact_check_outlined, AppColors.primary, tr('Проверка объявлений', 'Санҷиши эълонҳо'), part('moderation')),
      (Icons.support_agent_rounded, _kBlue, tr('Ответ на обращения', 'Ҷавоб ба мурољиатҳо'), part('support')),
      (Icons.flag_outlined, _kOrange, tr('Жалобы', 'Шикоятҳо'), part('reports')),
      (Icons.gavel_outlined, _kPurple, tr('Обжалования', 'Шикоятҳо ба баҳо'), part('appeals')),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Скорость работы', 'Суръати кор'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(tr('Среднее время за последние 7 дней', 'Вақти миёна дар 7 рӯзи охир'),
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 12),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: r.$2.withValues(alpha: 0.14), shape: BoxShape.circle),
                    child: Icon(r.$1, size: 18, color: r.$2),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.$3, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        Text(
                          tr('Закрыто: ${(r.$4['count'] as num?)?.toInt() ?? 0}',
                              'Баста шуд: ${(r.$4['count'] as num?)?.toInt() ?? 0}'),
                          style: TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _fmtMinutes((r.$4['avg_minutes'] as num?)?.toDouble()),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _fmtMinutes(double? m) {
    if (m == null) return '—';
    if (m < 60) return tr('${m.round()} мин', '${m.round()} дақ.');
    if (m < 1440) return tr('${(m / 60).toStringAsFixed(1)} ч', '${(m / 60).toStringAsFixed(1)} соат');
    return tr('${(m / 1440).toStringAsFixed(1)} дн', '${(m / 1440).toStringAsFixed(1)} рӯз');
  }

  Widget _sectionTitle(String text) =>
      Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800));

  Widget _metricsGrid(Map<String, dynamic> s) {
    int n(String k) => (s[k] as num?)?.toInt() ?? 0;
    final items = [
      (Icons.post_add_rounded, _kBlue, tr('Объявления', 'Эълонҳо'), n('listings_created')),
      (Icons.inventory_2_outlined, AppColors.primary, tr('Активные', 'Фаъол'), n('listings_active')),
      (Icons.person_add_alt_1_rounded, _kPurple, tr('Регистрации', 'Сабтнома'), n('registrations')),
      (Icons.chat_bubble_outline_rounded, _kOrange, tr('Сообщения', 'Паёмҳо'), n('messages')),
    ];
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 16),
              decoration: cardDecoration(radius: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: items[i].$2.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(items[i].$1, color: items[i].$2, size: 20),
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      items[i].$4.toString(),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    items[i].$3,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, height: 1.2),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 10,
                    width: double.infinity,
                    child: CustomPaint(painter: _WavePainter(items[i].$2)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _analytics(Map<String, dynamic> s) {
    final raw = (s['series'] as List?) ?? const [];
    final days = raw.length > 31 ? raw.sublist(raw.length - 31) : raw;
    final reg = [for (final d in days) ((d as Map)['reg'] as num?)?.toDouble() ?? 0];
    final lst = [for (final d in days) ((d as Map)['lst'] as num?)?.toDouble() ?? 0];
    final labels = [for (final d in days) _shortDate((d as Map)['d']?.toString() ?? '')];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.bar_chart_rounded, color: AppColors.primary, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr('Аналитика площадки', 'Таҳлили майдон'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < _periods.length; i++) ...[
                  _pill(tr(_periods[i].$1, _periods[i].$2), selected: _period == i, onTap: () {
                    setState(() => _period = i);
                    _load();
                  }),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _legend(AppColors.primary, tr('Регистрации', 'Сабтнома')),
              const SizedBox(width: 14),
              _legend(_kBlue, tr('Объявления', 'Эълонҳо')),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 170,
            width: double.infinity,
            child: days.length < 2
                ? Center(child: Text(tr('Нет данных', 'Маълумот нест'), style: TextStyle(color: AppColors.muted)))
                : CustomPaint(painter: _LineChartPainter(reg: reg, lst: lst, grid: AppColors.muted.withValues(alpha: 0.15))),
          ),
          if (labels.length >= 2) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(labels.first, style: TextStyle(fontSize: 11, color: AppColors.muted)),
                Text(labels[labels.length ~/ 2], style: TextStyle(fontSize: 11, color: AppColors.muted)),
                Text(labels.last, style: TextStyle(fontSize: 11, color: AppColors.muted)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// 'yyyy-mm-dd' → 'dd.mm'
  String _shortDate(String d) => d.length >= 10 ? '${d.substring(8, 10)}.${d.substring(5, 7)}' : d;

  Widget _pill(String text, {required bool selected, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.muted.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppColors.ink,
          ),
        ),
      ),
    );
  }

  Widget _legend(Color c, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      );

  /// Быстрые действия: две строки, прокрутка вбок. Разделы с ожидающими задачами
  /// (красная точка) поднимаются в начало.
  Widget _actionsGrid() {
    // Последнее поле — нужное право; пустое — раздел виден всем админам.
    final all = <(String, IconData, String, VoidCallback, String)>[
      ('support', Icons.list_alt_rounded, tr('Обращения', 'Мурољиатҳо'), () => _open(const SupportTicketsScreen(), direct: true), 'support.reply'),
      ('moder', Icons.fact_check_outlined, tr('Проверка', 'Санҷиш'), () => _open(const ModerationScreen(), direct: true), 'listings.approve'),
      ('', Icons.inventory_2_outlined, tr('Все объявления', 'Ҳама эълонҳо'), () => _open(const AdminListingsScreen()), 'listings.view'),
      ('reports', Icons.flag_outlined, tr('Жалобы', 'Шикоятҳо'), () => _open(const ReportsScreen()), 'reports.view'),
      ('appeals', Icons.gavel_outlined, tr('Обжалования', 'Шикоят'), () => _open(const AdminAppealsScreen()), 'reports.view'),
      ('complaints', Icons.person_off_outlined, tr('Жалобы на польз.', 'Шикоят ба корбар'), () => _open(const UserComplaintsScreen()), 'reports.view'),
      // Журнал читает только главный админ.
      if (_isSuper)
        ('', Icons.history_rounded, tr('Журнал', 'Журнал'), () => _open(const AdminLogScreen()), ''),
      ('', Icons.campaign_rounded, tr('Рассылка', 'Паҳн кардан'), () => _open(const AdminBroadcastScreen()), 'content.manage'),
      ('', Icons.manage_search_rounded, tr('Поиск по ID', 'Ҷустуҷӯ ID'), () => _open(const AdminChatsScreen(), direct: true), 'users.view'),
    ];

    // Управление администраторами — только для главного админа.
    if (_isSuper) {
      all.add(('', Icons.admin_panel_settings_outlined, tr('Администраторы', 'Администраторҳо'),
          () => _open(const AdminManagersScreen()), ''));
    }

    // Скрываем разделы, на которые у админа нет права (сервер всё равно проверит).
    final items = [for (final it in all) if (it.$5.isEmpty || _can(it.$5)) (it.$1, it.$2, it.$3, it.$4)];
    if (items.isEmpty) return const SizedBox.shrink();

    // Сначала разделы с ожидающими задачами: тот, где последним прибавилось, — первым.
    // Остальные — в исходном порядке.
    final order = List<int>.generate(items.length, (i) => i);
    int pending(int i) => _counts[items[i].$1] ?? 0;
    DateTime bumped(int i) => _bumpedAt[items[i].$1] ?? DateTime(2000);
    order.sort((a, b) {
      final pa = pending(a) > 0 ? 0 : 1;
      final pb = pending(b) > 0 ? 0 : 1;
      if (pa != pb) return pa - pb;
      if (pa == 0) {
        final byTime = bumped(b).compareTo(bumped(a));
        if (byTime != 0) return byTime;
      }
      return a - b;
    });
    final sorted = [for (final i in order) items[i]];
    // Заполняем столбцами: первый элемент — верхняя строка, второй — нижняя и т. д.
    final top = [for (var i = 0; i < sorted.length; i += 2) sorted[i]];
    final bottom = [for (var i = 1; i < sorted.length; i += 2) sorted[i]];

    return LayoutBuilder(
      builder: (context, c) {
        // Четыре плитки видно сразу, остальные — прокруткой вбок
        final w = (c.maxWidth - 30) / 4;
        Widget row(List<(String, IconData, String, VoidCallback)> list) => Row(
              children: [
                for (final it in list)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: _actionTile(it.$1, it.$2, it.$3, it.$4, w),
                  ),
              ],
            );
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Column(
            children: [
              row(top),
              const SizedBox(height: 10),
              row(bottom),
            ],
          ),
        );
      },
    );
  }

  Widget _actionTile(String key, IconData icon, String title, VoidCallback onTap, double width) {
    final count = _counts[key] ?? 0;
    return SizedBox(
      width: width,
      height: 104,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
            decoration: cardDecoration(radius: 20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: AppColors.primary, size: 22),
                    ),
                    if (count > 0)
                      Positioned(
                        right: -6,
                        top: -4,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: Text(
                            count > 99 ? '99+' : '$count',
                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Два сглаженных графика: регистрации (зелёный с заливкой) и объявления (синий).
class _LineChartPainter extends CustomPainter {
  _LineChartPainter({required this.reg, required this.lst, required this.grid});

  final List<double> reg;
  final List<double> lst;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    final n = math.min(reg.length, lst.length);
    if (n < 2) return;

    // Сетка: три горизонтальные линии.
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = size.height * i / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    var maxV = 1.0;
    for (var i = 0; i < n; i++) {
      maxV = math.max(maxV, math.max(reg[i], lst[i]));
    }
    final top = 8.0;
    final h = size.height - top;
    List<Offset> pts(List<double> vals) => [
          for (var i = 0; i < n; i++)
            Offset(size.width * i / (n - 1), top + h - vals[i] / maxV * h),
        ];

    final regPts = pts(reg);
    final lstPts = pts(lst);
    final regPath = _smooth(regPts);

    // Заливка под зелёной линией.
    final fill = Path.from(regPath)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.primary.withValues(alpha: 0.28), AppColors.primary.withValues(alpha: 0.0)],
        ).createShader(Offset.zero & size),
    );

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_smooth(lstPts), stroke..color = _kBlue);
    canvas.drawPath(regPath, stroke..color = AppColors.primary);

    // Точка на последнем дне.
    final dot = Paint();
    dot.color = AppColors.primary;
    canvas.drawCircle(regPts.last, 4.5, dot);
    dot.color = _kBlue;
    canvas.drawCircle(lstPts.last, 4.5, dot);
  }

  Path _smooth(List<Offset> p) {
    final path = Path()..moveTo(p[0].dx, p[0].dy);
    for (var i = 0; i < p.length - 1; i++) {
      final a = p[i];
      final b = p[i + 1];
      path.quadraticBezierTo(a.dx, a.dy, (a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
    }
    path.lineTo(p.last.dx, p.last.dy);
    return path;
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter old) =>
      old.reg != reg || old.lst != lst || old.grid != grid;
}

/// Волна в нижней части карточки метрики — как в макете.
class _WavePainter extends CustomPainter {
  _WavePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(0, size.height * 0.5);
    path.quadraticBezierTo(size.width * 0.25, 0, size.width * 0.5, size.height * 0.5);
    path.quadraticBezierTo(size.width * 0.75, size.height, size.width, size.height * 0.5);
    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.22));
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) => old.color != color;
}
