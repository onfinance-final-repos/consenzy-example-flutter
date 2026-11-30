// Sign-in: the organisation's logo and name (GET /organization), then "Log in as" one of the synthetic demo
// customers. In a real app this is your own login; afterwards your backend mints the Consenzy principal session.
// Developer settings (the gear) switch between the in-app demo and a session server.

import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:onfinance_consenzy/onfinance_consenzy.dart';

import '../app_state.dart';
import '../session/account.dart';
import '../session/app_session.dart';
import '../session/backend.dart';
import '../theme/brand.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'developer_settings_sheet.dart';
import 'guardian_consent_screen.dart';
import 'main_shell.dart';
import 'privacy_choices_screen.dart';
import 'sign_up_screen.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  ExampleBackend? _backend;
  List<DemoCustomer>? _customers;
  Object? _loadError;
  bool _loading = false;
  int _loadGeneration = 0;

  DemoCustomer? _signingIn;
  Object? _signInError;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  // Customers and branding for the current mode. In Session server mode this is GET /demo-customers and
  // GET /organization; the in-app demo is always Demo Bank.
  Future<void> _load() async {
    final app = AppScope.read(context);
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _loadError = null;
      _signInError = null;
      _customers = null;
      _backend = null;
    });
    Organization? organization;
    try {
      final backend = await app.backend();
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _backend = backend);
      final orgFuture = backend.organization(); // never throws: falls back to Demo Bank
      try {
        final customers = await backend.demoCustomers();
        if (!mounted || generation != _loadGeneration) return;
        setState(() => _customers = customers);
      } finally {
        organization = await orgFuture;
      }
    } catch (e) {
      if (mounted && generation == _loadGeneration) setState(() => _loadError = e);
    } finally {
      if (mounted && generation == _loadGeneration) {
        app.organization = organization ?? Organization.fallback;
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _onCustomerTap(DemoCustomer customer) async {
    if (_signingIn != null) return;
    if (!customer.actsThroughGuardian) return _signIn(customer, ActingAs.dataPrincipal);
    final actingAs = await showMinorSignInChoice(context, firstName: firstNameOf(customer.label));
    if (actingAs != null) await _signIn(customer, actingAs);
  }

  Future<void> _signIn(DemoCustomer customer, String actingAs) async {
    final backend = _backend;
    if (backend == null) return;
    setState(() {
      _signingIn = customer;
      _signInError = null;
    });
    try {
      final session = await AppSession.start(backend, externalRef: customer.externalRef, actingAs: actingAs);
      // First run: the customer has never consented (no consents in any status) → ask before the tabs.
      bool firstRun;
      try {
        firstRun = (await session.session.listConsents()).isEmpty;
      } catch (_) {
        firstRun = false;
      }
      if (!mounted) {
        await session.logout();
        return;
      }
      final account = Account(session: session, customer: customer);
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => firstRun ? PrivacyChoicesScreen(account: account, firstRun: true) : MainShell(account: account),
      ));
    } catch (e) {
      if (mounted) setState(() => _signInError = e);
    } finally {
      if (mounted) setState(() => _signingIn = null);
    }
  }

  // "Open an account" (session server only): POST /signup on the sign-up screen, then sign in as the new customer
  // exactly like tapping their "Log in as" row. They have no consents, so the privacy choices screen comes first.
  Future<void> _openAccount() async {
    final backend = _backend;
    if (backend == null || _signingIn != null) return;
    final customer = await Navigator.of(context).push<DemoCustomer>(MaterialPageRoute(
      builder: (_) => SignUpScreen(backend: backend),
    ));
    if (customer == null || !mounted) return;
    setState(() {
      final known = _customers ?? const <DemoCustomer>[];
      if (!known.any((c) => c.externalRef == customer.externalRef)) _customers = [...known, customer];
    });
    await _signIn(customer, ActingAs.dataPrincipal);
  }

  Future<void> _openDeveloperSettings() => showDeveloperSettings(context, onChanged: _load);

  /// Sign-up is a session server feature; while the backend loads, go by the mode.
  bool get _canSignUp => _backend?.supportsSignUp ?? AppScope.read(context).mode == ExampleMode.sessionServer;

  @override
  Widget build(BuildContext context) {
    final org = AppScope.of(context).organization;
    final brand = Brand.of(org.reType);
    final customers = _customers;
    final signingIn = _signingIn;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 40, 20, 24),
          children: [
            OrgLogo(initials: logoInitials(org.name)),
            const SizedBox(height: 16),
            Semantics(header: true, child: Text(org.name, style: AppText.title, key: const Key('org-name'))),
            const SizedBox(height: 4),
            Text(brand.tagline, style: AppText.body.copyWith(color: Palette.secondary)),
            const SizedBox(height: 28),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text('Log in as', style: AppText.label.copyWith(color: Palette.secondary)),
                ),
                if (_loading && customers == null)
                  const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                if (customers != null && customers.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: Text('No demo customers on this server.', style: AppText.body.copyWith(color: Palette.secondary)),
                  ),
                for (final (i, c) in (customers ?? const <DemoCustomer>[]).indexed) ...[
                  if (i > 0) const RowDivider(indent: 72),
                  _CustomerRow(customer: c, enabled: signingIn == null, onTap: () => _onCustomerTap(c)),
                ],
                if (_loadError != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: ErrorText('Could not load customers. ${describeError(_loadError!)}'),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            if (_canSignUp)
              PrimaryButton(
                key: const Key('open-account'),
                label: 'Open an account',
                onPressed: _backend == null || signingIn != null ? null : _openAccount,
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'Opening an account needs a session server (Developer settings).',
                  key: const Key('open-account-unavailable'),
                  style: AppText.caption.copyWith(color: Palette.secondary),
                  textAlign: TextAlign.center,
                ),
              ),
            if (signingIn != null) ...[
              const SizedBox(height: 12),
              _SigningIn(name: firstNameOf(signingIn.label)),
            ],
            if (_signInError != null) ErrorText('Could not sign you in. ${describeError(_signInError!)}'),
            const SizedBox(height: 32),
            Center(
              child: Text(
                'Secured by Consenzy · DPDP Act, 2023',
                style: AppText.caption.copyWith(color: Palette.secondary),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: TextButton.icon(
                key: const Key('developer-settings'),
                onPressed: _openDeveloperSettings,
                icon: const Icon(Icons.settings_outlined, size: 18),
                label: const Text('Developer settings'),
                style: TextButton.styleFrom(
                  foregroundColor: Palette.secondary,
                  textStyle: AppText.label,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomerRow extends StatelessWidget {
  const _CustomerRow({required this.customer, required this.enabled, required this.onTap});

  final DemoCustomer customer;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: InkWell(
          key: Key('customer-${customer.externalRef}'),
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                Avatar(avatarInitials(customer.label)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(customer.label, style: AppText.headline),
                    const SizedBox(height: 2),
                    Text(customer.externalRef, style: AppText.caption.copyWith(color: Palette.secondary)),
                    if (customer.actsThroughGuardian) ...[
                      const SizedBox(height: 6),
                      const Pill.warning('Minor · guardian consent'),
                    ],
                  ]),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right, color: Palette.secondary),
              ]),
            ),
          ),
        ),
      );
}

/// The primary-colour full-width loading state while a session is minted.
class _SigningIn extends StatelessWidget {
  const _SigningIn({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          key: const Key('signing-in'),
          height: 52,
          decoration: BoxDecoration(color: BrandColors.of(context).primary, borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                'Signing in as $name…',
                style: AppText.button.copyWith(color: Colors.white),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ]),
        ),
      );
}
