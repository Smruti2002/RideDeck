import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

enum ProxyFailure { notConfigured, offline, rateLimited, rejected, server }

class ProxyException implements Exception {
  const ProxyException(this.kind, [this.detail = '']);
  final ProxyFailure kind;
  final String detail;

  String get riderMessage => switch (kind) {
    ProxyFailure.notConfigured => 'Search is not set up in this build',
    ProxyFailure.offline => 'No connection',
    ProxyFailure.rateLimited => 'Too many searches. Try again in a minute',
    ProxyFailure.rejected => 'This copy of the app could not be verified',
    ProxyFailure.server => 'Search is not working right now',
  };

  @override
  String toString() => 'ProxyException($kind, $detail)';
}

/// Talks to our search and routing proxy. The phone holds no provider key:
/// it sends a Firebase App Check token, and the proxy adds the keys.
class ProxyClient {
  ProxyClient({
    required this.baseUrl,
    required this.appCheckToken,
    http.Client? client,
    this.timeout = const Duration(seconds: 12),
  }) : _http = client ?? http.Client();

  final String baseUrl;
  final Future<String?> Function() appCheckToken;
  final Duration timeout;
  final http.Client _http;

  bool get configured => baseUrl.isNotEmpty;

  Future<Map<String, dynamic>> get(String path, Map<String, String> query) =>
      _send('GET', path, query: query);

  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body, {
    Duration? timeout,
  }) => _send('POST', path, body: body, timeout: timeout);

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    Duration? timeout,
  }) async {
    final limit = timeout ?? this.timeout;
    if (!configured) throw const ProxyException(ProxyFailure.notConfigured);
    final base = Uri.parse(baseUrl);
    final uri = base.replace(
      path: '${base.path.replaceAll(RegExp(r'/$'), '')}/$path',
      queryParameters: query,
    );
    final headers = <String, String>{'Accept': 'application/json'};
    final token = await appCheckToken();
    if (token != null) headers['X-Firebase-AppCheck'] = token;
    http.Response r;
    try {
      if (method == 'GET') {
        r = await _http.get(uri, headers: headers).timeout(limit);
      } else {
        headers['Content-Type'] = 'application/json';
        r = await _http
            .post(uri, headers: headers, body: jsonEncode(body))
            .timeout(limit);
      }
    } on SocketException catch (e) {
      throw ProxyException(ProxyFailure.offline, e.message);
    } on TimeoutException {
      throw const ProxyException(ProxyFailure.offline, 'timeout');
    } on http.ClientException catch (e) {
      throw ProxyException(ProxyFailure.offline, e.message);
    }
    if (r.statusCode == 429) {
      throw const ProxyException(ProxyFailure.rateLimited);
    }
    if (r.statusCode == 401 || r.statusCode == 403) {
      throw ProxyException(ProxyFailure.rejected, '${r.statusCode}');
    }
    if (r.statusCode != 200) {
      throw ProxyException(ProxyFailure.server, '${r.statusCode}');
    }
    final decoded = jsonDecode(r.body);
    if (decoded is! Map<String, dynamic>) {
      throw const ProxyException(ProxyFailure.server, 'bad body');
    }
    return decoded;
  }
}
