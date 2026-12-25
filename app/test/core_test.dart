import 'dart:io';

import 'package:borc_takip/core/amount_formatter.dart';
import 'package:borc_takip/core/config.dart';
import 'package:borc_takip/core/dates.dart';
import 'package:borc_takip/core/theme.dart';
import 'package:borc_takip/core/units.dart';
import 'package:borc_takip/data/models.dart';
import 'package:borc_takip/data/reminder_planner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Debt debt({
  String due = '2026-12-30',
  String direction = 'payable',
  String name = 'Ahmet',
  int remaining = 125000,
  String unit = 'TRY',
  String status = 'open',
}) => Debt(<String, Object?>{
  'id': '$due$name$direction',
  'contactId': 'c',
  'contactName': name,
  'direction': direction,
  'unit': unit,
  'amount': remaining,
  'paid': 0,
  'remaining': remaining,
  'issueDate': '2026-01-01',
  'dueDate': due.isEmpty ? null : due,
  'status': status,
});

void main() {
  group('KYT-3: tutar', () {
    test('yazılır ve okunur', () {
      expect(Unit.tryLira.format(125050), '1.250,50 ₺');
      expect(Unit.tryLira.format(5), '0,05 ₺');
      expect(Unit.gold24.format(100000), '100 gr 24 ayar');
      expect(Unit.gold22.format(1234567), '1.234,567 gr 22 ayar');
      expect(Unit.gold24.format(2500), '2,5 gr 24 ayar');
      expect(Unit.tryLira.parse('1.250,5'), 125050);
      expect(Unit.gold24.parse('0,001'), 1);
      expect(Unit.tryLira.parse('0,1')! + Unit.tryLira.parse('0,2')!, Unit.tryLira.parse('0,3'));
      for (final String bad in <String>['', ',', 'abc', '1,234', '-5', '1,2,3']) {
        expect(Unit.tryLira.parse(bad), isNull, reason: bad);
      }
    });
    test('yazılan her tutar aynen geri okunur', () {
      for (final Unit u in Unit.values) {
        for (final int n in <int>[1, 9, 10, 99, 100, 999, 1000, 123456, 99999999, maxAmount]) {
          expect(u.parse(u.formatNumber(n)), n, reason: '${u.code} $n');
        }
      }
    });
    test('birimler ve sınır sunucuyla aynı', () {
      final String server = File('../backend/src/modules/debts/routes.ts').readAsStringSync();
      final String units = RegExp(r"unit: z\.enum\(\[([^\]]+)\]").firstMatch(server)!.group(1)!;
      expect(RegExp(r'\w+').allMatches(units).map((RegExpMatch m) => m.group(0)), Unit.values.map((Unit u) => u.code));
      expect(RegExp(r'MAX_AMOUNT = ([\d_]+)').firstMatch(server)!.group(1)!.replaceAll('_', ''), '$maxAmount');
    });
  });

  group('tutar alanı', () {
    String type(String keys, {int decimals = 2}) {
      TextEditingValue v = TextEditingValue.empty;
      for (final String k in keys.split('')) {
        final int at = v.selection.baseOffset < 0 ? v.text.length : v.selection.baseOffset;
        v = AmountFormatter(decimals).formatEditUpdate(
          v,
          TextEditingValue(
            text: v.text.replaceRange(at, at, k),
            selection: TextSelection.collapsed(offset: at + 1),
          ),
        );
      }
      return v.text;
    }

    test('binlik nokta koyar, basılan noktayı virgül sayar', () {
      expect(type('1250'), '1.250');
      expect(type('1250.5'), '1.250,5');
      expect(type('1250,559'), '1.250,55');
      expect(type('1,2345', decimals: 3), '1,234');
      expect(type(',5'), '0,5');
      expect(type('007'), '7');
      expect(type('1,5,5'), '1,55');
    });
    test('yapıştırılan metin ve ortadan silme', () {
      TextEditingValue paste(String s) => const AmountFormatter(2).formatEditUpdate(
        TextEditingValue.empty,
        TextEditingValue(
          text: s,
          selection: TextSelection.collapsed(offset: s.length),
        ),
      );
      expect(paste('1.250,75').text, '1.250,75');
      expect(paste('1250.75').text, '1.250,75');
      expect(paste('12.500').text, '12.500');
      final TextEditingValue cut = const AmountFormatter(2).formatEditUpdate(
        const TextEditingValue(text: '12.345', selection: TextSelection.collapsed(offset: 2)),
        const TextEditingValue(text: '1.345', selection: TextSelection.collapsed(offset: 1)),
      );
      expect((cut.text, cut.selection.baseOffset), ('1.345', 1));
    });
  });

  test('VAD-1, VAD-2: gün Türkiye saatine göre döner', () {
    expect(today(DateTime.utc(2026, 12, 31, 20, 59)), day(2026, 12, 31));
    expect(today(DateTime.utc(2026, 12, 31, 21)), day(2027, 1, 1));
    final DateTime now = DateTime.utc(2026, 12, 26, 8);
    String due(int n) => dueText(addDays(day(2026, 12, 26), n), now: now);
    expect(
      <String>[due(0), due(1), due(-1), due(3), due(-5), due(10)],
      <String>[
        'Bugün', 'Yarın', 'Dün, 1 gün gecikti', '29 Aralık, 3 gün kaldı', '21 Aralık, 5 gün gecikti', '5 Ocak 2027, 10 gün kaldı', //
      ],
    );
    expect(dueText(null), 'Vadesi belli değil');
  });

  group('hatırlatma', () {
    final DateTime now = DateTime.utc(2026, 12, 26, 8);

    test('HAT-1, HAT-2: 3 gün önce, vade günü ve ertesi gün 09.00', () {
      final List<PlannedReminder> plan = planReminders(<Debt>[debt()], now);
      expect(plan.map((PlannedReminder r) => (r.at, r.title)), <(DateTime, String)>[
        (DateTime.utc(2026, 12, 27, 6), '3 gün sonra ödemeniz var'),
        (DateTime.utc(2026, 12, 30, 6), 'Ödemenizin günü geldi'),
        (DateTime.utc(2026, 12, 31, 6), 'Ödemenizin vadesi dün doldu'),
      ]);
      expect(plan.first.body, 'Ahmet: 1.250,00 ₺');
      expect(planReminders(<Debt>[debt(direction: 'receivable')], now)[1].title, 'Tahsilat günü geldi');
    });
    test('HAT-3: aynı günün kayıtları tek bildirimde, alacak ve borç ayrı', () {
      final List<PlannedReminder> plan = planReminders(<Debt>[
        for (final String n in <String>['Ali', 'Veli', 'Can', 'Ece']) debt(name: n),
        debt(name: 'Ali', unit: 'USD'),
        debt(direction: 'receivable'),
      ], now);
      expect(plan.length, 6);
      expect(plan.first.body, '5 kayıt: Ali, Veli ve 2 cari daha');
    });
    test('HAT-4, VAD-3: kapanan, vadesiz ve geçmiş için bildirim kurulmaz', () {
      expect(planReminders(<Debt>[debt(status: 'paid'), debt(status: 'cancelled'), debt(due: ''), debt(due: '2026-12-25')], now), isEmpty);
      expect(planReminders(<Debt>[debt(due: '2026-12-26')], now).single.title, 'Ödemenizin vadesi dün doldu');
    });
    test('en yakın 60 bildirim kurulur', () {
      final List<Debt> many = <Debt>[for (int i = 90; i > 0; i--) debt(due: isoDay(addDays(day(2026, 12, 26), i)))];
      final List<PlannedReminder> plan = planReminders(many, now);
      expect(plan.length, maxReminders);
      expect(plan.first.at, DateTime.utc(2026, 12, 27, 6));
    });
  });

  test('GUV-4: yayın sürümü düz HTTP kabul etmez', () {
    expect(() => apiUrl(defined: 'http://ornek.test/api', release: true), throwsStateError);
    expect(() => apiUrl(defined: '', release: true), throwsStateError);
    expect(apiUrl(defined: 'https://ornek.test/api', release: true).scheme, 'https');
  });

  test('metin renkleri iki temada da okunur (4,5:1)', () {
    double contrast(Color a, Color b) {
      final List<double> l = <double>[a.computeLuminance(), b.computeLuminance()]..sort();
      return (l[1] + 0.05) / (l[0] + 0.05);
    }

    for (final Tones t in <Tones>[Tones.light, Tones.dark]) {
      for (final Color bg in <Color>[t.paper, t.sheet]) {
        for (final Color fg in <Color>[t.text, t.muted, t.receivable, t.payable, t.late]) {
          expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$fg / $bg');
        }
      }
    }
  });
}
