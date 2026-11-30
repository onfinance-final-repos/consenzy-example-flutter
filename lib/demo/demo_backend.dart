// DEMO ONLY. Not part of a real integration.
//
// The in-app demo's stand-in for "your backend": it mints sessions and answers consent checks from DemoStore, and
// hands the SDK the fake transport (demo_transport.dart). Nothing leaves the device and no credentials exist.
// In a real app these two calls are made by your server with the org API key (see session_server_backend.dart).

import 'package:http/http.dart' as http;

import '../session/backend.dart';
import 'demo_store.dart';
import 'demo_transport.dart';

class DemoBackend implements ExampleBackend {
  DemoBackend(this.store, {Duration latency = Duration.zero}) : _client = demoHttpClient(store, latency: latency);

  /// Loads the synthetic fixtures from assets/demo-fixtures.json.
  static Future<DemoBackend> load({Duration latency = const Duration(milliseconds: 250)}) async =>
      DemoBackend(await DemoStore.load(), latency: latency);

  final DemoStore store;
  final http.Client _client;

  @override
  String get label => 'In-app demo';

  @override
  http.Client? sdkHttpClient() => _client;

  @override
  bool get allowInsecureHttp => false;

  // The in-app demo is always Demo Bank (what the session server's /organization returns for its demo mode).
  @override
  Future<Organization> organization() async => Organization.fromJson(const {'name': 'Demo Bank', 're_type': 'Bank'});

  @override
  Future<List<DemoCustomer>> demoCustomers() async => [for (final p in store.principals) DemoCustomer.fromJson(p)];

  // Opening an account needs a session server: the in-app demo's customers are fixed.
  @override
  bool get supportsSignUp => false;

  @override
  Future<DemoCustomer> signUp({
    required String fullName,
    required String phone,
    String? email,
    String preferredLanguage = 'en',
  }) async =>
      throw UnsupportedError('Opening an account needs a session server (Developer settings).');

  @override
  Future<SessionGrant> mintSession({required String externalRef, String actingAs = 'data_principal'}) async {
    final out = store.mint(externalRef: externalRef, actingAs: actingAs);
    if (out.status != 201) throw BackendException(out.status, '${(out.body! as Map)['detail']}');
    return SessionGrant.fromJson({
      ...(out.body! as Map).cast<String, Object?>(),
      'base_url': demoBaseUrl,
      'mode': 'in-app-demo',
    });
  }

  @override
  Future<ConsentCheckResult> checkConsent({required String externalRef, required String purposeCode}) async {
    final out = store.check(externalRef: externalRef, purposeCode: purposeCode);
    if (out.status != 200) throw BackendException(out.status, '${(out.body! as Map)['detail']}');
    return ConsentCheckResult.fromJson((out.body! as Map).cast<String, Object?>());
  }
}
