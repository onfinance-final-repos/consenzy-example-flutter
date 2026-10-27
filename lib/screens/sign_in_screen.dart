// Sign-in: pick the mode (in-app demo or session server) and a synthetic demo customer. In a real app this is your
// own login; afterwards your backend mints the Consenzy principal session for the signed-in customer.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:onfinance_consenzy/onfinance_consenzy.dart';

import '../demo/demo_backend.dart';
import '../session/app_session.dart';
import '../session/backend.dart';
import '../session/session_server_backend.dart';
import '../widgets/common.dart';
import 'home_screen.dart';

enum ExampleMode { inAppDemo, sessionServer }

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.demoBackend, this.initialMode = ExampleMode.inAppDemo});

  final DemoBackend? demoBackend;
  final ExampleMode initialMode;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

// The in-app demo keeps its in-memory data for the life of the app, across sign-outs.
DemoBackend? _sharedDemoBackend;

class _SignInScreenState extends State<SignInScreen> {
  late ExampleMode _mode = widget.initialMode;
  final _serverUrl = TextEditingController(text: defaultSessionServerUrl());
  ExampleBackend? _backend;
  List<DemoCustomer> _customers = const [];
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCustomers());
  }

  @override
  void dispose() {
    _serverUrl.dispose();
    super.dispose();
  }

  Future<ExampleBackend> _makeBackend() async {
    switch (_mode) {
      case ExampleMode.inAppDemo:
        return widget.demoBackend ?? (_sharedDemoBackend ??= await DemoBackend.load());
      case ExampleMode.sessionServer:
        return SessionServerBackend(_serverUrl.text.trim());
    }
  }

  Future<void> _loadCustomers() async {
    setState(() {
      _busy = true;
      _error = null;
      _customers = const [];
    });
    try {
      final backend = await _makeBackend();
      final customers = await backend.demoCustomers();
      if (!mounted) return;
      setState(() {
        _backend = backend;
        _customers = customers;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signIn(DemoCustomer customer, String actingAs) async {
    final backend = _backend;
    if (backend == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final appSession = await AppSession.start(backend, externalRef: customer.externalRef, actingAs: actingAs);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => HomeScreen(appSession: appSession, customer: customer, demoBackend: widget.demoBackend),
      ));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Demo Bank: sign in')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'A fictional bank app using the Consenzy Flutter SDK. Pick where sessions come from, then a synthetic '
            'customer. No credentials are involved.',
          ),
          const SizedBox(height: 16),
          SegmentedButton<ExampleMode>(
            segments: const [
              ButtonSegment(value: ExampleMode.inAppDemo, label: Text('In-app demo')),
              ButtonSegment(value: ExampleMode.sessionServer, label: Text('Session server')),
            ],
            selected: {_mode},
            onSelectionChanged: (s) {
              setState(() => _mode = s.first);
              unawaited(_loadCustomers());
            },
          ),
          const SizedBox(height: 8),
          if (_mode == ExampleMode.inAppDemo)
            const Text('Everything runs on the device: the real SDK talks to a fake HTTP transport (lib/demo/).')
          else ...[
            const Text('The example session server mints cps_ sessions and answers consent checks.'),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: TextField(
                  key: const Key('server-url'),
                  controller: _serverUrl,
                  decoration: const InputDecoration(labelText: 'Session server URL', border: OutlineInputBorder()),
                  keyboardType: TextInputType.url,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(onPressed: _busy ? null : _loadCustomers, child: const Text('Connect')),
            ]),
          ],
          if (_busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
          if (_error != null) MessageCard(text: describeError(_error!), error: true),
          const SectionTitle('Demo customers'),
          for (final c in _customers)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.label, style: Theme.of(context).textTheme.titleSmall),
                  Text(c.externalRef, style: Theme.of(context).textTheme.bodySmall),
                  if (c.actsThroughGuardian) const Text('Consent only through a verified guardian (DPDP s.9).'),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton(
                      key: Key('sign-in-${c.externalRef}'),
                      onPressed: _busy ? null : () => _signIn(c, ActingAs.dataPrincipal),
                      child: Text(c.actsThroughGuardian ? 'Sign in as the child' : 'Sign in'),
                    ),
                    if (c.actsThroughGuardian)
                      FilledButton.tonal(
                        key: Key('sign-in-guardian-${c.externalRef}'),
                        onPressed: _busy ? null : () => _signIn(c, ActingAs.guardian),
                        child: const Text('Sign in as guardian'),
                      ),
                  ]),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}
