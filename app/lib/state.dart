import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/config.dart';
import 'data/api_client.dart';
import 'data/device_name.dart';
import 'data/ledger.dart';
import 'data/models.dart';
import 'data/notifications.dart';
import 'data/reminder_planner.dart';
import 'data/store.dart';

/// `main` içinde marka.json'dan doldurulur.
final Provider<String> brandProvider = Provider<String>((_) => throw UnimplementedError());
final Provider<Store> storeProvider = Provider<Store>((_) => SecureStore());
final Provider<Notifications> notificationsProvider = Provider<Notifications>((_) => LocalNotifications());

final Provider<ApiClient> apiProvider = Provider<ApiClient>(
  (Ref ref) => ApiClient(
    baseUrl: apiUrl(),
    store: ref.watch(storeProvider),
    deviceName: deviceName,
    onSessionEnded: () => ref.read(sessionProvider.notifier).ended(),
  ),
);
final Provider<Ledger> ledgerProvider = Provider<Ledger>((Ref ref) => Ledger(ref.watch(apiProvider)));
final Provider<Account> accountProvider = Provider<Account>((Ref ref) => Account(ref.watch(apiProvider)));

enum Session { loading, signedOut, expired, signedIn }

final NotifierProvider<SessionNotifier, Session> sessionProvider = NotifierProvider<SessionNotifier, Session>(SessionNotifier.new);

class SessionNotifier extends Notifier<Session> {
  @override
  Session build() {
    unawaited(_restore());
    return Session.loading;
  }

  Future<void> _restore() async {
    final bool found = await ref.read(apiProvider).restore();
    if (state == Session.loading) state = found ? Session.signedIn : Session.signedOut;
  }

  void signedIn() {
    ref.read(ledgerVersionProvider.notifier).bump();
    state = Session.signedIn;
  }

  Future<void> signOut() async {
    await ref.read(apiProvider).signOut();
    await _leave(Session.signedOut);
  }

  /// Sunucu oturumu kapattı: süre doldu ya da başka cihazdan kapatıldı.
  void ended() => unawaited(_leave(Session.expired));

  Future<void> _leave(Session next) async {
    state = next;
    // Telefonu devralan kişiye önceki firmanın bildirimi gitmesin (OTR-6)
    await ref.read(notificationsProvider).cancelAll();
  }
}

/// Her değişiklikten sonra artar; açık ekranların hepsi verisini yeniler.
final NotifierProvider<LedgerVersion, int> ledgerVersionProvider = NotifierProvider<LedgerVersion, int>(LedgerVersion.new);

class LedgerVersion extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final FutureProvider<Summary> summaryProvider = FutureProvider.autoDispose<Summary>((Ref ref) {
  ref.watch(ledgerVersionProvider);
  return ref.watch(ledgerProvider).summary();
});
final contactProvider = FutureProvider.autoDispose.family<Contact, String>((Ref ref, String id) {
  ref.watch(ledgerVersionProvider);
  return ref.watch(ledgerProvider).contact(id);
});
final debtProvider = FutureProvider.autoDispose.family<DebtDetail, String>((Ref ref, String id) {
  ref.watch(ledgerVersionProvider);
  return ref.watch(ledgerProvider).debt(id);
});
final FutureProvider<Profile> profileProvider = FutureProvider.autoDispose<Profile>((Ref ref) => ref.watch(accountProvider).profile());

/// Telefonda saklanan tercihler.
final NotifierProvider<Preference, String?> themeProvider = NotifierProvider<Preference, String?>(() => Preference('tema'));
final NotifierProvider<Preference, String?> remindersProvider = NotifierProvider<Preference, String?>(() => Preference('hatirlatma'));

class Preference extends Notifier<String?> {
  Preference(this._key);
  final String _key;
  bool _changed = false;

  @override
  String? build() {
    unawaited(() async {
      final String? saved = await ref.read(storeProvider).read(_key);
      if (!_changed) state = saved;
    }());
    return null;
  }

  Future<void> set(String value) async {
    _changed = true;
    state = value;
    await ref.read(storeProvider).write(_key, value);
  }
}

ThemeMode themeMode(String? value) => switch (value) {
  'acik' => ThemeMode.light,
  'koyu' => ThemeMode.dark,
  _ => ThemeMode.system,
};

/// Bildirimleri güncel listeye göre baştan kurar (HAT-4).
Future<void> syncReminders(WidgetRef ref) async {
  final Notifications notifications = ref.read(notificationsProvider);
  if (ref.read(remindersProvider) == 'kapali') return notifications.cancelAll();
  try {
    final List<Debt> debts = await ref.read(ledgerProvider).reminders();
    if (ref.read(sessionProvider) != Session.signedIn) return;
    await notifications.replaceAll(planReminders(debts, DateTime.now()));
  } on ApiException {
    // Bağlantı yok: önceden kurulmuş bildirimler yerinde kalır
  }
}
