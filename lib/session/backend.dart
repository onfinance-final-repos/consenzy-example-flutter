// The app's view of "your backend": the two calls that need an organisation API key and therefore must never run in
// the app itself. The SDK only ever sees the short-lived principal session token (cps_…) that mintSession returns.
//
// Two implementations:
//   * SessionServerBackend (lib/session/session_server_backend.dart): the example session server over HTTP.
//   * DemoBackend (lib/demo/demo_backend.dart): the in-app demo, no network at all.

import 'package:http/http.dart' as http;

import '../theme/brand.dart' show ReType;

/// A synthetic customer offered on the sign-in screen (`GET /demo-customers`).
class DemoCustomer {
  const DemoCustomer({required this.externalRef, required this.label, required this.actsThroughGuardian});

  factory DemoCustomer.fromJson(Map<String, Object?> json) => DemoCustomer(
        externalRef: json['external_ref']! as String,
        label: (json['label'] as String?) ?? json['external_ref']! as String,
        actsThroughGuardian: (json['acts_through_guardian'] as bool?) ?? false,
      );

  final String externalRef;
  final String label;

  /// A child or person with disability: consent only through a guardian session (DPDP s.9).
  final bool actsThroughGuardian;
}

/// `POST /session` response: a principal session minted by the backend.
class SessionGrant {
  const SessionGrant({
    required this.token,
    required this.baseUrl,
    required this.principalId,
    required this.actingAs,
    required this.capabilities,
    required this.expiresAt,
    required this.mode,
  });

  factory SessionGrant.fromJson(Map<String, Object?> json) => SessionGrant(
        token: json['token']! as String,
        baseUrl: json['base_url']! as String,
        principalId: json['principal_id']! as String,
        actingAs: (json['acting_as'] as String?) ?? 'data_principal',
        capabilities: [...((json['capabilities'] as List?) ?? const []).whereType<String>()],
        expiresAt: DateTime.parse(json['expires_at']! as String),
        mode: (json['mode'] as String?) ?? 'live',
      );

  /// The principal session token (`cps_…`). Never an org key.
  final String token;

  /// The Consenzy base URL to give the SDK.
  final String baseUrl;
  final String principalId;
  final String actingAs;
  final List<String> capabilities;
  final DateTime expiresAt;

  /// `demo` or `live` (session server), or `in-app-demo`.
  final String mode;
}

/// `POST /consent-check` response (Consenzy `POST /v1/consents/check`).
class ConsentCheckResult {
  const ConsentCheckResult({
    required this.allowed,
    this.basis,
    this.consentId,
    this.ledgerEventId,
    this.ledgerHash,
    this.expiresAt,
  });

  factory ConsentCheckResult.fromJson(Map<String, Object?> json) => ConsentCheckResult(
        allowed: json['allowed'] == true,
        basis: json['basis'] as String?,
        consentId: json['consent_id'] as String?,
        ledgerEventId: json['ledger_event_id']?.toString(),
        ledgerHash: json['ledger_hash'] as String?,
        expiresAt: json['expires_at'] == null ? null : DateTime.parse(json['expires_at']! as String),
      );

  final bool allowed;
  final String? basis;
  final String? consentId;
  final String? ledgerEventId;
  final String? ledgerHash;
  final DateTime? expiresAt;
}

/// Who the app is talking to (`GET /organization`), for branding: the name and the kind of regulated entity.
class Organization {
  const Organization({required this.name, required this.reType, this.slug});

  factory Organization.fromJson(Map<String, Object?> json) {
    final name = (json['name'] as String?)?.trim();
    return Organization(
      slug: json['slug'] as String?,
      name: name == null || name.isEmpty ? fallback.name : name,
      reType: ReType.parse(json['re_type']),
    );
  }

  /// The in-app demo's organisation, and what the app shows when `GET /organization` fails.
  static const fallback = Organization(name: 'Demo Bank', reType: ReType.bank);

  final String? slug;
  final String name;

  /// `Bank`, `NBFC`, `Insurer`, `AMC` or `Payments`; null or unknown values read as Bank.
  final ReType reType;

  @override
  bool operator ==(Object other) =>
      other is Organization && other.slug == slug && other.name == name && other.reType == reType;

  @override
  int get hashCode => Object.hash(slug, name, reType);
}

/// The backend refused or failed a call.
class BackendException implements Exception {
  const BackendException(this.status, this.message);

  final int status;
  final String message;

  @override
  String toString() => 'BackendException($status): $message';
}

/// "Your backend" as seen by the app.
abstract interface class ExampleBackend {
  /// Shown on the home screen, e.g. "In-app demo".
  String get label;

  /// Who the app is talking to, for branding. Never throws: falls back to [Organization.fallback].
  Future<Organization> organization();

  /// Customers the sign-in screen offers.
  Future<List<DemoCustomer>> demoCustomers();

  /// Whether [signUp] works here ("Open an account"). The in-app demo has no sign-up.
  bool get supportsSignUp;

  /// Opens an account for a new customer (`POST /signup`) and returns them, ready to sign in as `data_principal`.
  /// [phone] is the 10 typed digits (the server adds +91). Refusals throw [BackendException] with the server's
  /// plain-words `detail` as the message.
  Future<DemoCustomer> signUp({
    required String fullName,
    required String phone,
    String? email,
    String preferredLanguage = 'en',
  });

  /// Mints a principal session for [externalRef]. A real backend derives the customer from its own login instead of
  /// trusting the app; [actingAs] `guardian` only after it has authenticated the parent or lawful guardian.
  Future<SessionGrant> mintSession({required String externalRef, String actingAs = 'data_principal'});

  /// Asks the consent ledger whether [purposeCode] is allowed for [externalRef] before processing data for it.
  Future<ConsentCheckResult> checkConsent({required String externalRef, required String purposeCode});

  /// The `http.Client` to inject into `ConsentSession(httpClient: …)`, or null for the SDK's default client.
  http.Client? sdkHttpClient();

  /// Whether the SDK may use a plain-http base URL that is not a loopback/emulator host (dev setups only).
  bool get allowInsecureHttp;
}
