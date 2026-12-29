import 'package:flutter/foundation.dart';
import 'dart:async';
import 'taj_toast.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'ig_dialog.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'about_page.dart';
import 'chat_screen.dart';
import 'auth_screen.dart';
import 'avatar_crop_screen.dart';
import 'copy_id.dart';
import 'glass_widgets.dart';
import 'favorites_store.dart';
import 'contacts_setup_sheet.dart';
import 'seller_stats_screen.dart';
import 'listing_card.dart';
import 'user_reviews_screen.dart';
import 'lang_store.dart';
import 'legal_screen.dart';
import 'login_methods_sheet.dart';
import 'my_listings_tab.dart';
import 'nav_state.dart';
import 'push.dart';
import 'seller_contacts.dart';
import 'theme.dart';
import 'user_profile_screen.dart';
import 'wallet_sheet.dart';
import 'phone_input.dart';
import 'promo_sheet.dart';
import 'theme_store.dart';
import 'welcome_screen.dart';
import 'green_button.dart';

/// Вкладка «Войти»: форма входа, если никто не вошёл, иначе профиль.
class AccountTab extends StatelessWidget {
  const AccountTab({super.key});

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return const WelcomeScreen();
    return _ProfilePage(user: user);
  }
}

/// Данные профиля и счётчики для шапки.
class _ProfileData {
  const _ProfileData({
    this.name,
    this.city,
    this.phone,
    this.listingsCount = 0,
    this.isAdmin = false,
    this.avatarUrl,
    this.publicId,
    this.reviews = const [],
  });

  final List<Map<String, dynamic>> reviews;

  final String? publicId;
  final String? name;
  final String? city;
  final String? phone;
  final int listingsCount;
  final bool isAdmin;
  final String? avatarUrl;

  static const empty = _ProfileData();
}

class _ProfilePage extends StatefulWidget {
  const _ProfilePage({required this.user});

  final User user;

  @override
  State<_ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<_ProfilePage> {
  late Future<_ProfileData> _data = _load();

  Future<_ProfileData> _load() async {
    final db = Supabase.instance.client;
    final uid = widget.user.id;
    final profile = await db
        .from('profiles')
        .select('name, city, phone, is_admin, avatar_url, public_id')
        .eq('id', uid)
        .maybeSingle();
    final listings = await db.from('listings').select('id').eq('user_id', uid);
    final reviews = List<Map<String, dynamic>>.from(await db
        .from('reviews')
        .select('rating, body, created_at')
        .eq('reviewed_id', uid)
        .order('created_at', ascending: false));
    return _ProfileData(
      reviews: reviews,
      name: profile?['name'] as String?,
      city: profile?['city'] as String?,
      phone: profile?['phone'] as String?,
      listingsCount: listings.length,
      isAdmin: profile?['is_admin'] == true,
      avatarUrl: profile?['avatar_url'] as String?,
      publicId: profile?['public_id'] as String?,
    );
  }

  void _reload() => setState(() => _data = _load());

  Future<void> _edit(_ProfileData d) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _EditProfileSheet(user: widget.user, data: d),
    );
    if (saved == true && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final isGuest = widget.user.isAnonymous;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: Text(
          tr('Профиль', 'Профил'),
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.title),
        ),
        // Выбор языка в шапке, а не отдельной строкой: экономит место сверху
        actions: [
          ValueListenableBuilder<bool>(
            valueListenable: tajikLang,
            builder: (_, tg, __) => Padding(
              padding: const EdgeInsets.only(right: 8),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: () => showLanguagePicker(context),
                child: Text(tg ? '🌍 Русский' : '🌍 Тоҷикӣ'),
              ),
            ),
          ),
        ],
      ),
      body: ShaderMask(
        // Мягкое затухание у верхнего края: карточки под шапкой не обрываются жёсткой линией
        shaderCallback: (rect) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Colors.transparent, Colors.black, Colors.black],
          stops: [0, (28 / rect.height).clamp(0.0, 0.5), 1],
        ).createShader(rect),
        blendMode: BlendMode.dstIn,
        child: FutureBuilder<_ProfileData>(
        future: _data,
        builder: (context, snap) {
          final d = snap.data ?? _ProfileData.empty;
          final hasName = d.name != null && d.name!.isNotEmpty;
          final name = isGuest ? 'Гость' : (hasName ? d.name! : 'Пользователь');
          return RefreshIndicator(
            onRefresh: () async {
              _reload();
              await _data;
            },
            child: ListView(
              // Нижний отступ с запасом, чтобы кнопка «Выйти» не уходила под плавающую нижнюю панель
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
              children: [
                _ProfileHeader(
                  name: name,
                  isAdmin: d.isAdmin,
                  avatarUrl: d.avatarUrl,
                  city: d.city,
                  publicId: d.publicId,
                  phone: d.phone,
                  email: widget.user.email,
                  onEdit: isGuest ? null : () => _edit(d),
                ),
                const SizedBox(height: 12),
                if (!isGuest) ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => UserReviewsScreen(userId: widget.user.id)),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16)),
                      child: Row(
                        children: [
                          Text(tr('Отзывы', 'Бознигариҳо'), style: const TextStyle(fontWeight: FontWeight.w700)),
                          const Spacer(),
                          SellerStars(rating: {
                            'avg': d.reviews.isEmpty
                                ? 0
                                : d.reviews.fold<num>(0, (a, r) => a + ((r['rating'] as num?) ?? 0)) / d.reviews.length,
                            'count': d.reviews.length,
                          }),
                          const SizedBox(width: 4),
                          Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (!isGuest)
                  ContactsQuickRow(uid: widget.user.id, phone: d.phone, onChanged: _reload),
                const SizedBox(height: 16),
                if (isGuest) ...[
                  const _GuestBanner(),
                  const SizedBox(height: 16),
                ],
                _WalletCard(onTap: () async {
                  await showWalletSheet(context);
                }),
                const SizedBox(height: 12),
                _MenuCard(
                  children: [
                    _MenuTile(
                      icon: Icons.list_alt_rounded,
                      title: tr('Мои объявления', 'Эълонҳои ман'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const MyListingsTab()),
                      ),
                    ),
                    _MenuTile(
                      icon: Icons.insights_rounded,
                      title: tr('Статистика объявлений', 'Омори эълонҳо'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const SellerStatsScreen()),
                      ),
                    ),
                    _MenuTile(
                      icon: Icons.confirmation_number_outlined,
                      title: tr('Активировать промокод', 'Фаъолсозии промокод'),
                      onTap: () => showPromoSheet(context),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: darkMode,
                      builder: (_, dark, __) => SwitchListTile(
                        secondary: const Icon(Icons.dark_mode_outlined, color: AppColors.primary),
                        title: Text(tr('Тёмная тема', 'Мавзӯи торик'),
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        value: dark,
                        activeTrackColor: AppColors.primary,
                        onChanged: (v) => setThemeMode(dark: v),
                      ),
                    ),
                    _MenuTile(
                      icon: Icons.favorite_border_rounded,
                      title: tr('Избранное', 'Интихобшуда'),
                      onTap: () => tabIndex.value = 1,
                    ),
                    _MenuTile(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: tr('Сообщения', 'Паёмҳо'),
                      onTap: () => tabIndex.value = 3,
                    ),
                    if (!d.isAdmin)
                      _MenuTile(
                        icon: Icons.support_agent_rounded,
                        title: tr('Поддержка', 'Дастгирӣ'),
                        onTap: () => tabIndex.value = 3,
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                  child: Text(
                    tr('Настройки', 'Танзимот'),
                    style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
                  ),
                ),
                _MenuCard(
                  children: [
                    if (!isGuest)
                      _MenuTile(
                        icon: Icons.edit_outlined,
                        title: tr('Редактировать профиль', 'Тағйири профил'),
                        onTap: () => _edit(d),
                      ),
                    if (!isGuest && kIsWeb)
                      _MenuTile(
                        icon: Icons.notifications_active_outlined,
                        title: tr('Включить уведомления на телефон', 'Огоҳиҳо ба телефон'),
                        onTap: () async {
                          final err = await enablePush();
                          showTajToast(SnackBar(
                            content: Text(err ?? tr('Уведомления включены', 'Огоҳиҳо фаъол шуд')),
                          ));
                        },
                      ),
                    if (!isGuest && !kIsWeb) const _PushSwitchTile(),
                    if (!isGuest)
                      _MenuTile(
                        icon: Icons.login_rounded,
                        title: tr('Способы входа', 'Роҳҳои воридшавӣ'),
                        onTap: () => showLoginMethodsSheet(context),
                      ),
                    _MenuTile(
                      icon: Icons.privacy_tip_outlined,
                      title: tr('Политика конфиденциальности', 'Сиёсати махфият'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const PrivacyPolicyPage()),
                      ),
                    ),
                    _MenuTile(
                      icon: Icons.description_outlined,
                      title: tr('Условия использования', 'Шартҳои истифода'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const TermsPage()),
                      ),
                    ),
                    _MenuTile(
                      icon: Icons.info_outline,
                      title: tr('О приложении', 'Дар бораи барнома'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AboutPage()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _MenuCard(
                  children: [
                    _MenuTile(
                      icon: Icons.support_agent_rounded,
                      title: tr('Связь с поддержкой', 'Алоқа бо дастгирӣ'),
                      onTap: () => _showSupportSheet(context),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (!isGuest)
                  OutlinedButton(
                    onPressed: () => _confirmSignOut(context),
                    child: Text(tr('Выйти', 'Баромадан')),
                  ),
                if (!isGuest) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => _confirmDeleteAccount(context),
                    child: Text(
                      tr('Удалить аккаунт', 'Ҳисобро нест кардан'),
                      style: const TextStyle(color: AppColors.ruby),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
      )
    );
  }
}


class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.name,
    required this.city,
    this.publicId,
    required this.phone,
    required this.email,
    this.avatarUrl,
    this.onEdit,
    this.isAdmin = false,
  });

  final String name;
  final String? city;
  final String? publicId;
  final String? phone;
  final String? email;
  final String? avatarUrl;
  final VoidCallback? onEdit;
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: glowDecoration(radius: 20),
      child: Column(
        children: [
          Row(
            children: [
              UserAvatar(name: name, url: avatarUrl, radius: 34),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                        ),
                        if (isAdmin) ...[
                          const SizedBox(width: 6),
                          Image.asset('assets/admin_badge.png', height: 44),
                        ],
                      ],
                    ),
                    if (publicId != null) ...[
                      CopyIdLine(label: 'ID профиля:', id: publicId!),
                      const SizedBox(height: 4),
                    ],
                    if (city != null && city!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(city!, style: TextStyle(color: AppColors.muted)),
                    ],
                    if (phone != null && phone!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(phone!, style: TextStyle(color: AppColors.muted)),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      email ?? 'Вход без почты',
                      style: TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (onEdit != null) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(onPressed: onEdit, child: const Text('Редактировать')),
            ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: glowDecoration(radius: 16),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.primary),
          ),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: AppColors.muted, fontSize: 13)),
        ],
      ),
    );
  }
}

/// Форма редактирования имени, города и телефона продавца.
class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.user, required this.data});

  final User user;
  final _ProfileData data;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final _name = TextEditingController(text: widget.data.name ?? '');
  late final _city = TextEditingController(text: widget.data.city ?? '');
  late final _phone = TextEditingController(text: widget.data.phone ?? '');
  final _whatsapp = TextEditingController();
  final _telegram = TextEditingController();
  late String? _avatarUrl = widget.data.avatarUrl;
  bool _uploading = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  /// Подгружаем уже сохранённые WhatsApp и Telegram.
  Future<void> _loadContacts() async {
    final c = await SellerContacts.own(widget.user.id);
    if (!mounted) return;
    setState(() {
      _whatsapp.text = c.whatsapp ?? '';
      _telegram.text = c.telegram == null
          ? ''
          : (SellerContacts.isTelegramPhone(c.telegram!) ? c.telegram! : '@${c.telegram}');
    });
  }

  /// Выбор фото из галереи, подгонка в круге и загрузка в бакет avatars (путь: <id пользователя>/avatar.png).
  Future<void> _pickAvatar() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
      maxWidth: 1200,
    );
    if (picked == null) return;
    final original = await picked.readAsBytes();
    if (!mounted) return;
    final cropped = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AvatarCropScreen(bytes: original),
      ),
    );
    if (cropped == null) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final db = Supabase.instance.client;
      final path = '${widget.user.id}/avatar.png';
      await db.storage.from('avatars').uploadBinary(
            path,
            cropped,
            fileOptions: const FileOptions(contentType: 'image/png', upsert: true),
          );
      final url = db.storage.from('avatars').getPublicUrl(path);
      // Метка времени, чтобы браузер не показывал старое фото из кеша
      if (mounted) {
        setState(() => _avatarUrl = '$url?v=${DateTime.now().millisecondsSinceEpoch}');
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Не удалось загрузить фото');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    _phone.dispose();
    _whatsapp.dispose();
    _telegram.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final phone = _phone.text.replaceAll(RegExp(r'[\s\-()]'), '');
    if (phone.isNotEmpty && !RegExp(r'^\+992\d{9}$').hasMatch(phone)) {
      setState(() => _error = 'Телефон в формате +992 и 9 цифр');
      return;
    }
    // Контакты необязательны; если заполнены, проверяем формат
    final waRaw = _whatsapp.text.trim();
    final waNum = waRaw.isEmpty ? null : SellerContacts.normalizeWhatsapp(waRaw);
    if (waRaw.isNotEmpty && waNum == null) {
      setState(() => _error = 'WhatsApp: номер в формате +992 (9 цифр) или +7 (10 цифр)');
      return;
    }
    final tgRaw = _telegram.text.trim();
    final tgNick = tgRaw.isEmpty ? null : SellerContacts.normalizeTelegram(tgRaw);
    if (tgRaw.isNotEmpty && tgNick == null) {
      setState(() => _error = 'Telegram: ник от 5 символов (латиница, цифры, _) или номер +992 / +7');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.from('profiles').upsert({
        'id': widget.user.id,
        'name': _name.text.trim(),
        'city': _city.text.trim(),
        'phone': phone.isEmpty ? null : phone,
        'avatar_url': _avatarUrl,
      });
      await SellerContacts.save(
        widget.user.id,
        whatsapp: waNum,
        telegram: tgNick,
        show: true,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      // Показываем причину из базы, чтобы её было видно и можно было исправить.
      if (mounted) setState(() => _error = 'Не удалось сохранить: ${e.message}');
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось сохранить. Попробуйте позже');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Редактировать профиль',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          Center(
            child: GestureDetector(
              onTap: _uploading ? null : _pickAvatar,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  UserAvatar(
                    name: _name.text.trim().isEmpty ? 'П' : _name.text.trim(),
                    url: _avatarUrl,
                    radius: 40,
                  ),
                  if (_uploading) const CircularProgressIndicator(strokeWidth: 2),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: CircleAvatar(
                      radius: 13,
                      backgroundColor: AppColors.surface,
                      child: Icon(Icons.camera_alt_rounded, size: 15, color: AppColors.primary),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text('Нажмите, чтобы сменить фото', style: TextStyle(color: AppColors.muted, fontSize: 12)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Имя'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _city,
            decoration: const InputDecoration(labelText: 'Город'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            inputFormatters: [PhoneLimitFormatter()],
            decoration: const InputDecoration(labelText: 'Телефон', hintText: '+992900000000'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _whatsapp,
            keyboardType: TextInputType.phone,
            inputFormatters: [PhoneLimitFormatter()],
            decoration: const InputDecoration(
              labelText: 'WhatsApp (необязательно)',
              hintText: '+992900000000 или +79001234567',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _telegram,
            decoration: const InputDecoration(
              labelText: 'Telegram (необязательно)',
              hintText: '@ваш_ник или номер +992… / +7…',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: AppColors.ruby)),
          ],
          const SizedBox(height: 18),
          GreenButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Сохранить'),
          ),
        ],
      ),
    );
  }
}

class _GuestBanner extends StatelessWidget {
  const _GuestBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.mint,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Вы вошли как гость',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            'Зарегистрируйтесь по почте, чтобы не потерять объявления и избранное.',
            style: TextStyle(color: AppColors.muted, height: 1.4),
          ),
          const SizedBox(height: 14),
          GreenButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const _RegisterPage()),
            ),
            child: const Text('Зарегистрироваться'),
          ),
        ],
      ),
    );
  }
}

/// Экран регистрации поверх гостевого входа. Закрывается сам, когда пользователь подтвердил почту.
class _RegisterPage extends StatefulWidget {
  const _RegisterPage();

  @override
  State<_RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<_RegisterPage> {
  StreamSubscription<AuthState>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      final user = state.session?.user;
      if (user != null && !user.isAnonymous && mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const AuthScreen();
}

/// Карточка «Баланс и пополнение»: зелёное стекло, сумма, кнопка перехода.
class _WalletCard extends StatefulWidget {
  const _WalletCard({required this.onTap});

  final Future<void> Function() onTap;

  @override
  State<_WalletCard> createState() => _WalletCardState();
}

class _WalletCardState extends State<_WalletCard> {
  int? _balance;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await Supabase.instance.client.rpc('get_balance') as int? ?? 0;
      if (mounted) setState(() => _balance = b);
    } catch (_) {}
  }

  Future<void> _open() async {
    await widget.onTap();
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final balanceText = _balance == null ? '…' : '${formatWalletMoney(_balance!)} TJS';
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(26),
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: _open,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1FB08A), Color(0xFF0A5C4B), Color(0xFF0E7C66)],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            boxShadow: [
              BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10)),
            ],
          ),
          child: Row(
            children: [
              // Иконка в стеклянном квадрате
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Colors.white.withValues(alpha: 0.28), Colors.white.withValues(alpha: 0.06)],
                  ),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                ),
                child: const Icon(Icons.account_balance_wallet_rounded, color: Color(0xFF8BF5D2), size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tr('Баланс и пополнение', 'Баланс ва пуркунӣ'),
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        balanceText,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 24),
                      ),
                    ),
                  ],
                ),
              ),
              Container(width: 1, height: 40, color: Colors.white.withValues(alpha: 0.3)),
              const SizedBox(width: 12),
              SizedBox(
                width: 92,
                child: Text(
                  tr('Пополнить и поднять в TOP', 'Пуркунӣ ва боло бурдан ба TOP'),
                  maxLines: 2,
                  style: const TextStyle(color: Color(0xFFBFEFE0), fontSize: 12, height: 1.25),
                ),
              ),
              const SizedBox(width: 10),
              // Круглая стеклянная кнопка
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Colors.white.withValues(alpha: 0.25), Colors.white.withValues(alpha: 0.05)],
                  ),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                ),
                child: const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 22),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: glowDecoration(radius: 18),
      child: Column(children: children),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.icon, required this.title, required this.onTap});

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primary),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}

/// Контакты поддержки. Пустое значение скрывает пункт меню.
const kSupportEmail = 'support@tajbozor.pro';
const kSupportTelegram = ''; // имя пользователя без @, например tajbozor_support
const kSupportWhatsapp = ''; // номер в международном формате без +, например 992900000000

/// Окно «Связь с поддержкой»: чат в приложении, e-mail, позже Telegram и WhatsApp.
Future<void> _showSupportSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Связь с поддержкой', 'Алоқа бо дастгирӣ'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            _SupportOption(
              icon: Icons.chat_bubble_outline_rounded,
              title: tr('Чат с поддержкой', 'Чати дастгирӣ'),
              onTap: () {
                Navigator.pop(ctx);
                _openSupportChat(context);
              },
            ),
            _SupportOption(
              icon: Icons.mail_outline_rounded,
              title: tr('Написать на e-mail', 'Ба e-mail нависед'),
              subtitle: kSupportEmail,
              onTap: () {
                Navigator.pop(ctx);
                _openExternal(Uri(scheme: 'mailto', path: kSupportEmail));
              },
            ),
            if (kSupportTelegram.isNotEmpty)
              _SupportOption(
                icon: Icons.send_rounded,
                title: tr('Поддержка в Telegram', 'Дастгирӣ дар Telegram'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openExternal(Uri.parse('https://t.me/$kSupportTelegram'));
                },
              ),
            if (kSupportWhatsapp.isNotEmpty)
              _SupportOption(
                icon: Icons.chat_rounded,
                title: tr('Поддержка в WhatsApp', 'Дастгирӣ дар WhatsApp'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openExternal(Uri.parse('https://wa.me/$kSupportWhatsapp'));
                },
              ),
          ],
        ),
      ),
    ),
  );
}

class _SupportOption extends StatelessWidget {
  const _SupportOption({required this.icon, required this.title, required this.onTap, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primary),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}

/// Сразу открывает диалог с поддержкой (создаёт его, если его ещё нет).
Future<void> _openSupportChat(BuildContext context) async {
  try {
    final id = await findOrCreateConversation(kind: 'support');
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(conversationId: id, title: tr('Поддержка', 'Дастгирӣ')),
      ),
    );
  } catch (_) {
    if (!context.mounted) return;
    showTajToast(
      SnackBar(content: Text(tr('Не удалось открыть чат поддержки', 'Кушодани чати дастгирӣ муяссар нашуд'))),
    );
  }
}

Future<void> _openExternal(Uri uri) async {
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    // Нет приложения для ссылки: ничего не делаем
  }
}

/// Удаление аккаунта: объявления скрываются сразу, аккаунт удаляется окончательно через 14 дней.
/// Если войти снова в этот срок, аккаунт восстанавливается.
Future<void> _confirmDeleteAccount(BuildContext context) async {
  final controller = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final confirmed = controller.text.trim() == 'Delete';
        return IgAlertDialog(
          title: Text(tr('Удалить аккаунт?', 'Ҳисобро нест кардан?')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(
                'Ваши объявления будут скрыты, а аккаунт удалён через 14 дней. Если войдёте снова в этот срок, аккаунт восстановится.',
                'Эълонҳои шумо пинҳон мешаванд ва ҳисоб пас аз 14 рӯз нест карда мешавад. Агар дар ин муддат боз ворид шавед, ҳисоб барқарор мешавад.',
              )),
              const SizedBox(height: 14),
              Text(tr(
                'Чтобы подтвердить, напишите слово Delete:',
                'Барои тасдиқ калимаи Delete-ро нависед:',
              )),
              const SizedBox(height: 8),
              TextField(
                controller: controller,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Delete'),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('Отмена', 'Бекор')),
            ),
            TextButton(
              onPressed: confirmed ? () => Navigator.pop(ctx, true) : null,
              child: Text(
                tr('Удалить', 'Нест кардан'),
                style: TextStyle(color: confirmed ? AppColors.ruby : AppColors.muted),
              ),
            ),
          ],
        );
      },
    ),
  );
  controller.dispose();
  if (ok != true) return;
  try {
    await Supabase.instance.client.rpc('request_account_deletion');
    await Supabase.instance.client.auth.signOut();
    if (context.mounted) {
      showTajToast(SnackBar(
        content: Text(tr(
          'Аккаунт помечен на удаление. Войдите снова в течение 14 дней, чтобы его восстановить.',
          'Ҳисоб барои нест кардан нишон шуд. Барои барқарорсозӣ дар муддати 14 рӯз боз ворид шавед.',
        )),
      ));
    }
  } catch (e) {
    if (context.mounted) {
      showTajToast(
        SnackBar(content: Text(tr('Не удалось удалить аккаунт: $e', 'Нест кардани ҳисоб нашуд: $e'))),
      );
    }
  }
}

/// Спрашивает подтверждение и только после «Выйти» завершает сеанс.
Future<void> _confirmSignOut(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 18),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.28),
              blurRadius: 28,
              spreadRadius: -4,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary.withValues(alpha: 0.12),
              ),
              child: const Icon(Icons.logout_rounded, color: AppColors.primary, size: 28),
            ),
            const SizedBox(height: 16),
            Text(
              tr('Подтвердить выход?', 'Баромадани худро тасдиқ кунед?'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.title),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'Вы уверены, что хотите выйти из аккаунта?',
                'Шумо мутмаин ҳастед, ки аз ҳисоб баромадан мехоҳед?',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: AppColors.muted),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      side: BorderSide(color: AppColors.primary.withValues(alpha: 0.35)),
                    ),
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(tr('Отмена', 'Бекор'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      backgroundColor: AppColors.ruby,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    ),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(tr('Выйти', 'Баромадан'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (ok == true) {
    await Supabase.instance.client.auth.signOut();
  }
}

/// Переключатель уведомлений на Android: видно, включены они или выключены.
class _PushSwitchTile extends StatefulWidget {
  const _PushSwitchTile();

  @override
  State<_PushSwitchTile> createState() => _PushSwitchTileState();
}

class _PushSwitchTileState extends State<_PushSwitchTile> {
  bool? _on;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    androidPushOn().then((v) {
      if (mounted) setState(() => _on = v);
    });
  }

  Future<void> _toggle(bool v) async {
    if (_busy) return;
    setState(() => _busy = true);
    final err = v ? await enablePush() : await disableAndroidPush();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _on = err == null ? v : !v;
    });
    if (err != null) {
      showTajToast(SnackBar(content: Text(err)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      secondary: const Icon(Icons.notifications_active_outlined, color: AppColors.primary),
      title: Text(tr('Уведомления на телефоне', 'Огоҳиҳо ба телефон'),
          style: const TextStyle(fontWeight: FontWeight.w600)),
      value: _on ?? false,
      activeTrackColor: AppColors.primary,
      onChanged: (_on == null || _busy) ? null : _toggle,
    );
  }
}
