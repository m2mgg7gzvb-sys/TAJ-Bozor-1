import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'yandex_map_view.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'call_options_sheet.dart';
import 'call_screen.dart';
import 'callback_sheet.dart';
import 'chat_screen.dart';
import 'create_listing_screen.dart';
import 'fallback_photo.dart';
import 'glass_widgets.dart';
import 'favorites_store.dart';
import 'listing_card.dart';
import 'listing_utils.dart';
import 'listings_screen.dart';
import 'nav_state.dart';
import 'credit_application_screen.dart';
import 'green_button.dart';
import 'price_history_card.dart';
import 'safety_tips_screen.dart';
import 'photo_viewer.dart';
import 'lang_store.dart';
import 'listing_reports.dart';
import 'copy_id.dart';
import 'theme.dart';
import 'user_profile_screen.dart';

/// Показывать кнопку «Кредит» на странице объявления.
/// Выключено, пока кредитная функция не готова (нужна регистрация организации для публикации).
const bool kCreditButtonVisible = false;

/// Страница объявления: галерея, цена, кнопки связи, описание, продавец,
/// похожие объявления и другие объявления продавца.
class ListingDetailScreen extends StatefulWidget {
  const ListingDetailScreen({super.key, required this.item});

  final Map<String, dynamic> item;

  @override
  State<ListingDetailScreen> createState() => _ListingDetailScreenState();
}

class _ListingDetailScreenState extends State<ListingDetailScreen> {
  // Фото идут карточками: следующее выглядывает краем, как в Авито
  final _pageCtrl = PageController(viewportFraction: 0.88);
  int _page = 0;
  bool _descOpen = false;
  Map<String, dynamic>? _seller;
  late final Future<List<Map<String, dynamic>>> _similar = _loadSimilar();
  late final Future<List<Map<String, dynamic>>> _sellerItems = _loadSellerItems();

  // Копия объявления: после правки владельцем обновляем её из базы.
  late Map<String, dynamic> _item = Map<String, dynamic>.from(widget.item);
  int? _views;

  String get _id => _item['id'] as String;
  String? get _userId => _item['user_id'] as String?;
  bool get _isOwner => _userId != null && _userId == Supabase.instance.client.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    _loadSeller();
    _loadRole();
    _countView();
  }

  bool _isAdmin = false;

  /// Узнаём, админ ли текущий пользователь: ID объявления видят только владелец и админы.
  Future<void> _loadRole() async {
    final me = Supabase.instance.client.auth.currentUser?.id;
    if (me == null) return;
    try {
      final p = await Supabase.instance.client.from('profiles').select('is_admin').eq('id', me).maybeSingle();
      if (mounted) setState(() => _isAdmin = p?['is_admin'] == true);
    } catch (_) {
      // Без роли ID просто не показывается
    }
  }

  /// Засчитывает просмотр (не для владельца) и получает общее число просмотров.
  Future<void> _countView() async {
    try {
      final n = await Supabase.instance.client.rpc('bump_listing_view', params: {'lid': _id});
      if (mounted) setState(() => _views = (n as num?)?.toInt());
    } catch (_) {
      // Без счётчика экран работает как раньше
    }
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => CreateListingScreen(listing: _item)),
    );
    if (saved != true) return;
    try {
      final row = await Supabase.instance.client
          .from('listings')
          .select(listingSelect)
          .eq('id', _id)
          .single();
      if (mounted) setState(() => _item = Map<String, dynamic>.from(row));
    } catch (_) {
      // Если не удалось обновить, покажем старые данные до следующего открытия.
    }
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSeller() async {
    final uid = _userId;
    if (uid == null) return;
    try {
      final row = await Supabase.instance.client
          .from('profiles')
          .select('name, city, phone, avatar_url, phone_verified')
          .eq('id', uid)
          .maybeSingle();
      if (mounted && row != null) setState(() => _seller = Map<String, dynamic>.from(row));
    } catch (_) {
      // Без продавца страница всё равно работает.
    }
  }

  Future<List<Map<String, dynamic>>> _loadSimilar() async {
    final cat = _item['category_id'];
    var query = Supabase.instance.client
        .from('listings')
        .select(listingSelect)
        .eq('status', 'active')
        .neq('id', _id);
    if (cat != null) query = query.eq('category_id', cat);
    final rows = await query.order('created_at', ascending: false).limit(10);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> _loadSellerItems() async {
    final uid = _userId;
    if (uid == null) return [];
    final rows = await Supabase.instance.client
        .from('listings')
        .select(listingSelect)
        .eq('status', 'active')
        .eq('user_id', uid)
        .neq('id', _id)
        .order('created_at', ascending: false)
        .limit(10);
    return List<Map<String, dynamic>>.from(rows);
  }

  /// Записываем событие (звонок, поделились) для статистики. Ошибка не мешает пользователю.
  Future<void> _logEvent(String kind) async {
    try {
      await Supabase.instance.client.from('listing_events').insert({'listing_id': _id, 'kind': kind});
    } catch (_) {}
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// «Написать»: открывает переписку с продавцом. Гостя отправляем входить.
  Future<void> _write() async {
    final me = Supabase.instance.client.auth.currentUser;
    final messenger = ScaffoldMessenger.of(context);
    if (me == null) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      tabIndex.value = loginTabIndex;
      return;
    }
    if (_userId == null) {
      messenger.showSnackBar(const SnackBar(content: Text('Не удалось найти продавца')));
      return;
    }
    if (_userId == me.id) {
      messenger.showSnackBar(const SnackBar(content: Text('Это ваше объявление')));
      return;
    }
    try {
      final id = await findOrCreateConversation(kind: 'listing', listingId: _id, sellerId: _userId);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(conversationId: id, title: _item['title'] as String),
        ),
      );
    } on PostgrestException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Не удалось открыть переписку: ${e.message}')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Не удалось открыть переписку')));
    }
  }

  static const _carLabels = {
    'year': 'Год выпуска',
    'mileage_km': 'Пробег',
    'condition': 'Состояние',
    'body_type': 'Тип кузова',
    'fuel': 'Топливо',
    'engine_volume': 'Объём двигателя',
    'gearbox': 'Коробка',
    'drive': 'Привод',
    'steering': 'Руль',
    'model': 'Модель',
    'generation': 'Поколение',
    'trim': 'Комплектация',
    'color': 'Цвет',
    'vin': 'VIN',
  };

  /// Строки характеристик авто (только заполненные поля).
  List<MapEntry<String, String>> _carRows() {
    final raw = _item['details'];
    if (raw is! Map) return [];
    final d = Map<String, dynamic>.from(raw);
    final rows = <MapEntry<String, String>>[];
    for (final key in _carLabels.keys) {
      final v = d[key];
      if (v == null || '$v'.trim().isEmpty) continue;
      var text = '$v';
      if (key == 'mileage_km') text = '$text км';
      if (key == 'engine_volume') text = '$text л';
      if (key == 'vin') text = _maskVin(text);
      rows.add(MapEntry(_carLabels[key]!, text));
    }
    return rows;
  }

  /// VIN показываем частично: первые 3 и последние 4 символа.
  String _maskVin(String vin) {
    if (vin.length <= 7) return vin;
    return '${vin.substring(0, 3)}••••••••${vin.substring(vin.length - 4)}';
  }

  /// Открывает адрес продавца в Яндекс Картах.
  Future<void> _openMap() async {
    final lat = (_item['lat'] as num?)?.toDouble();
    final lng = (_item['lng'] as num?)?.toDouble();
    if (lat != null && lng != null) {
      final url = Uri.parse('https://yandex.ru/maps/?pt=$lng,$lat&z=16&l=map');
      await launchUrl(url, mode: LaunchMode.externalApplication);
      return;
    }
    final address = _item['address'] as String?;
    if (address == null || address.isEmpty) {
      _toast('Адрес пока не указан');
      return;
    }
    final url = Uri.parse('https://yandex.ru/maps/?text=${Uri.encodeQueryComponent(address)}');
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  Future<void> _call() async {
    final phone = _seller?['phone'] as String?;
    if (phone == null || phone.isEmpty) {
      _toast('Номер продавца пока не указан');
      return;
    }
    unawaited(_logEvent('call'));
    final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
    if (!ok && mounted) _toast('Не удалось открыть звонок');
  }

  /// Окно выбора: звонок через Интернет или обычный телефонный звонок.
  void _showCallOptions() {
    showCallOptionsSheet(
      context,
      onInternet: _callInternet,
      onDirect: _call,
    );
  }

  /// Звонок через Интернет (Agora) продавцу объявления.
  void _callInternet() {
    final me = Supabase.instance.client.auth.currentUser?.id;
    final seller = _userId;
    if (me == null) {
      _toast(tr('Войдите, чтобы звонить через Интернет', 'Барои занги Интернет ворид шавед'));
      return;
    }
    if (seller == null || seller == me) {
      _toast(tr('Это ваше объявление', 'Ин эълони шумост'));
      return;
    }
    unawaited(_logEvent('call_internet'));
    final channel = pairChannel(me, seller);
    unawaited(inviteToCall(calleeId: seller, channel: channel));
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CallScreen(
          channel: pairChannel(me, seller),
          title: (_seller?['name'] as String?) ?? tr('Продавец', 'Фурӯшанда'),
        ),
      ),
    );
  }

  void _share() {
    unawaited(_logEvent('share'));
    final text = '${_item['title']} — ${priceText(_item)}\nTAJ Bozor';
    Share.share(text);
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: 'https://tajbozor.netlify.app/?listing=$_id'));
    if (mounted) _toast('Ссылка скопирована');
  }

  String _date() {
    final raw = _item['created_at'] as String?;
    if (raw == null) return '';
    final d = DateTime.tryParse(raw)?.toLocal();
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return 'Опубликовано ${two(d.day)}.${two(d.month)}.${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final photos = photoUrls(item);
    final city = item['city'] as String?;
    final address = item['address'] as String?;
    final description = item['description'] as String?;
    final sellerName = (_seller?['name'] as String?)?.trim();
    final sellerCity = (_seller?['city'] as String?) ?? city;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: Text(
          tr('Объявление', 'Эълон'),
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.title),
        ),
        actions: [
          if (!_isOwner && Supabase.instance.client.auth.currentUser != null)
            IconButton(
              tooltip: 'Пожаловаться',
              icon: const Icon(Icons.flag_outlined),
              onPressed: () => showReportDialog(context, _id),
            ),
          if (_isOwner)
            IconButton(
              tooltip: 'Редактировать',
              icon: const Icon(Icons.edit_rounded),
              onPressed: _edit,
            ),
          IconButton(
            tooltip: 'Поделиться',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: _share,
          ),
          IconButton(
            tooltip: 'Скопировать ссылку',
            icon: const Icon(Icons.link_rounded),
            onPressed: _copyLink,
          ),
          ValueListenableBuilder<Set<String>>(
            valueListenable: FavoritesStore.ids,
            builder: (context, favIds, _) {
              final fav = favIds.contains(_id);
              return IconButton(
                tooltip: 'В избранное',
                icon: Icon(fav ? Icons.favorite : Icons.favorite_border, color: fav ? AppColors.ruby : null),
                onPressed: () async {
                  final error = await FavoritesStore.toggle(_id);
                  if (error != null && mounted) _toast(error);
                },
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          // Галерея
          SizedBox(
            height: 300,
            child: Stack(
              children: [
                photos.isEmpty
                    ? SizedBox.expand(child: FallbackPhoto(item: item))
                    : PageView.builder(
                        controller: _pageCtrl,
                        padEnds: false,
                        itemCount: photos.length,
                        onPageChanged: (i) => setState(() => _page = i),
                        itemBuilder: (_, i) => Padding(
                          padding: EdgeInsets.only(left: i == 0 ? 16 : 6, right: 6, top: 8, bottom: 0),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: GestureDetector(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => PhotoViewer(photos: photos, initialIndex: i)),
                              ),
                              child: Image.network(
                                photos[i],
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => FallbackPhoto(item: item),
                              ),
                            ),
                          ),
                        ),
                      ),
                if (photos.length > 1)
                  Positioned(
                    left: 28,
                    top: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${_page + 1} из ${photos.length}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Цена и название
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            priceText(item),
                            style: const TextStyle(color: AppColors.primary, fontSize: 28, fontWeight: FontWeight.w800),
                          ),
                          OldPriceLine(
                            listingId: _id,
                            price: num.tryParse('${item['price']}'),
                            currency: item['currency'] as String? ?? 'TJS',
                          ),
                        ],
                      ),
                    ),
                    if (_views != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.visibility_outlined, size: 20, color: AppColors.muted),
                          const SizedBox(width: 4),
                          Text(
                            '$_views',
                            style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(item['title'] as String, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                if (item['public_id'] != null && (_isOwner || _isAdmin))
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: CopyIdLine(
                      label: 'ID объявления:',
                      id: '${item['public_id']}',
                      suffix: ' · укажите его в поддержке',
                    ),
                  ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (city != null && city.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(20)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.place_rounded, size: 16, color: AppColors.primary),
                            const SizedBox(width: 4),
                            Text(city, style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    if (_date().isNotEmpty)
                      Text(_date(), style: TextStyle(color: AppColors.muted, fontSize: 13)),
                  ],
                ),

                const SizedBox(height: 18),

                if (item['lat'] != null && item['lng'] != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      height: 180,
                      child: YandexMap(
                        center: LatLng((item['lat'] as num).toDouble(), (item['lng'] as num).toDouble()),
                        zoom: 15,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (address != null && address.isNotEmpty) ...[
                  Text(address, style: const TextStyle(fontSize: 15)),
                  TextButton.icon(
                    onPressed: _openMap,
                    icon: const Icon(Icons.map_outlined, size: 18),
                    label: Text(tr('Показать на карте', 'Дар харита нишон додан')),
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: AppColors.primary),
                  ),
                  const SizedBox(height: 8),
                ],

                if (_isOwner && item['status'] == 'moderation') ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xFFFFF4DE), borderRadius: BorderRadius.circular(14)),
                    child: const Text('На проверке · до 30 минут',
                        style: TextStyle(color: Color(0xFF9A5B00), fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(height: 14),
                ],
                // Кнопки связи: заказать звонок сверху, ниже «Позвонить» и «Написать»
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2D8CFF)),
                  onPressed: () => showCallbackSheet(context, listingId: _id),
                  child: Text(tr('Заказать звонок', 'Занг сафориш додан')),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF13C15A)),
                        onPressed: _showCallOptions,
                        child: Text(tr('Позвонить', 'Занг задан')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(40),
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(color: AppColors.primary),
                        ),
                        onPressed: _write,
                        child: Text(tr('Написать', 'Навиштан')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => showReportDialog(context, _id),
                    icon: const Icon(Icons.flag_outlined, size: 18),
                    label: Text(tr('Пожаловаться на объявление', 'Шикоят аз эълон')),
                    style: TextButton.styleFrom(foregroundColor: AppColors.muted),
                  ),
                ),

                // Продавец
                const SizedBox(height: 20),
                GestureDetector(
                  onTap: _item['user_id'] == null
                      ? null
                      : () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => UserProfileScreen(userId: _item['user_id'] as String),
                            ),
                          ),
                  child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: glowDecoration(radius: 18),
                  child: Row(
                    children: [
                      UserAvatar(
                        name: (_seller?['name'] as String?) ?? '',
                        url: _seller?['avatar_url'] as String?,
                        radius: 24,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (sellerName != null && sellerName.isNotEmpty) ? sellerName : 'Частное лицо',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                            ),
                            const SizedBox(height: 2),
                            if (_seller?['phone_verified'] == true)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 4),
                                child: Row(
                                  children: [
                                    Icon(Icons.verified_rounded, size: 16, color: AppColors.primary),
                                    SizedBox(width: 4),
                                    Text('Телефон подтверждён', style: TextStyle(fontSize: 12, color: AppColors.primary)),
                                  ],
                                ),
                              ),
                            _SellerRating(sellerId: _item['user_id'] as String?),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                ),

                // Про автомобиль
                if (_carRows().isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(tr('Про автомобиль', 'Дар бораи мошин'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Container(
                    decoration: glowDecoration(radius: 16),
                    child: Column(
                      children: [
                        for (final r in _carRows())
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(r.key, style: TextStyle(color: AppColors.muted)),
                                ),
                                Text(r.value, style: const TextStyle(fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],

                // Описание
                if (description != null && description.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(tr('Описание', 'Тавсиф'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(
                    description,
                    maxLines: _descOpen ? null : 6,
                    overflow: _descOpen ? TextOverflow.visible : TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, height: 1.5),
                  ),
                  if (description.length > 280)
                    TextButton(
                      onPressed: () => setState(() => _descOpen = !_descOpen),
                      child: Text(_descOpen ? 'Свернуть' : 'Читать полностью'),
                    ),
                ],

                // История цены (показывается, если цену меняли)
                const SizedBox(height: 24),
                PriceHistoryCard(listingId: _id),

                // Ориентир цены, рассрочка и памятка о безопасности
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  child: _PriceHint(future: _similar, price: num.tryParse('${_item['price']}')),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Row(
                    children: [
                      if (kCreditButtonVisible && num.tryParse('${_item['price']}') != null) ...[
                        Expanded(
                          child: GreenButton.icon(
                            height: 44,
                            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => CreditApplicationScreen(
                                price: num.parse('${_item['price']}'),
                                listingId: _id,
                                title: _item['title'] as String?,
                              ),
                            )),
                            icon: const Icon(Icons.account_balance_outlined, size: 18),
                            label: const Text('Кредит'),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const SafetyTipsScreen()),
                          ),
                          icon: const Icon(Icons.shield_outlined, size: 18),
                          label: const Text('Безопасность'),
                        ),
                      ),
                    ],
                  ),
                ),

                _MoreVariants(item: _item),

                // Похожие объявления
                const SizedBox(height: 24),
                _Strip(future: _similar),

                // Другие объявления продавца
                const SizedBox(height: 24),
                _Strip(future: _sellerItems),

                const SizedBox(height: 90),
              ],
            ),
          ),
        ],
      ),

    );
  }
}

/// Горизонтальная прокрутка карточек. Пустой список не показывает ничего.
class _Strip extends StatelessWidget {
  const _Strip({required this.future});

  final Future<List<Map<String, dynamic>>> future;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SizedBox(height: 230, child: Center(child: CircularProgressIndicator()));
        }
        final items = snap.data ?? [];
        if (items.isEmpty) {
          return Text(tr('Пока ничего нет', 'Ҳоло ҳеҷ чиз нест'), style: TextStyle(color: AppColors.muted));
        }
        return SizedBox(
          height: 270,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => SizedBox(width: 170, child: ListingCard(item: items[i])),
          ),
        );
      },
    );
  }
}

/// Строка «Отзывы» с пятью звёздами: закрашены по средней оценке продавца.
class _SellerRating extends StatelessWidget {
  const _SellerRating({required this.sellerId});

  final String? sellerId;

  Future<List<Map<String, dynamic>>> _load() async {
    if (sellerId == null) return [];
    final rows = await Supabase.instance.client
        .from('reviews')
        .select('rating')
        .eq('reviewed_id', sellerId!);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _load(),
      builder: (_, snap) {
        final rows = snap.data ?? const <Map<String, dynamic>>[];
        final sum = rows.fold<int>(0, (s, r) => s + ((r['rating'] as num?)?.toInt() ?? 0));
        final filled = rows.isEmpty ? 0 : (sum / rows.length).round();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr('Отзывы', 'Шарҳҳо'), style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(width: 6),
            for (var i = 1; i <= 5; i++)
              Icon(
                i <= filled ? Icons.star_rounded : Icons.star_outline_rounded,
                size: 16,
                color: i <= filled ? const Color(0xFFF2B600) : AppColors.muted,
              ),
          ],
        );
      },
    );
  }
}

/// Ориентир: средняя цена похожих объявлений и где находится цена этого объявления.
class _PriceHint extends StatelessWidget {
  const _PriceHint({required this.future, required this.price});

  final Future<List<Map<String, dynamic>>> future;
  final num? price;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: future,
      builder: (context, snap) {
        final p = price;
        if (snap.connectionState != ConnectionState.done || p == null) return const SizedBox.shrink();
        final prices = [
          for (final r in snap.data ?? const <Map<String, dynamic>>[])
            if (num.tryParse('${r['price']}') != null) num.parse('${r['price']}'),
        ];
        if (prices.length < 10) return const SizedBox.shrink();
        final avg = prices.reduce((a, b) => a + b) / prices.length;
        final diff = (p - avg) / avg * 100;
        final verdict = diff.abs() < 5
            ? 'Цена близка к среднему'
            : diff < 0
                ? 'Ниже среднего на ${diff.abs().round()}%'
                : 'Выше среднего на ${diff.round()}%';
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(12)),
          child: Row(
            children: [
              const Icon(Icons.insights_rounded, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Средняя цена похожих: ${groupDigits(avg)} TJS (${prices.length} объявл.)\n$verdict',
                  style: const TextStyle(fontSize: 13, height: 1.35),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// «Найти больше вариантов»: три готовые выборки с уже выставленными фильтрами.
class _MoreVariants extends StatelessWidget {
  const _MoreVariants({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final price = num.tryParse('${item['price']}');
    if (price == null) return const SizedBox.shrink();
    final details = (item['details'] as Map?) ?? const {};
    final brand = '${details['brand'] ?? ''}'.trim();
    final model = '${details['model'] ?? ''}'.trim();
    final generation = '${details['generation'] ?? ''}'.trim();
    final cats = item['categories'];
    final slug = cats is Map
        ? cats['slug'] as String?
        : (cats is List && cats.isNotEmpty ? (cats.first as Map)['slug'] as String? : null);
    final isCar = slug == 'auto';
    final categoryId = item['category_id'] as int?;
    final subcategoryId = item['subcategory_id'] as int?;
    final id = item['id'] as String?;
    final maxPrice = '${price.round()}';

    void open(ListingsScreen screen) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

    final modelSel = <String, dynamic>{
      'brand': brand,
      'model': model,
      if (generation.isNotEmpty) 'generation': generation,
    };
    final options = <Widget>[
      if (isCar && brand.isNotEmpty && model.isNotEmpty)
        _VariantTile(
          icon: Icons.directions_car_outlined,
          title: 'Эта модель',
          subtitle: '$brand $model${generation.isNotEmpty ? ' · $generation' : ''}',
          onTap: () => open(ListingsScreen(
            categoryId: categoryId,
            subcategoryId: subcategoryId,
            title: '$brand $model',
            carFilter: true,
            excludeId: id,
            savedFilters: {'sel': modelSel, 'txt': <String, String>{}},
          )),
        ),
      if (isCar && brand.isNotEmpty && model.isNotEmpty)
        _VariantTile(
          icon: Icons.payments_outlined,
          title: 'Такая же модель до такой цены',
          subtitle: 'До ${groupDigits(price)} TJS',
          onTap: () => open(ListingsScreen(
            categoryId: categoryId,
            subcategoryId: subcategoryId,
            title: '$brand $model до ${groupDigits(price)} TJS',
            carFilter: true,
            excludeId: id,
            savedFilters: {'sel': modelSel, 'txt': {'priceMax': maxPrice}},
          )),
        ),
      if (isCar)
        _VariantTile(
          icon: Icons.swap_horiz_rounded,
          title: 'Другие марки и модели',
          subtitle: 'Все марки, до ${groupDigits(price)} TJS',
          onTap: () => open(ListingsScreen(
            categoryId: categoryId,
            subcategoryId: subcategoryId,
            title: 'До ${groupDigits(price)} TJS',
            carFilter: true,
            excludeId: id,
            savedFilters: {'sel': <String, dynamic>{}, 'txt': {'priceMax': maxPrice}},
          )),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Найти больше вариантов', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          for (final o in options) Padding(padding: const EdgeInsets.only(bottom: 8), child: o),
        ],
      ),
    );
  }
}

class _VariantTile extends StatelessWidget {
  const _VariantTile({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(icon, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: TextStyle(color: AppColors.muted, fontSize: 13)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
