import 'package:material_ui/material_ui.dart';

import '../core/amount_formatter.dart';
import '../core/units.dart';

class AmountField extends StatelessWidget {
  const AmountField({required this.controller, required this.unit, this.max, this.maxMessage, this.autofocus = false, super.key});
  final TextEditingController controller;
  final Unit unit;
  final int? max;
  final String? maxMessage;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: const ValueKey<String>('tutar'),
    controller: controller,
    autofocus: autofocus,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: <AmountFormatter>[AmountFormatter(unit.decimals)],
    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
    decoration: InputDecoration(labelText: unit.isGold ? 'Miktar' : 'Tutar', suffixText: unit.suffix),
    validator: (String? text) {
      final int? amount = unit.parse(text ?? '');
      if (amount == null || amount == 0) return unit.isGold ? 'Kaç gram olduğunu yazın.' : 'Tutarı yazın.';
      if (amount > (max ?? maxAmount)) return maxMessage ?? 'Tutar çok büyük.';
      return null;
    },
  );
}
