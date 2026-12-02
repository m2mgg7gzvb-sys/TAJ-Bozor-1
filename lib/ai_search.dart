import 'package:supabase_flutter/supabase_flutter.dart';

/// Варианты написания для запроса через ИИ (Edge Function ai-search).
/// Пустой список при любой ошибке или без ключа на сервере: поиск продолжается как обычно.
Future<List<String>> aiSearchTerms(String query) async {
  try {
    final res = await Supabase.instance.client.functions.invoke('ai-search', body: {'query': query});
    final data = res.data;
    if (data is! Map) return [];
    final raw = data['terms'];
    if (raw is! List) return [];
    return raw.whereType<String>().toList();
  } catch (_) {
    return [];
  }
}
