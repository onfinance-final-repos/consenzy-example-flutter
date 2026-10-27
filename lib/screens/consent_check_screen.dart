// Journey 2: check consent before using data for a purpose.
//
// "Send me offers" does not trust the app's own state: it asks the backend, which calls Consenzy
// POST /v1/consents/check with its org key (here: POST /consent-check on the session server, or the in-app demo).
// It proceeds only when allowed, fails closed on any error, and keeps consent_id and ledger_hash as the audit trail.

import 'package:flutter/material.dart';

import '../session/app_session.dart';
import '../session/backend.dart';
import '../widgets/common.dart';
import 'consent_collection_screen.dart';

const offersPurposeCode = 'marketing';

class ConsentCheckScreen extends StatefulWidget {
  const ConsentCheckScreen({super.key, required this.appSession});

  final AppSession appSession;

  @override
  State<ConsentCheckScreen> createState() => _ConsentCheckScreenState();
}

class _ConsentCheckScreenState extends State<ConsentCheckScreen> {
  ConsentCheckResult? _result;
  Object? _error;
  bool _busy = false;

  Future<void> _sendMeOffers() async {
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      final result = await widget.appSession.checkConsent(offersPurposeCode);
      if (!mounted) return;
      setState(() => _result = result);
      if (result.allowed) {
        // Allowed: this is where your backend would send the offer, storing consent_id + ledger_hash with it.
      }
    } catch (e) {
      // Fail closed: an error means "do not process".
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Check consent before use')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
          'Before Demo Bank uses your data for "marketing", its backend asks the Consenzy ledger. The offer is sent '
          'only when consent is active.',
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('send-offers'),
          onPressed: _busy ? null : _sendMeOffers,
          child: const Text('Send me offers'),
        ),
        if (_busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
        if (_error != null) MessageCard(text: 'Not sent (failed closed). ${describeError(_error!)}', error: true),
        if (r != null && r.allowed) ...[
          const MessageCard(
            key: Key('offer-sent'),
            text: 'Allowed: offer sent (demo).',
            icon: Icons.check_circle_outline,
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                KeyValue('basis', r.basis ?? '-'),
                KeyValue('consent_id', r.consentId ?? '-'),
                KeyValue('ledger_event_id', r.ledgerEventId ?? '-'),
                KeyValue('ledger_hash', r.ledgerHash ?? '-'),
                KeyValue('expires_at', r.expiresAt == null ? 'no expiry' : formatDate(r.expiresAt!)),
              ]),
            ),
          ),
        ],
        if (r != null && !r.allowed) ...[
          const MessageCard(
            key: Key('offer-blocked'),
            text: 'Not sent: there is no active consent for marketing.',
            error: true,
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ConsentCollectionScreen(appSession: widget.appSession),
            )),
            child: const Text('Give consent for marketing'),
          ),
        ],
      ]),
    );
  }
}
