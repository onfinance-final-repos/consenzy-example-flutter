// Widget tests: the bank-grade screens driving the real SDK against the in-app demo (lib/demo/).

import 'package:consenzy_example/app.dart';
import 'package:consenzy_example/demo/demo_backend.dart';
import 'package:consenzy_example/session/backend.dart';
import 'package:consenzy_example/theme/brand.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// The in-app demo, branded as another organisation (the real in-app demo is always Demo Bank).
class _BrandedDemoBackend extends DemoBackend {
  _BrandedDemoBackend(super.store, this.org);

  final Organization org;

  @override
  Future<Organization> organization() async => org;
}

/// The in-app demo with a backend whose consent check always fails.
class _CheckFailsDemoBackend extends DemoBackend {
  _CheckFailsDemoBackend(super.store);

  @override
  Future<ConsentCheckResult> checkConsent({required String externalRef, required String purposeCode}) async =>
      throw const BackendException(0, 'Session server unreachable');
}

/// The in-app demo plus a working "Open an account", standing in for a session server's POST /signup.
class _SignUpDemoBackend extends DemoBackend {
  _SignUpDemoBackend(super.store, {this.refuseWith});

  final BackendException? refuseWith;
  final calls = <Map<String, Object?>>[];

  @override
  bool get supportsSignUp => true;

  @override
  Future<DemoCustomer> signUp({
    required String fullName,
    required String phone,
    String? email,
    String preferredLanguage = 'en',
  }) async {
    calls.add({'full_name': fullName, 'phone': phone, 'email': email, 'preferred_language': preferredLanguage});
    final refusal = refuseWith;
    if (refusal != null) throw refusal;
    final principal = {
      'external_ref': 'CUST-7KQ2MZ9P',
      'principal_id': '0b7c6a52-1f0e-4c1e-9a3d-5d2f7e8a0099',
      'label': '$fullName (new customer)',
      'preferred_language': preferredLanguage,
      'acts_through_guardian': false,
      'guardian_verified': false,
    };
    (store.fixtures['principals']! as List).add(principal); // the demo store can now mint sessions for them
    return DemoCustomer.fromJson(principal);
  }
}

void main() {
  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(400, 2400) // phone width, tall enough to build whole screens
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

  Future<void> start(WidgetTester tester, {DemoBackend? backend}) async {
    await tester.pumpWidget(ConsenzyExampleApp(demoBackend: backend ?? newDemoBackend()));
    await tester.pumpAndSettle();
  }

  Key k(String key) => Key(key);
  bool switchValue(WidgetTester tester, String key) => tester.widget<Switch>(find.byKey(k(key))).value;
  VoidCallback? onPressed(WidgetTester tester, String key) => tester
      .widget<FilledButton>(find.descendant(of: find.byKey(k(key)), matching: find.byType(FilledButton)))
      .onPressed;

  testWidgets('sign-in: Demo Bank branding, the demo customers and the minor pill', (tester) async {
    await start(tester);
    expect(find.byKey(k('org-name')), findsOneWidget);
    expect(find.text('Demo Bank'), findsOneWidget);
    expect(find.text('DB'), findsOneWidget);
    expect(find.text('Banking that respects your data'), findsOneWidget);
    expect(find.text('Log in as'), findsOneWidget);
    expect(find.text('Asha (adult customer)'), findsOneWidget);
    expect(find.text(adult), findsOneWidget);
    expect(find.byKey(k('customer-$adult')), findsOneWidget);
    expect(find.byKey(k('customer-$minor')), findsOneWidget);
    expect(find.text('Minor · guardian consent'), findsOneWidget);
    expect(find.text('Secured by Consenzy · DPDP Act, 2023'), findsOneWidget);
    final theme = Theme.of(tester.element(find.text('Log in as')));
    expect(theme.colorScheme.primary, const Color(0xFF1D4ED8));
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF4F6F9));
  });

  testWidgets('adult: first-run consent → Home, Offers, Privacy (turn off, turn on), a rights request, log out',
      (tester) async {
    await start(tester);
    await tap(tester, find.byKey(k('customer-$adult')));

    // First-run consent: nothing pre-ticked, Allow disabled until a purpose is switched on.
    expect(find.text('Your privacy choices'), findsOneWidget);
    expect(find.text('Demo Bank asks before using your data.'), findsOneWidget);
    expect(find.text('How Demo Bank uses your personal data'), findsOneWidget);
    expect(find.text('Kept for 365 days'), findsOneWidget);
    for (final code in ['marketing', 'analytics', 'credit_offers']) {
      expect(switchValue(tester, 'consent-switch-$code'), isFalse);
    }
    expect(find.text('Allow selected (0)'), findsOneWidget);
    expect(onPressed(tester, 'allow-selected'), isNull);
    expect(find.text('You can change this anytime in Privacy.'), findsOneWidget);

    await tap(tester, find.byKey(k('read-full-notice')));
    expect(find.text('Show less'), findsOneWidget);
    await tap(tester, find.byKey(k('lang-hi')));
    expect(find.text('मार्केटिंग संदेश'), findsOneWidget);
    await tap(tester, find.byKey(k('lang-en')));
    expect(find.text('Marketing messages'), findsOneWidget);

    await tap(tester, find.byKey(k('consent-switch-marketing')));
    expect(find.text('Allow selected (1)'), findsOneWidget);
    await tap(tester, find.byKey(k('allow-selected')));

    // Home: greeting, hero, quick actions, activity; marketing is allowed, so no nudge.
    expect(find.textContaining(', Asha'), findsOneWidget);
    expect(find.text('Savings account ••4821'), findsOneWidget);
    expect(find.text('₹2,45,80,560.50'), findsOneWidget);
    expect(find.text('Available balance'), findsOneWidget);
    expect(find.text('+₹12,50,000.00'), findsOneWidget);
    expect(find.text('−₹486.00'), findsOneWidget);
    expect(find.byKey(k('offers-nudge')), findsNothing);
    await tap(tester, find.byKey(k('toggle-balance')));
    expect(find.text('••••••'), findsOneWidget);
    await tap(tester, find.text('Send money'));
    expect(find.text('Demo only: Send money'), findsOneWidget);

    // Offers: allowed by the backend check, with the ledger hash.
    await tap(tester, find.byKey(k('tab-offers')));
    expect(find.text('Pre-approved personal loan'), findsOneWidget);
    expect(find.text('Cashback credit card'), findsOneWidget);
    expect(find.text('Fixed deposit at 7.4%'), findsOneWidget);
    expect(find.textContaining('Personalised with your consent · ledger '), findsOneWidget);
    await tap(tester, find.text('View offer').first);
    expect(find.text('Demo only: Pre-approved personal loan'), findsOneWidget);

    // Privacy: marketing is on; turn it off with a reason, turn analytics on.
    await tap(tester, find.byKey(k('tab-privacy')));
    expect(find.text('Your data, your choice'), findsOneWidget);
    expect(find.text('Notice v3 · English'), findsOneWidget);
    expect(switchValue(tester, 'privacy-switch-marketing'), isTrue);
    expect(find.textContaining('On since '), findsOneWidget);
    expect(switchValue(tester, 'privacy-switch-analytics'), isFalse);
    await tap(tester, find.byKey(k('privacy-switch-marketing')));
    expect(find.text('Turn off Marketing messages?'), findsOneWidget);
    expect(
      find.text('Demo Bank will stop using your data for this. This is recorded in your consent history.'),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(k('withdraw-reason')), 'Too many messages');
    await tap(tester, find.byKey(k('confirm-turn-off')));
    expect(switchValue(tester, 'privacy-switch-marketing'), isFalse);
    await tap(tester, find.byKey(k('privacy-switch-analytics')));
    expect(switchValue(tester, 'privacy-switch-analytics'), isTrue);

    // The privacy notice sheet.
    await tap(tester, find.byKey(k('read-privacy-notice')));
    expect(find.byKey(k('notice-sheet-title')), findsOneWidget);
    await tap(tester, find.byKey(k('notice-lang-hi')));
    expect(find.text('डेमो बैंक आपके व्यक्तिगत डेटा का उपयोग कैसे करता है'), findsOneWidget);
    await tester.tapAt(const Offset(200, 20)); // dismiss
    await tester.pumpAndSettle();

    // My requests: the seeded WhatsApp erasure, then a new access request filed from the app.
    expect(find.text('Erasure request'), findsOneWidget);
    expect(find.textContaining('via WhatsApp · Reply due '), findsOneWidget);
    expect(find.text('In progress'), findsOneWidget);
    await tap(tester, find.byKey(k('rights-access')));
    expect(find.text('Get a copy of my data'), findsNWidgets(2));
    await tester.enterText(find.byKey(k('access-note')), 'Please send a summary');
    await tap(tester, find.byKey(k('send-request')));
    expect(find.text('Request sent. We reply within 90 days.'), findsOneWidget);
    expect(find.text('Access request'), findsOneWidget);
    expect(find.textContaining('via app · Reply due '), findsOneWidget);
    expect(find.text('Received'), findsOneWidget);

    // Offers again: marketing is off now → locked, then turned on.
    await tap(tester, find.byKey(k('tab-offers')));
    expect(find.text('Personalised offers are off'), findsOneWidget);
    await tap(tester, find.byKey(k('turn-on-offers')));
    expect(find.text('Pre-approved personal loan'), findsOneWidget);

    // Profile → session details → log out.
    await tap(tester, find.byKey(k('tab-profile')));
    expect(find.byKey(k('profile-name')), findsOneWidget);
    expect(find.text('Asha'), findsOneWidget);
    expect(find.byKey(k('guardian-pill')), findsNothing);
    expect(find.text('Demo Bank · demo app · consents are recorded in Consenzy'), findsOneWidget);
    await tap(tester, find.byKey(k('profile-session')));
    expect(find.text('In-app demo'), findsOneWidget);
    expect(find.text('data_principal'), findsOneWidget);
    expect(find.text('consents:write, requests:read, requests:write'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(k('profile-help')));
    expect(find.text('My requests'), findsOneWidget);
    await tap(tester, find.byKey(k('tab-profile')));
    await tap(tester, find.byKey(k('log-out')));
    expect(find.text('Log in as'), findsOneWidget);

    // Consents exist now, so the next sign-in goes straight to the tabs.
    await tap(tester, find.byKey(k('customer-$adult')));
    expect(find.text('Your privacy choices'), findsNothing);
    expect(find.textContaining(', Asha'), findsOneWidget);
  });

  testWidgets('"Not now" records nothing; the Home nudge turns on marketing only', (tester) async {
    await start(tester);
    await tap(tester, find.byKey(k('customer-$adult')));
    await tap(tester, find.byKey(k('not-now')));

    expect(find.byKey(k('offers-nudge')), findsOneWidget);
    expect(find.text('Offers picked for you'), findsOneWidget);
    expect(find.text('Turn on marketing messages to see personalised offers.'), findsOneWidget);
    await tap(tester, find.byKey(k('home-turn-on')));
    expect(find.byKey(k('offers-nudge')), findsNothing);

    await tap(tester, find.byKey(k('tab-privacy')));
    expect(switchValue(tester, 'privacy-switch-marketing'), isTrue);
    expect(switchValue(tester, 'privacy-switch-analytics'), isFalse);
    expect(switchValue(tester, 'privacy-switch-credit_offers'), isFalse);
  });

  testWidgets('rights forms: correction needs both fields, erasure warns, nomination needs a contact', (tester) async {
    await start(tester);
    await tap(tester, find.byKey(k('customer-$adult')));
    await tap(tester, find.byKey(k('not-now')));
    await tap(tester, find.byKey(k('tab-privacy')));
    for (final right in ['access', 'correction', 'erasure', 'grievance', 'nomination']) {
      expect(find.byKey(k('rights-$right')), findsOneWidget);
    }

    await tap(tester, find.byKey(k('rights-correction')));
    await tap(tester, find.byKey(k('send-request')));
    expect(find.text('Required'), findsNWidgets(2));
    await tester.enterText(find.byKey(k('correction-field')), 'Address line 1');
    await tester.enterText(find.byKey(k('correction-value')), '12 MG Road');
    await tap(tester, find.byKey(k('send-request')));
    expect(find.text('Request sent. We reply within 90 days.'), findsOneWidget);
    expect(find.text('Correction request'), findsOneWidget);

    await tap(tester, find.byKey(k('rights-erasure')));
    expect(find.text('Some data must be kept by law, e.g. KYC records.'), findsOneWidget);
    await tap(tester, find.byKey(k('send-request')));
    expect(find.text('Erasure request'), findsNWidgets(2)); // the seeded WhatsApp one and this one

    await tap(tester, find.byKey(k('rights-grievance')));
    await tap(tester, find.byKey(k('send-request')));
    expect(find.text('Required'), findsOneWidget);
    await tester.enterText(find.byKey(k('grievance-description')), 'My erasure request is late');
    await tap(tester, find.byKey(k('send-request')));
    expect(find.text('Grievance'), findsOneWidget);

    await tap(tester, find.byKey(k('rights-nomination')));
    await tester.enterText(find.byKey(k('nominee-name')), 'Meera Rao');
    await tester.enterText(find.byKey(k('nominee-relationship')), 'Sister');
    await tap(tester, find.byKey(k('send-request')));
    expect(find.text('Add an email or a phone number'), findsOneWidget);
    await tester.enterText(find.byKey(k('nominee-phone')), '98000 00007');
    await tap(tester, find.byKey(k('send-request')));
    expect(find.text('Nomination'), findsOneWidget);
    expect(find.text('Request sent. We reply within 90 days.'), findsOneWidget);
  });

  testWidgets('minor: as the child consent is refused (s.9); as the guardian it is recorded for the child',
      (tester) async {
    await start(tester);
    await tap(tester, find.byKey(k('customer-$minor')));
    expect(find.text('Continue as Kabir (child)'), findsOneWidget);
    expect(find.text('Continue as parent or guardian'), findsOneWidget);
    await tap(tester, find.byKey(k('continue-as-child')));

    const s9 = 'A parent or guardian must give consent for Kabir (DPDP Act s.9).';
    expect(find.byKey(k('guardian-required')), findsOneWidget);
    expect(find.text(s9), findsOneWidget);
    expect(find.byKey(k('consent-switch-marketing')), findsNothing);
    expect(find.byKey(k('allow-selected')), findsNothing);
    await tap(tester, find.byKey(k('continue')));

    // The child cannot turn marketing on either: the API refuses with 422 (guardian required).
    expect(find.byKey(k('offers-nudge')), findsOneWidget);
    await tap(tester, find.byKey(k('home-turn-on')));
    expect(find.text(s9), findsOneWidget);
    expect(find.byKey(k('guardian-banner')), findsNothing);

    await tap(tester, find.byKey(k('tab-profile')));
    await tap(tester, find.byKey(k('log-out')));

    await tap(tester, find.byKey(k('customer-$minor')));
    await tap(tester, find.byKey(k('continue-as-guardian')));
    expect(find.text('Privacy choices for Kabir'), findsOneWidget);
    expect(find.text("You are giving consent as Kabir's parent or guardian."), findsOneWidget);
    await tap(tester, find.byKey(k('consent-switch-credit_offers')));
    await tap(tester, find.byKey(k('allow-selected')));

    expect(find.text("Managing Kabir's account as guardian"), findsOneWidget);
    await tap(tester, find.byKey(k('tab-privacy')));
    expect(switchValue(tester, 'privacy-switch-credit_offers'), isTrue);
    await tap(tester, find.byKey(k('tab-profile')));
    expect(find.byKey(k('guardian-pill')), findsOneWidget);
    expect(find.text('Kabir, 12'), findsOneWidget);
  });

  testWidgets('branding follows re_type: an NBFC gets its colours, tagline, logo and loan content', (tester) async {
    await start(
      tester,
      backend: _BrandedDemoBackend(newStore(), const Organization(name: 'OnFi Demo Finance', reType: ReType.nbfc)),
    );
    expect(find.text('OnFi Demo Finance'), findsOneWidget);
    expect(find.text('DF'), findsOneWidget);
    expect(find.text('Loans in minutes, on your terms'), findsOneWidget);
    expect(Theme.of(tester.element(find.text('Log in as'))).colorScheme.primary, const Color(0xFF0F766E));

    await tap(tester, find.byKey(k('customer-$adult')));
    expect(find.text('OnFi Demo Finance asks before using your data.'), findsOneWidget);
    await tap(tester, find.byKey(k('not-now')));
    expect(find.text('Home loan ••7710'), findsOneWidget);
    expect(find.text('₹1,18,45,800.00'), findsOneWidget);
    expect(find.text('Outstanding · next EMI ₹1,12,450 on 5 Dec'), findsOneWidget);
    expect(find.text('Pay EMI'), findsOneWidget);
    expect(find.text('+₹1,50,00,000.00'), findsOneWidget);
  });

  testWidgets('offers fail closed when the consent check errors', (tester) async {
    await start(tester, backend: _CheckFailsDemoBackend(newStore()));
    await tap(tester, find.byKey(k('customer-$adult')));
    await tap(tester, find.byKey(k('not-now')));
    expect(find.byKey(k('offers-nudge')), findsNothing);
    await tap(tester, find.byKey(k('tab-offers')));
    expect(find.text('Could not check your consent. Offers stay off.'), findsOneWidget);
    expect(find.text('Pre-approved personal loan'), findsNothing);
  });

  testWidgets('developer settings: the mode switch and the server URL', (tester) async {
    await start(tester);
    await tap(tester, find.byKey(k('developer-settings')));
    expect(find.text('Developer settings'), findsNWidgets(2));
    expect(find.byKey(k('server-url')), findsNothing);
    await tap(tester, find.byKey(k('mode-session-server')));
    expect(find.byKey(k('server-url')), findsOneWidget);
    expect(find.byKey(k('connect')), findsOneWidget);
    await tap(tester, find.byKey(k('mode-in-app-demo')));
    expect(find.byKey(k('server-url')), findsNothing);
    await tester.tapAt(const Offset(200, 20)); // dismiss
    await tester.pumpAndSettle();
    expect(find.byKey(k('customer-$adult')), findsOneWidget);
    expect(find.text('Demo Bank'), findsOneWidget);
  });

  testWidgets('open an account: only with a session server; the in-app demo shows a caption', (tester) async {
    await start(tester);
    expect(find.byKey(k('open-account')), findsNothing);
    expect(find.text('Opening an account needs a session server (Developer settings).'), findsOneWidget);
  });

  testWidgets('open an account: device checks, then create → signed in → privacy choices', (tester) async {
    final backend = _SignUpDemoBackend(newStore());
    await start(tester, backend: backend);
    expect(find.text('Opening an account needs a session server (Developer settings).'), findsNothing);
    await tap(tester, find.byKey(k('open-account')));

    expect(find.text('Open your Demo Bank account'), findsOneWidget);
    expect(
      find.text('Takes a minute. We ask for your privacy choices next, and share nothing until you agree.'),
      findsOneWidget,
    );
    expect(find.byKey(k('signup-phone-prefix')), findsOneWidget);
    expect(find.text('+91'), findsOneWidget);
    expect(find.text('Your details are stored by Demo Bank in Consenzy (demo).'), findsOneWidget);

    // Same rules and messages as the server, before any request.
    await tap(tester, find.byKey(k('signup-submit')));
    expect(find.text('Enter your full name.'), findsOneWidget);
    expect(find.text('Enter a 10-digit Indian mobile number.'), findsOneWidget);
    await tester.enterText(find.byKey(k('signup-name')), '  Ravi   Kumar ');
    await tester.enterText(find.byKey(k('signup-phone')), '5876543210');
    await tester.enterText(find.byKey(k('signup-email')), 'ravi@example');
    await tap(tester, find.byKey(k('signup-submit')));
    expect(find.text('Enter your full name.'), findsNothing);
    expect(find.text('Enter a 10-digit Indian mobile number.'), findsOneWidget);
    expect(find.text('Enter a valid email address, or leave it empty.'), findsOneWidget);
    expect(backend.calls, isEmpty);

    await tester.enterText(find.byKey(k('signup-phone')), '98765 43210x'); // digits only, at most 10
    expect(
        tester
            .widget<EditableText>(
                find.descendant(of: find.byKey(k('signup-phone')), matching: find.byType(EditableText)))
            .controller
            .text,
        '9876543210');
    await tester.enterText(find.byKey(k('signup-email')), '');
    await tap(tester, find.byKey(k('signup-lang-hi')));
    await tap(tester, find.byKey(k('signup-submit')));
    expect(backend.calls.single, {
      'full_name': 'Ravi Kumar',
      'phone': '9876543210',
      'email': null,
      'preferred_language': 'hi',
    });

    // Signed in as the new customer (data_principal): no consents yet, so the privacy choices screen.
    expect(find.text('Your privacy choices'), findsOneWidget);
    expect(find.text('Demo Bank asks before using your data.'), findsOneWidget);
    expect(find.byKey(k('lang-hi')), findsOneWidget);
    await tap(tester, find.byKey(k('not-now')));
    expect(find.textContaining(', Ravi'), findsOneWidget);

    // Back on sign-in, they are listed under "Log in as".
    await tap(tester, find.byKey(k('tab-profile')));
    expect(find.text('CUST-7KQ2MZ9P'), findsOneWidget);
    await tap(tester, find.byKey(k('log-out')));
    expect(find.byKey(k('customer-CUST-7KQ2MZ9P')), findsOneWidget);
  });

  testWidgets('open an account: a server refusal shows its detail inline', (tester) async {
    const detail = 'too many new accounts on this server; restart it or raise MAX_SIGNUPS';
    await start(tester, backend: _SignUpDemoBackend(newStore(), refuseWith: const BackendException(429, detail)));
    await tap(tester, find.byKey(k('open-account')));
    await tester.enterText(find.byKey(k('signup-name')), 'Ravi Kumar');
    await tester.enterText(find.byKey(k('signup-phone')), '9876543210');
    await tap(tester, find.byKey(k('signup-submit')));
    expect(find.byKey(k('signup-error')), findsOneWidget);
    expect(find.text(detail), findsOneWidget);
    expect(find.text('Open your Demo Bank account'), findsOneWidget);
  });

  testWidgets('the crore-scale hero amount stays on one line inside the card at 320 dp', (tester) async {
    tester.view.physicalSize = const Size(320, 2400);
    for (final (org, amount) in [
      (const Organization(name: 'Demo Bank', reType: ReType.bank), '₹2,45,80,560.50'),
      (const Organization(name: 'OnFi Demo Mutual Fund', reType: ReType.amc), '₹3,48,25,310.75'),
      (const Organization(name: 'OnFi Demo Pay', reType: ReType.payments), '₹1,32,48,900.00'),
    ]) {
      await start(tester, backend: _BrandedDemoBackend(newStore(), org));
      await tap(tester, find.byKey(k('customer-$adult')));
      await tap(tester, find.byKey(k('not-now')));
      final text = find.byKey(k('hero-amount'));
      expect(tester.widget<Text>(text).data, amount);
      expect(tester.getSize(text).height, lessThan(30 * 1.2 * 1.5), reason: 'one line of 30-pt display text');
      final card = tester.getRect(find.byKey(k('hero-card')));
      final shown = tester.getRect(text); // after any scale-down
      expect(shown.left >= card.left && shown.right <= card.right, isTrue, reason: '$shown inside $card');
      await tester.pumpWidget(const SizedBox()); // fresh app for the next organisation
    }
  });
}
