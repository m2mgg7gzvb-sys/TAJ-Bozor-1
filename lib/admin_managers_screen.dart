import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'green_button.dart';
import 'lang_store.dart';
import 'theme.dart';

/// Группы прав для редактора. Раздел «Администраторы» намеренно не выдаётся:
/// управлять админами может только главный админ.
class _PermGroup {
  const _PermGroup(this.title, this.perms);

  final String title;
  final List<(String, String)> perms;
}

const _kPermGroups = <_PermGroup>[
  _PermGroup('Объявления', [
    ('listings.view', 'Просмотр объявлений'),
    ('listings.create', 'Создание объявлений'),
    ('listings.edit', 'Редактирование объявлений'),
    ('listings.delete', 'Удаление объявлений'),
    ('listings.approve', 'Одобрение объявлений'),
    ('listings.reject', 'Отклонение объявлений'),
    ('listings.status', 'Изменение статуса объявлений'),
  ]),
  _PermGroup('Пользователи', [
    ('users.view', 'Просмотр пользователей'),
    ('users.edit', 'Редактирование пользователей'),
    ('users.block', 'Блокировка пользователей'),
    ('users.unblock', 'Разблокировка пользователей'),
    ('users.delete', 'Удаление пользователей'),
  ]),
  _PermGroup('Жалобы', [
    ('reports.view', 'Просмотр жалоб'),
    ('reports.handle', 'Обработка жалоб'),
    ('reports.close', 'Закрытие жалоб'),
    ('reports.delete', 'Удаление жалоб'),
  ]),
  _PermGroup('Финансы', [
    ('finance.view_payments', 'Просмотр платежей'),
    ('finance.view_stats', 'Просмотр финансовой статистики'),
    ('finance.refunds', 'Управление возвратами'),
    ('finance.view_transactions', 'Просмотр транзакций'),
    ('finance.edit', 'Изменение финансовых данных'),
  ]),
  _PermGroup('Категории и контент', [
    ('categories.view', 'Просмотр категорий'),
    ('categories.create', 'Создание категорий'),
    ('categories.edit', 'Редактирование категорий'),
    ('categories.delete', 'Удаление категорий'),
    ('content.manage', 'Управление баннерами и контентом'),
  ]),
  _PermGroup('Настройки', [
    ('settings.view', 'Просмотр настроек'),
    ('settings.edit', 'Изменение настроек платформы'),
  ]),
];

String _fmtDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

/// Экран «Администраторы» — только для главного админа.
class AdminManagersScreen extends StatefulWidget {
  const AdminManagersScreen({super.key});

  @override
  State<AdminManagersScreen> createState() => _AdminManagersScreenState();
}

class _AdminManagersScreenState extends State<AdminManagersScreen> {
  final _db = Supabase.instance.client;
  List<Map<String, dynamic>> _admins = [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final res = await _db.rpc('admin_list_admins') as List? ?? [];
      _admins = res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      _failed = true;
    }
    if (mounted) setState(() => _loading = false);
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Статус с учётом срока: истёкшая временная блокировка считается активной.
  String _statusLabel(Map<String, dynamic> a) {
    final s = a['status'] as String? ?? 'active';
    if (s == 'disabled') return tr('Отключён', 'Ғайрифаъол');
    if (s == 'blocked') {
      final until = DateTime.tryParse(a['blocked_until'] as String? ?? '')?.toLocal();
      if (until == null) return tr('Заблокирован', 'Масдуд');
      if (until.isAfter(DateTime.now())) {
        return tr('Заблокирован до ${_fmtDate(until)}', 'Масдуд то ${_fmtDate(until)}');
      }
    }
    return tr('Активен', 'Фаъол');
  }

  Color _statusColor(Map<String, dynamic> a) {
    final label = _statusLabel(a);
    if (label.startsWith(tr('Активен', 'Фаъол'))) return AppColors.primary;
    if (label.contains(tr('Отключён', 'Ғайрифаъол'))) return AppColors.muted;
    return const Color(0xFFE5484D);
  }

  Future<void> _addAdmin() async {
    final ctrl = TextEditingController();
    final id = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Новый администратор', 'Администратори нав')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: tr('ID пользователя', 'ID-и корбар'),
            hintText: tr('например, USR-12345', 'масалан, USR-12345'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Отмена', 'Бекор'))),
          GreenButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(tr('Найти', 'Ёфтан'))),
        ],
      ),
    );
    ctrl.dispose();
    if (id == null || id.isEmpty) return;
    try {
      final p = await _db.from('profiles').select('id').eq('public_id', id).maybeSingle();
      if (p == null) {
        _snack(tr('Пользователь не найден', 'Корбар ёфт нашуд'));
        return;
      }
      await _db.rpc('admin_grant_admin', params: {'p_user': p['id']});
      await _load();
      final a = _admins.where((e) => e['id'] == p['id']).toList();
      if (a.isNotEmpty) await _editAdmin(a.first);
    } catch (_) {
      _snack(tr('Не удалось добавить администратора', 'Администратор илова нашуд'));
    }
  }

  Future<void> _editAdmin(Map<String, dynamic> a) async {
    if (a['is_super'] == true) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _AdminEditSheet(admin: a),
    );
    if (saved == true) {
      _snack(tr('Сохранено', 'Захира шуд'));
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(tr('Администраторы', 'Администраторҳо'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addAdmin,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(tr('Добавить', 'Илова')),
      ),
      body: RefreshIndicator(onRefresh: _load, child: _body()),
    );
  }

  Widget _body() {
    if (_loading && _admins.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_failed) {
      return ListView(children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text(tr('Не удалось загрузить список', 'Рӯйхат бор нашуд'), textAlign: TextAlign.center),
        ),
      ]);
    }
    if (_admins.isEmpty) {
      return ListView(children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text(tr('Администраторов пока нет', 'Администратор ҳоло нест'), textAlign: TextAlign.center),
        ),
      ]);
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
      itemCount: _admins.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final a = _admins[i];
        final isSuper = a['is_super'] == true;
        final perms = (a['perms'] as List?)?.length ?? 0;
        return Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: isSuper ? null : () => _editAdmin(a),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(isSuper ? Icons.workspace_premium_rounded : Icons.shield_outlined,
                      color: AppColors.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text((a['name'] as String?)?.trim().isNotEmpty == true ? a['name'] as String : '—',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        Text('${a['public_id'] ?? ''}', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(
                          isSuper
                              ? tr('Главный администратор', 'Администратори асосӣ')
                              : '${_statusLabel(a)} · ${tr('прав: $perms', 'ҳуқуқ: $perms')}'
                                  '${a['legacy'] == true ? tr(' · полный доступ (старый)', ' · пуриҳуқуқ (кӯҳна)') : ''}',
                          style: TextStyle(color: isSuper ? AppColors.primary : _statusColor(a), fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  if (!isSuper) const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AdminEditSheet extends StatefulWidget {
  const _AdminEditSheet({required this.admin});

  final Map<String, dynamic> admin;

  @override
  State<_AdminEditSheet> createState() => _AdminEditSheetState();
}

class _AdminEditSheetState extends State<_AdminEditSheet> {
  late final Set<String> _perms = {...((widget.admin['perms'] as List?) ?? []).cast<String>()};
  late String _status = _initialStatus();
  DateTime? _until;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _until = DateTime.tryParse(widget.admin['blocked_until'] as String? ?? '')?.toLocal();
  }

  String _initialStatus() {
    final s = widget.admin['status'] as String? ?? 'active';
    if (s == 'blocked') {
      final until = DateTime.tryParse(widget.admin['blocked_until'] as String? ?? '');
      if (until != null && until.isBefore(DateTime.now())) return 'active';
    }
    return s;
  }

  Future<void> _pickUntil() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _until ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _until = DateTime(picked.year, picked.month, picked.day, 23, 59));
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.rpc('admin_set_access', params: {
        'p_user': widget.admin['id'],
        'p_perms': _perms.toList(),
        'p_status': _status,
        'p_until': _status == 'blocked' ? _until?.toUtc().toIso8601String() : null,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Не удалось сохранить', 'Захира нашуд'))));
    }
  }

  Future<void> _makeSuper() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Сделать главным администратором?', 'Администратори асосӣ кунем?')),
        content: Text(tr(
          'Он сможет всё, включая управление администраторами. Вернуть обратно из приложения нельзя.',
          'Ӯ ҳама чизро метавонад, аз ҷумла идоракунии администраторон. Аз барнома бармегардонда намешавад.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Отмена', 'Бекор'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Сделать', 'Кардан'))),
        ],
      ),
    );
    if (ok != true || _busy) return;
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.rpc('admin_make_super_admin', params: {'p_user': widget.admin['id']});
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Не удалось сделать главным', 'Администратори асосӣ карда нашуд'))));
    }
  }

  Future<void> _revoke() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Снять роль администратора?', 'Нақши администраторро гирем?')),
        content: Text(tr('Все сессии этого администратора будут завершены.', 'Ҳамаи сессияҳои ин администратор қатъ мешаванд.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Отмена', 'Бекор'))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Снять роль', 'Гирифтан'), style: const TextStyle(color: Color(0xFFE5484D))),
          ),
        ],
      ),
    );
    if (ok != true || _busy) return;
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.rpc('admin_revoke_admin', params: {'p_user': widget.admin['id']});
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Не удалось снять роль', 'Нақш гирифта нашуд'))));
    }
  }

  Widget _statusChip(String value, String label) => ChoiceChip(
        label: Text(label),
        selected: _status == value,
        onSelected: (_) => setState(() => _status = value),
      );

  @override
  Widget build(BuildContext context) {
    final a = widget.admin;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text((a['name'] as String?)?.trim().isNotEmpty == true ? a['name'] as String : '—',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            Text('${a['public_id'] ?? ''}', style: TextStyle(color: AppColors.muted)),
            if (a['legacy'] == true)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  tr('Этот админ назначен раньше и сейчас имеет полный доступ. Сохраните права, чтобы ограничить его.',
                      'Ин администратор пеш таъин шудааст ва ҳоло пуриҳуқуқ аст. Ҳуқуқҳоро захира кунед.'),
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ),
            const SizedBox(height: 16),
            Text(tr('Статус', 'Ҳолат'), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _statusChip('active', tr('Активен', 'Фаъол')),
              _statusChip('blocked', tr('Заблокирован', 'Масдуд')),
              _statusChip('disabled', tr('Отключён', 'Ғайрифаъол')),
            ]),
            if (_status == 'blocked') ...[
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: Text(
                    _until == null
                        ? tr('Срок: бессрочно', 'Муддат: номуайян')
                        : tr('Срок: до ${_fmtDate(_until!)}', 'Муддат: то ${_fmtDate(_until!)}'),
                    style: TextStyle(color: AppColors.muted),
                  ),
                ),
                TextButton(onPressed: _pickUntil, child: Text(tr('Выбрать дату', 'Санаро интихоб кунед'))),
                if (_until != null)
                  TextButton(onPressed: () => setState(() => _until = null), child: Text(tr('Бессрочно', 'Номуайян'))),
              ]),
            ],
            const SizedBox(height: 16),
            Text(tr('Права доступа', 'Ҳуқуқҳои дастрасӣ'), style: const TextStyle(fontWeight: FontWeight.w700)),
            for (final g in _kPermGroups) ...[
              const SizedBox(height: 10),
              Text(g.title, style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800)),
              for (final (key, label) in g.perms)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(label),
                  value: _perms.contains(key),
                  onChanged: (v) => setState(() => v == true ? _perms.add(key) : _perms.remove(key)),
                ),
            ],
            const SizedBox(height: 16),
            GreenButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(tr('Сохранить', 'Захира кардан')),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: _busy ? null : _makeSuper,
                child: Text(tr('Сделать главным администратором', 'Администратори асосӣ кардан'),
                    style: TextStyle(color: AppColors.primary)),
              ),
            ),
            Center(
              child: TextButton(
                onPressed: _busy ? null : _revoke,
                child: Text(tr('Снять роль администратора', 'Нақши администраторро гирифтан'),
                    style: const TextStyle(color: Color(0xFFE5484D))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
