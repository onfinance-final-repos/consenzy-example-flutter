// The session server contract (POST /session, POST /consent-check, GET /demo-customers), with a fake HTTP client.

import 'dart:convert';

import 'package:consenzy_example/session/backend.dart';
import 'package:consenzy_example/session/session_server_backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final calls = <http.Request>[];

  SessionServerBackend backend() => SessionServerBackend(
        'http://10.0.2.2:8787/',
        client: MockClient((req) async {
          calls.add(req);
          final json = switch (req.url.path) {
            '/demo-customers' => [
                {'external_ref': 'CUST-DEMO-0001', 'label': 'Asha (adult customer)', 'acts_through_guardian': false},
              ],
            '/session' => {
                'token': 'cps_demo_0000',
                'session_id': 's',
                'principal_id': 'p',
                'expires_at': '2026-10-27T10:15:00.000Z',
                'acting_as': (jsonDecode(req.body) as Map)['acting_as'],
                'capabilities': ['consents:write', 'requests:read', 'requests:write'],
                'base_url': 'http://10.0.2.2:8787',
                'mode': 'demo',
              },
            '/consent-check' => {
                'allowed': true,
                'basis': 'consent',
                'consent_id': 'c',
                'ledger_event_id': 7,
                'ledger_hash': 'ab' * 32,
                'expires_at': null,
              },
            _ => {'detail': 'not found'},
          };
          final status = req.url.path == '/consent-check' && (jsonDecode(req.body) as Map)['purpose_code'] == ''
              ? 422
              : (json is Map && json['detail'] != null ? 404 : 200);
          return http.Response(jsonEncode(status == 422 ? {'detail': 'purpose_code is required'} : json), status);
        }),
      );

  setUp(calls.clear);

  test('demo customers', () async {
    final customers = await backend().demoCustomers();
    expect(customers.single.externalRef, 'CUST-DEMO-0001');
    expect(calls.single.method, 'GET');
  });

  test('POST /session sends external_ref and acting_as and returns the base URL for the SDK', () async {
    final grant = await backend().mintSession(externalRef: 'CUST-DEMO-CHILD-7', actingAs: 'guardian');
    expect(jsonDecode(calls.single.body), {'external_ref': 'CUST-DEMO-CHILD-7', 'acting_as': 'guardian'});
    expect(calls.single.url.toString(), 'http://10.0.2.2:8787/session');
    expect(grant.token, startsWith('cps_'));
    expect(grant.baseUrl, 'http://10.0.2.2:8787');
    expect(grant.actingAs, 'guardian');
  });

  test('POST /consent-check returns consent_id and ledger_hash; errors surface as BackendException', () async {
    final r = await backend().checkConsent(externalRef: 'CUST-DEMO-0001', purposeCode: 'marketing');
    expect(r.allowed, isTrue);
    expect(r.ledgerEventId, '7');
    expect(r.ledgerHash, hasLength(64));
    await expectLater(
      backend().checkConsent(externalRef: 'CUST-DEMO-0001', purposeCode: ''),
      throwsA(isA<BackendException>().having((e) => e.status, 'status', 422)),
    );
  });
}
