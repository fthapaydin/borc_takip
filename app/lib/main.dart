import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/config.dart';
import 'state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final String brand = await loadBrand();
  runApp(
    ProviderScope(
      // Hata ekranda gösterilir ve kullanıcı yeniden dener; arkada sessizce tekrar edilmez
      retry: (_, _) => null,
      overrides: [brandProvider.overrideWithValue(brand)],
      child: const LedgerApp(),
    ),
  );
}
