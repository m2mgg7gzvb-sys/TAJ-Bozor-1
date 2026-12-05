import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'listing_card.dart';
import 'listing_utils.dart';
import 'listings_screen.dart';
import 'theme.dart';
import 'green_button.dart';

/// Порядок категорий на экране «Все категории». Категории из базы, которых нет в списке, идут в конец.
const _order = [
  'electronics',
  'appliances',
  'home',
  'parts',
  'fashion',
  'free',
  'hobby',
  'auto',
  'real-estate',
  'services',
  'construction',
  'jobs',
  'travel',
  'kids',
  'animals-plants',
  'business',
];

/// Категории, у которых на экране показываются подкатегории под заголовком.
const _groupedSlugs = {
  'auto',
  'real-estate',
  'services',
  'jobs',
  'travel',
  'animals-plants',
  'business',
  'appliances',
  'kids',
  'fashion',
  'hobby',
  'construction',
  'home',
};

/// Категории, которых нет на экране отдельно: их подкатегории показаны в другой категории.
/// «Новостройки» стоят подкатегорией «Недвижимости».
const _hiddenSlugs = {'new-buildings'};

/// 3D-иконки категорий (те же, что на главной).
String? _imageForSlug(String slug) {
  switch (slug) {
    case 'auto':
      return 'assets/icons/auto.png';
    case 'real-estate':
      return 'assets/icons/realestate.png';
    case 'electronics':
      return 'assets/icons/phone.png';
    case 'home':
      return 'assets/icons/home.png';
    case 'services':
      return 'assets/icons/services.png';
    case 'jobs':
      return 'assets/icons/jobs.png';
    case 'parts':
      return 'assets/icons/parts.png';
    case 'fashion':
      return 'assets/icons/fashion.png';
    case 'business':
      return 'assets/icons/business.png';
    case 'travel':
      return 'assets/icons/travel.png';
    case 'hobby':
      return 'assets/icons/hobby.png';
    case 'new-buildings':
      return 'assets/icons/new-buildings.png';
    case 'kids':
      return 'assets/icons/kids.png';
    case 'animals-plants':
      return 'assets/icons/animals-plants.png';
    case 'appliances':
      return 'assets/icons/appliances.png';
    case 'free':
      return 'assets/icons/free.png';
    default:
      return null;
  }
}

IconData _iconForSlug(String slug) {
  switch (slug) {
    case 'auto':
      return Icons.directions_car_rounded;
    case 'parts':
      return Icons.build_circle_rounded;
    case 'real-estate':
      return Icons.home_rounded;
    case 'jobs':
      return Icons.work_rounded;
    case 'business':
      return Icons.business_center_rounded;
    case 'electronics':
      return Icons.smartphone_rounded;
    case 'services':
      return Icons.handyman_rounded;
    case 'home':
      return Icons.chair_rounded;
    case 'fashion':
      return Icons.checkroom_rounded;
    case 'travel':
      return Icons.luggage_rounded;
    case 'hobby':
      return Icons.sports_soccer_rounded;
    default:
      return Icons.category_rounded;
  }
}

/// Категории и их подкатегории, загруженные из базы.
class _CatData {
  const _CatData(this.cats, this.subsByCat);

  final List<Map<String, dynamic>> cats;
  final Map<int, List<Map<String, dynamic>>> subsByCat;
}

/// Экран «Все категории»: заголовки категорий, под ними плитки подкатегорий и лента объявлений внизу.
class AllCategoriesScreen extends StatefulWidget {
  const AllCategoriesScreen({super.key});

  @override
  State<AllCategoriesScreen> createState() => _AllCategoriesScreenState();
}

class _AllCategoriesScreenState extends State<AllCategoriesScreen> {
  late Future<_CatData> _future;
  late Future<List<Map<String, dynamic>>> _listingsFuture;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _listingsFuture = _loadListings();
  }

  Future<_CatData> _load() async {
    final db = Supabase.instance.client;
    final catRows = await db
        .from('categories')
        .select('id, slug, name_ru')
        .order('sort_order')
        .order('id');
    final subRows = await db
        .from('subcategories')
        .select('id, category_id, slug, name_ru')
        .order('sort')
        .order('id');
    final subsByCat = <int, List<Map<String, dynamic>>>{};
    for (final s in List<Map<String, dynamic>>.from(subRows)) {
      final catId = s['category_id'] as int;
      subsByCat.putIfAbsent(catId, () => []).add(s);
    }
    return _CatData(List<Map<String, dynamic>>.from(catRows), subsByCat);
  }

  /// Последние активные объявления из всех категорий: выводятся внизу экрана.
  Future<List<Map<String, dynamic>>> _loadListings() async {
    final rows = await Supabase.instance.client
        .from('listings')
        .select(listingSelect)
        .eq('status', 'active')
        .order('created_at', ascending: false)
        .limit(20);
    return List<Map<String, dynamic>>.from(rows);
  }

  void _open(Map<String, dynamic> c) {
    final slug = c['slug'] as String;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ListingsScreen(
          categoryId: c['id'] as int,
          title: c['name_ru'] as String,
          carFilter: slug == 'auto',
        ),
      ),
    );
  }

  void _openSub(Map<String, dynamic> parent, Map<String, dynamic> sub) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ListingsScreen(
          categoryId: parent['id'] as int,
          title: sub['name_ru'] as String,
          carFilter: (parent['slug'] as String) == 'auto',
          subcategoryId: sub['id'] as int,
        ),
      ),
    );
  }

  /// Плитки идут подряд по две в ряд. Если плиток нечётное число, последняя занимает всю ширину.
  List<Widget> _pairs(List<Widget> tiles) {
    final widgets = <Widget>[];
    for (var i = 0; i < tiles.length; i += 2) {
      final hasSecond = i + 1 < tiles.length;
      widgets.add(Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Row(
          children: [
            Expanded(child: SizedBox(height: 60, child: tiles[i])),
            if (hasSecond) ...[
              const SizedBox(width: 8),
              Expanded(child: SizedBox(height: 60, child: tiles[i + 1])),
            ],
          ],
        ),
      ));
    }
    return widgets;
  }

  Widget _header(Map<String, dynamic> c) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _open(c),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  c['name_ru'] as String,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.title),
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.arrow_circle_right_rounded, color: AppColors.title, size: 22),
            ],
          ),
        ),
      );

  /// Разделы экрана: заголовок категории с её подкатегориями, либо одиночная плитка категории.
  List<Widget> _buildSections(_CatData data) {
    final bySlug = {for (final c in data.cats) c['slug'] as String: c};
    final ordered = <Map<String, dynamic>>[];
    final used = <String>{};
    for (final s in _order) {
      final c = bySlug[s];
      if (c != null) {
        ordered.add(c);
        used.add(s);
      }
    }
    for (final c in data.cats) {
      if (!used.contains(c['slug'] as String)) ordered.add(c);
    }

    final widgets = <Widget>[];
    var plain = <Widget>[];
    void flushPlain() {
      widgets.addAll(_pairs(plain));
      plain = [];
    }

    for (final c in ordered) {
      final slug = c['slug'] as String;
      if (_hiddenSlugs.contains(slug)) continue;
      final subs = data.subsByCat[c['id'] as int] ?? const <Map<String, dynamic>>[];
      if (_groupedSlugs.contains(slug) && subs.isNotEmpty) {
        flushPlain();
        widgets.add(_header(c));
        widgets.addAll(_pairs([
          for (final s in subs)
            _Tile(
              cat: {'slug': slug, 'name_ru': s['name_ru']},
              plain: true,
              onTap: () => _openSub(c, s),
            ),
        ]));
      } else {
        plain.add(_Tile(cat: c, onTap: () => _open(c)));
      }
    }
    flushPlain();
    return widgets;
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
        titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.title),title: const Text('Все категории')),
      body: FutureBuilder<_CatData>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: GreenButton(
                onPressed: () => setState(() => _future = _load()),
                child: const Text('Повторить'),
              ),
            );
          }
          final data = snapshot.data ?? const _CatData([], {});
          return ListView(
            padding: const EdgeInsets.only(top: 12, bottom: 24),
            children: [
              ..._buildSections(data),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _listingsFuture,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final list = snap.data ?? [];
                  if (list.isEmpty) {
                    return Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Text('Объявлений пока нет', style: TextStyle(color: AppColors.muted)),
                    );
                  }
                  return GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.66,
                    children: [for (final item in list) ListingCard(item: item)],
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.cat, required this.onTap, this.plain = false});

  final Map<String, dynamic> cat;
  final VoidCallback onTap;

  /// Подкатегория: только название, без 3D-иконки.
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final slug = cat['slug'] as String;
    final name = cat['name_ru'] as String;
    final image = plain ? null : _imageForSlug(slug);
    return Material(
      color: const Color(0xFFEEF1F0),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                  color: AppColors.onLight,
                ),
              ),
            ),
            if (!plain)
              Positioned(
                right: 8,
                bottom: 4,
                child: image != null
                    ? Image.asset(image, width: 32, height: 32, fit: BoxFit.contain)
                    : Icon(_iconForSlug(slug), color: AppColors.primary, size: 26),
              ),
          ],
        ),
      ),
    );
  }
}
