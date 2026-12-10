import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import '../l10n/l10n.dart';

/// API base URL. Override per build:
///   flutter run --dart-define=API_BASE_URL=https://school.example.pk/api
/// Android emulator talking to a backend on the same PC: http://10.0.2.2:3000/api
const String kApiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:3000/api');

class ApiException implements Exception {
  ApiException(this.status, this.code, this.message, [this.details]);
  final int status;
  final String code;
  final String message;
  final Object? details;

  bool get isUnauthorized => status == 401;

  @override
  String toString() => message;
}

/// Thin JSON client. The JWT is attached to every request; a 401 calls [onUnauthorized]
/// so the app can return to the login screen.
class ApiClient {
  ApiClient({http.Client? httpClient, String? baseUrl})
      : _http = httpClient ?? http.Client(),
        baseUrl = baseUrl ?? kApiBaseUrl;

  final http.Client _http;
  final String baseUrl;
  String? token;
  void Function()? onUnauthorized;

  Uri _uri(String path, [Map<String, String?>? query]) {
    final q = <String, String>{
      for (final e in (query ?? const {}).entries)
        if (e.value != null && e.value!.isNotEmpty) e.key: e.value!,
    };
    return Uri.parse('$baseUrl$path').replace(queryParameters: q.isEmpty ? null : q);
  }

  Map<String, String> get _headers => {
        'accept': 'application/json',
        // The server answers in this language where it can (help guides).
        'accept-language': Lang.code,
        if (token != null) 'authorization': 'Bearer $token',
      };

  Future<dynamic> get(String path, {Map<String, String?>? query}) =>
      _send(() => _http.get(_uri(path, query), headers: _headers));

  Future<dynamic> post(String path, [Object? body]) => _send(() => _http.post(
        _uri(path),
        headers: {..._headers, 'content-type': 'application/json'},
        body: jsonEncode(body ?? const {}),
      ));

  Future<dynamic> put(String path, Object body) => _send(() => _http.put(
        _uri(path),
        headers: {..._headers, 'content-type': 'application/json'},
        body: jsonEncode(body),
      ));

  Future<dynamic> patch(String path, Object body) => _send(() => _http.patch(
        _uri(path),
        headers: {..._headers, 'content-type': 'application/json'},
        body: jsonEncode(body),
      ));

  Future<dynamic> delete(String path) => _send(() => _http.delete(_uri(path), headers: _headers));

  /// Authenticated image download (QR codes). Works on web, where image headers are not supported.
  Future<Uint8List> bytes(String path) async {
    final res = await _guard(() => _http.get(_uri(path), headers: {if (token != null) 'authorization': 'Bearer $token'}));
    if (res.statusCode >= 400) throw ApiException(res.statusCode, 'image', tr('Could not load image'));
    return res.bodyBytes;
  }

  Future<http.Response> _guard(Future<http.Response> Function() call) async {
    try {
      return await call().timeout(const Duration(seconds: 20));
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(0, 'network', tr('No connection to the school server. Check your internet and try again.'));
    }
  }

  Future<dynamic> _send(Future<http.Response> Function() call) async {
    final res = await _guard(call);
    final text = utf8.decode(res.bodyBytes);
    final dynamic data = text.isEmpty ? null : _tryJson(text);
    if (res.statusCode >= 400) {
      if (res.statusCode == 401 && token != null) onUnauthorized?.call();
      final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
      throw ApiException(
        res.statusCode,
        (map['error'] as String?) ?? 'error',
        _friendly(map) ?? 'Something went wrong (${res.statusCode})',
        map['details'],
      );
    }
    return data;
  }

  static dynamic _tryJson(String text) {
    try {
      return jsonDecode(text);
    } catch (_) {
      return null;
    }
  }

  static String? _friendly(Map<String, dynamic> m) {
    if (m['error'] == 'validation_error' && m['details'] is List && (m['details'] as List).isNotEmpty) {
      final d = (m['details'] as List).first as Map<String, dynamic>;
      return '${(d['path'] as List?)?.join('.') ?? 'Input'}: ${d['message']}';
    }
    return m['message'] as String?;
  }
}
