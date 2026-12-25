import 'package:flutter/services.dart';

import 'units.dart';

/// Yazarken binlik noktaları koyar. Klavyeden basılan nokta da virgül sayılır:
/// bazı telefonların sayı klavyesinde virgül yoktur.
class AmountFormatter extends TextInputFormatter {
  const AmountFormatter(this.decimals);

  final int decimals;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    String text = newValue.text;
    final int cursor = newValue.selection.baseOffset;
    final bool typedDot = cursor > 0 && text.length == oldValue.text.length + 1 && text[cursor - 1] == '.';
    final bool pastedDecimalDot = text.length > oldValue.text.length + 1 && !text.contains(',') && !RegExp(r'^\d{1,3}(\.\d{3})*$').hasMatch(text);
    if (typedDot) {
      text = text.replaceRange(cursor - 1, cursor, ',');
    } else if (pastedDecimalDot && '.'.allMatches(text).length == 1) {
      text = text.replaceFirst('.', ',');
    }

    // İmleçten sonra kaç anlamlı karakter kaldığı korunur
    final int tail = cursor < 0 ? 0 : _significant(text.substring(cursor.clamp(0, text.length))).length;
    final String clean = _significant(text);
    final int comma = clean.indexOf(',');
    String whole = comma < 0 ? clean : clean.substring(0, comma);
    String? fraction = comma < 0 ? null : clean.substring(comma + 1).replaceAll(',', '');
    if (whole.length > 11) return oldValue;
    whole = whole.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (whole.isEmpty && fraction != null) whole = '0';
    if (fraction != null && fraction.length > decimals) fraction = fraction.substring(0, decimals);
    final String result = groupThousands(whole) + (fraction == null ? '' : ',$fraction');

    int offset = result.length;
    for (int left = tail; left > 0 && offset > 0;) {
      offset--;
      if (result[offset] != '.') left--;
    }
    // İmleç binlik noktasının önünde durur; yoksa silme tuşu yalnızca noktayı siler ve takılır
    if (offset > 0 && result[offset - 1] == '.') offset--;
    return TextEditingValue(
      text: result,
      selection: TextSelection.collapsed(offset: offset),
    );
  }

  static String _significant(String s) => s.replaceAll(RegExp(r'[^\d,]'), '');
}
