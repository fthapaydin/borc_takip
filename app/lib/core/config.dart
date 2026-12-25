import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Ürün adı: `assets/marka.json`. Android uygulama adı ve sunucu e-postaları da aynı dosyayı okur.
Future<String> loadBrand() async {
  final Object? json = jsonDecode(await rootBundle.loadString('assets/marka.json'));
  return (json! as Map<String, Object?>)['ad']! as String;
}

/// Adres derlemede verilir: `--dart-define=API_URL=https://...`
/// Verilmezse yerel sunucu kullanılır; Android emülatörü bilgisayara 10.0.2.2 ile ulaşır.
Uri apiUrl({
  String defined = const String.fromEnvironment('API_URL'),
  bool release = kReleaseMode,
}) {
  final bool android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final Uri uri = Uri.parse(defined.isNotEmpty ? defined : 'http://${android ? '10.0.2.2' : 'localhost'}:4100/api/v1');
  // GUV-4: parola ve oturum anahtarı düz HTTP ile gitmez
  if (release && uri.scheme != 'https') {
    throw StateError('Yayın sürümü için API_URL https:// ile verilmelidir.');
  }
  return uri;
}
