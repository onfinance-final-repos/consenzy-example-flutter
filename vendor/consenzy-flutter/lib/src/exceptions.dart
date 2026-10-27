// Copyright 2026 OnFinance. SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

/// Base type for every error the SDK throws.
sealed class ConsentException implements Exception {
  const ConsentException();
}

/// The API answered with a non-2xx status.
///
/// [detail] is the decoded `detail` member of the JSON error body: usually a
/// `String`, or a `List` of validation errors for HTTP 422. When the body was
/// not JSON it holds the raw text (possibly empty).
final class ConsentApiException extends ConsentException {
  const ConsentApiException(this.status, this.detail);

  /// Builds an exception from a raw response body.
  factory ConsentApiException.fromBody(int status, String body) {
    Object? detail = body;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, Object?> && decoded.containsKey('detail')) {
        detail = decoded['detail'];
      }
    } on FormatException {
      // Keep the raw body (proxies and load balancers may return HTML/text).
    }
    return ConsentApiException(status, detail);
  }

  final int status;
  final Object? detail;

  /// A single human-readable line, also for FastAPI's list-shaped 422 details.
  String get message {
    final d = detail;
    if (d is String) return d;
    if (d is List) {
      return d.map((e) {
        if (e is Map) {
          final loc = e['loc'];
          final where = loc is List ? loc.where((p) => p != 'body').join('.') : '';
          return where.isEmpty ? '${e['msg']}' : '$where: ${e['msg']}';
        }
        return '$e';
      }).join('; ');
    }
    return d == null ? 'HTTP $status' : '$d';
  }

  bool get isUnauthorized => status == 401;
  bool get isNotFound => status == 404;
  bool get isConflict => status == 409;

  /// HTTP 403, e.g. the session lacks the capability for this call.
  bool get isForbidden => status == 403;

  /// A 403 because the principal session was minted without the capability
  /// the call needs (`consents:write`, `requests:write` or `requests:read`).
  bool get isMissingCapability => status == 403 && message.startsWith('session lacks capability');

  /// A 422 because consent for a child or a person with disability must be
  /// given by a verified parent or lawful guardian (DPDP s.9): the session was
  /// not minted with `acting_as=guardian`, or the guardian is not yet verified.
  bool get isGuardianRequired {
    if (status != 422 || detail is! String) return false;
    final m = message.toLowerCase();
    return m.contains('guardian') && !m.contains('does not act through a guardian');
  }

  @override
  String toString() => 'ConsentApiException($status): $message';
}

/// The request never produced an HTTP response (DNS, TLS, socket, timeout),
/// after any retries the SDK was allowed to make.
final class ConsentNetworkException extends ConsentException {
  const ConsentNetworkException(this.cause);

  final Object cause;

  @override
  String toString() => 'ConsentNetworkException: $cause';
}

/// The session provider returned something that is not a principal session
/// token. Organisation API keys (`cdm_…`) are always rejected: they must never
/// ship inside a mobile app.
final class InvalidSessionTokenException extends ConsentException {
  const InvalidSessionTokenException(this.message);

  final String message;

  @override
  String toString() => 'InvalidSessionTokenException: $message';
}
