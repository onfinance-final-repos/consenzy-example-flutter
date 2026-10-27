// Widget tests: the screens driving the real SDK against the in-app demo.

import 'package:consenzy_example/app.dart';
import 'package:consenzy_example/screens/guardian_consent_screen.dart';
import 'package:consenzy_example/screens/rights_requests_screen.dart';
import 'package:consenzy_example/session/app_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(1200, 3200)
      ..devicePixelRatio = 1.0;
  });

  tearDown(() => TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.views.first
    ..resetPhysicalSize()
    ..resetDevicePixelRatio());

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('sign in, collect consent (en/hi/fallback), check consent, withdraw, sign out', (tester) async {
    await tester.pumpWidget(ConsenzyExampleApp(demoBackend: newDemoBackend()));
    await tester.pumpAndSettle();
    expect(find.text('Asha (adult customer)'), findsOneWidget);

    await tap(tester, find.byKey(const Key('sign-in-$adult')));
    expect(find.text('Demo Bank'), findsOneWidget);
    expect(find.textContaining('acting as data_principal'), findsOneWidget);

    // Journey 1: notice and language switch.
    await tap(tester, find.text('1. Consent collection'));
    expect(find.text('How Demo Bank uses your personal data'), findsOneWidget);
    expect(find.text('Kept for 365 days'), findsOneWidget);
    await tap(tester, find.byKey(const Key('lang-hi')));
    expect(find.text('मार्केटिंग संदेश'), findsOneWidget);
    expect(find.byKey(const Key('notice-fallback')), findsNothing);
    await tap(tester, find.byKey(const Key('lang-ta')));
    expect(find.byKey(const Key('notice-fallback')), findsOneWidget);
    expect(find.text('How Demo Bank uses your personal data'), findsOneWidget);

    // Nothing is pre-selected; record marketing only.
    expect(tester.widget<FilledButton>(find.byKey(const Key('record-consent'))).onPressed, isNull);
    await tap(tester, find.byKey(const Key('purpose-marketing')));
    await tap(tester, find.byKey(const Key('record-consent')));
    expect(find.byKey(const Key('granted-marketing')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Journey 2: consent check before sending offers.
    await tap(tester, find.text('2. Check consent before use'));
    await tap(tester, find.byKey(const Key('send-offers')));
    expect(find.byKey(const Key('offer-sent')), findsOneWidget);
    expect(find.text('ledger_hash'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Journey 3: withdraw with a reason.
    await tap(tester, find.text('3. Preferences centre'));
    expect(find.byKey(const Key('active-marketing')), findsOneWidget);
    await tap(tester, find.byKey(const Key('withdraw-marketing')));
    await tester.enterText(find.byKey(const Key('withdraw-reason')), 'Too many messages');
    await tap(tester, find.byKey(const Key('confirm-withdraw')));
    expect(find.byKey(const Key('no-active-consents')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Journey 2 again: now blocked.
    await tap(tester, find.text('2. Check consent before use'));
    await tap(tester, find.byKey(const Key('send-offers')));
    expect(find.byKey(const Key('offer-blocked')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, find.byKey(const Key('sign-out')));
    expect(find.text('Demo Bank: sign in'), findsOneWidget);
  });

  testWidgets('journey 1: the SDK consent sheet records consent', (tester) async {
    await tester.pumpWidget(ConsenzyExampleApp(demoBackend: newDemoBackend()));
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const Key('sign-in-$adult')));
    await tap(tester, find.text('1. Consent collection'));
    await tap(tester, find.text('SDK sheet'));
    await tap(tester, find.byKey(const Key('open-consent-sheet')));
    expect(find.text('Accept selected'), findsOneWidget);
    expect(find.text('Reject all'), findsOneWidget);
    await tap(tester, find.text('Reject all'));
    expect(find.text('Rejected: nothing was recorded'), findsOneWidget);
  });

  testWidgets('journey 4: file a request and see it tracked with the WhatsApp request', (tester) async {
    final backend = newDemoBackend();
    late AppSession session;
    await tester.runAsync(() async => session = await AppSession.start(backend, externalRef: adult));
    await tester.pumpWidget(MaterialApp(home: RightsRequestsScreen(appSession: session)));
    await tester.pumpAndSettle();
    expect(find.text('Received via WhatsApp (ref wamid.DEMO-0001)'), findsOneWidget);

    await tap(tester, find.byKey(const Key('kind-erasure')));
    await tap(tester, find.byKey(const Key('file-request')));
    expect(find.byKey(const Key('filed')), findsOneWidget);
    expect(find.text('Received via this app'), findsOneWidget);

    await tap(tester, find.byKey(const Key('kind-correction')));
    await tester.enterText(find.byKey(const Key('field-name')), 'Bad Name');
    await tap(tester, find.byKey(const Key('file-request')));
    expect(find.textContaining('Not sent (checked on the device)'), findsOneWidget);
  });

  testWidgets('journey 5: refused as the child, recorded by the guardian, nominee filed', (tester) async {
    await tester.pumpWidget(MaterialApp(home: GuardianConsentScreen(backend: newDemoBackend())));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('step3-nominate'))).onPressed, isNull);

    await tap(tester, find.byKey(const Key('step1-child')));
    expect(find.byKey(const Key('guardian-required')), findsOneWidget);
    expect(find.textContaining('HTTP 422'), findsOneWidget);

    await tap(tester, find.byKey(const Key('step2-guardian')));
    expect(find.byKey(const Key('guardian-granted-credit_offers')), findsOneWidget);

    await tap(tester, find.byKey(const Key('step3-nominate')));
    expect(find.byKey(const Key('nomination-filed')), findsOneWidget);
  });
}
