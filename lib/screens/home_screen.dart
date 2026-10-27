// Home: who is signed in (principal, acting_as, capabilities, mode) and the five journeys. Sign out revokes the
// session (ConsentSession.logout -> POST /v1/me/logout).

import 'package:flutter/material.dart';

import '../demo/demo_backend.dart';
import '../session/app_session.dart';
import '../session/backend.dart';
import 'consent_check_screen.dart';
import 'consent_collection_screen.dart';
import 'guardian_consent_screen.dart';
import 'preferences_screen.dart';
import 'rights_requests_screen.dart';
import 'sign_in_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.appSession, required this.customer, this.demoBackend});

  final AppSession appSession;
  final DemoCustomer customer;
  final DemoBackend? demoBackend;

  Future<void> _signOut(BuildContext context) async {
    final navigator = Navigator.of(context);
    try {
      await appSession.logout();
    } finally {
      await navigator.pushReplacement(MaterialPageRoute<void>(builder: (_) => SignInScreen(demoBackend: demoBackend)));
    }
  }

  void _open(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final g = appSession.grant;
    final journeys = <(String, String, Widget)>[
      (
        '1. Consent collection',
        'Notice in English or Hindi, pick purposes, record consent',
        ConsentCollectionScreen(appSession: appSession)
      ),
      (
        '2. Check consent before use',
        '"Send me offers" asks the backend to check marketing consent first',
        ConsentCheckScreen(appSession: appSession)
      ),
      ('3. Preferences centre', 'Active consents and withdrawal', PreferencesScreen(appSession: appSession)),
      (
        '4. Rights requests',
        'Access, correction, erasure, grievance and status tracking',
        RightsRequestsScreen(appSession: appSession)
      ),
      (
        '5. Guardian consent for a minor',
        'CUST-DEMO-CHILD-7: refused as the child, recorded by the guardian',
        GuardianConsentScreen(backend: appSession.backend)
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Demo Bank'),
        actions: [
          TextButton(
            key: const Key('sign-out'),
            onPressed: () => _signOut(context),
            child: const Text('Sign out'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(customer.label, style: Theme.of(context).textTheme.titleMedium),
                Text('${appSession.externalRef} · acting as ${g.actingAs}'),
                Text('Capabilities: ${g.capabilities.join(', ')}'),
                Text('Mode: ${appSession.backend.label}'),
                Text('Session expires ${g.expiresAt.toLocal().toString().substring(0, 16)}'),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          for (final (title, subtitle, screen) in journeys)
            Card(
              child: ListTile(
                title: Text(title),
                subtitle: Text(subtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, screen),
              ),
            ),
        ],
      ),
    );
  }
}
