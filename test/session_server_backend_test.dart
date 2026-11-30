// The session server contract (POST /session, POST /consent-check, GET /demo-customers, GET /organization), with a
// fake HTTP client.

import 'dart:convert';

import 'package:consenzy_example/session/backend.dart';
import 'package:consenzy_example/session/session_server_backend.dart';
import 'package:consenzy_example/theme/brand.dart';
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
            '/organization' => {'slug': 'demo', 'name': 'Demo Bank', 're_type': 'Bank'},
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

  test('GET /organization returns the name and re_type for branding', () async {
    final org = await backend().organization();
    expect(calls.single.method, 'GET');
    expect(calls.single.url.toString(), 'http://10.0.2.2:8787/organization');
    expect(org.slug, 'demo');
    expect(org.name, 'Demo Bank');
    expect(org.reType, ReType.bank);
  });

  test('GET /organization keeps the /o/<slug> path prefix, like /demo-customers', () async {
    final requested = <Uri>[];
    final b = SessionServerBackend(
      'https://sessions.example.invalid/o/onfi-demo-nbfc/',
      client: MockClient((req) async {
        requested.add(req.url);
        return http.Response(
          jsonEncode(req.url.path.endsWith('/organization')
              ? {'slug': 'onfi-demo-nbfc', 'name': 'OnFi Demo Finance', 're_type': 'NBFC'}
              : [{'external_ref': 'CUST-DEMO-0001', 'label': 'Asha (adult customer)'}]),
          200,
        );
      }),
    );
    final org = await b.organization();
    await b.demoCustomers();
    expect(requested.map((u) => u.toString()), [
      'https://sessions.example.invalid/o/onfi-demo-nbfc/organization',
      'https://sessions.example.invalid/o/onfi-demo-nbfc/demo-customers',
    ]);
    expect(org.name, 'OnFi Demo Finance');
    expect(org.reType, ReType.nbfc);
  });

  test('GET /organization: null or unknown re_type reads as Bank; any failure falls back to Demo Bank', () async {
    SessionServerBackend answering(int status, Object? body) => SessionServerBackend(
          'http://10.0.2.2:8787',
          client: MockClient((_) async => http.Response(jsonEncode(body), status)),
        );

    final noType = await answering(200, {'slug': 's', 'name': 'OnFi Demo Wealth', 're_type': null}).organization();
    expect((noType.name, noType.reType), ('OnFi Demo Wealth', ReType.bank));
    final unknown = await answering(200, {'slug': 's', 'name': 'X', 're_type': 'Broker'}).organization();
    expect(unknown.reType, ReType.bank);

    for (final failing in [
      answering(404, {'detail': 'unknown organisation'}),
      answering(500, null),
      answering(200, ['not', 'an', 'object']),
      SessionServerBackend('http://10.0.2.2:8787', client: MockClient((_) async => throw http.ClientException('down'))),
    ]) {
      final org = await failing.organization();
      expect((org.name, org.reType), ('Demo Bank', ReType.bank));
    }
  });

  test('POST /signup keeps the /o/<slug> prefix, sends the typed digits, omits a blank email', () async {
    final requests = <http.Request>[];
    final b = SessionServerBackend(
      'https://sessions.example.invalid/o/onfi-demo-bank',
      client: MockClient((req) async {
        requests.add(req);
        final body = jsonDecode(req.body) as Map;
        return http.Response(
          jsonEncode({
            'external_ref': 'CUST-7KQ2MZ9P',
            'label': '${body['full_name']} (new customer)',
            'acts_through_guardian': false,
          }),
          201,
        );
      }),
    );

    final customer = await b.signUp(fullName: 'Ravi Kumar', phone: '9876543210', preferredLanguage: 'hi');
    expect(requests.single.method, 'POST');
    expect(requests.single.url.toString(), 'https://sessions.example.invalid/o/onfi-demo-bank/signup');
    expect(requests.single.headers['content-type'], startsWith('application/json'));
    expect(jsonDecode(requests.single.body), {
      'full_name': 'Ravi Kumar',
      'phone': '9876543210',
      'preferred_language': 'hi',
    });
    expect(customer.externalRef, 'CUST-7KQ2MZ9P');
    expect(customer.label, 'Ravi Kumar (new customer)');
    expect(customer.actsThroughGuardian, isFalse);

    await b.signUp(fullName: 'Ravi Kumar', phone: '9876543210', email: ' ravi@example.com ', preferredLanguage: 'en');
    expect(jsonDecode(requests.last.body), {
      'full_name': 'Ravi Kumar',
      'phone': '9876543210',
      'email': 'ravi@example.com',
      'preferred_language': 'en',
    });
    expect(b.supportsSignUp, isTrue);
  });

  test('POST /signup refusals (422 / 429 / 502) surface the server detail as the message', () async {
    for (final (status, detail) in [
      (422, 'Enter a 10-digit Indian mobile number.'),
      (429, 'too many new accounts on this server; restart it or raise MAX_SIGNUPS'),
      (502, "this server's key cannot create customers (it needs config:write)"),
    ]) {
      final b = SessionServerBackend(
        'http://10.0.2.2:8787',
        client: MockClient((_) async => http.Response(jsonEncode({'detail': detail}), status)),
      );
      await expectLater(
        b.signUp(fullName: 'Ravi Kumar', phone: '9876543210'),
        throwsA(isA<BackendException>()
            .having((e) => e.status, 'status', status)
            .having((e) => e.message, 'message', detail)),
      );
    }
  });
}
