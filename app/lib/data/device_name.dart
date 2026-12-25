import 'package:device_info_plus/device_info_plus.dart';

String? _cached;

/// Giriş geçmişinde görünen ad (OTR-1). HTTP başlığında gider, bu yüzden ASCII'ye indirilir.
Future<String> deviceName() async => _cached ??= await _read();

Future<String> _read() async {
  try {
    final BaseDeviceInfo info = await DeviceInfoPlugin().deviceInfo;
    final String name = switch (info) {
      AndroidDeviceInfo(:final String manufacturer, :final String model, :final AndroidBuildVersion version) =>
        '$manufacturer $model, Android ${version.release}',
      IosDeviceInfo(:final String modelName, :final String systemVersion) => '$modelName, iOS $systemVersion',
      WebBrowserInfo(:final BrowserName browserName) => 'Web, ${browserName.name}',
      _ => 'Bilgisayar',
    };
    return name.replaceAll(RegExp(r'[^\x20-\x7E]'), '');
  } catch (_) {
    return 'Bilinmeyen cihaz';
  }
}
