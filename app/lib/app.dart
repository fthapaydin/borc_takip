import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'features/auth/sign_in_screen.dart';
import 'features/home/home_shell.dart';
import 'state.dart';

class LedgerApp extends ConsumerStatefulWidget {
  const LedgerApp({super.key});

  @override
  ConsumerState<LedgerApp> createState() => _LedgerAppState();
}

class _LedgerAppState extends ConsumerState<LedgerApp> {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    // Oturum bitince açık kalmış ekranlar giriş ekranının üstünde durmasın
    ref.listen<Session>(sessionProvider, (_, _) => _navigator.currentState?.popUntil((Route<dynamic> r) => r.isFirst));
    return MaterialApp(
      navigatorKey: _navigator,
      title: ref.watch(brandProvider),
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: themeMode(ref.watch(themeProvider)),
      locale: const Locale('tr', 'TR'),
      supportedLocales: const <Locale>[Locale('tr', 'TR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: switch (ref.watch(sessionProvider)) {
        Session.loading => const Scaffold(),
        Session.signedIn => const HomeShell(),
        Session.signedOut => const SignInScreen(),
        Session.expired => const SignInScreen(expired: true),
      },
    );
  }
}
