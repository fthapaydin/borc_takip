import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state.dart';
import '../../widgets/common.dart';
import '../contacts/contact_form.dart';
import '../contacts/contacts_view.dart';
import '../debts/debt_form.dart';
import '../due/due_view.dart';
import '../settings/settings_view.dart';
import 'summary_view.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _tab = 0;
  DueFilter _filter = const DueFilter();
  late final AppLifecycleListener _lifecycle;
  late final List<ProviderSubscription<Object?>> _subscriptions;

  @override
  void initState() {
    super.initState();
    // Uygulama saatler sonra öne gelince gün değişmiş olabilir: liste ve bildirimler tazelenir
    _lifecycle = AppLifecycleListener(onResume: () => ref.read(ledgerVersionProvider.notifier).bump());
    // Üstte form açıkken de dinler; `ref.listen` örtülen ekranda duraklar
    final ProviderContainer container = ProviderScope.containerOf(context, listen: false);
    void sync(Object? _, Object? _) {
      if (mounted) unawaited(syncReminders(ref));
    }

    _subscriptions = <ProviderSubscription<Object?>>[container.listen(ledgerVersionProvider, sync), container.listen(remindersProvider, sync)];
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (ref.read(remindersProvider) != 'kapali') await ref.read(notificationsProvider).requestPermission();
      if (mounted) await syncReminders(ref);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    for (final ProviderSubscription<Object?> s in _subscriptions) {
      s.close();
    }
    super.dispose();
  }

  void _showDue(DueFilter filter) => setState(() {
    _filter = filter;
    _tab = 1;
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Narrow(
          child: switch (_tab) {
            0 => SummaryView(onShowDue: _showDue),
            1 => DueView(filter: _filter, onFilter: (DueFilter f) => setState(() => _filter = f)),
            2 => const ContactsView(),
            _ => const SettingsView(),
          },
        ),
      ),
      floatingActionButton: switch (_tab) {
        0 || 1 => FloatingActionButton.extended(
          key: const ValueKey<String>('kayit-ekle'),
          onPressed: () => push<void>(context, const DebtForm()),
          icon: const Icon(Icons.add),
          label: const Text('Kayıt ekle'),
        ),
        2 => FloatingActionButton.extended(
          key: const ValueKey<String>('cari-ekle'),
          onPressed: () => push<String>(context, const ContactForm()),
          icon: const Icon(Icons.add),
          label: const Text('Cari ekle'),
        ),
        _ => null,
      },
      bottomNavigationBar: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outline)),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (int i) => setState(() => _tab = i),
          destinations: const <Widget>[
            NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Özet'),
            NavigationDestination(icon: Icon(Icons.event_outlined), selectedIcon: Icon(Icons.event), label: 'Vadeler'),
            NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Cariler'),
            NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Ayarlar'),
          ],
        ),
      ),
    );
  }
}
