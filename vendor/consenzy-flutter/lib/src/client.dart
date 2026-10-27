// Copyright 2026 OnFinance. SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException, HandshakeException;
import 'dart:math';

import 'package:http/http.dart' as http;

import 'data_request.dart';
import 'exceptions.dart';
import 'models.dart';

/// Returns a principal session token (`cps_…`) for the signed-in customer.
///
/// Implement it by calling **your own backend**, which authenticates the
/// customer and mints the token with `POST /v1/principal-sessions` using the
/// organisation API key. The key itself must never reach the device.
typedef SessionProvider = Future<String> Function();

/// How long to wait before retry number [attempt] (0-based). [retryAfter] is
/// the server's `Retry-After` hint on 429/503, when present.
typedef BackoffPolicy = Duration Function(int attempt, Duration? retryAfter);

/// Default exponential backoff: 250 ms, 500 ms, 1 s (+ up to 50% jitter),
/// or the server's `Retry-After` capped at 10 s.
Duration defaultBackoff(int attempt, Duration? retryAfter) {
  if (retryAfter != null) {
    return retryAfter > const Duration(seconds: 10) ? const Duration(seconds: 10) : retryAfter;
  }
  final base = 250 * pow(2, attempt).toInt();
  return Duration(milliseconds: base + _random.nextInt(base ~/ 2 + 1));
}

final _random = Random.secure();

/// A random (version 4) UUID, used for `Idempotency-Key`.
String uuidV4() {
  final b = List<int>.generate(16, (_) => _random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// Client for the principal (`/v1/me`) API of a Consent Data Master server.
///
/// * Authenticates only with principal session tokens (`cps_…`) obtained from
///   [sessionProvider]; organisation API keys (`cdm_…`) are rejected.
/// * Caches the token and, on a 401, asks the provider for a fresh one and
///   retries the call once.
/// * Retries GETs and the two idempotent POSTs (consent grant, rights request)
///   on network errors, 5xx and 429, up to [maxRetries] times with backoff,
///   reusing the same `Idempotency-Key` on every attempt.
///
/// For certificate pinning, pass an `IOClient` wrapping a `dart:io`
/// `HttpClient` built from a `SecurityContext` (see the README).
class ConsentSession {
  ConsentSession({
    required String baseUrl,
    required SessionProvider sessionProvider,
    http.Client? httpClient,
    this.maxRetries = 3,
    BackoffPolicy backoff = defaultBackoff,
    this.timeout = const Duration(seconds: 30),
    bool allowInsecureHttp = false,
  })  : _baseUrl = _parseBaseUrl(baseUrl, allowInsecureHttp),
        _provider = sessionProvider,
        _http = httpClient ?? http.Client(),
        _ownsClient = httpClient == null,
        _backoff = backoff {
    if (maxRetries < 0) throw ArgumentError.value(maxRetries, 'maxRetries', 'must be >= 0');
  }

  final Uri _baseUrl;
  final SessionProvider _provider;
  final http.Client _http;
  final bool _ownsClient;
  final BackoffPolicy _backoff;

  /// Maximum number of retries (not counting the first attempt).
  final int maxRetries;

  /// Per-attempt timeout.
  final Duration timeout;

  Future<String>? _tokenFuture;

  static Uri _parseBaseUrl(String raw, bool allowInsecureHttp) {
    final uri = Uri.parse(raw.endsWith('/') ? raw.substring(0, raw.length - 1) : raw);
    if (!uri.hasScheme || uri.host.isEmpty) {
      throw ArgumentError.value(raw, 'baseUrl', 'must be an absolute URL');
    }
    final loopback = uri.host == 'localhost' || uri.host == '127.0.0.1' || uri.host == '::1' || uri.host == '10.0.2.2';
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && (loopback || allowInsecureHttp))) {
      throw ArgumentError.value(raw, 'baseUrl', 'must use https (http is allowed only for loopback/emulator hosts)');
    }
    return uri;
  }

  // ------------------------------------------------------------------ API

  /// `GET /v1/me`.
  Future<Me> me() async => Me.fromJson(_object(await _send('GET', '/v1/me')));

  /// `GET /v1/me/notice`: the latest notice in [language] (default: the
  /// principal's preferred language), falling back to English.
  Future<Notice> currentNotice({String? language}) async {
    if (language != null && !supportedNoticeLanguages.contains(language)) {
      throw ArgumentError.value(language, 'language', 'not a supported notice language');
    }
    final body = await _send('GET', '/v1/me/notice', query: {if (language != null) 'language': language});
    return Notice.fromJson(_object(body));
  }

  /// `GET /v1/me/consents`.
  Future<List<Consent>> listConsents({bool activeOnly = false, int? limit, int? offset}) async {
    final body = await _send('GET', '/v1/me/consents', query: {
      'active_only': '$activeOnly',
      if (limit != null) 'limit': '$limit',
      if (offset != null) 'offset': '$offset',
    });
    return _list(body).map(Consent.fromJson).toList(growable: false);
  }

  /// `POST /v1/me/consents` with `channel: "mobile_app"`. Only pass the ids
  /// the customer actively selected. Safe to retry: an [idempotencyKey] is
  /// generated when not given and reused across retries.
  Future<List<Consent>> giveConsent(String noticeId, List<String> purposeIds, {String? idempotencyKey}) async {
    if (purposeIds.isEmpty) throw ArgumentError.value(purposeIds, 'purposeIds', 'select at least one purpose');
    if (purposeIds.length > 20) throw ArgumentError.value(purposeIds, 'purposeIds', 'at most 20 purposes');
    if (purposeIds.toSet().length != purposeIds.length) {
      throw ArgumentError.value(purposeIds, 'purposeIds', 'duplicate entries');
    }
    final body = await _send(
      'POST',
      '/v1/me/consents',
      body: {'notice_id': noticeId, 'purpose_ids': purposeIds, 'channel': 'mobile_app'},
      idempotencyKey: idempotencyKey ?? uuidV4(),
    );
    return _list(body).map(Consent.fromJson).toList(growable: false);
  }

  /// `POST /v1/me/consents/{id}/withdraw`. Not retried automatically.
  Future<Consent> withdrawConsent(String consentId, {String? reason}) async {
    final r = reason?.trim();
    final body = await _send(
      'POST',
      '/v1/me/consents/${Uri.encodeComponent(consentId)}/withdraw',
      body: {if (r != null && r.isNotEmpty) 'reason': r},
    );
    return Consent.fromJson(_object(body));
  }

  /// `GET /v1/me/data-requests`.
  Future<List<DataRequestRecord>> listDataRequests({int? limit, int? offset}) async {
    final body = await _send('GET', '/v1/me/data-requests', query: {
      if (limit != null) 'limit': '$limit',
      if (offset != null) 'offset': '$offset',
    });
    return _list(body).map(DataRequestRecord.fromJson).toList(growable: false);
  }

  /// `POST /v1/me/data-requests`. Throws [ArgumentError] without calling the
  /// API when [request] fails client-side validation.
  Future<DataRequestRecord> fileDataRequest(DataRequest request, {String? idempotencyKey}) async {
    final errors = request.validate();
    if (errors.isNotEmpty) throw ArgumentError(errors.join('; '));
    final body = await _send(
      'POST',
      '/v1/me/data-requests',
      body: request.toJson(),
      idempotencyKey: idempotencyKey ?? uuidV4(),
    );
    return DataRequestRecord.fromJson(_object(body));
  }

  /// `GET /v1/me/breach-notices`: personal data breach intimations sent to
  /// this principal (DPDP Rules r.7(1)), newest first. Every session can read
  /// them, like the profile.
  Future<List<BreachNotice>> listBreachNotices({int? limit, int? offset}) async {
    final body = await _send('GET', '/v1/me/breach-notices', query: {
      if (limit != null) 'limit': '$limit',
      if (offset != null) 'offset': '$offset',
    });
    return _list(body).map(BreachNotice.fromJson).sortedNewestFirst();
  }

  /// `POST /v1/me/breach-notices/{breach_id}/acknowledge`: records that the
  /// principal has read the notice ("I have read this"). Throws
  /// [ArgumentError] without calling the API unless [breachId] is a UUID. The
  /// server keeps the first acknowledgement time, so the call is retried like
  /// a GET and is safe to repeat.
  Future<BreachNotice> acknowledgeBreachNotice(String breachId) async {
    if (!isUuid(breachId)) throw ArgumentError.value(breachId, 'breachId', 'must be a UUID');
    final body = await _send('POST', '/v1/me/breach-notices/$breachId/acknowledge', idempotent: true);
    return BreachNotice.fromJson(_object(body));
  }

  /// `POST /v1/me/logout`: revokes the session server-side and clears the
  /// cached token. The cache is cleared even if the call fails.
  Future<void> logout() async {
    try {
      if (_tokenFuture != null) await _send('POST', '/v1/me/logout', refreshOn401: false);
    } on ConsentApiException catch (e) {
      if (e.status != 401) rethrow; // already expired or revoked: logged out
    } finally {
      _tokenFuture = null;
    }
  }

  /// Drops the cached token so the next call asks [SessionProvider] again.
  void clearToken() => _tokenFuture = null;

  /// Closes the underlying HTTP client if this session created it.
  void close() {
    if (_ownsClient) _http.close();
  }

  // ------------------------------------------------------------------ transport

  Future<String> _token() {
    final existing = _tokenFuture;
    if (existing != null) return existing;
    final f = _fetchToken();
    _tokenFuture = f;
    f.then((_) {}, onError: (Object _) {
      if (identical(_tokenFuture, f)) _tokenFuture = null;
    });
    return f;
  }

  Future<String> _fetchToken() async {
    final token = (await _provider()).trim();
    validateSessionToken(token);
    return token;
  }

  /// Throws [InvalidSessionTokenException] unless [token] looks like a
  /// principal session token.
  static void validateSessionToken(String token) {
    if (token.startsWith('cdm_')) {
      throw const InvalidSessionTokenException(
        'An organisation API key (cdm_…) was supplied. API keys must never be embedded in or sent to a '
        'mobile app. Mint a short-lived principal session token (cps_…) on your backend with '
        'POST /v1/principal-sessions and return that instead.',
      );
    }
    if (!token.startsWith('cps_') || token.length > 128 || token.contains(RegExp(r'\s'))) {
      throw const InvalidSessionTokenException('Expected a principal session token starting with "cps_".');
    }
  }

  Future<Object?> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    String? idempotencyKey,
    bool refreshOn401 = true,
    bool idempotent = false,
  }) async {
    final uri = _baseUrl.replace(
      path: '${_baseUrl.path}$path',
      queryParameters: (query == null || query.isEmpty) ? null : query,
    );
    final retryable = method == 'GET' || idempotencyKey != null || idempotent;
    var refreshed = !refreshOn401;
    var attempt = 0;

    while (true) {
      final tokenFuture = _token();
      final token = await tokenFuture;
      final http.Response res;
      try {
        final req = http.Request(method, uri)
          ..followRedirects = false
          ..headers['Authorization'] = 'Bearer $token'
          ..headers['Accept'] = 'application/json';
        if (idempotencyKey != null) req.headers['Idempotency-Key'] = idempotencyKey;
        if (body != null) {
          req.headers['Content-Type'] = 'application/json';
          req.body = jsonEncode(body);
        }
        res = await http.Response.fromStream(await _http.send(req).timeout(timeout)).timeout(timeout);
      } on Object catch (e) {
        if (!_isTransient(e)) rethrow;
        if (retryable && attempt < maxRetries) {
          await Future<void>.delayed(_backoff(attempt++, null));
          continue;
        }
        throw ConsentNetworkException(e);
      }

      final status = res.statusCode;
      if (status == 401 && !refreshed) {
        refreshed = true;
        if (identical(_tokenFuture, tokenFuture)) _tokenFuture = null;
        continue;
      }
      if ((status >= 500 || status == 429) && retryable && attempt < maxRetries) {
        await Future<void>.delayed(_backoff(attempt++, _retryAfter(res)));
        continue;
      }
      if (status < 200 || status >= 300) {
        throw ConsentApiException.fromBody(status, res.body);
      }
      if (status == 204 || res.bodyBytes.isEmpty) return null;
      return jsonDecode(utf8.decode(res.bodyBytes));
    }
  }

  static bool _isTransient(Object e) =>
      e is SocketException || e is TimeoutException || e is HandshakeException || e is http.ClientException;

  static Duration? _retryAfter(http.Response res) {
    final v = int.tryParse(res.headers['retry-after'] ?? '');
    return v == null || v < 0 ? null : Duration(seconds: v);
  }

  static Map<String, Object?> _object(Object? body) => (body! as Map).cast<String, Object?>();

  static Iterable<Map<String, Object?>> _list(Object? body) =>
      (body! as List).map((e) => (e as Map).cast<String, Object?>());
}
