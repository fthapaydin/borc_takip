const List<String> _months = <String>[
  'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
  'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık', //
];

/// Günler saatsiz ve UTC tutulur; yaz saati ya da saat dilimi günü kaydıramaz.
DateTime day(int year, int month, int d) => DateTime.utc(year, month, d);
DateTime parseDay(String iso) => DateTime.parse('${iso}T00:00:00Z');
String isoDay(DateTime d) => d.toIso8601String().substring(0, 10);
DateTime addDays(DateTime d, int n) => d.add(Duration(days: n));

/// Türkiye 2016'dan beri yıl boyu UTC+3 (VAD-1).
const Duration turkeyOffset = Duration(hours: 3);
DateTime today([DateTime? now]) {
  final DateTime t = (now ?? DateTime.now()).toUtc().add(turkeyOffset);
  return day(t.year, t.month, t.day);
}

String longDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
String shortDate(DateTime d, {DateTime? now}) => d.year == today(now).year ? '${d.day} ${_months[d.month - 1]}' : longDate(d);

/// Giriş geçmişi gibi an bilgileri için: "26 Aralık 2026 09:05".
String dateTimeText(DateTime instant) {
  final DateTime t = instant.toUtc().add(turkeyOffset);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${longDate(day(t.year, t.month, t.day))} ${two(t.hour)}:${two(t.minute)}';
}

String dueText(DateTime? due, {DateTime? now}) {
  if (due == null) return 'Vadesi belli değil';
  final int n = due.difference(today(now)).inDays;
  return switch (n) {
    0 => 'Bugün',
    1 => 'Yarın',
    -1 => 'Dün, 1 gün gecikti',
    < 0 => '${shortDate(due, now: now)}, ${-n} gün gecikti',
    _ => '${shortDate(due, now: now)}, $n gün kaldı',
  };
}
