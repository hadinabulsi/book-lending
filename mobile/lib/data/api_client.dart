import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Error carrying a message from the server (or a network problem).
class ApiException implements Exception {
  final int status; // 0 = could not reach the server
  final String code, message;
  ApiException(this.status, this.code, this.message);
  @override
  String toString() => message;
}

/// True when [u] points at the local machine or a private LAN address, where
/// plain http is acceptable during development.
bool isLocalHost(Uri u) {
  final h = u.host;
  if (h == 'localhost' || h == '::1') return true;
  final m = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$')
      .firstMatch(h);
  if (m == null) return false;
  final a = int.parse(m[1]!), b = int.parse(m[2]!);
  return a == 10 ||
      a == 127 ||
      (a == 192 && b == 168) ||
      (a == 172 && b >= 16 && b <= 31);
}

/// Thin JSON-over-HTTP client. Knows the base URL and the bearer token, nothing else.
class ApiClient {
  ApiClient({http.Client? client, String? baseUrl})
    : _http = client ?? http.Client(),
      baseUrl = (baseUrl ?? defaultBaseUrl()).replaceAll(RegExp(r'/+$'), '') {
    final u = Uri.parse(this.baseUrl);
    if (u.scheme != 'https' && (kReleaseMode || !isLocalHost(u))) {
      throw ArgumentError(
        'API_URL must be https, or a local/LAN address: $baseUrl',
      );
    }
  }
  final http.Client _http;
  final String baseUrl;
  String? token;

  /// Called when the server rejects the token we hold (expired, password changed, account disabled).
  void Function(ApiException)? onSessionExpired;

  /// Override with: flutter run --dart-define=API_URL=http://192.168.1.5:3000
  static String defaultBaseUrl() {
    const env = String.fromEnvironment('API_URL');
    if (env.isNotEmpty) return env;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000'; // emulator -> host PC
    }
    return 'http://localhost:3000';
  }

  Future<dynamic> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final headers = {
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    final sent = token;
    http.Response res;
    try {
      final req = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) req.body = jsonEncode(body);
      // One timeout over send AND body read, so a stalled body cannot hang forever.
      Future<http.Response> read() async =>
          http.Response.fromStream(await _http.send(req));
      res = await read().timeout(const Duration(seconds: 15));
    } catch (_) {
      throw ApiException(0, 'network', 'network');
    }
    if (res.statusCode == 204) return null;
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw ApiException(
        res.statusCode,
        'bad_response',
        'Bad response from server',
      );
    }
    if (res.statusCode >= 400) {
      final err = ApiException(
        res.statusCode,
        data is Map ? data['error']?.toString() ?? 'error' : 'error',
        data is Map
            ? data['message']?.toString() ?? 'Request failed'
            : 'Request failed',
      );
      if (err.status == 401 &&
          sent != null &&
          sent == token &&
          !path.startsWith('/auth/login')) {
        onSessionExpired?.call(err);
      }
      throw err;
    }
    return data;
  }

  Future<dynamic> get(String p, {Map<String, String>? query}) =>
      request('GET', p, query: query);
  Future<dynamic> post(String p, Map<String, dynamic> b) =>
      request('POST', p, body: b);
  Future<dynamic> patch(String p, Map<String, dynamic> b) =>
      request('PATCH', p, body: b);
  Future<dynamic> put(String p) => request('PUT', p);
  Future<dynamic> delete(String p) => request('DELETE', p);
}
