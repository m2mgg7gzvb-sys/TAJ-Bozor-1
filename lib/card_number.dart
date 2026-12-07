import 'package:flutter/services.dart';

/// Проверка номера карты по алгоритму Луна (контрольная сумма).
/// Возвращает текст ошибки или null, если ошибки нет.
String? cardNumberError(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;
  if (digits.length < 16) return 'Номер введен не полностью';
  return isLuhnValid(digits) ? null : 'Неправильный номер карты';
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
