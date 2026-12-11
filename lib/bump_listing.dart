import 'package:flutter/material.dart';
import 'taj_toast.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Поднимает объявление в топ (не чаще раза в 24 часа).
Future<void> bumpListing(BuildContext context, String listingId) async {
  try {
    await Supabase.instance.client.rpc('bump_listing', params: {'p_id': listingId});
    showTajToast(const SnackBar(content: Text('Объявление поднято в топ')));
  } catch (e) {
    final text = '$e';
    showTajToast(SnackBar(
      content: Text(text.contains('too_soon')
          ? 'Поднять можно не чаще раза в 24 часа'
          : 'Не удалось поднять объявление'),
    ));
  }
}
