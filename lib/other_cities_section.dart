import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'city_distance.dart';
import 'glass_widgets.dart';
import 'lang_store.dart';
import 'listing_card.dart';
import 'listing_utils.dart';
import 'theme.dart';

/// Объявления из других городов (кроме [city]), от ближайших к дальним.
/// Используется, когда в выбранном городе объявления закончились.
Future<List<Map<String, dynamic>>> loadOtherCities(String? city) async {
  if (city == null) return [];
  final rows = await Supabase.instance.client
      .from('listings')
      .select(listingSelect)
      .eq('status', 'active')
      .neq('city', city)
      .order('created_at', ascending: false)
      .limit(500);
  final items = List<Map<String, dynamic>>.from(rows);
  int dist(Map<String, dynamic> i) => cityDistanceKm(city, (i['city'] as String?) ?? '') ?? 1 << 30;
  items.sort((a, b) => dist(a).compareTo(dist(b)));
  await attachSellerRatings(items);
  return items;
}

/// Плашка «N объявлений в других городах» и сетка этих объявлений.
class OtherCitiesSection extends StatelessWidget {
  const OtherCitiesSection({super.key, required this.future});

  final Future<List<Map<String, dynamic>>> future;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const SizedBox.shrink();
        final others = snap.data ?? const <Map<String, dynamic>>[];
        if (others.isEmpty) return const SizedBox.shrink();
        final n = others.length;
        final countText = n >= 500 ? '500+' : '$n';
        return Column(
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                image: const DecorationImage(image: AssetImage('assets/banners/others_bg.png'), fit: BoxFit.cover),
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [const Color(0xFF3FBF9F).withValues(alpha: 0.6), const Color(0xFF3FBF9F).withValues(alpha: 0)],
                ),
              ),
              child: AspectRatio(
                aspectRatio: 3,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: 0.6,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 18),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('$countText объявлений', '$countText эълон'),
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1.1, color: Colors.white),
                          ),
                          Text(
                            tr('в других городах', 'дар шаҳрҳои дигар'),
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1.1, color: Colors.white),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tr('от ближайших к дальним', 'аз наздиктарин то дуртарин'),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: TwoColumnGrid(children: [for (final item in others) GlowCard(child: ListingCard(item: item))]),
            ),
          ],
        );
      },
    );
  }
}

/// Сетка из двух колонок на обычном Row: высота карточки = ширина / 0.66, без GridView.
class TwoColumnGrid extends StatelessWidget {
  const TwoColumnGrid({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 2) {
      final a = children[i];
      final b = i + 1 < children.length ? children[i + 1] : null;
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 8));
      rows.add(Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: AspectRatio(aspectRatio: 0.66, child: a)),
          const SizedBox(width: 8),
          Expanded(child: b == null ? const SizedBox.shrink() : AspectRatio(aspectRatio: 0.66, child: b)),
        ],
      ));
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }
}
