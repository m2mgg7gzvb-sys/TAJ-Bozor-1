import 'dart:math' as math;

import 'city_store.dart';

/// Координаты центров городов для расстояний. Города без координат расстояние не получают.
const _cityPoints = <String, (double, double)>{
  'Душанбе': (38.5598, 68.7870),
  'Худжанд': (40.2833, 69.6221),
  'Куляб': (37.9144, 69.7858),
  'Бохтар': (37.8386, 68.7756),
  'Турсунзода': (38.5144, 68.2500),
  'Истаравшан': (40.1500, 69.0000),
  'Пенджикент': (39.4900, 67.6100),
  'Исфара': (40.1000, 70.6000),
  'Кайраккум': (40.1500, 69.1500),
  'Канибадам': (40.2700, 70.4000),
  'Гиссар': (38.5000, 68.6000),
  'Вахдат': (38.5667, 69.0000),
  'Хорог': (37.4933, 71.5528),
  'Рогун': (38.7000, 69.2000),
  'Нурек': (38.3667, 69.3500),
  'Яван': (38.0000, 69.0000),
  'Ховалинг': (37.6000, 69.6000),
};

/// Расстояние по прямой между двумя городами в километрах, либо null, если координат нет.
int? cityDistanceKm(String from, String to) {
  final a = _cityPoints[from];
  final b = _cityPoints[to];
  if (a == null || b == null) return null;
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.$1 - a.$1);
  final dLon = rad(b.$2 - a.$2);
  final h = math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.$1)) * math.cos(rad(b.$1)) * math.pow(math.sin(dLon / 2), 2);
  return (2 * r * math.asin(math.sqrt(h.toDouble()))).round();
}

/// Текст вида «Канибадам - 251 км от Душанбе» для объявления в другом городе, либо null.
String? distanceLabel(String? listingCity) {
  final from = selectedCity.value;
  if (from == null || listingCity == null || listingCity.isEmpty || from == listingCity) return null;
  final km = cityDistanceKm(from, listingCity);
  if (km == null) return null;
  return '$listingCity - $km км от $from';
}
