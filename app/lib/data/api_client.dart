import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'store.dart';

typedef Json = Map<String, Object?>;

/// Kullanıcıya olduğu gibi gösterilebilen hata.
class ApiException implements Exception {
  const ApiException(this.code, this.message);

  final String code;
  final String message;

  static const ApiException offline =
      ApiException('baglanti_yok', 'Sunucuya ulaşılamadı. İnternet bağlantınızı kontrol edip tekrar deneyin.');

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({required this.baseUrl, required this.store, required this.deviceName, required this.onSessionEnded, http.Client? client})
    : _http = client ?? http.Client();

  final Uri baseUrl;
  final Store store;
  final Future<String> Function() deviceName;
  final void Function() onSessionEnded;
  final http.Client _http;

  static const String _key = 'oturum';
  static const Duration _timeout = Duration(seconds: 20);

  ({String access, String refresh})? _tokens;
  Future<bool>? _refreshing;

  Future<bool> restore() async {
    try {
      final String? saved = await store.read(_key);
      if (saved == null) return false;
      final Json json = jsonDecode(saved) as Json;
      _tokens = (access: json['access']! as String, refresh: json['refresh']! as String);
      return true;
    } catch (_) {
      // Bozuk ya da çözülemeyen kayıt (ör. yedekten dönen telefon): yeniden giriş istenir
      await store.delete(_key);
      return false;
    }
  }

  Future<void> acceptTokens(Json body) async {
    final ({String access, String refresh}) t = (access: body['accessToken']! as String, refresh: body['refreshToken']! as String);
    _tokens = t;
    await store.write(_key, jsonEncode(<String, String>{'access': t.access, 'refresh': t.refresh}));
  }

  /// Bağlantı yoksa da telefondaki oturum silinir (OTR-6).
  Future<void> signOut() async {
    final String? refresh = _tokens?.refresh;
    await _forget();
    if (refresh == null) return;
    try {
      await _send('POST', '/auth/logout', body: <String, Object?>{'refreshToken': refresh});
    } on ApiException {
      // Sunucuya ulaşılamadı; oturum süresi dolunca orada da kapanır
    }
  }

  Future<void> _forget() async {
    _tokens = null;
    await store.delete(_key);
  }

  Future<Json> get(String path, [Map<String, String>? query]) => _authorized('GET', path, query: query);
  Future<Json> post(String path, [Json? body]) => _authorized('POST', path, body: body ?? const <String, Object?>{});
  Future<Json> put(String path, Json body) => _authorized('PUT', path, body: body);
  Future<Json> patch(String path, Json body) => _authorized('PATCH', path, body: body);
  Future<Json> delete(String path) => _authorized('DELETE', path);

  /// Oturum gerektirmeyen uçlar: kayıt, giriş, parola sıfırlama.
  Future<Json> open(String path, Json body) => _send('POST', path, body: body);

  Future<Json> _authorized(String method, String path, {Json? body, Map<String, String>? query}) async {
    final String? used = _tokens?.access;
    try {
      return await _send(method, path, body: body, query: query, token: used);
    } on ApiException catch (e) {
      if (e.code != 'oturum_bitti') rethrow;
      // Beklerken başka bir istek anahtarı yenilemiş olabilir
      final bool renewed = _tokens != null && _tokens!.access != used;
      if (!renewed && !await (_refreshing ??= _refresh().whenComplete(() => _refreshing = null))) rethrow;
      return _send(method, path, body: body, query: query, token: _tokens?.access);
    }
  }

  /// Aynı anda tek yenileme yapılır. Bağlantı hatasında oturum silinmez.
  Future<bool> _refresh() async {
    final String? refresh = _tokens?.refresh;
    if (refresh == null) return false;
    try {
      await acceptTokens(await _send('POST', '/auth/refresh', body: <String, Object?>{'refreshToken': refresh}));
      return true;
    } on ApiException catch (e) {
      if (e.code != 'oturum_bitti') rethrow;
      await _forget();
      onSessionEnded();
      return false;
    }
  }

  Future<Json> _send(String method, String path, {Json? body, Map<String, String>? query, String? token}) async {
    final http.Request request = http.Request(
      method,
      baseUrl.replace(path: '${baseUrl.path}$path', queryParameters: query == null || query.isEmpty ? null : query),
    );
    request.headers['x-device-name'] = await deviceName();
    if (token != null) request.headers['authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final http.Response response;
    try {
      response = await http.Response.fromStream(await _http.send(request).timeout(_timeout)).timeout(_timeout);
    } on Exception {
      throw ApiException.offline;
    }
    final Object? json;
    try {
      json = response.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw ApiException.offline;
    }
    if (response.statusCode < 300) return json is Json ? json : const <String, Object?>{};
    if (json case {'error': {'code': final String code, 'message': final String message}}) throw ApiException(code, message);
    throw const ApiException('sunucu_hatasi', 'İşlem tamamlanamadı. Lütfen tekrar deneyin.');
  }
}
