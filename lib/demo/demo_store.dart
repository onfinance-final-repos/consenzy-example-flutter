// DEMO ONLY. Not part of a real integration.
//
// An in-memory stand-in for Consenzy, ported from the example session server's src/mock.js so that the in-app demo
// and the server's demo mode behave the same: capability checks, the s.9 guardian rule, Idempotency-Key replay,
// consent supersede/withdraw, rights requests with validation and time-based status progression, and consent check.
// All data is synthetic (assets/demo-fixtures.json) and lives in memory; restarting the app resets it.

import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:onfinance_consenzy/onfinance_consenzy.dart' show uuidV4;

const demoFixturesAsset = 'assets/demo-fixtures.json';

const allCapabilities = ['consents:write', 'requests:read', 'requests:write'];
const requestTypes = ['access', 'correction', 'completion', 'updating', 'erasure', 'grievance', 'nomination'];
const guardianRequiredDetail =
    'this principal acts through a guardian: the session must be minted with acting_as=guardian (s.9)';
final _uuidRe = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);
final _fieldKeyRe = RegExp(r'^[a-z][a-z0-9_]{0,63}$');

Map<String, Object?> _map(Object? v) => (v! as Map).cast<String, Object?>();
List<Map<String, Object?>> _maps(Object? v) => [for (final e in v! as List) _map(e)];

/// A status code plus JSON body, like an HTTP response.
class DemoResponse {
  const DemoResponse(this.status, [this.body]);

  final int status;
  final Object? body;
}

class DemoSession {
  DemoSession({
    required this.token,
    required this.sessionId,
    required this.principal,
    required this.expiresAt,
    required this.actingAs,
    required this.capabilities,
  });

  final String token;
  final String sessionId;
  final Map<String, Object?> principal;
  final DateTime expiresAt;
  final String actingAs;
  final List<String> capabilities;
  bool revoked = false;

  String get externalRef => principal['external_ref']! as String;
}

class _ConsentRow {
  _ConsentRow(this.data, this.ref, this.ledgerEventId, this.ledgerHash, this.seq);

  final Map<String, Object?> data;
  final String ref;
  final int ledgerEventId;
  final String ledgerHash;
  final int seq;
}

class _RequestRow {
  _RequestRow(this.data, this.ref, this.receivedMs, this.fixedStatus);

  final Map<String, Object?> data;
  final String ref;
  final int receivedMs;
  final String? fixedStatus;
}

class DemoStore {
  DemoStore(this.fixtures, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    for (final seed in _maps(fixtures['seed_data_requests'])) {
      final p = _principalByRef(seed['external_ref']! as String)!;
      final receivedMs = _nowMs() - (seed['received_days_ago']! as int) * 86400000;
      _requests.add(_requestRow(
        p,
        seed['request_type']! as String,
        _map(seed['details']),
        seed['channel']! as String,
        seed['channel_reference'] as String?,
        receivedMs,
        id: seed['id']! as String,
        fixedStatus: seed['status'] as String?,
      ));
    }
  }

  /// Loads assets/demo-fixtures.json.
  static Future<DemoStore> load({AssetBundle? bundle, DateTime Function()? clock}) async {
    final raw = await (bundle ?? rootBundle).loadString(demoFixturesAsset);
    return DemoStore(_map(jsonDecode(raw)), clock: clock);
  }

  final Map<String, Object?> fixtures;
  final DateTime Function() _clock;
  final Map<String, DemoSession> _sessions = {};
  final List<_ConsentRow> _consents = [];
  final List<_RequestRow> _requests = [];
  final Map<String, DemoResponse> _idempotency = {};

  int _nowMs() => _clock().millisecondsSinceEpoch;
  static String _iso(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();

  List<Map<String, Object?>> get principals => _maps(fixtures['principals']);
  Map<String, Object?> get _notice => _map(fixtures['notice']);
  List<Map<String, Object?>> get _purposes => _maps(fixtures['purposes']);

  Map<String, Object?>? _principalByRef(String ref) {
    for (final p in principals) {
      if (p['external_ref'] == ref) return p;
    }
    return null;
  }

  _RequestRow _requestRow(
    Map<String, Object?> p,
    String type,
    Map<String, Object?> details,
    String channel,
    String? channelReference,
    int receivedMs, {
    String? id,
    String? fixedStatus,
  }) {
    final slaDays = fixtures['request_sla_days']! as int;
    return _RequestRow(
      {
        'id': id ?? uuidV4(),
        'principal_id': p['principal_id'],
        'request_type': type,
        'status': fixedStatus ?? 'received',
        'channel': channel,
        'channel_reference': channelReference,
        'details': details,
        'response': null,
        'assigned_to': null,
        'due_at': _iso(receivedMs + slaDays * 86400000),
        'received_at': _iso(receivedMs),
        'closed_at': null,
        'created_at': _iso(receivedMs),
        'updated_at': _iso(receivedMs),
        'api_key_id': null,
      },
      p['external_ref']! as String,
      receivedMs,
      fixedStatus,
    );
  }

  // Demo requests move on by themselves (received -> in_progress -> completed) so status tracking has something to
  // show. Seeded requests keep their fixed status.
  _RequestRow _progressed(_RequestRow row) {
    if (row.fixedStatus != null) return row;
    final age = (_nowMs() - row.receivedMs) / 1000;
    final progression = _map(fixtures['status_progression_seconds']);
    final ip = progression['in_progress']! as int;
    final done = progression['completed']! as int;
    final d = row.data;
    if (age >= done) {
      d['status'] = 'completed';
      d['closed_at'] ??= _iso(row.receivedMs + done * 1000);
      d['response'] ??= {'summary': 'Demo: your ${d['request_type']} request was completed.'};
      d['updated_at'] = d['closed_at'];
    } else if (age >= ip) {
      d['status'] = 'in_progress';
      d['updated_at'] = _iso(row.receivedMs + ip * 1000);
    }
    return row;
  }

  // ---------------------------------------------------------------- org-key calls (your backend's side)

  /// `POST /v1/principal-sessions`.
  DemoResponse mint({
    required String externalRef,
    String actingAs = 'data_principal',
    List<String>? capabilities,
    int ttlSeconds = 900,
  }) {
    final p = _principalByRef(externalRef);
    if (p == null) return const DemoResponse(404, {'detail': 'principal not found'});
    if (actingAs == 'guardian' && p['acts_through_guardian'] != true) {
      return const DemoResponse(422, {'detail': 'principal does not act through a guardian'});
    }
    final caps = capabilities ?? allCapabilities;
    if (caps.any((c) => !allCapabilities.contains(c))) {
      return const DemoResponse(403, {'detail': 'cannot grant capabilities the minting key lacks'});
    }
    final token = 'cps_demo_${uuidV4().replaceAll('-', '')}';
    final expiresAt = DateTime.fromMillisecondsSinceEpoch(_nowMs() + ttlSeconds * 1000, isUtc: true);
    final session = DemoSession(
      token: token,
      sessionId: uuidV4(),
      principal: p,
      expiresAt: expiresAt,
      actingAs: actingAs,
      capabilities: [...caps]..sort(),
    );
    _sessions[token] = session;
    return DemoResponse(201, {
      'token': token,
      'session_id': session.sessionId,
      'principal_id': p['principal_id'],
      'expires_at': expiresAt.toIso8601String(),
      'acting_as': actingAs,
      'capabilities': session.capabilities,
      'application_id': null,
    });
  }

  /// `POST /v1/consents/check`.
  DemoResponse check({required String externalRef, required String purposeCode}) {
    final p = _principalByRef(externalRef);
    if (p == null) return const DemoResponse(404, {'detail': 'principal not found'});
    for (final c in _consents) {
      if (c.ref == externalRef && c.data['purpose_code'] == purposeCode && c.data['status'] == 'active') {
        return DemoResponse(200, {
          'allowed': true,
          'basis': 'consent',
          'consent_id': c.data['id'],
          'expires_at': c.data['expires_at'],
          'ledger_event_id': c.ledgerEventId,
          'ledger_hash': c.ledgerHash,
        });
      }
    }
    return const DemoResponse(200, {
      'allowed': false,
      'basis': null,
      'consent_id': null,
      'expires_at': null,
      'ledger_event_id': null,
      'ledger_hash': null,
    });
  }

  // ---------------------------------------------------------------- principal API (/v1/me/*)

  DemoSession? session(String token) {
    final s = _sessions[token];
    if (s == null || s.revoked || !s.expiresAt.isAfter(_clock().toUtc())) return null;
    return s;
  }

  void logout(String token) => _sessions[token]?.revoked = true;

  Map<String, Object?> me(DemoSession s) => {
        'principal_id': s.principal['principal_id'],
        'external_ref': s.principal['external_ref'],
        'preferred_language': s.principal['preferred_language'],
        'acts_through_guardian': s.principal['acts_through_guardian'],
        'guardian_verified': s.principal['guardian_verified'],
        'acting_as': s.actingAs,
        'capabilities': s.capabilities,
      };

  /// The notice in [language], falling back to English when there is no translation.
  Map<String, Object?> notice(String language) {
    final translations = _map(_notice['translations']);
    final lang = translations.containsKey(language) ? language : 'en';
    final tr = _map(translations[lang]);
    final trPurposes = _map(tr['purposes']);
    return {
      'id': _notice['id'],
      'version': _notice['version'],
      'language': lang,
      'title': tr['title'],
      'body': tr['body'],
      'purposes': [
        for (final pp in _purposes)
          {
            'id': pp['id'],
            'code': pp['code'],
            'name': _map(trPurposes[pp['code']])['name'],
            'description': _map(trPurposes[pp['code']])['description'],
            'data_categories': pp['data_categories'],
            'retention_days': pp['retention_days'],
          }
      ],
    };
  }

  List<Map<String, Object?>> listConsents(DemoSession s, {bool activeOnly = false}) {
    final rows =
        _consents.where((c) => c.ref == s.externalRef && (!activeOnly || c.data['status'] == 'active')).toList()
          ..sort((a, b) {
            final byDate = (b.data['created_at']! as String).compareTo(a.data['created_at']! as String);
            return byDate != 0 ? byDate : a.seq.compareTo(b.seq);
          });
    return [for (final r in rows) Map.of(r.data)];
  }

  DemoResponse grant(DemoSession s, Map<String, Object?>? body) {
    if (!s.capabilities.contains('consents:write')) {
      return const DemoResponse(403, {'detail': 'session lacks the consents:write capability'});
    }
    if (s.principal['acts_through_guardian'] == true && s.actingAs != 'guardian') {
      return const DemoResponse(422, {'detail': guardianRequiredDetail});
    }
    if (body?['notice_id'] != _notice['id']) return const DemoResponse(404, {'detail': 'notice not found'});
    final ids = body!['purpose_ids'];
    if (ids is! List || ids.isEmpty) {
      return const DemoResponse(422, {
        'detail': [
          {
            'loc': ['body', 'purpose_ids'],
            'msg': 'List should have at least 1 item',
            'type': 'too_short'
          }
        ]
      });
    }
    final purposes = <Map<String, Object?>>[];
    for (final id in ids) {
      final match = _purposes.where((pp) => pp['id'] == id);
      if (match.isEmpty) return const DemoResponse(422, {'detail': 'purpose not in notice'});
      purposes.add(match.first);
    }
    final t = _nowMs();
    final out = <Map<String, Object?>>[];
    for (final pp in purposes) {
      for (final old in _consents) {
        if (old.ref == s.externalRef && old.data['purpose_code'] == pp['code'] && old.data['status'] == 'active') {
          old.data['status'] = 'superseded';
          old.data['updated_at'] = _iso(t);
        }
      }
      final id = uuidV4();
      final row = _ConsentRow(
        {
          'id': id,
          'principal_id': s.principal['principal_id'],
          'purpose_id': pp['id'],
          'purpose_code': pp['code'],
          'notice_id': _notice['id'],
          'status': 'active',
          'channel': body['channel'] ?? 'mobile_app',
          'consent_manager_ref': null,
          'application_id': null,
          'given_at': _iso(t),
          'expires_at': body['expires_at'],
          'withdrawn_at': null,
          'withdrawal_reason': null,
          'created_at': _iso(t),
          'updated_at': _iso(t),
        },
        s.externalRef,
        _consents.length + 1,
        // Demo stand-in for the ledger's SHA-256 hash chain: 64 random hex characters.
        (uuidV4() + uuidV4()).replaceAll('-', ''),
        _consents.length,
      );
      _consents.add(row);
      out.add(Map.of(row.data));
    }
    return DemoResponse(201, out);
  }

  DemoResponse withdraw(DemoSession s, String consentId, String? reason) {
    if (!s.capabilities.contains('consents:write')) {
      return const DemoResponse(403, {'detail': 'session lacks the consents:write capability'});
    }
    final matches = _consents.where((r) => r.data['id'] == consentId && r.ref == s.externalRef);
    if (matches.isEmpty) return const DemoResponse(404, {'detail': 'consent not found'});
    final c = matches.first;
    if (c.data['status'] != 'active') return const DemoResponse(409, {'detail': 'consent is not active'});
    final t = _iso(_nowMs());
    c.data
      ..['status'] = 'withdrawn'
      ..['withdrawn_at'] = t
      ..['withdrawal_reason'] = reason
      ..['updated_at'] = t;
    return DemoResponse(200, Map.of(c.data));
  }

  DemoResponse listRequests(DemoSession s) {
    if (!s.capabilities.contains('requests:read')) {
      return const DemoResponse(403, {'detail': 'session lacks the requests:read capability'});
    }
    final rows = _requests.where((r) => r.ref == s.externalRef).map(_progressed).toList()
      ..sort((a, b) => (b.data['received_at']! as String).compareTo(a.data['received_at']! as String));
    return DemoResponse(200, [for (final r in rows) Map.of(r.data)]);
  }

  DemoResponse fileRequest(DemoSession s, Map<String, Object?>? body) {
    if (!s.capabilities.contains('requests:write')) {
      return const DemoResponse(403, {'detail': 'session lacks the requests:write capability'});
    }
    final type = body?['request_type'];
    if (type is! String || !requestTypes.contains(type)) {
      return DemoResponse(422, {
        'detail': [
          {
            'loc': ['body', 'request_type'],
            'msg': 'Input should be ${requestTypes.join(', ')}',
            'type': 'literal_error'
          }
        ]
      });
    }
    final details = body!['details'] == null ? <String, Object?>{} : _map(body['details']);
    final problem = _validateDetails(type, details);
    if (problem != null) {
      return DemoResponse(422, {
        'detail': [
          {
            'loc': ['body', 'details', problem.$1],
            'msg': problem.$2,
            'type': 'value_error'
          }
        ]
      });
    }
    final row = _requestRow(s.principal, type, details, (body['channel'] as String?) ?? 'app', null, _nowMs());
    _requests.add(row);
    return DemoResponse(201, Map.of(row.data));
  }

  /// Replays the first successful response for the same principal, endpoint and Idempotency-Key.
  DemoResponse idempotent(DemoSession s, String endpoint, String? key, DemoResponse Function() run) {
    if (key == null || key.isEmpty) return run();
    final k = '${s.principal['principal_id']}:$endpoint:$key';
    final hit = _idempotency[k];
    if (hit != null) return hit;
    final res = run();
    if (res.status < 300) _idempotency[k] = res;
    return res;
  }
}

/// Mirrors the server's per-type checks. Returns (field, message) for the first problem, or null.
(String, String)? _validateDetails(String type, Map<String, Object?> d) {
  bool short(Object? v) => v == null || (v is String && v.length <= 500);
  switch (type) {
    case 'access':
      return short(d['note']) ? null : ('note', 'String should have at most 500 characters');
    case 'correction' || 'completion' || 'updating':
      final f = d['fields'];
      if (f is! Map || f.isEmpty) return ('fields', 'Dictionary should have at least 1 item');
      for (final k in f.keys) {
        if (k is! String || !_fieldKeyRe.hasMatch(k)) return ('fields', 'invalid field name: $k');
      }
      return null;
    case 'erasure':
      return short(d['reason']) ? null : ('reason', 'String should have at most 500 characters');
    case 'grievance':
      final desc = d['description'];
      if (desc is! String || desc.trim().isEmpty) return ('description', 'Field required');
      final rel = d['related_request_id'];
      if (rel != null && (rel is! String || !_uuidRe.hasMatch(rel))) {
        return ('related_request_id', 'Input should be a valid UUID');
      }
      return null;
    case 'nomination':
      if (d['nominee_name'] == null || d['nominee_name'] == '') return ('nominee_name', 'Field required');
      if (d['relationship'] == null || d['relationship'] == '') return ('relationship', 'Field required');
      if ((d['nominee_email'] ?? '') == '' && (d['nominee_phone'] ?? '') == '') {
        return ('nominee_email', 'nominee_email or nominee_phone is required');
      }
      return null;
    default:
      return null;
  }
}
