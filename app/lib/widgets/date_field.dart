import 'package:material_ui/material_ui.dart';

import '../core/dates.dart';

class DateField extends StatelessWidget {
  const DateField({
    required this.label,
    required this.value,
    required this.onChanged,
    this.first,
    this.last,
    this.emptyText = '',
    this.onClear,
    super.key,
  });
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final DateTime? first;
  final DateTime? last;
  final String emptyText;
  final VoidCallback? onClear;

  Future<void> _pick(BuildContext context) async {
    final DateTime firstDate = first ?? day(2000, 1, 1);
    final DateTime lastDate = last ?? day(2099, 12, 31);
    DateTime initial = value ?? today();
    if (initial.isBefore(firstDate)) initial = firstDate;
    if (initial.isAfter(lastDate)) initial = lastDate;
    final DateTime? picked = await showDatePicker(context: context, initialDate: initial, firstDate: firstDate, lastDate: lastDate);
    if (picked != null) onChanged(day(picked.year, picked.month, picked.day));
  }

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => _pick(context),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        suffixIcon: value != null && onClear != null
            ? IconButton(tooltip: 'Tarihi kaldır', onPressed: onClear, icon: const Icon(Icons.close))
            : const Icon(Icons.calendar_today_outlined, size: 20),
      ),
      child: Text(value == null ? emptyText : longDate(value!), style: Theme.of(context).textTheme.bodyLarge),
    ),
  );
}
