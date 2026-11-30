import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_appeals_screen.dart';
import 'admin_broadcast_screen.dart';
import 'admin_listings_screen.dart';
import 'admin_log.dart';
import 'admin_mfa.dart';
import 'admin_threads.dart';
import 'lang_store.dart';
import 'listing_reports.dart';
import 'moderation_screen.dart';
import 'support_tickets_screen.dart';
import 'theme.dart';
import 'user_complaints.dart';

/// Вкладка «Панель» для админов: аналитика приложения и все админские разделы.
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

  @override
  void initState() {
    super.initState();
    _load();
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

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 120 + MediaQuery.paddingOf(context).bottom),
        children: [
          Text(tr('Панель', 'Панел'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          Text(tr('Аналитика', 'Таҳлил'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _periods.length; i++)
                ChoiceChip(
                  label: Text(tr(_periods[i].$1, _periods[i].$2)),
                  selected: _period == i,
                  selectedColor: AppColors.primary.withValues(alpha: 0.18),
                  onSelected: (_) {
                    setState(() => _period = i);
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (_loading && _stats == null)
            const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
          else if (_error != null)
            Text(_error!, style: TextStyle(color: AppColors.muted))
          else if (_stats != null) ...[
            _metricsGrid(_stats!),
            const SizedBox(height: 16),
            _chart(_stats!),
          ],
          const SizedBox(height: 24),
          Text(tr('Управление', 'Идора'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          _PanelTile(
            icon: Icons.list_alt_rounded,
            title: tr('Обращения', 'Мурољиатҳо'),
            subtitle: tr('Все обращения пользователей', 'Ҳама мурољиатҳои корбарон'),
            onTap: () => _open(const SupportTicketsScreen(), direct: true),
          ),
          _PanelTile(
            icon: Icons.fact_check_outlined,
            title: tr('Проверка объявлений', 'Санҷиши эълонҳо'),
            subtitle: tr('Новые и изменённые объявления', 'Эълонҳои нав ва тағйирёфта'),
            onTap: () => _open(const ModerationScreen(), direct: true),
          ),
          _PanelTile(
            icon: Icons.inventory_2_outlined,
            title: tr('Все объявления', 'Ҳама эълонҳо'),
            subtitle: tr('Заморозка, блокировка, удаление', 'Яхкунӣ, масдуд, нест кардан'),
            onTap: () => _open(const AdminListingsScreen()),
          ),
          _PanelTile(
            icon: Icons.flag_outlined,
            title: tr('Жалобы', 'Шикоятҳо'),
            subtitle: tr('Жалобы пользователей на объявления', 'Шикоятҳо ба эълонҳо'),
            onTap: () => _open(const ReportsScreen()),
          ),
          _PanelTile(
            icon: Icons.gavel_outlined,
            title: tr('Обжалования отзывов', 'Шикоят ба баҳоҳо'),
            subtitle: tr('Продавцы оспаривают отзывы о себе', 'Фурӯшандагон баҳоҳоро шикоят мекунанд'),
            onTap: () => _open(const AdminAppealsScreen()),
          ),
          _PanelTile(
            icon: Icons.person_off_outlined,
            title: tr('Жалобы на пользователей', 'Шикоят ба корбарон'),
            subtitle: tr('Жалобы на профили и переписку', 'Шикоят ба профил ва муколима'),
            onTap: () => _open(const UserComplaintsScreen()),
          ),
          _PanelTile(
            icon: Icons.history_rounded,
            title: tr('Журнал действий', 'Журнали амалҳо'),
            subtitle: tr('Кто и что менял у объявлений', 'Кӣ ва чиро дар эълонҳо тағйир дод'),
            onTap: () => _open(const AdminLogScreen()),
          ),
          _PanelTile(
            icon: Icons.campaign_rounded,
            title: tr('Рассылка', 'Паҳн кардан'),
            subtitle: tr('Уведомление всем пользователям', 'Огоҳӣ ба ҳамаи корбарон'),
            onTap: () => _open(const AdminBroadcastScreen()),
          ),
          _PanelTile(
            icon: Icons.manage_search_rounded,
            title: tr('Поиск по ID', 'Ҷустуҷӯ бо ID'),
            subtitle: tr('Открыть объявление и управлять им', 'Кушодани эълон ва идоракунӣ'),
            onTap: () => _open(const AdminChatsScreen(), direct: true),
          ),
        ],
      ),
    );
  }

  Widget _metricsGrid(Map<String, dynamic> s) {
    int n(String k) => (s[k] as num?)?.toInt() ?? 0;
    final items = [
      (tr('Регистрации', 'Сабтнома'), n('registrations')),
      (tr('Новые объявления', 'Эълонҳои нав'), n('listings_created')),
      (tr('Переписки', 'Муколимаҳо'), n('conversations')),
      (tr('Сообщения', 'Паёмҳо'), n('messages')),
      (tr('Активные объявления', 'Эълонҳои фаъол'), n('listings_active')),
      (tr('Истекли / скрыты', 'Мӯҳлаташон гузашт / пинҳон'), n('listings_expired') + n('listings_hidden')),
    ];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final it in items)
          SizedBox(
            width: (MediaQuery.sizeOf(context).width - 32 - 10) / 2,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: cardDecoration(radius: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(it.$2.toString(), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(it.$1, style: TextStyle(fontSize: 13, color: AppColors.muted)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Столбики по дням: регистрации и новые объявления (последние 31 день периода).
  Widget _chart(Map<String, dynamic> s) {
    final raw = (s['series'] as List?) ?? const [];
    final days = raw.length > 31 ? raw.sublist(raw.length - 31) : raw;
    if (days.isEmpty) return const SizedBox.shrink();
    int v(dynamic m, String k) => ((m as Map)[k] as num?)?.toInt() ?? 0;
    final maxV = days.fold<int>(1, (mx, d) {
      final a = v(d, 'reg');
      final b = v(d, 'lst');
      return [mx, a, b].reduce((x, y) => x > y ? x : y);
    });
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration(radius: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _legend(AppColors.primary, tr('Регистрации', 'Сабтнома')),
              const SizedBox(width: 12),
              _legend(AppColors.ink, tr('Объявления', 'Эълонҳо')),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final d in days)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(child: _bar(v(d, 'reg') / maxV, AppColors.primary)),
                          Expanded(child: _bar(v(d, 'lst') / maxV, AppColors.ink)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bar(double fraction, Color color) => Container(
        height: (120 * fraction).clamp(2, 120).toDouble(),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
      );

  Widget _legend(Color c, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      );
}

class _PanelTile extends StatelessWidget {
  const _PanelTile({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: cardDecoration(radius: 14),
            child: Row(
              children: [
                Icon(icon, color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(subtitle, style: TextStyle(fontSize: 12, color: AppColors.muted)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
