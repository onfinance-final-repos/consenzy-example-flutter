// DEMO ONLY. Not part of a real integration.
//
// A fake at the HTTP layer: an http.Client (package:http's MockClient) that answers the Consenzy principal API
// (/v1/me/*) from DemoStore. It is passed to ConsentSession(httpClient: …), so the REAL SDK code runs unchanged —
// token handling, Idempotency-Key, JSON decoding, ConsentApiException — only the network is replaced.
// A real app passes nothing (or an IOClient for certificate pinning).

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'demo_store.dart';

/// Base URL the in-app demo hands to the SDK. `.invalid` never resolves, so nothing can leave the device.
const demoBaseUrl = 'https://consenzy.demo.invalid';

/// Builds the fake transport. [latency] makes loading states visible in the UI.
http.Client demoHttpClient(DemoStore store, {Duration latency = Duration.zero}) {
  return MockClient((request) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    return _route(store, request);
  });
}

http.Response _json(int status, Object? body) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

http.Response _send(DemoResponse r) => _json(r.status, r.body);

http.Response _route(DemoStore store, http.Request req) {
  final path = req.url.path;
  if (!path.startsWith('/v1/me')) return _json(404, {'detail': 'not found'});

  final auth = RegExp(r'^Bearer (cps_\S+)$').firstMatch(req.headers['authorization'] ?? '');
  final token = auth?.group(1);
  final s = token == null ? null : store.session(token);
  if (s == null) return _json(401, {'detail': 'invalid or expired session token'});

  Map<String, Object?>? body() => req.body.isEmpty ? null : (jsonDecode(req.body) as Map).cast<String, Object?>();
  final q = req.url.queryParameters;
  final limit = (int.tryParse(q['limit'] ?? '') ?? 50).clamp(1, 200);
  final offset = (int.tryParse(q['offset'] ?? '') ?? 0).clamp(0, 1 << 30);
  List<T> page<T>(List<T> rows) => rows.skip(offset).take(limit).toList();
  final idempotencyKey = req.headers['idempotency-key'];
  final rest = path.substring('/v1/me'.length);

  switch ((req.method, rest)) {
    case ('GET', '' || '/'):
      return _json(200, store.me(s));
    case ('GET', '/notice'):
      return _json(200, store.notice(q['language'] ?? s.principal['preferred_language']! as String));
    case ('GET', '/consents'):
      return _json(200, page(store.listConsents(s, activeOnly: q['active_only'] == 'true')));
    case ('POST', '/consents'):
      return _send(store.idempotent(s, 'consents', idempotencyKey, () => store.grant(s, body())));
    case ('GET', '/data-requests'):
      final out = store.listRequests(s);
      return out.status == 200 ? _json(200, page(out.body! as List)) : _send(out);
    case ('POST', '/data-requests'):
      return _send(store.idempotent(s, 'data-requests', idempotencyKey, () => store.fileRequest(s, body())));
    case ('GET', '/breach-notices'):
      return _json(200, const []);
    case ('POST', '/logout'):
      store.logout(token!);
      return http.Response('', 204);
  }

  final withdraw = RegExp(r'^/consents/([^/]+)/withdraw$').firstMatch(rest);
  if (req.method == 'POST' && withdraw != null) {
    final reason = body()?['reason'] as String?;
    return _send(store.withdraw(s, Uri.decodeComponent(withdraw.group(1)!), reason));
  }
  if (req.method == 'POST' && RegExp(r'^/breach-notices/[^/]+/acknowledge$').hasMatch(rest)) {
    return _json(404, {'detail': 'breach notice not found'});
  }
  return _json(404, {'detail': 'not found'});
}
