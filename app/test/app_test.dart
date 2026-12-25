import 'dart:async';
import 'dart:convert';

import 'package:borc_takip/core/theme.dart';
import 'package:flutter/rendering.dart';
import 'package:borc_takip/app.dart';
import 'package:borc_takip/data/api_client.dart';
import 'package:borc_takip/data/notifications.dart';
import 'package:borc_takip/data/reminder_planner.dart';
import 'package:borc_takip/data/store.dart';
import 'package:borc_takip/state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class FakeNotifications implements Notifications {
  List<PlannedReminder> planned = <PlannedReminder>[];
  int cancelled = 0;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> replaceAll(List<PlannedReminder> plan) async => planned = plan;
  @override
  Future<void> cancelAll() async {
    planned = <PlannedReminder>[];
    cancelled++;
  }
}

http.Response reply(Object? body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: <String, String>{'content-type': 'application/json'});
http.Response failure(int status, String code, String message) => reply(<String, Object?>{
  'error': <String, String>{'code': code, 'message': message},
}, status);

final Map<String, Object?> tokens = <String, Object?>{'accessToken': 'a2', 'refreshToken': 'r2'};
String savedSession(String n) => jsonEncode(<String, String>{'access': 'a$n', 'refresh': 'r$n'});

Map<String, Object?> debtJson({String status = 'open', int remaining = 100000}) => <String, Object?>{
  'id': 'd1',
  'contactId': 'c1',
  'contactName': 'Demir İnşaat',
  'direction': 'receivable',
  'unit': 'XAU24',
  'amount': 100000,
  'paid': 100000 - remaining,
  'remaining': remaining,
  'issueDate': '2026-01-01',
  'dueDate': '2099-01-01',
  'status': status,
  'payments': <Object?>[],
  'history': <Object?>[],
};

/// Ekranların ihtiyaç duyduğu yanıtları veren sahte sunucu.
http.Response defaults(http.Request r) => switch (r.url.path.replaceFirst('/api/v1', '')) {
  '/me' => reply(<String, String>{'fullName': 'Ayşe', 'email': 'a@b.test', 'firmName': 'Yıldız Ticaret'}),
  '/summary' => reply(<String, Object?>{
    'today': '2026-12-26',
    'todayCount': 1,
    'overdueCount': 0,
    'weekCount': 0,
    'totals': <Object?>[
      <String, Object?>{'direction': 'receivable', 'unit': 'XAU24', 'remaining': 100000, 'overdue': 0},
      <String, Object?>{'direction': 'payable', 'unit': 'TRY', 'remaining': 99999999999, 'overdue': 0},
    ],
    'dueToday': <Object?>[debtJson()],
    'overdue': <Object?>[],
    'week': <Object?>[],
  }),
  '/debts/reminders' => reply(<String, Object?>{
    'items': <Object?>[debtJson()],
  }),
  '/debts/d1' => reply(debtJson()),
  '/debts' || '/contacts' => reply(<String, Object?>{'items': <Object?>[], 'next': null}),
  '/auth/login' => reply(tokens),
  _ => reply(null, 204),
};

void main() {
  late MemoryStore store;
  late FakeNotifications notifications;
  late List<http.Request> requests;

  setUp(() {
    store = MemoryStore();
    notifications = FakeNotifications();
    requests = <http.Request>[];
  });

  ApiClient client(FutureOr<http.Response> Function(http.Request) handler, {void Function()? onEnded}) => ApiClient(
    baseUrl: Uri.parse('http://localhost/api/v1'),
    store: store,
    deviceName: () async => 'Test',
    onSessionEnded: onEnded ?? () {},
    client: MockClient((http.Request r) async {
      requests.add(r);
      return handler(r);
    }),
  );

  Future<void> pumpApp(
    WidgetTester tester, {
    FutureOr<http.Response> Function(http.Request)? handler,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          brandProvider.overrideWithValue('Deneme Defteri'),
          storeProvider.overrideWithValue(store),
          notificationsProvider.overrideWithValue(notifications),
          apiProvider.overrideWith((Ref ref) => client(handler ?? defaults, onEnded: () => ref.read(sessionProvider.notifier).ended())),
        ],
        child: const LedgerApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  int count(String path) => requests.where((http.Request r) => r.url.path.endsWith(path)).length;

  group('oturum yenileme', () {
    test('OTR-3: süresi dolan anahtar bir kez yenilenir, bekleyen istekler tekrarlanır', () async {
      store.values['oturum'] = savedSession('1');
      final ApiClient api = client((http.Request r) {
        if (r.url.path.endsWith('/refresh')) return reply(tokens);
        return r.headers['authorization'] == 'Bearer a2' ? defaults(r) : failure(401, 'oturum_bitti', 'x');
      });
      await api.restore();
      await Future.wait(<Future<Json>>[api.get('/me'), api.get('/summary'), api.get('/debts')]);
      expect(count('/refresh'), 1);
      expect(store.values['oturum'], savedSession('2'));
    });

    test('bağlantı kopunca oturum silinmez, sunucu reddedince silinir', () async {
      store.values['oturum'] = savedSession('1');
      bool online = false;
      bool ended = false;
      final ApiClient api = client((http.Request r) {
        if (r.url.path.endsWith('/refresh') && !online) throw http.ClientException('yok');
        return failure(401, 'oturum_bitti', 'x');
      }, onEnded: () => ended = true);
      await api.restore();
      await expectLater(api.get('/me'), throwsA(ApiException.offline));
      expect((store.values.containsKey('oturum'), ended), (true, false));
      online = true;
      await expectLater(api.get('/me'), throwsA(isA<ApiException>()));
      expect((store.values.containsKey('oturum'), ended), (false, true));
    });
  });

  testWidgets('giriş: hata gösterilir, doğru parolayla özet açılır, bildirim kurulur', (WidgetTester tester) async {
    bool wrong = true;
    await pumpApp(
      tester,
      handler: (http.Request r) {
        if (r.url.path.endsWith('/login') && wrong) return failure(401, 'giris_hatali', 'E-posta veya parola hatalı.');
        return defaults(r);
      },
    );
    expect(find.text('Deneme Defteri'), findsOneWidget);
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();
    expect(count('/login'), 0);
    await tester.enterText(find.byKey(const ValueKey<String>('eposta')), 'a@b.test');
    await tester.enterText(find.byKey(const ValueKey<String>('parola')), 'dogru-at-pil');
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();
    expect(find.text('E-posta veya parola hatalı.'), findsOneWidget);
    wrong = false;
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();
    expect(find.text('Yıldız Ticaret'), findsOneWidget);
    expect(find.text('100 gr 24 ayar'), findsWidgets);
    expect(find.text('Demir İnşaat'), findsOneWidget);
    expect(store.values['oturum'], savedSession('2'));
    expect(notifications.planned, isNotEmpty);
  });

  testWidgets('OTR-6: çıkışta anahtar ve bildirimler silinir, sunucuya haber verilir', (WidgetTester tester) async {
    store.values['oturum'] = savedSession('1');
    await pumpApp(tester);
    expect(notifications.planned, isNotEmpty);
    await tester.tap(find.text('Ayarlar'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey<String>('cikis')), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey<String>('cikis')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Çıkış yap'));
    await tester.pumpAndSettle();
    expect(find.text('Giriş yap'), findsOneWidget);
    expect((store.values.containsKey('oturum'), notifications.planned.length, count('/logout')), (false, 0, 1));
  });

  testWidgets('oturum başka yerden kapatılınca açık ekranlar kapanır, giriş ekranı gelir', (WidgetTester tester) async {
    store.values['oturum'] = savedSession('1');
    bool closed = false;
    await pumpApp(tester, handler: (http.Request r) => closed ? failure(401, 'oturum_bitti', 'x') : defaults(r));
    await tester.tap(find.text('Demir İnşaat'));
    await tester.pumpAndSettle();
    closed = true;
    await tester.tap(find.byTooltip('Diğer işlemler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaydı iptal et'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey<String>('neden')), 'x');
    await tester.tap(find.text('İptal et'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Oturumunuz kapandı'), findsOneWidget);
  });

  testWidgets('ODE-3: iki kez basılan ve yeniden denenen ödeme aynı istek numarasıyla gider', (WidgetTester tester) async {
    store.values['oturum'] = savedSession('1');
    Completer<http.Response> pending = Completer<http.Response>();
    await pumpApp(tester, handler: (http.Request r) => r.url.path.endsWith('/payments') ? pending.future : defaults(r));
    await tester.tap(find.text('Demir İnşaat'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('odeme-gir')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey<String>('tutar')), '200');
    await tester.tap(find.text('Kaydet'));
    await tester.pump();
    expect(find.textContaining('daha fazlası girilemez'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey<String>('tutar')), '40,5');
    await tester.tap(find.text('Kaydet'));
    await tester.tap(find.text('Kaydet'), warnIfMissed: false);
    await tester.pump();
    pending.completeError(http.ClientException('koptu'));
    pending = Completer<http.Response>()..complete(reply(<String, String>{'id': 'p1'}, 201));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sunucuya ulaşılamadı'), findsOneWidget);
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    final List<Json> sent = <Json>[
      for (final http.Request r in requests)
        if (r.url.path.endsWith('/payments')) jsonDecode(r.body) as Json,
    ];
    expect(sent.length, 2);
    expect(sent[0]['requestId'], sent[1]['requestId']);
    expect(sent[0]['amount'], 40500);
  });

  for (final int delay in const <int>[0, 30, 400]) {
    testWidgets('ODE-1: ödemeden sonra altta kalan ekranlar yenilenir (yanıt $delay ms)', (WidgetTester tester) async {
      store.values['oturum'] = savedSession('1');
      bool paid = false;
      await pumpApp(
        tester,
        handler: (http.Request r) async {
          if (delay > 0) await Future<void>.delayed(Duration(milliseconds: delay));
          if (r.url.path.endsWith('/payments')) paid = true;
          if (r.url.path.endsWith('/debts/d1')) return reply(debtJson(remaining: paid ? 60000 : 100000));
          return defaults(r);
        },
      );
      await tester.tap(find.text('Demir İnşaat'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('odeme-gir')));
      await tester.pumpAndSettle();
      expect(find.text('₺ ile ödendiyse karşılığı olan gramı girin.'), findsOneWidget); // ODE-5
      await tester.enterText(find.byKey(const ValueKey<String>('tutar')), '40');
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle(const Duration(milliseconds: 10));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('60 gr 24 ayar'), findsOneWidget);
      final int before = count('/summary');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(count('/summary') + (before > 1 ? 1 : 0), greaterThan(1));
    });
  }

  for (final Brightness brightness in Brightness.values) {
    testWidgets('seçim düğmeleri okunur: ${brightness.name}', (WidgetTester tester) async {
      final ThemeData theme = buildTheme(brightness);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Row(
              children: <Widget>[
                for (final bool selected in <bool>[true, false]) ChoiceChip(label: Text('$selected'), selected: selected, onSelected: (_) {}),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final bool selected in <bool>[true, false]) {
        final Color text = tester.renderObject<RenderParagraph>(find.text('$selected')).text.style!.color!;
        final Color back = selected ? theme.chipTheme.selectedColor! : theme.chipTheme.backgroundColor!;
        final double a = text.computeLuminance() + 0.05, b = back.computeLuminance() + 0.05;
        expect(a > b ? a / b : b / a, greaterThan(4.5), reason: 'seçili: $selected');
      }
    });
  }

  for (final (Size size, double scale) in const <(Size, double)>[(Size(320, 640), 1.0), (Size(390, 844), 1.6), (Size(1200, 800), 1.0)]) {
    testWidgets('ekranlar taşmaz: ${size.width.toInt()} genişlik, yazı ×$scale', (WidgetTester tester) async {
      store.values['oturum'] = savedSession('1');
      await pumpApp(tester, size: size, textScale: scale);
      for (final String tab in <String>['Vadeler', 'Cariler', 'Ayarlar', 'Özet']) {
        await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(tab)));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Kayıt ekle'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Kaydet'), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
