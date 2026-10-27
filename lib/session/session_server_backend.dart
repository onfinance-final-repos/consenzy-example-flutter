// Session server mode: the app talks to the example session server
// (https://github.com/never2average/consenzy-example-session-server), which holds the org API key and mints
// principal sessions. In its demo mode the server also serves a mock /v1/me API; in live mode it mints real sessions
// against your Consenzy organisation and returns your deployment's base URL (e.g. https://consenzy.onfinance.ai).

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'backend.dart';

/// Default session server URL: `--dart-define=SESSION_SERVER_URL=…`, else the emulator/simulator loopback address.
String defaultSessionServerUrl() {
  const fromDefine = String.fromEnvironment('SESSION_SERVER_URL');
  if (fromDefine.isNotEmpty) return fromDefine;
  // The Android emulator reaches the host machine at 10.0.2.2; the iOS simulator shares the host's localhost.
  return defaultTargetPlatform == TargetPlatform.android ? 'http://10.0.2.2:8787' : 'http://localhost:8787';
}

class SessionServerBackend implements ExampleBackend {
  SessionServerBackend(String serverUrl, {http.Client? client})
      : serverUrl = Uri.parse(serverUrl.endsWith('/') ? serverUrl.substring(0, serverUrl.length - 1) : serverUrl),
        _client = client ?? http.Client();

  final Uri serverUrl;
  final http.Client _client;

  @override
  String get label => 'Session server ($serverUrl)';

  // The SDK uses its own default client against the base URL the server returns.
  @override
  http.Client? sdkHttpClient() => null;

  // A demo-mode server answers with base_url = the host the app called, which is plain http on a LAN IP when you run
  // the app on a physical device. Allow that only in debug builds; release builds need https.
  @override
  bool get allowInsecureHttp => kDebugMode;

  @override
  Future<List<DemoCustomer>> demoCustomers() async {
    final body = await _call('GET', '/demo-customers');
    return [for (final c in body as List) DemoCustomer.fromJson((c as Map).cast<String, Object?>())];
  }

  // POST /session: the session provider behind ConsentSession (see lib/session/app_session.dart).
  // In production your backend authenticates the customer with its own login and never trusts external_ref from the
  // app; this example server checks it against an allow-list instead.
  @override
  Future<SessionGrant> mintSession({required String externalRef, String actingAs = 'data_principal'}) async {
    final body = await _call('POST', '/session', {'external_ref': externalRef, 'acting_as': actingAs});
    return SessionGrant.fromJson((body as Map).cast<String, Object?>());
  }

  // POST /consent-check: your backend asks Consenzy (POST /v1/consents/check) before it processes data.
  @override
  Future<ConsentCheckResult> checkConsent({required String externalRef, required String purposeCode}) async {
    final body = await _call('POST', '/consent-check', {'external_ref': externalRef, 'purpose_code': purposeCode});
    return ConsentCheckResult.fromJson((body as Map).cast<String, Object?>());
  }

  Future<Object?> _call(String method, String path, [Map<String, Object?>? json]) async {
    final uri = serverUrl.replace(path: '${serverUrl.path}$path');
    final http.Response res;
    try {
      res = method == 'GET'
          ? await _client.get(uri).timeout(const Duration(seconds: 15))
          : await _client
              .post(uri, headers: {'content-type': 'application/json'}, body: jsonEncode(json))
              .timeout(const Duration(seconds: 15));
    } on Exception catch (e) {
      throw BackendException(0, 'Session server unreachable at $serverUrl ($e)');
    }
    final decoded = res.body.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final detail = decoded is Map ? decoded['detail'] : null;
      throw BackendException(res.statusCode, '${detail ?? 'HTTP ${res.statusCode}'}');
    }
    return decoded;
  }
}
