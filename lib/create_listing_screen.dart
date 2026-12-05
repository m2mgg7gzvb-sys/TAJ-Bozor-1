import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'car_catalog.dart';
import 'car_generations.dart';
import 'city_store.dart';
import 'confirm_delete.dart';
import 'error_log.dart';
import 'map_picker.dart';
import 'picker_sheet.dart';
import 'laptop_catalog.dart';
import 'listing_draft.dart';
import 'tech_catalog.dart';
import 'phone_catalog.dart';
import 'theme.dart';
import 'admin_log.dart';
import 'green_button.dart';

const _bodyTypes = ['Седан', 'Хэтчбек', 'Универсал', 'Кроссовер', 'Внедорожник', 'Купе', 'Кабриолет', 'Минивэн', 'Пикап'];
const _fuels = ['Бензин', 'Дизель', 'Гибрид', 'Электро', 'Газ/бензин'];
const _gearboxes = ['Автомат', 'Механика', 'Робот', 'Вариатор'];
const _drives = ['Передний', 'Задний', 'Полный'];
const _wheels = ['Левый', 'Правый'];
const _conditions = ['Новый', 'С пробегом'];

/// Справочник авто — см. car_catalog.dart.
final _carYears = carYears;

/// Подача объявления: категория, описание, цена, город, фото и для авто — характеристики.
class CreateListingScreen extends StatefulWidget {
  const CreateListingScreen({super.key, this.listing, this.adminEdit = false});

  /// Если передано — экран открывается для правки уже опубликованного объявления.
  final Map<String, dynamic>? listing;

  /// Правка админом: статус и телефон владельца не меняются, всё пишется в журнал.
  final bool adminEdit;

  @override
  State<CreateListingScreen> createState() => _CreateListingScreenState();
}

class _CreateListingScreenState extends State<CreateListingScreen> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  bool _negotiable = false;
  double? _lat;
  double? _lng;
  final _brandCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  final List<XFile> _photos = [];
  // Фото уже опубликованного объявления (в режиме правки): path и position
  final List<Map<String, dynamic>> _existingPhotos = [];
  // Пути фото, которые убрали при правке: удалим при сохранении
  final List<String> _removedPhotoPaths = [];
  int get _totalPhotos => _existingPhotos.length + _photos.length;

  // Характеристики автомобиля
  final _yearCtrl = TextEditingController();
  final _mileageCtrl = TextEditingController();
  final _engineCtrl = TextEditingController();
  final _generationCtrl = TextEditingController();
  final _trimCtrl = TextEditingController();
  final _colorCtrl = TextEditingController();
  final _vinCtrl = TextEditingController();
  String? _bodyType;
  String? _fuel;
  String? _gearbox;
  String? _drive;
  String? _wheel;
  String? _condition;
  String? _country;
  String? _gai;
  String? _owners;
  String? _turbo;
  String? _seller;
  final _seatsCtrl = TextEditingController();
  final _powerCtrl = TextEditingController();
  final _consumptionCtrl = TextEditingController();
  final _accelCtrl = TextEditingController();
  final _trunkCtrl = TextEditingController();
  final _clearanceCtrl = TextEditingController();
  final _optionsSel = <String>{};

  // Характеристики телефона (цвет — общий контроллер _colorCtrl)
  String? _phoneBrand;
  String? _phoneMemory;
  String? _phoneRam;
  String? _phoneSim;
  String? _phoneCondition;
  String? _phoneSeller;
  String? _lapBrand, _lapDiagonal, _lapType, _lapCpu, _lapRam, _lapStorage, _lapGpu, _lapOs, _lapCondition, _lapSeller;
  final _techVals = <String, String?>{};
  final _techNumCtrls = <String, TextEditingController>{};

  TextEditingController _techNumCtrl(String k) => _techNumCtrls.putIfAbsent(k, () => TextEditingController());

  List<Map<String, dynamic>> _categories = [];
  bool _loadingCategories = true;
  int? _categoryId;
  List<Map<String, dynamic>> _subcategories = [];
  int? _subcategoryId;
  bool _saving = false;
  bool _showErrors = false;
  int _days = 14;
  String? _error;

  /// Справочник марок: для мотоциклов свой список.
  Map<String, Map<String, List<String>>> get _catalog =>
      _subcategoryId == motoSubcategoryId ? motoCatalog : carCatalog;

  bool get _isAuto => _categories.any((c) => c['id'] == _categoryId && c['slug'] == 'auto');

  /// Телефон: категория «Электроника», подкатегория «Телефоны».
  bool get _isPhone =>
      _categories.any((c) => c['id'] == _categoryId && c['slug'] == phoneCategorySlug) &&
      _subcategoryId == phoneSubcategoryId;

  /// Остальные подкатегории «Электроники» с общим набором характеристик.
  bool get _isTech => hasTech(_categoryId ?? -1, _subcategoryId);

  /// Есть ли в наборе поля, которые заполняются в этой форме.
  bool get _techHasForm => techFieldsFor(_categoryId ?? -1, _subcategoryId, _techVals['property_type']).any((f) => f.inForm);

  /// Ноутбук: категория «Электроника», подкатегория «Ноутбуки».
  bool get _isLaptop =>
      _categories.any((c) => c['id'] == _categoryId && c['slug'] == phoneCategorySlug) &&
      _subcategoryId == laptopSubcategoryId;

  @override
  void initState() {
    super.initState();
    if (widget.listing != null) {
      _prefill();
      _negotiable = widget.listing!['negotiable'] == true;
    }
    _loadCategories();
    _loadPhone();
    if (widget.listing == null) _restoreDraft();
  }

  /// Восстанавливает черновик, если поля ещё пустые.
  Future<void> _restoreDraft() async {
    final d = await ListingDraft.load();
    if (d == null || !mounted) return;
    void fill(TextEditingController c, String k) {
      if (c.text.isEmpty) c.text = (d[k] ?? '').toString();
    }

    fill(_titleCtrl, 'title');
    fill(_descCtrl, 'description');
    fill(_priceCtrl, 'price');
    fill(_cityCtrl, 'city');
    fill(_addressCtrl, 'address');
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Восстановлен черновик')),
    );
  }

  /// Сохраняет черновик: заголовок, описание, цену, город и адрес.
  Future<void> _saveDraft() async {
    final ok = await ListingDraft.save({
      'title': _titleCtrl.text,
      'description': _descCtrl.text,
      'price': _priceCtrl.text,
      'city': _cityCtrl.text,
      'address': _addressCtrl.text,
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Черновик сохранён' : 'Не удалось сохранить черновик')),
    );
  }

  /// Подставляем телефон из профиля, чтобы не вводить его каждый раз.
  Future<void> _loadPhone() async {
    final me = Supabase.instance.client.auth.currentUser?.id;
    if (me == null) return;
    try {
      final p = await Supabase.instance.client.from('profiles').select('phone').eq('id', me).maybeSingle();
      final phone = p?['phone'] as String?;
      // В поле храним только 9 цифр без +992: из «+992929990835» получаем «929990835».
      if (mounted && phone != null && _phoneCtrl.text.isEmpty) {
        var digits = phone.replaceAll(RegExp(r'\D'), '');
        if (digits.startsWith('992')) digits = digits.substring(3);
        _phoneCtrl.text = digits.length > 9 ? digits.substring(0, 9) : digits;
      }
    } catch (_) {
      // Телефон введут вручную
    }
  }

  @override
  void dispose() {
    for (final c in _techNumCtrls.values) {
      c.dispose();
    }
    for (final c in [
      _titleCtrl,
      _descCtrl,
      _priceCtrl,
      _cityCtrl,
      _addressCtrl,
      _phoneCtrl,
      _brandCtrl,
      _modelCtrl,
      _seatsCtrl,
      _powerCtrl,
      _consumptionCtrl,
      _accelCtrl,
      _trunkCtrl,
      _clearanceCtrl,
      _yearCtrl,
      _mileageCtrl,
      _engineCtrl,
      _generationCtrl,
      _trimCtrl,
      _colorCtrl,
      _vinCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Фото уже опубликованного объявления: грузим из listing_images по порядку position.
  Future<void> _loadExistingPhotos() async {
    try {
      final rows = await Supabase.instance.client
          .from('listing_images')
          .select('path, position')
          .eq('listing_id', widget.listing!['id'] as String)
          .order('position', ascending: true);
      if (!mounted) return;
      setState(() {
        _existingPhotos
          ..clear()
          ..addAll(List<Map<String, dynamic>>.from(rows as List));
      });
    } catch (e, st) {
      ErrorLog.report('listing_photos_load', e.toString(), st);
    }
  }

  /// Режим правки: заполняем поля уже опубликованного объявления.
  void _prefill() {
    final l = widget.listing!;
    final price = num.tryParse('${l['price']}');
    _titleCtrl.text = (l['title'] as String?) ?? '';
    _descCtrl.text = (l['description'] as String?) ?? '';
    _priceCtrl.text = price == null ? '' : (price % 1 == 0 ? price.toStringAsFixed(0) : '$price');
    _cityCtrl.text = (l['city'] as String?) ?? '';
    _addressCtrl.text = (l['address'] as String?) ?? '';
    _lat = (l['lat'] as num?)?.toDouble();
    _lng = (l['lng'] as num?)?.toDouble();
    _categoryId = l['category_id'] as int?;
    _subcategoryId = l['subcategory_id'] as int?;
    _loadSubcategories(_categoryId);
    _loadExistingPhotos();
    final d =Map<String, dynamic>.from((l['details'] as Map?) ?? {});
    String s(String k) => '${d[k] ?? ''}';
    _brandCtrl.text = s('brand');
    _modelCtrl.text = s('model');
    _yearCtrl.text = s('year');
    _mileageCtrl.text = s('mileage_km');
    _engineCtrl.text = s('engine_volume');
    _generationCtrl.text = s('generation');
    _trimCtrl.text = s('trim');
    _colorCtrl.text = s('color');
    _vinCtrl.text = s('vin');
    _bodyType = d['body_type'] as String?;
    _fuel = d['fuel'] as String?;
    _gearbox = d['gearbox'] as String?;
    _drive = d['drive'] as String?;
    _wheel = d['steering'] as String?;
    _condition = d['condition'] as String?;
    _country = d['country'] as String?;
    _gai = d['gai_registered'] as String?;
    _owners = d['owners'] as String?;
    _turbo = d['turbo'] as String?;
    _seller = d['seller_type'] as String?;
    _seatsCtrl.text = s('seats');
    _powerCtrl.text = s('power_hp');
    _consumptionCtrl.text = s('fuel_consumption');
    _accelCtrl.text = s('acceleration');
    _trunkCtrl.text = s('trunk_l');
    _clearanceCtrl.text = s('clearance_mm');
    _optionsSel.addAll(s('options').split(',').map((e) => e.trim()).where((e) => e.isNotEmpty));
    _phoneBrand = d['brand'] as String?;
    _phoneMemory = d['memory'] as String?;
    _phoneRam = d['ram'] as String?;
    _phoneSim = d['sim'] as String?;
    _phoneCondition = d['condition'] as String?;
    _phoneSeller = d['seller_type'] as String?;
    _lapBrand = d['brand'] as String?;
    _lapDiagonal = d['diagonal'] as String?;
    _lapType = d['laptop_type'] as String?;
    _lapCpu = d['cpu'] as String?;
    _lapRam = d['ram'] as String?;
    _lapStorage = d['storage'] as String?;
    _lapGpu = d['gpu'] as String?;
    _lapOs = d['os'] as String?;
    _lapCondition = d['condition'] as String?;
    _lapSeller = d['seller_type'] as String?;
    for (final k in techAllKeys) {
      _techVals[k] = d[k] as String?;
      _techNumCtrl(k).text = '${d[k] ?? ''}';
    }
  }

  /// Подкатегории выбранной категории (их может не быть).
  Future<void> _loadSubcategories(int? categoryId) async {
    if (categoryId == null) {
      if (mounted) setState(() => _subcategories = []);
      return;
    }
    try {
      final rows = await Supabase.instance.client
          .from('subcategories')
          .select('id, name_ru')
          .eq('category_id', categoryId)
          .order('sort');
      if (mounted) setState(() => _subcategories = List<Map<String, dynamic>>.from(rows));
    } catch (_) {
      if (mounted) setState(() => _subcategories = []);
    }
  }

  Future<void> _loadCategories() async {
    try {
      final rows = await Supabase.instance.client
          .from('categories')
          .select('id, slug, name_ru')
          .order('sort_order').order('id');
      if (mounted) setState(() => _categories = List<Map<String, dynamic>>.from(rows));
    } catch (_) {
      // Список останется пустым, пользователь увидит подсказку.
    } finally {
      if (mounted) setState(() => _loadingCategories = false);
    }
  }

  Future<void> _pickPhotos() async {
    final picked = await ImagePicker().pickMultiImage(imageQuality: 80, maxWidth: 1600);
    if (picked.isEmpty) return;
    setState(() => _photos.addAll(picked.take(5 - _totalPhotos)));
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _saving = false;
    });
  }

  /// Пустое обязательное поле (проверяется при публикации и подсвечивается красным).
  bool _emptyFor(String key) {
    switch (key) {
      case 'category':
        return _categoryId == null;
      case 'subcategory':
        return _subcategories.isNotEmpty && _subcategoryId == null;
      case 'title':
        return _isAuto ? false : _titleCtrl.text.trim().length < 3;
      case 'price':
        final p = num.tryParse(_priceCtrl.text.trim().replaceAll(',', '.'));
        return p == null || p < 0;
      case 'city':
        return _cityCtrl.text.trim().isEmpty;
      case 'phone':
        return !widget.adminEdit && _phoneCtrl.text.length != 9;
      case 'photos':
        return _totalPhotos == 0;
      case 'brand':
        return _isAuto && _brandCtrl.text.isEmpty;
      case 'model':
        return _isAuto && _modelCtrl.text.isEmpty;
    }
    return false;
  }

  /// Красная рамка вокруг поля, если после попытки публикации оно не заполнено.
  Widget _hl(String key, Widget child) {
    if (!_showErrors || !_emptyFor(key)) return child;
    // Рамка поверх поля, иначе белый фон поля её перекрывает и её не видно
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.red.shade600, width: 2),
      ),
      child: child,
    );
  }

  String _daysWord(int n) {
    final m10 = n % 10;
    final m100 = n % 100;
    if (m100 >= 11 && m100 <= 14) return 'дней';
    if (m10 == 1) return 'день';
    if (m10 >= 2 && m10 <= 4) return 'дня';
    return 'дней';
  }

  /// Название авто как на Авито: «Марка Модель объём КПП, год».
  String _autoTitle() {
    const gearShort = {'Автомат': 'AT', 'Механика': 'MT', 'Робот': 'RT', 'Вариатор': 'CVT'};
    // Буква поколения (например «G» из «G (1998–2009)») идёт в название после модели.
    final genFirst = _generationCtrl.text.trim().split(' ').first;
    final genCode = RegExp(r'^[A-ZА-Я][A-Za-z0-9]{0,2}$').hasMatch(genFirst) ? genFirst : '';
    final head = [
      _brandCtrl.text.trim(),
      _modelCtrl.text.trim(),
      genCode,
      _engineCtrl.text.trim(),
      if (_gearbox != null) gearShort[_gearbox] ?? '',
    ].where((e) => e.isNotEmpty).join(' ');
    final year = _yearCtrl.text.trim();
    if (head.isEmpty) return year;
    return year.isEmpty ? head : '$head, $year';
  }

  /// Выпадающий список, который не падает, если сохранённого значения нет в списке.
  Widget _pick(String hint, String current, List<String> items, ValueChanged<String> onChanged) {
    return _drop(hint, items.contains(current) ? current : null, items, (v) => onChanged(v ?? ''));
  }

  /// Марка и модель: тап открывает окно с поиском сверху (вместо длинного выпадающего списка).
  Widget _searchPick(String hint, String current, List<String> items, ValueChanged<String> onChanged) {
    final value = items.contains(current) ? current : '';
    final field = InputDecorator(
      decoration: InputDecoration(
        hintText: hint,
        suffixIcon: const Icon(Icons.arrow_drop_down),
      ).applyDefaults(Theme.of(context).inputDecorationTheme),
      isEmpty: value.isEmpty,
      child: Text(value, style: const TextStyle(color: AppColors.onLight)),
    );
    final tappable = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () async {
        final picked = await showModalBottomSheet<String>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (ctx) => PickerSheet(
            title: hint,
            items: items,
            current: value.isEmpty ? null : value,
          ),
        );
        if (picked == null || !mounted) return;
        setState(() => onChanged(picked));
      },
      child: IgnorePointer(child: field),
    );
    final key = const {'Марка': 'brand', 'Модель': 'model'}[hint];
    return key == null ? tappable : _hl(key, tappable);
  }

  /// Открывает карту и сохраняет выбранную точку.
  Future<void> _pickPoint() async {
    final initial = (_lat != null && _lng != null) ? LatLng(_lat!, _lng!) : null;
    final p = await pickMapPoint(context, initial: initial, city: _cityCtrl.text);
    if (p == null || !mounted) return;
    setState(() {
      _lat = p.latitude;
      _lng = p.longitude;
    });
  }

  /// Характеристики авто: заполненные поля, пустые не сохраняем.
  Map<String, dynamic> _carDetails() {
    final m = <String, dynamic>{};
    void put(String key, String? value) {
      if (value != null && value.trim().isNotEmpty) m[key] = value.trim();
    }

    put('brand', _brandCtrl.text);
    put('model', _modelCtrl.text);
    put('year', _yearCtrl.text);
    put('mileage_km', _mileageCtrl.text);
    put('body_type', _bodyType);
    put('fuel', _fuel);
    put('engine_volume', _engineCtrl.text);
    put('gearbox', _gearbox);
    put('drive', _drive);
    put('steering', _wheel);
    put('condition', _condition);
    put('generation', _generationCtrl.text);
    put('trim', _trimCtrl.text);
    put('color', _colorCtrl.text);
    put('vin', _vinCtrl.text.toUpperCase());
    put('country', _country);
    put('gai_registered', _gai);
    put('owners', _owners);
    put('turbo', _turbo);
    put('seller_type', _seller);
    put('seats', _seatsCtrl.text);
    put('power_hp', _powerCtrl.text);
    put('fuel_consumption', _consumptionCtrl.text);
    put('acceleration', _accelCtrl.text);
    put('trunk_l', _trunkCtrl.text);
    put('clearance_mm', _clearanceCtrl.text);
    put('options', (_optionsSel.toList()..sort()).join(', '));
    return m;
  }

  /// Характеристики телефона: пустые поля не сохраняем.
  Map<String, dynamic> _phoneDetails() {
    final m = <String, dynamic>{};
    void put(String key, String? value) {
      if (value != null && value.trim().isNotEmpty) m[key] = value.trim();
    }

    put('brand', _phoneBrand);
    put('memory', _phoneMemory);
    put('ram', _phoneRam);
    put('sim', _phoneSim);
    put('color', _colorCtrl.text);
    put('condition', _phoneCondition);
    put('seller_type', _phoneSeller);
    return m;
  }

  /// Авто: блок «Про автомобиль» плюс характеристики подкатегории.
  Map<String, dynamic> _autoDetails() => {..._carDetails(), ..._techDetails()};

  Map<String, dynamic> _techDetails() {
    final m = <String, dynamic>{};
    for (final f in techFieldsFor(_categoryId ?? -1, _subcategoryId, _techVals['property_type']).where((f) => f.inForm)) {
      final v = f.range ? _techNumCtrl(f.key).text : _techVals[f.key];
      if (v != null && v.trim().isNotEmpty) m[f.key] = v.trim();
    }
    return m;
  }

  Map<String, dynamic> _laptopDetails() {
    final m = <String, dynamic>{};
    void put(String key, String? value) {
      if (value != null && value.trim().isNotEmpty) m[key] = value.trim();
    }

    put('brand', _lapBrand);
    put('diagonal', _lapDiagonal);
    put('laptop_type', _lapType);
    put('cpu', _lapCpu);
    put('ram', _lapRam);
    put('storage', _lapStorage);
    put('gpu', _lapGpu);
    put('os', _lapOs);
    put('color', _colorCtrl.text);
    put('condition', _lapCondition);
    put('seller_type', _lapSeller);
    return m;
  }

  /// Удаление: объявление скрывается (статус «hidden»), данные не теряются.
  Future<void> _delete() async {
    final id = widget.listing!['id'] as String;
    final ok = await confirmDeleteByTyping(context);
    if (ok != true) return;
    try {
      await Supabase.instance.client.from('listings').update({'status': 'hidden'}).eq('id', id);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      _fail('Не удалось удалить. Попробуйте снова');
    }
  }

  Future<void> _submit() async {
    final title = _isAuto ? _autoTitle() : _titleCtrl.text.trim();
    final price = num.tryParse(_priceCtrl.text.trim().replaceAll(',', '.'));
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return _fail('Войдите, чтобы подать объявление');
    if (_totalPhotos < 3) {
      setState(() => _showErrors = true);
      return _fail('Добавьте минимум 3 фото');
    }
    const requiredKeys = ['category', 'subcategory', 'title', 'price', 'city', 'phone', 'photos', 'brand', 'model'];
    if (requiredKeys.any(_emptyFor)) {
      setState(() => _showErrors = true);
      return _fail('Заполните поля, выделенные красным');
    }
    if (title.length < 3) return _fail('Название — от 3 символов');
    if (!widget.adminEdit && _phoneCtrl.text.length != 9) return _fail('Номер телефона: +992 и 9 цифр');
    if (_isAuto) {
      final yearText = _yearCtrl.text.trim();
      final year = int.tryParse(yearText);
      if (yearText.isNotEmpty && (year == null || year < 1950 || year > 2030)) {
        return _fail('Год выпуска — число от 1950 до 2030');
      }
      final vin = _vinCtrl.text.trim();
      if (vin.isNotEmpty && vin.length != 17) return _fail('VIN — ровно 17 символов');
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final db = Supabase.instance.client;
      // Телефон сохраняем в профиле: по нему с объявлением связываются покупатели.
      if (!widget.adminEdit) {
        await db.from('profiles').update({'phone': '+992${_phoneCtrl.text}'}).eq('id', user.id);
      }
      final editing = widget.listing;
      if (editing != null) {
        // Правка: фото не меняем, обновляем только текстовые поля и характеристики.
        final listingId = editing['id'] as String;
        await db.from('listings').update({
          if (!widget.adminEdit) 'status': 'moderation',
          'category_id': _categoryId,
          'subcategory_id': _subcategoryId,
          'title': title,
          'description': _descCtrl.text.trim(),
          'price': price,
          'negotiable': _negotiable,
          'city': _cityCtrl.text.trim(),
          'address': _addressCtrl.text.trim(),
          'lat': _lat,
          'lng': _lng,
          'details': _isAuto ? _autoDetails() : (_isPhone ? _phoneDetails() : (_isLaptop ? _laptopDetails() : (_isTech ? _techDetails() : null))),
        }).eq('id', listingId);

        // Фото: удаляем убранные, перенумеровываем оставшиеся, добавляем новые.
        for (final path in _removedPhotoPaths) {
          await db.storage.from('listing-photos').remove([path]);
          await db.from('listing_images').delete().eq('listing_id', listingId).eq('path', path);
        }
        for (var i = 0; i < _existingPhotos.length; i++) {
          await db
              .from('listing_images')
              .update({'position': i})
              .eq('listing_id', listingId)
              .eq('path', _existingPhotos[i]['path'] as String);
        }
        // Папка фото — владельца объявления, даже если правит админ.
        final ownerId = (editing['user_id'] as String?) ?? user.id;
        final stamp = DateTime.now().millisecondsSinceEpoch;
        for (var i = 0; i < _photos.length; i++) {
          final bytes = await _photos[i].readAsBytes();
          final path = '$ownerId/$listingId/${stamp}_$i.jpg';
          await db.storage.from('listing-photos').uploadBinary(
                path,
                bytes,
                fileOptions: const FileOptions(contentType: 'image/jpeg'),
              );
          await db.from('listing_images').insert({
            'listing_id': listingId,
            'path': path,
            'position': _existingPhotos.length + i,
          });
        }
        if (widget.adminEdit) {
          final photosChanged = _removedPhotoPaths.isNotEmpty || _photos.isNotEmpty;
          await adminNotifyEdit(
            listingId: listingId,
            ownerId: (editing['user_id'] as String?) ?? '',
            listingTitle: title,
            changes: photosChanged ? 'текст, характеристики, фото' : 'текст, характеристики',
          );
        }
        if (!mounted) return;
        Navigator.of(context).pop(true);
        return;
      }
      final row = await db
          .from('listings')
          .insert({
            'user_id': user.id,
            'category_id': _categoryId,
            'subcategory_id': _subcategoryId,
            'title': title,
            'description': _descCtrl.text.trim(),
            'price': price,
          'negotiable': _negotiable,
            'currency': 'TJS',
            'city': _cityCtrl.text.trim(),
            'address': _addressCtrl.text.trim(),
            'lat': _lat,
            'lng': _lng,
            'details': _isAuto ? _autoDetails() : (_isPhone ? _phoneDetails() : (_isLaptop ? _laptopDetails() : (_isTech ? _techDetails() : null))),
            'status': 'moderation',
            'expires_at': DateTime.now().toUtc().add(Duration(days: _days)).toIso8601String(),
          })
          .select('id')
          .single();
      final listingId = row['id'] as String;

      for (var i = 0; i < _photos.length; i++) {
        final bytes = await _photos[i].readAsBytes();
        final path = '${user.id}/$listingId/$i.jpg';
        await db.storage.from('listing-photos').uploadBinary(
              path,
              bytes,
              fileOptions: const FileOptions(contentType: 'image/jpeg'),
            );
        await db.from('listing_images').insert({
          'listing_id': listingId,
          'path': path,
          'position': i,
        });
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e, st) {
      // Сохраняем реальную причину в журнал ошибок, пользователю показываем общий текст.
      ErrorLog.report(widget.adminEdit ? 'admin_listing_save' : 'listing_save', e.toString(), st);
      _fail('Не удалось опубликовать. Проверьте сеть и попробуйте снова');
    }
  }

  Widget _field(TextEditingController c, String hint, {TextInputType? type, int? maxLength, ValueChanged<String>? onChanged}) {
    return TextField(
      controller: c,
      keyboardType: type,
      maxLength: maxLength,
      onChanged: onChanged,
      decoration: InputDecoration(hintText: hint, counterText: ''),
    );
  }

  Widget _drop(String hint, String? value, List<String> items, ValueChanged<String?> onChanged) {
    final dd = DropdownButtonFormField<String>(
      key: ValueKey('$hint-$value'),
      initialValue: value,
      hint: Text(hint),
      items: [for (final i in items) DropdownMenuItem<String>(value: i, child: Text(i))],
      onChanged: (v) => setState(() => onChanged(v)),
    );
    final key = const {'Марка': 'brand', 'Модель': 'model', 'Город': 'city'}[hint];
    return key == null ? dd : _hl(key, dd);
  }

  /// Блок «Про телефон»: показывается для подкатегории «Телефоны». Все поля необязательные.
  List<Widget> _phoneSection() {
    return [
      const SizedBox(height: 20),
      const Text('Про телефон', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      const SizedBox(height: 4),
      Text(
        'Чем подробнее характеристики, тем лучше объявление находят через фильтры. Всё необязательно.',
        style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.35),
      ),
      const SizedBox(height: 12),
      _pick('Производитель', _phoneBrand ?? '', phoneBrands, (v) {
        _phoneBrand = v.isEmpty ? null : v;
      }),
      const SizedBox(height: 12),
      _pick('Память', _phoneMemory ?? '', phoneMemory, (v) {
        _phoneMemory = v.isEmpty ? null : v;
      }),
      const SizedBox(height: 12),
      _pick('Оперативная память', _phoneRam ?? '', phoneRam, (v) {
        _phoneRam = v.isEmpty ? null : v;
      }),
      const SizedBox(height: 12),
      _pick('SIM-карты', _phoneSim ?? '', phoneSims, (v) {
        _phoneSim = v.isEmpty ? null : v;
      }),
      const SizedBox(height: 12),
      _field(_colorCtrl, 'Цвет'),
      const SizedBox(height: 12),
      _pick('Состояние', _phoneCondition ?? '', phoneConditions, (v) {
        _phoneCondition = v.isEmpty ? null : v;
      }),
      const SizedBox(height: 12),
      _pick('Продавец', _phoneSeller ?? '', phoneSellers, (v) {
        _phoneSeller = v.isEmpty ? null : v;
      }),
    ];
  }

  /// Блок «Характеристики» для остальных подкатегорий «Электроники».
  List<Widget> _techSection() {
    return [
      const SizedBox(height: 20),
      const Text('Характеристики', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      const SizedBox(height: 4),
      Text(
        'Чем подробнее характеристики, тем лучше объявление находят через фильтры. Всё необязательно.',
        style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.35),
      ),
      for (final f in techFieldsFor(_categoryId ?? -1, _subcategoryId, _techVals['property_type']).where((f) => f.inForm)) ...[
        const SizedBox(height: 12),
        if (f.range)
          _field(_techNumCtrl(f.key), f.label, type: TextInputType.number)
        else
          _pick(f.label, _techVals[f.key] ?? '', f.options, (v) {
            _techVals[f.key] = v.isEmpty ? null : v;
          }),
      ],
    ];
  }

  /// Блок «Про ноутбук»: показывается, когда выбрана подкатегория «Ноутбуки».
  List<Widget> _laptopSection() {
    return [
      const SizedBox(height: 20),
      const Text('Про ноутбук', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      const SizedBox(height: 4),
      Text(
        'Чем подробнее характеристики, тем лучше объявление находят через фильтры. Всё необязательно.',
        style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.35),
      ),
      const SizedBox(height: 12),
      _pick('Производитель', _lapBrand ?? '', laptopBrands, (v) {
        _lapBrand = v.isEmpty ? null : v;
      }),
      const SizedBox(height: 12),
      _pick('Диагональ экрана, дюйм', _lapDiagonal ?? '', laptopDiagonals, (v) {
        _lapDiagonal = v.isEmpty ? null : v;
      }),
      const SizedBox(height: 12),
      _pick('Тип ноутбука', _lapType ?? '', laptopTypes, (v) {
        _lapType = v.isEmpty ? null : v;
      }),
      const SizedBox(height: 12),
      _pick('Процессор', _lapCpu ?? '', laptopCpus, (v) {
        _lapCpu = v.isEmpty ? null : v;
      }),
      const SizedBox(height: 12),
      _pick('Оперативная память', _lapRam ?? '', laptopRam, (v) {
        _lapRam = v.isEmpty ? null : v;
      }),
      const SizedBox(height: 12),
      _pick('Накопитель', _lapStorage ?? '', laptopStorage, (v) {
        _lapStorage = v.isEmpty ? null : v;
      }),
      const SizedBox(height: 12),
      _pick('Видеокарта', _lapGpu ?? '', laptopGpus, (v) {
        _lapGpu = v.isEmpty ? null : v;
      }),
      const SizedBox(height: 12),
      _pick('Операционная система', _lapOs ?? '', laptopOs, (v) {
        _lapOs = v.isEmpty ? null : v;
      }),
      const SizedBox(height: 12),
      _field(_colorCtrl, 'Цвет'),
      const SizedBox(height: 12),
      _pick('Состояние', _lapCondition ?? '', phoneConditions, (v) {
        _lapCondition = v.isEmpty ? null : v;
      }),
      const SizedBox(height: 12),
      _pick('Продавец', _lapSeller ?? '', phoneSellers, (v) {
        _lapSeller = v.isEmpty ? null : v;
      }),
    ];
  }

  /// Блок «Про автомобиль»: показывается, когда выбрана категория «Авто».
  List<Widget> _carSection() {
    return [
      const SizedBox(height: 20),
      const Text('Про автомобиль', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      const SizedBox(height: 4),
      Text(
        'Марка и модель обязательны, название объявления соберётся из них. Остальное можно не заполнять.',
        style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.35),
      ),
      const SizedBox(height: 12),
      _searchPick('Марка', _brandCtrl.text, _catalog.keys.toList(), (v) {
        _brandCtrl.text = v;
        _modelCtrl.text = '';
        _generationCtrl.text = '';
      }),
      const SizedBox(height: 12),
      _searchPick(
        'Модель',
        _modelCtrl.text,
        _catalog[_brandCtrl.text]?.keys.toList() ?? const [],
        (v) {
          _modelCtrl.text = v;
          _generationCtrl.text = '';
        },
      ),
      if (carGenerationsFor(_brandCtrl.text, _modelCtrl.text).isNotEmpty) ...[
        const SizedBox(height: 12),
        _pick(
          'Поколение',
          _generationCtrl.text,
          carGenerationsFor(_brandCtrl.text, _modelCtrl.text),
          (v) => _generationCtrl.text = v,
        ),
        if (_generationCtrl.text.isNotEmpty)
          carGenerationPhoto(_brandCtrl.text, _modelCtrl.text, _generationCtrl.text),
      ],
      const SizedBox(height: 12),
      _pick('Год выпуска', _yearCtrl.text, _carYears, (v) => _yearCtrl.text = v),
      const SizedBox(height: 12),
      Text(
        'Название: ${_autoTitle()}',
        style: TextStyle(color: AppColors.muted, fontSize: 13),
      ),
      const SizedBox(height: 12),
      _field(_mileageCtrl, 'Пробег, км', type: TextInputType.number),
      const SizedBox(height: 12),
      _drop('Состояние', _condition, _conditions, (v) => _condition = v),
      const SizedBox(height: 12),
      _drop('Тип кузова', _bodyType, _bodyTypes, (v) => _bodyType = v),
      const SizedBox(height: 12),
      _drop('Топливо', _fuel, _fuels, (v) => _fuel = v),
      const SizedBox(height: 12),
      _pick('Объём двигателя, л', _engineCtrl.text, carEngineVolumes, (v) => _engineCtrl.text = v),
      const SizedBox(height: 12),
      _drop('Коробка передач', _gearbox, _gearboxes, (v) => _gearbox = v),
      const SizedBox(height: 12),
      _drop('Привод', _drive, _drives, (v) => _drive = v),
      const SizedBox(height: 12),
      _drop('Руль', _wheel, _wheels, (v) => _wheel = v),
      const SizedBox(height: 12),
      _drop('Страна бренда', _country, carCountries, (v) => _country = v),
      const SizedBox(height: 12),
      _drop('Регистрация в ГАИ', _gai, carGaiOptions, (v) => _gai = v),
      const SizedBox(height: 12),
      _drop('Владельцев по ПТС', _owners, carOwners, (v) => _owners = v),
      const SizedBox(height: 12),
      _drop('Турбина', _turbo, carYesNo, (v) => _turbo = v),
      const SizedBox(height: 12),
      _drop('Продавец', _seller, carSellerTypes, (v) => _seller = v),
      const SizedBox(height: 12),
      _field(_powerCtrl, 'Мощность, л.с.', type: TextInputType.number),
      const SizedBox(height: 12),
      _field(
        _consumptionCtrl,
        'Расход на 100 км, л',
        type: const TextInputType.numberWithOptions(decimal: true),
      ),
      const SizedBox(height: 12),
      _field(
        _accelCtrl,
        'Разгон до 100 км/ч, сек',
        type: const TextInputType.numberWithOptions(decimal: true),
      ),
      const SizedBox(height: 12),
      _field(_seatsCtrl, 'Количество мест', type: TextInputType.number),
      const SizedBox(height: 12),
      _field(_trunkCtrl, 'Объём багажника, л', type: TextInputType.number),
      const SizedBox(height: 12),
      _field(_clearanceCtrl, 'Клиренс, мм', type: TextInputType.number),
      const SizedBox(height: 12),
      const Text('Опции', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final o in carOptions)
            FilterChip(
              label: Text(o),
              selected: _optionsSel.contains(o),
              onSelected: (v) => setState(() {
                if (v) {
                  _optionsSel.add(o);
                } else {
                  _optionsSel.remove(o);
                }
              }),
            ),
        ],
      ),
      const SizedBox(height: 12),
      _pick('Цвет', _colorCtrl.text, carColors, (v) => _colorCtrl.text = v),
      const SizedBox(height: 12),
      _field(_trimCtrl, 'Комплектация или модификация'),
      const SizedBox(height: 12),
      _field(_vinCtrl, 'VIN, 17 символов (не показывается полностью)', maxLength: 17),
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
        titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.title),
        title: Text(widget.listing == null ? 'Подать объявление' : 'Редактировать объявление'),
        actions: [
          if (widget.listing == null)
            TextButton(onPressed: _saveDraft, child: const Text('Черновик')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const Text('Категория', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (_loadingCategories)
            const LinearProgressIndicator()
          else
            _hl(
              'category',
              DropdownButtonFormField<int>(
              initialValue: _categoryId,
              hint: const Text('Выберите категорию'),
              items: [
                for (final c in _categories)
                  DropdownMenuItem<int>(
                    value: c['id'] as int,
                    child: Text(c['name_ru'] as String),
                  ),
              ],
              onChanged: (v) {
                setState(() {
                  _categoryId = v;
                  _subcategoryId = null;
                });
                _loadSubcategories(v);
              },
            ),
            ),
          const SizedBox(height: 16),
          if (_subcategories.isNotEmpty) ...[
            const Text('Подкатегория', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            _hl(
              'subcategory',
              DropdownButtonFormField<int>(
              initialValue: _subcategoryId,
              hint: const Text('Выберите подкатегорию'),
              items: [
                for (final s in _subcategories)
                  DropdownMenuItem<int>(
                    value: s['id'] as int,
                    child: Text(s['name_ru'] as String),
                  ),
              ],
              onChanged: (v) => setState(() => _subcategoryId = v),
            ),
            ),
            const SizedBox(height: 16),
          ],
          if (!_isAuto) ...[
            _hl(
              'title',
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(hintText: 'Название объявления'),
              ),
            ),
            const SizedBox(height: 12),
          ],
          _hl(
            'phone',
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(9),
              ],
              decoration: const InputDecoration(
                hintText: '9 цифр, например 901234567',
                prefixText: '+992 ',
              ),
            ),
          ),
          const SizedBox(height: 12),
          _hl(
            'price',
            TextField(
              controller: _priceCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(hintText: 'Цена, TJS'),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Цена с торгом'),
            subtitle: const Text('Покупатели увидят метку «Торг»'),
            value: _negotiable,
            onChanged: (v) => setState(() => _negotiable = v),
          ),
          const SizedBox(height: 12),
          _drop(
            'Город',
            _cityCtrl.text.isEmpty ? null : _cityCtrl.text,
            [
              ...tajCities,
              if (_cityCtrl.text.isNotEmpty && !tajCities.contains(_cityCtrl.text)) _cityCtrl.text,
            ],
            (v) => _cityCtrl.text = v ?? '',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _addressCtrl,
            decoration: const InputDecoration(hintText: 'Адрес (улица, дом) для карты'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _pickPoint,
            icon: const Icon(Icons.location_on_outlined),
            label: Text(_lat == null ? 'Указать точку на карте' : 'Точка выбрана · изменить'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descCtrl,
            maxLines: 5,
            maxLength: 5000,
            decoration: const InputDecoration(hintText: 'Описание'),
          ),
          if (_isAuto) ..._carSection(),
          if (_isPhone) ..._phoneSection(),
          if (_isLaptop) ..._laptopSection(),
          if (_techHasForm) ..._techSection(),
          if (widget.listing == null) ...[
          const SizedBox(height: 16),
          Text(
            'Срок объявления: $_days ${_daysWord(_days)}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Slider(
            value: _days.toDouble(),
            min: 7,
            max: 30,
            divisions: 23,
            label: '$_days',
            onChanged: (v) => setState(() => _days = v.round()),
          ),
          Text(
            'От 7 до 30 дней. По истечении срока объявление снимается с публикации.',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          ],
          const SizedBox(height: 16),
          const Text('Фото (до 5)', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _hl('photos', Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _existingPhotos.length; i++)
                Chip(
                  avatar: const Icon(Icons.image_outlined, size: 18),
                  label: Text('Фото ${i + 1}'),
                  onDeleted: () => setState(() {
                    _removedPhotoPaths.add(_existingPhotos[i]['path'] as String);
                    _existingPhotos.removeAt(i);
                  }),
                ),
              for (var i = 0; i < _photos.length; i++)
                Chip(
                  avatar: const Icon(Icons.image_outlined, size: 18),
                  label: Text('Фото ${_existingPhotos.length + i + 1}'),
                  onDeleted: () => setState(() => _photos.removeAt(i)),
                ),
              if (_totalPhotos < 5)
                ActionChip(
                  avatar: const Icon(Icons.add_a_photo_outlined, size: 18),
                  label: const Text('Добавить'),
                  onPressed: _pickPhotos,
                ),
            ],
          )),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!, style: TextStyle(color: Colors.red.shade700)),
          ],
          if (widget.listing != null && !widget.adminEdit) ...[
            const SizedBox(height: 12),
            TextButton(
              onPressed: _saving ? null : _delete,
              child: Text('Удалить объявление', style: TextStyle(color: Colors.red.shade700)),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 12,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: SizedBox(
            height: 54,
            child: GreenButton(
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                    )
                  : Text(widget.listing == null ? 'Опубликовать' : 'Сохранить'),
            ),
          ),
        ),
      ),
    );
  }
}
