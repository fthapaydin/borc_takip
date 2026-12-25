/// Tutarlar birimin en küçük parçasıyla tam sayıdır: kuruş, sent, miligram (KYT-3).
/// Bu dosyada ve hiçbir hesapta `double` kullanılmaz.
enum Unit {
  tryLira('TRY', 'Türk lirası', '₺', 2),
  usd('USD', 'Dolar', r'$', 2),
  eur('EUR', 'Euro', '€', 2),
  gbp('GBP', 'Sterlin', '£', 2),
  gold24('XAU24', 'Gram altın, 24 ayar', 'gr 24 ayar', 3),
  gold22('XAU22', 'Gram altın, 22 ayar', 'gr 22 ayar', 3);

  const Unit(this.code, this.label, this.suffix, this.decimals);

  final String code;
  final String label;
  final String suffix;
  final int decimals;

  bool get isGold => decimals == 3;
  int get scale => isGold ? 1000 : 100;

  static Unit fromCode(String code) => values.firstWhere((Unit u) => u.code == code);

  /// 125050 → "1.250,50 ₺". Altında gereksiz sıfır yazılmaz: 100000 → "100 gr 24 ayar".
  String format(int amount) => '${formatNumber(amount)} $suffix';

  String formatNumber(int amount) {
    final String whole = groupThousands((amount ~/ scale).toString());
    String fraction = (amount % scale).toString().padLeft(decimals, '0');
    if (isGold) fraction = fraction.replaceFirst(RegExp(r'0+$'), '');
    return fraction.isEmpty ? whole : '$whole,$fraction';
  }

  /// "1.250,5" → 125050. Okunamayan ya da fazla haneli metinde null döner.
  int? parse(String text) {
    final RegExpMatch? m = RegExp(r'^(\d{1,12})(?:,(\d*))?$').firstMatch(text.trim().replaceAll('.', ''));
    final String fraction = m?.group(2) ?? '';
    if (m == null || fraction.length > decimals) return null;
    return int.parse(m.group(1)!) * scale + int.parse('0${fraction.padRight(decimals, '0')}');
  }
}

String groupThousands(String digits) =>
    digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.');

/// Sunucudaki sınırla aynıdır (backend/src/modules/debts/routes.ts).
const int maxAmount = 1000000000000;
