// One signed-in customer: the SDK's ConsentSession + ConsentController, wired to "your backend" (ExampleBackend) as
// the session provider. The app never holds an org API key; it only ever sees cps_… principal session tokens.

import 'package:onfinance_consenzy/onfinance_consenzy.dart';

import 'backend.dart';

class AppSession {
  AppSession._(this.backend, this.externalRef, this.actingAs, this.grant, this.session, this.controller);

  /// Mints the first session (to learn the base URL), then builds the SDK client with a [SessionProvider] that hands
  /// out that token first and asks the backend for a fresh one whenever the SDK needs it again (expiry, a 401).
  static Future<AppSession> start(
    ExampleBackend backend, {
    required String externalRef,
    String actingAs = ActingAs.dataPrincipal,
    String language = 'en',
  }) async {
    final grant = await backend.mintSession(externalRef: externalRef, actingAs: actingAs);
    String? firstToken = grant.token;

    Future<String> sessionProvider() async {
      final cached = firstToken;
      firstToken = null;
      if (cached != null) return cached;
      return (await backend.mintSession(externalRef: externalRef, actingAs: actingAs)).token;
    }

    final session = ConsentSession(
      baseUrl: grant.baseUrl,
      sessionProvider: sessionProvider,
      httpClient: backend.sdkHttpClient(), // in-app demo: the fake transport in lib/demo/demo_transport.dart
      allowInsecureHttp: backend.allowInsecureHttp,
    );
    return AppSession._(
      backend,
      externalRef,
      actingAs,
      grant,
      session,
      ConsentController(session: session, language: language),
    );
  }

  final ExampleBackend backend;
  final String externalRef;
  final String actingAs;
  final SessionGrant grant;

  /// The SDK client for `/v1/me/*` (headless calls).
  final ConsentSession session;

  /// Shared state for the SDK's drop-in widgets.
  final ConsentController controller;

  bool get isGuardian => actingAs == ActingAs.guardian;

  /// Consent check before processing, done by the backend (it needs the org key).
  Future<ConsentCheckResult> checkConsent(String purposeCode) =>
      backend.checkConsent(externalRef: externalRef, purposeCode: purposeCode);

  /// Records consent for the purposes with these [purposeCodes] in the current notice (e.g. `marketing` from the
  /// Home or Offers "Turn on" buttons): the same `giveConsent` call as the consent screen, with just those ids.
  Future<List<Consent>> giveConsentFor(List<String> purposeCodes) async {
    final notice = await session.currentNotice();
    final ids = [
      for (final p in notice.purposes)
        if (purposeCodes.contains(p.code)) p.id
    ];
    if (ids.isEmpty) throw StateError('The privacy notice has no "${purposeCodes.join(', ')}" purpose.');
    return session.giveConsent(notice.id, ids);
  }

  /// Revokes the session server-side (`POST /v1/me/logout`) and releases the client.
  Future<void> logout() async {
    try {
      await session.logout();
    } finally {
      controller.dispose();
      session.close();
    }
  }
}
