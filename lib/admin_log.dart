import 'lang_store.dart';
import 'error_log.dart';
import 'package:flutter/material.dart';

import 'glass_widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_threads.dart';
import 'theme.dart';
import 'green_button.dart';

final adminActionNames = <String, String>{
  'approve': tr('Опубликовано', 'Нашр шуд'),
  'freeze': tr('Заморожено', 'Музд шудааст'),
  'unfreeze': tr('Разморожено', 'Аз музд баромад'),
  'block': tr('Заблокировано', 'Маҳдуд шудааст'),
  'unblock': tr('Разблокировано', 'Маҳдудият бардошта шуд'),
  'delete': tr('Удалено', 'Нест карда шуд'),
  'restore': tr('Возвращено в активные', 'Ба фаъолон баргардонида шуд'),
  'report_closed': tr('Жалоба закрыта', 'Шикоят пӯшида шуд'),
  'report_block': tr('Жалоба: объявление заблокировано', 'Шикоят: эълон маҳдуд шуд'),
  'message': tr('Сообщение администратора', 'Паёми администратор'),
  'profile_hide': tr('Скрыто через профиль пользователя', 'Аз профили корбар пинҳон шуд'),
  'edit': tr('Изменено администратором', 'Аз ҷониби администратор тағйир ёфт'),
  'user_block': tr('Пользователь: блокировка', 'Корбар: маҳдуд кардан'),
  'user_admin_role': tr('Пользователь: права админа', 'Корбар: ҳуқуқҳои админ'),
  'user_verified': tr('Пользователь: бейдж «Проверено»', 'Корбар: нишони «Тасдиқшуда»'),
};

/// Меняет статус объявления от имени админа, сохраняет причину для владельца и пишет в журнал.
Future<void> adminSetStatus({
  required String listingId,
  required String status,
  required String action,
  String? note,
}) async {
  final db = Supabase.instance.client;
  final listing = await db
      .from('listings')
      .select('user_id, title, status, public_id')
      .eq('id', listingId)
      .maybeSingle();
  // Право проверяет сервер по новому статусу (одобрить / отклонить / остальное).
  await db.rpc('admin_set_listing_status', params: {
    'p_id': listingId,
    'p_status': status,
    'p_note': note,
  });
  await db.from('admin_log').insert({
    'listing_id': listingId,
    'action': action,
    'note': note,
    'from_value': listing?['status'],
    'to_value': status,
  });
  await _notifyOwner(listing, listingId, action, note, await _currentAdmin());
}

/// Имя и публичный ID текущего админа (для уведомления владельцу). Ошибка не мешает решению.
Future<({String name, String publicId})> _currentAdmin() async {
  try {
    final db = Supabase.instance.client;
    final uid = db.auth.currentUser?.id;
    if (uid == null) return (name: '—', publicId: '—');
    final p = await db.from('profiles').select('name, public_id').eq('id', uid).maybeSingle();
    final name = (p?['name'] as String?)?.trim();
    return (
      name: (name == null || name.isEmpty) ? tr('Админ', 'Админ') : name,
      publicId: (p?['public_id'] as String?) ?? '—',
    );
  } catch (_) {
    return (name: tr('Админ', 'Админ'), publicId: '—');
  }
}

String _two(int v) => v.toString().padLeft(2, '0');

/// Время для уведомления: дд.мм.гггг чч:мм.
String _noticeTime() {
  final n = DateTime.now();
  return '${_two(n.day)}.${_two(n.month)}.${n.year} ${_two(n.hour)}:${_two(n.minute)}';
}

/// Уведомление владельцу о любом действии админа: и в колокольчик, и сообщением в переписке.
/// Ошибка не отменяет решение, но попадает в журнал ошибок.
Future<void> _notifyOwner(
  Map<String, dynamic>? listing,
  String listingId,
  String action,
  String? note,
  ({String name, String publicId}) admin,
) async {
  final ownerId = listing?['user_id'] as String?;
  final title = (listing?['title'] as String?) ?? '';
  final listingPid = (listing?['public_id'] as String?) ?? '—';
  final reason = (note == null || note.isEmpty) ? '—' : note;
  final heading = switch (action) {
    'approve' => tr('Объявление опубликовано', 'Эълон нашр шуд'),
    'block' || 'report_block' => tr('Объявление заблокировано', 'Эълон маҳдуд карда шуд'),
    'freeze' => tr('Объявление заморожено', 'Эълон музд карда шуд'),
    'unfreeze' => tr('Объявление разморожено', 'Эълон аз музд баромад'),
    'restore' => tr('Объявление снова активно', 'Эълон боз фаъол аст'),
    'delete' => tr('Объявление удалено', 'Эълон нест карда шуд'),
    _ => null,
  };
  if (ownerId == null || heading == null) return;
  final body = tr(
    'Администратор: ${admin.name} · ${admin.publicId}\nОбъявление: «$title» · $listingPid\nПричина: $reason\nВремя: ${_noticeTime()}',
    'Администратор: ${admin.name} · ${admin.publicId}\nЭълон: «$title» · $listingPid\nСабаб: $reason\nВақт: ${_noticeTime()}',
  );
  await _sendNotice(ownerId, listingId, heading, body);
}

/// Отправка уведомления через серверную функцию: она пишет в колокольчик и в переписку.
Future<void> _sendNotice(String ownerId, String listingId, String title, String body) async {
  try {
    await Supabase.instance.client.rpc('admin_notify_owner', params: {
      'p_owner': ownerId,
      'p_listing': listingId,
      'p_title': title,
      'p_body': body,
    });
  } catch (e, st) {
    ErrorLog.report('admin_notify', e.toString(), st);
  }
}

/// Уведомление владельцу о правке объявления администратором (вызывается из формы правки).
Future<void> adminNotifyEdit({
  required String listingId,
  required String ownerId,
  required String listingTitle,
  required String changes,
}) async {
  final admin = await _currentAdmin();
  final pid = await _listingPublicId(listingId);
  final body = tr(
    'Администратор: ${admin.name} · ${admin.publicId}\nОбъявление: «$listingTitle» · $pid\nИзменения: $changes\nВремя: ${_noticeTime()}',
    'Администратор: ${admin.name} · ${admin.publicId}\nЭълон: «$listingTitle» · $pid\nТағйирот: $changes\nВақт: ${_noticeTime()}',
  );
  await _sendNotice(ownerId, listingId, tr('Объявление изменено администратором', 'Эълон аз ҷониби администратор тағйир ёфт'), body);
}

Future<String> _listingPublicId(String listingId) async {
  try {
    final row = await Supabase.instance.client.from('listings').select('public_id').eq('id', listingId).maybeSingle();
    return (row?['public_id'] as String?) ?? '—';
  } catch (_) {
    return '—';
  }
}

/// Сообщение владельцу от имени администратора: пишется в журнал по объявлению и уходит уведомлением.
Future<void> adminSendMessage(String listingId, String text) async {
  final db = Supabase.instance.client;
  final listing = await db.from('listings').select('user_id, title').eq('id', listingId).maybeSingle();
  await db.from('admin_log').insert({'listing_id': listingId, 'action': 'message', 'note': text});
  final ownerId = listing?['user_id'] as String?;
  if (ownerId == null) return;
  await _sendNotice(
    ownerId,
    listingId,
    tr('Сообщение от администратора', 'Паём аз администратор'),
    tr('По объявлению «${listing?['title'] ?? ''}»: $text', 'Ба эълони «${listing?['title'] ?? ''}»: $text'),
  );
}

/// Окно с причиной. Возвращает текст (может быть пустым) или null, если отменили.
/// [required]: без причины кнопка «Далее» не нажимается (отклонение и удаление).
Future<String?> askReason(BuildContext context, String title, {bool required = false}) async {
  final ctrl = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => GlassDialog(
      title: title,
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLines: 3,
        decoration: InputDecoration(
          hintText: required
              ? tr('Причина (обязательно, увидит владелец)', 'Сабаб (ҳатмӣ, соҳиб мебинад)')
              : tr('Причина (увидит владелец, можно пропустить)', 'Сабаб (соҳиб мебинад, метавонед гузаред)'),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      actions: [
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            shape: ContinuousRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
          onPressed: () => Navigator.pop(ctx),
          child: Text(tr('Отмена', 'Бекор'), style: TextStyle(fontWeight: FontWeight.w700)),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: ctrl,
          builder: (_, v, __) {
            final blocked = required && v.text.trim().isEmpty;
            return GreenButton(
              height: 50,
              onPressed: blocked ? null : () => Navigator.pop(ctx, ctrl.text.trim()),
              child: Text(tr('Далее', 'Идома'), style: TextStyle(fontWeight: FontWeight.w700)),
            );
          },
        ),
      ],
    ),
  );
  ctrl.dispose();
  return result;
}

/// Журнал действий админов.
class AdminLogScreen extends StatefulWidget {
  const AdminLogScreen({super.key});

  @override
  State<AdminLogScreen> createState() => _AdminLogScreenState();
}

class _AdminLogScreenState extends State<AdminLogScreen> {
  late final Future<List<Map<String, dynamic>>> _future = _load();
  final _qCtrl = TextEditingController();
  String _query = '';
  /// 0 — все, 1 — сегодня, 2 — 7 дней, 3 — 30 дней.
  int _range = 0;
  DateTime? _day;

  @override
  void dispose() {
    _qCtrl.dispose();
    super.dispose();
  }

  /// Поиск по ID объявления и по админу, плюс период или конкретный день.
  bool _match(Map<String, dynamic> e) {
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty) {
      final fields = [e['listing_public_id'], e['no'], e['admin_name'], e['admin_public_id']];
      if (!fields.any((f) => '${f ?? ''}'.toLowerCase().contains(q))) return false;
    }
    final at = DateTime.tryParse((e['created_at'] as String?) ?? '')?.toLocal();
    final now = DateTime.now();
    if (_day != null) {
      final d = _day!;
      return at != null && at.year == d.year && at.month == d.month && at.day == d.day;
    }
    if (_range == 1) {
      return at != null && at.year == now.year && at.month == now.month && at.day == now.day;
    }
    if (_range == 2 || _range == 3) {
      final days = _range == 2 ? 7 : 30;
      return at != null && now.difference(at) <= Duration(days: days);
    }
    return true;
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) setState(() => _day = picked);
  }

  Widget _filters() {
    final chips = [tr('Все', 'Ҳама'), tr('Сегодня', 'Имрӯз'), tr('7 дней', '7 рӯз'), tr('30 дней', '30 рӯз')];
    String two(int v) => v.toString().padLeft(2, '0');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _qCtrl,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: tr('Поиск: ID объявления или админ', 'Ҷустуҷӯ: ID эълон ё админ'),
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() {
                        _qCtrl.clear();
                        _query = '';
                      }),
                    ),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < chips.length; i++)
                ChoiceChip(
                  label: Text(chips[i]),
                  selected: _day == null && _range == i,
                  onSelected: (_) => setState(() {
                    _day = null;
                    _range = i;
                  }),
                ),
              ActionChip(
                avatar: const Icon(Icons.event_outlined, size: 18),
                label: Text(_day == null
                    ? tr('Выбрать день', 'Интихоби рӯз')
                    : '${two(_day!.day)}.${two(_day!.month)}.${_day!.year}'),
                onPressed: _pickDay,
              ),
              if (_day != null)
                ActionChip(
                  avatar: const Icon(Icons.close_rounded, size: 18),
                  label: Text(tr('Сбросить день', 'Рӯзро бекор кардан')),
                  onPressed: () => setState(() => _day = null),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Журнал с публичными ID объявлений.
  Future<List<Map<String, dynamic>>> _load() async {
    final db = Supabase.instance.client;
    final rows = List<Map<String, dynamic>>.from(await db
        .from('admin_log')
        .select('action, note, created_at, listing_id, admin_name, admin_public_id, listing_public_id, from_value, to_value')
        .order('created_at', ascending: false)
        .limit(200));
    final ids = rows.map((r) => r['listing_id']).whereType<String>().toSet().toList();
    if (ids.isEmpty) return rows;
    final nums = await db.from('listings').select('id, public_id').inFilter('id', ids);
    final byId = {for (final n in nums) n['id'] as String: n['public_id']};
    return [
      for (final r in rows) {...r, 'no': byId[r['listing_id']]},
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.title),title: Text(tr('Журнал действий', 'Журнали амалҳо'))),
      body: Column(
        children: [
          _filters(),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text(tr('Не удалось загрузить журнал', 'Бор кардани журнал муяссар нашуд')));
          }
          final all = snap.data ?? const [];
          if (all.isEmpty) {
            return Center(child: Text(tr('Действий пока нет', 'Ҳоло амал нест'), style: TextStyle(color: AppColors.muted)));
          }
          final items = all.where(_match).toList();
          if (items.isEmpty) {
            return Center(child: Text(tr('По фильтру ничего не найдено', 'Бо филтр чизе ёфт нашуд'), style: TextStyle(color: AppColors.muted)));
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final e = items[i];
              final action = (e['action'] as String?) ?? '';
              final note = e['note'] as String?;
              final date = ((e['created_at'] as String?) ?? '').replaceFirst('T', ' ').split('.').first;
              final listingId = e['listing_id'] as String?;
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: listingId == null
                    ? null
                    : () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => AdminThreadScreen(listingId: listingId)),
                        ),
                child: Container(
                padding: const EdgeInsets.all(12),
                decoration: glowDecoration(radius: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${e['admin_name'] ?? tr('Админ', 'Админ')} · ${e['admin_public_id'] ?? '—'}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    Text(adminActionNames[action] ?? action, style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (e['from_value'] != null || e['to_value'] != null)
                      Text('${e['from_value'] ?? '—'} → ${e['to_value'] ?? '—'}',
                          style: const TextStyle(fontSize: 13)),
                    if (listingId != null)
                      Text(tr('Объявление: ${e['listing_public_id'] ?? e['no'] ?? '—'}', 'Эълон: ${e['listing_public_id'] ?? e['no'] ?? '—'}'),
                          style: TextStyle(color: AppColors.muted, fontSize: 12)),
                    if (note != null && note.isNotEmpty)
                      Text(action == 'message' ? note : tr('Причина: $note', 'Сабаб: $note'), style: TextStyle(fontSize: 13)),
                    Text(date, style: TextStyle(color: AppColors.muted, fontSize: 12)),
                  ],
                ),
                ),
              );
            },
          );
        },
            ),
          ),
        ],
      ),
    );
  }
}
