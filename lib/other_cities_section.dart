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
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
              child: Text(
                tr(
                  '$countText объявлений в других городах — от ближайших к дальним',
                  '$countText эълон дар шаҳрҳои дигар — аз наздиктарин то дуртарин',
                ),
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.title),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.66,
                children: [for (final item in others) GlowCard(child: ListingCard(item: item))],
              ),
            ),
          ],
        );
      },
    );
  }
}
