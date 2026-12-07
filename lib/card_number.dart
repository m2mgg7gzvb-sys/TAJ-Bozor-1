import 'package:flutter/services.dart';

/// Проверка номера карты по алгоритму Луна (контрольная сумма).
/// Возвращает текст ошибки или null, если ошибки нет.
String? cardNumberError(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;
  if (digits.length < 16) return 'Номер введен не полностью';
  return isLuhnValid(digits) ? null : 'Проверьте, верно ли введён номер карты';
}

/// Алгоритм Луна: каждую вторую цифру справа удваиваем, из двузначного результата вычитаем 9,
/// сумма всех цифр должна делиться на 10.
bool isLuhnValid(String digits) {
  var sum = 0;
  var doubleIt = false;
  for (var i = digits.length - 1; i >= 0; i--) {
    var d = digits.codeUnitAt(i) - 48;
    if (doubleIt) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
    doubleIt = !doubleIt;
  }
  return sum % 10 == 0;
}

/// Ввод номера карты: только цифры, группы по 4 через пробел, не больше 16 цифр.
class CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final clipped = digits.length > 16 ? digits.substring(0, 16) : digits;
    final buf = StringBuffer();
    for (var i = 0; i < clipped.length; i++) {
      if (i > 0 && i % 4 == 0) buf.write(' ');
      buf.write(clipped[i]);
    }
    final text = buf.toString();
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// Срок действия «ММ/ГГ»: месяц от 01 до 12 и карта не просрочена. Пока введено не полностью — без ошибки.
String? expiryError(String raw, {DateTime? now}) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 4) return null;
  final month = int.parse(digits.substring(0, 2));
  final year = 2000 + int.parse(digits.substring(2, 4));
  if (month < 1 || month > 12) return 'Проверьте срок действия';
  final today = now ?? DateTime.now();
  final expired = year < today.year || (year == today.year && month < today.month);
  return expired ? 'Срок действия истёк' : null;
}

/// Ввод срока: только цифры, после двух цифр ставится «/».
class ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final clipped = digits.length > 4 ? digits.substring(0, 4) : digits;
    final text = clipped.length > 2 ? '${clipped.substring(0, 2)}/${clipped.substring(2)}' : clipped;
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}
