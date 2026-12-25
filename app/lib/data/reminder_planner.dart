import '../core/dates.dart';
import 'models.dart';

class PlannedReminder {
  const PlannedReminder(this.at, this.title, this.body);
  final DateTime at;
  final String title;
  final String body;
}

/// Bildirim saati: Türkiye'de 09.00.
const int _hour = 9;

/// iOS uygulama başına en çok 64 bekleyen bildirim tutar; en yakın olanlar kurulur.
const int maxReminders = 60;

/// Vadeden 3 gün önce, vade günü ve ertesi gün. Aynı güne denk gelenler yön ve tür başına
/// tek bildirimde toplanır (HAT-1..4).
List<PlannedReminder> planReminders(List<Debt> debts, DateTime now) {
  final Map<(DateTime, int, Direction), List<Debt>> groups = <(DateTime, int, Direction), List<Debt>>{};
  for (final Debt d in debts) {
    if (!d.isOpen || d.dueDate == null) continue;
    for (final int offset in const <int>[-3, 0, 1]) {
      final DateTime at = addDays(d.dueDate!, offset).add(const Duration(hours: _hour) - turkeyOffset);
      if (at.isAfter(now)) (groups[(at, offset, d.direction)] ??= <Debt>[]).add(d);
    }
  }
  final List<PlannedReminder> plan = <PlannedReminder>[
    for (final MapEntry<(DateTime, int, Direction), List<Debt>>(key: (DateTime at, int offset, Direction direction), value: List<Debt> list)
        in groups.entries)
      PlannedReminder(at, _title(offset, direction), _body(list)),
  ]..sort((PlannedReminder a, PlannedReminder b) => a.at.compareTo(b.at));
  return plan.take(maxReminders).toList();
}

String _title(int offset, Direction direction) => switch ((offset, direction)) {
  (0, Direction.payable) => 'Ödemenizin günü geldi',
  (0, _) => 'Tahsilat günü geldi',
  (< 0, Direction.payable) => '3 gün sonra ödemeniz var',
  (< 0, _) => '3 gün sonra tahsilatınız var',
  (_, Direction.payable) => 'Ödemenizin vadesi dün doldu',
  _ => 'Tahsilatın vadesi dün doldu',
};

String _body(List<Debt> list) {
  if (list.length == 1) return '${list.first.contactName}: ${list.first.unit.format(list.first.remaining)}';
  final List<String> names = <String>{for (final Debt d in list) d.contactName}.toList();
  final String shown = names.take(2).join(', ');
  final int more = names.length - 2;
  return '${list.length} kayıt: $shown${more > 0 ? ' ve $more cari daha' : ''}';
}
