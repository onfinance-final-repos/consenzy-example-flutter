// The five journeys, run through the REAL SDK (ConsentSession) against the in-app demo transport.

import 'package:consenzy_example/screens/guardian_consent_screen.dart';
import 'package:consenzy_example/screens/rights_requests_screen.dart';
import 'package:consenzy_example/session/app_session.dart';
import 'package:consenzy_example/session/backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onfinance_consenzy/onfinance_consenzy.dart';

import 'helpers.dart';

void main() {
  late DateTime now;
  late ExampleBackend backend;

  setUp(() {
    now = DateTime.utc(2026, 10, 27, 10);
    backend = newDemoBackend(clock: () => now);
  });

  Future<AppSession> signIn(String ref, {String actingAs = ActingAs.dataPrincipal}) =>
      AppSession.start(backend, externalRef: ref, actingAs: actingAs);

  test('sign-in mints a cps_ principal session with every capability', () async {
    final s = await signIn(adult);
    expect(s.grant.token, startsWith('cps_'));
    final me = await s.session.me();
    expect(me.externalRef, adult);
    expect(me.actingAs, ActingAs.dataPrincipal);
    expect(me.canGiveConsent && me.canFileRequests && me.canReadRequests, isTrue);
  });

  test('journey 1: notice in en and hi, and English fallback for a language without a notice', () async {
    final s = await signIn(adult);
    final en = await s.session.currentNotice(language: 'en');
    expect(en.language, 'en');
    expect(en.title, 'How Demo Bank uses your personal data');
    expect(en.purposes.map((p) => p.code), ['marketing', 'analytics', 'credit_offers']);
    expect(en.purposes.first.dataCategories, ['name', 'email', 'phone']);
    expect(en.purposes.first.retentionDays, 365);

    final hi = await s.session.currentNotice(language: 'hi');
    expect(hi.language, 'hi');
    expect(hi.purposes.first.name, 'मार्केटिंग संदेश');

    final ta = await s.session.currentNotice(language: 'ta');
    expect(ta.language, 'en', reason: 'no Tamil notice is published, so the API falls back to English');
    expect(ta.title, en.title);
  });

  test('journey 1 + 3: grant, list, re-grant supersedes, withdraw with a reason', () async {
    final s = await signIn(adult);
    final notice = await s.session.currentNotice();
    final marketing = notice.purposes.firstWhere((p) => p.code == 'marketing');

    final granted = await s.session.giveConsent(notice.id, [marketing.id]);
    expect(granted.single.purposeCode, 'marketing');
    expect(granted.single.channel, 'mobile_app');
    expect(granted.single.isActive, isTrue);

    final again = await s.session.giveConsent(notice.id, [marketing.id]);
    final all = await s.session.listConsents();
    expect(all.firstWhere((c) => c.id == granted.single.id).status, 'superseded');

    var active = await s.session.listConsents(activeOnly: true);
    expect(active.map((c) => c.id), [again.single.id]);

    final withdrawn = await s.session.withdrawConsent(again.single.id, reason: 'No longer interested');
    expect(withdrawn.status, 'withdrawn');
    expect(withdrawn.withdrawalReason, 'No longer interested');
    active = await s.session.listConsents(activeOnly: true);
    expect(active, isEmpty);

    await expectLater(
      s.session.withdrawConsent(again.single.id),
      throwsA(isA<ConsentApiException>().having((e) => e.status, 'status', 409)),
    );
  });

  test('giveConsent replays the first response for the same Idempotency-Key', () async {
    final s = await signIn(adult);
    final notice = await s.session.currentNotice();
    final ids = [notice.purposes.first.id];
    final first = await s.session.giveConsent(notice.id, ids, idempotencyKey: 'demo-key-1');
    final replay = await s.session.giveConsent(notice.id, ids, idempotencyKey: 'demo-key-1');
    expect(replay.single.id, first.single.id);
    expect((await s.session.listConsents()).length, 1);
  });

  test('journey 2: consent check is denied until marketing is granted, then returns consent_id and ledger_hash',
      () async {
    final s = await signIn(adult);
    expect((await s.checkConsent('marketing')).allowed, isFalse);

    final notice = await s.session.currentNotice();
    final granted =
        await s.session.giveConsent(notice.id, [notice.purposes.firstWhere((p) => p.code == 'marketing').id]);
    final check = await s.checkConsent('marketing');
    expect(check.allowed, isTrue);
    expect(check.basis, 'consent');
    expect(check.consentId, granted.single.id);
    expect(check.ledgerHash, hasLength(64));

    await s.session.withdrawConsent(granted.single.id);
    expect((await s.checkConsent('marketing')).allowed, isFalse);
  });

  test('journey 4: file access, correction, erasure and grievance, then track them', () async {
    final s = await signIn(adult);
    final seeded = await s.session.listDataRequests();
    expect(seeded.single.channel, 'whatsapp');
    expect(seeded.single.status, 'in_progress');
    expect(seeded.single.requestType, 'erasure');

    for (final kind in RightsRequestKind.values) {
      final r = await s.session.fileDataRequest(buildRightsRequest(
        kind,
        note: 'Summary please',
        fieldName: 'address_line1',
        fieldValue: '12 MG Road',
        reason: 'Closing my account',
        description: 'My erasure request is late',
        relatedRequestId: seeded.single.id,
      ));
      expect(r.status, 'received');
      expect(r.channel, 'app');
      expect(r.dueAt.difference(r.receivedAt).inDays, 90);
    }
    final list = await s.session.listDataRequests();
    expect(list.map((r) => r.requestType).toSet(), {'access', 'correction', 'erasure', 'grievance'});
    expect(list, hasLength(5));

    // Status moves on with time: in_progress after 20 s, completed after 60 s.
    now = now.add(const Duration(seconds: 25));
    expect((await s.session.listDataRequests()).where((r) => r.channel == 'app').map((r) => r.status).toSet(),
        {'in_progress'});
    now = now.add(const Duration(seconds: 60));
    final done = (await s.session.listDataRequests()).where((r) => r.channel == 'app');
    expect(done.map((r) => r.status).toSet(), {'completed'});
    expect(done.first.closedAt, isNotNull);
  });

  test('journey 4: invalid details are rejected on the device before any request', () async {
    final s = await signIn(adult);
    await expectLater(
      s.session.fileDataRequest(buildRightsRequest(RightsRequestKind.correction, fieldName: 'Address Line')),
      throwsArgumentError,
    );
    await expectLater(s.session.fileDataRequest(buildRightsRequest(RightsRequestKind.grievance)), throwsArgumentError);
    expect((await s.session.listDataRequests()), hasLength(1));
  });

  test('journey 5: the child session is refused (guardian required), the guardian session records consent', () async {
    final refusal = await tryConsentAsChild(backend, ['credit_offers']);
    expect(refusal, isNotNull);
    expect(refusal!.status, 422);
    expect(refusal.isGuardianRequired, isTrue);
    expect(refusal.message, contains('acting_as=guardian (s.9)'));

    final (guardian, granted) = await consentAsGuardian(backend, ['credit_offers']);
    expect((await guardian.session.me()).isActingAsGuardian, isTrue);
    expect(granted.single.purposeCode, 'credit_offers');
    expect((await backend.checkConsent(externalRef: minor, purposeCode: 'credit_offers')).allowed, isTrue);

    final nomination = await fileNomination(
      guardian,
      const NominationRequest(nomineeName: 'Meera Rao', relationship: 'aunt', nomineePhone: '+919800000007'),
    );
    expect(nomination.requestType, 'nomination');
    expect(nomination.details['nominee_name'], 'Meera Rao');
  });

  test('a guardian session cannot be minted for an adult', () async {
    await expectLater(
      signIn(adult, actingAs: ActingAs.guardian),
      throwsA(isA<BackendException>().having((e) => e.status, 'status', 422)),
    );
  });

  test('logout revokes the session; the next call mints a fresh one through the session provider', () async {
    final s = await signIn(adult);
    await s.session.me();
    await s.session.logout();
    // The SDK dropped its cached token, so it asks the provider (our backend) for a new session.
    expect((await s.session.me()).externalRef, adult);
  });
}
