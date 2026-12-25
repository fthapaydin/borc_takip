// Gerçek sunucuya bağlı uçtan uca deneme: ekranlara dokunur, sahte yanıt yoktur.
// Önce `cd backend && npm run dev`, sonra `cd app && flutter test e2e`.
import 'dart:convert';
import 'dart:io';

import 'package:borc_takip/app.dart';
import 'package:borc_takip/data/api_client.dart';
import 'package:borc_takip/data/notifications.dart';
import 'package:borc_takip/data/reminder_planner.dart';
import 'package:borc_takip/data/store.dart';
import 'package:borc_takip/state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Notifications implements Notifications {
  List<PlannedReminder> planned = <PlannedReminder>[];
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> replaceAll(List<PlannedReminder> plan) async => planned = plan;
  @override
  Future<void> cancelAll() async => planned = <PlannedReminder>[];
}

/// Geliştirme sunucusunun posta günlüğündeki son kod.
String lastCode(String email) {
  final List<String> lines = File('../backend/.yerel/posta.log').readAsLinesSync();
  for (final String line in lines.reversed) {
    final Map<String, Object?> mail = jsonDecode(line) as Map<String, Object?>;
    final RegExpMatch? code = RegExp(r': (\d{6})').firstMatch(mail['text']! as String);
    if (mail['to'] == email && code != null) return code.group(1)!;
  }
  throw StateError('$email için kod yok');
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('kayıt, cari, borç, kısmi ödeme, çıkış, parola sıfırlama, giriş', (WidgetTester tester) async {
    HttpOverrides.global = null;
    final String email = 'akis${DateTime.now().millisecondsSinceEpoch}@ornek.test';
    final MemoryStore store = MemoryStore();
    final _Notifications notifications = _Notifications();
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          brandProvider.overrideWithValue('Deneme'),
          storeProvider.overrideWithValue(store),
          notificationsProvider.overrideWithValue(notifications),
          apiProvider.overrideWith(
            (Ref ref) => ApiClient(
              baseUrl: Uri.parse('http://localhost:4100/api/v1'),
              store: store,
              deviceName: () async => 'Uctan uca deneme',
              onSessionEnded: () => ref.read(sessionProvider.notifier).ended(),
            ),
          ),
        ],
        child: const LedgerApp(),
      ),
    );

    Future<void> see(Object target) async {
      final Finder finder = target is Finder ? target : find.text(target as String);
      for (int i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (finder.evaluate().isNotEmpty) return;
      }
      final List<String?> texts = tester.widgetList<Text>(find.byType(Text)).map((Text t) => t.data).toList();
      fail('Ekranda yok: $target. Görünenler: $texts');
    }

    Finder key(String k) => find.byKey(ValueKey<String>(k));
    Future<void> tap(Object target) async {
      await see(target);
      final Finder finder = target is Finder ? target : find.text(target as String).last;
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> type(String k, String text) async {
      await see(key(k));
      await tester.enterText(key(k), text);
      await tester.pump();
    }

    // Kayıt
    await tap('Hesap aç');
    await type('adsoyad', 'Ayşe Yıldız');
    await type('firma', 'Yıldız Ticaret');
    await type('eposta', email);
    await type('parola', 'ilk-parola-buydu');
    await tap('Devam et');
    await see('E-postanıza bakın');
    await type('kod', lastCode(email));
    await tap('Hesabı aç');
    await see('Defteriniz boş');

    // 100 gram altın alacak, cari kayıt sırasında eklenir
    await tap('Kayıt ekle');
    await tap(key('cari-sec'));
    await tap('Yeni cari');
    await type('cari-ad', 'Işık Kuyumculuk');
    await tap('Kaydet');
    await see('Işık Kuyumculuk');
    await tap(key('birim'));
    await tap('Gram altın, 24 ayar');
    await type('tutar', '100');
    await tap('Kaydet');
    await see('100 gr 24 ayar');
    expect(notifications.planned.map((PlannedReminder r) => r.title), <String>[
      '3 gün sonra tahsilatınız var',
      'Tahsilat günü geldi',
      'Tahsilatın vadesi dün doldu',
    ]);

    // Kısmi ödeme
    await tap('Cariler');
    await tap('Işık Kuyumculuk');
    await tap(find.textContaining('tarihli kayıt'));
    await tap(key('odeme-gir'));
    await type('tutar', '37,5');
    await tap('Kaydet');
    await see('62,5 gr 24 ayar');
    await see('Ödeme girildi: 37,5 gr 24 ayar');

    // Çıkış
    await tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    await tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    await tap('Ayarlar');
    await see('Güvenlik');
    await tester.scrollUntilVisible(key('cikis'), 200, scrollable: find.byType(Scrollable).first);
    await tap(key('cikis'));
    await tap(find.widgetWithText(TextButton, 'Çıkış yap'));
    await see('Parolamı unuttum');
    expect(store.values.containsKey('oturum'), isFalse);
    expect(notifications.planned, isEmpty);

    // Parola sıfırlama
    await tap('Parolamı unuttum');
    await type('eposta', email);
    await tap('Kod gönder');
    await see('Yeni parola');
    await type('kod', lastCode(email));
    await type('parola', 'ikinci-parola-bu');
    await tap('Parolayı değiştir');
    await see('Giriş yap');

    // Eski parola geçmez, yenisi geçer; kayıtlar duruyor
    await type('eposta', email);
    await type('parola', 'ilk-parola-buydu');
    await tap('Giriş yap');
    await see('E-posta veya parola hatalı.');
    await type('parola', 'ikinci-parola-bu');
    await tap('Giriş yap');
    await see('62,5 gr 24 ayar');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
