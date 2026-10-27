// Journey 5: guardian consent for a minor (DPDP s.9), customer CUST-DEMO-CHILD-7.
//
// Step 1: a session minted as the child (acting_as data_principal) tries ConsentSession.giveConsent and is refused
//         with 422; the SDK reports it as ConsentApiException.isGuardianRequired.
// Step 2: your backend authenticates the parent or lawful guardian and mints a session with acting_as=guardian; the
//         same giveConsent call now records consent.
// Step 3: the guardian files a nomination (DPDP s.14) with the SDK's NominationRequest.

import 'package:flutter/material.dart';
import 'package:onfinance_consenzy/onfinance_consenzy.dart';

import '../session/app_session.dart';
import '../session/backend.dart';
import '../widgets/common.dart';

const minorExternalRef = 'CUST-DEMO-CHILD-7';

/// Step 1: returns the API's refusal, or null if (unexpectedly) consent was recorded.
Future<ConsentApiException?> tryConsentAsChild(ExampleBackend backend, List<String> purposeCodes) async {
  final child = await AppSession.start(backend, externalRef: minorExternalRef, actingAs: ActingAs.dataPrincipal);
  try {
    final me = await child.session.me(); // me.needsGuardianSession is true: acts through a guardian, not one
    assert(me.actsThroughGuardian);
    final notice = await child.session.currentNotice();
    await child.session.giveConsent(notice.id, _ids(notice, purposeCodes));
    return null;
  } on ConsentApiException catch (e) {
    if (e.isGuardianRequired) return e;
    rethrow;
  } finally {
    await child.logout();
  }
}

/// Step 2: a guardian session (acting_as=guardian) records the consent.
Future<(AppSession, List<Consent>)> consentAsGuardian(ExampleBackend backend, List<String> purposeCodes) async {
  final guardian = await AppSession.start(backend, externalRef: minorExternalRef, actingAs: ActingAs.guardian);
  try {
    final me = await guardian.session.me();
    assert(me.isActingAsGuardian);
    final notice = await guardian.session.currentNotice();
    final granted = await guardian.session.giveConsent(notice.id, _ids(notice, purposeCodes));
    return (guardian, granted);
  } catch (_) {
    await guardian.logout();
    rethrow;
  }
}

/// Step 3: the guardian nominates someone to exercise the child's rights (s.14).
Future<DataRequestRecord> fileNomination(AppSession guardian, NominationRequest nomination) =>
    guardian.session.fileDataRequest(nomination);

List<String> _ids(Notice notice, List<String> codes) => [
      for (final p in notice.purposes)
        if (codes.contains(p.code)) p.id
    ];

class GuardianConsentScreen extends StatefulWidget {
  const GuardianConsentScreen({super.key, required this.backend});

  final ExampleBackend backend;

  @override
  State<GuardianConsentScreen> createState() => _GuardianConsentScreenState();
}

class _GuardianConsentScreenState extends State<GuardianConsentScreen> {
  // Only a purpose the bank may lawfully process for a child; s.9(3) bars tracking and targeted ads to children.
  static const _purposeCodes = ['credit_offers'];

  ConsentApiException? _refusal;
  AppSession? _guardian;
  List<Consent> _granted = const [];
  DataRequestRecord? _nomination;
  Object? _error;
  bool _busy = false;

  final _nomineeName = TextEditingController(text: 'Meera Rao');
  final _relationship = TextEditingController(text: 'aunt');
  final _nomineePhone = TextEditingController(text: '+919800000007');

  @override
  void dispose() {
    _guardian?.logout();
    for (final c in [_nomineeName, _relationship, _nomineePhone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() op) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await op();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _step1() => _run(() async {
        final refusal = await tryConsentAsChild(widget.backend, _purposeCodes);
        if (mounted) setState(() => _refusal = refusal);
      });

  Future<void> _step2() => _run(() async {
        await _guardian?.logout();
        _guardian = null;
        final (guardian, granted) = await consentAsGuardian(widget.backend, _purposeCodes);
        if (!mounted) {
          await guardian.logout();
          return;
        }
        setState(() {
          _guardian = guardian;
          _granted = granted;
        });
      });

  Future<void> _step3() => _run(() async {
        final record = await fileNomination(
          _guardian!,
          NominationRequest(
            nomineeName: _nomineeName.text,
            relationship: _relationship.text,
            nomineePhone: _nomineePhone.text,
          ),
        );
        if (mounted) setState(() => _nomination = record);
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Guardian consent')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
          'Kabir (CUST-DEMO-CHILD-7) is 12. Under DPDP s.9 only a verified parent or lawful guardian can give consent '
          'for him, so your backend must mint the session with acting_as=guardian after authenticating the guardian.',
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null) MessageCard(text: describeError(_error!), error: true),
        const SectionTitle('Step 1: the child tries to consent'),
        OutlinedButton(
          key: const Key('step1-child'),
          onPressed: _busy ? null : _step1,
          child: const Text('Try as the child (data_principal session)'),
        ),
        if (_refusal != null)
          MessageCard(
            key: const Key('guardian-required'),
            text: 'Refused (HTTP ${_refusal!.status}, isGuardianRequired): ${_refusal!.message}',
            error: true,
          ),
        const SectionTitle('Step 2: the guardian consents'),
        FilledButton(
          key: const Key('step2-guardian'),
          onPressed: _busy ? null : _step2,
          child: const Text('Sign in as guardian and record consent'),
        ),
        for (final c in _granted)
          Card(
            key: Key('guardian-granted-${c.purposeCode}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                KeyValue('purpose_code', c.purposeCode),
                KeyValue('consent id', c.id),
                KeyValue('status', c.status),
                const KeyValue('acting as', 'guardian'),
              ]),
            ),
          ),
        const SectionTitle('Step 3: nominate someone (s.14)'),
        Text('Filed through the guardian session.', style: theme.textTheme.bodySmall),
        for (final (c, label, key) in [
          (_nomineeName, 'Nominee name', 'nominee-name'),
          (_relationship, 'Relationship', 'nominee-relationship'),
          (_nomineePhone, 'Nominee phone (E.164)', 'nominee-phone'),
        ])
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              key: Key(key),
              controller: c,
              decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
            ),
          ),
        const SizedBox(height: 8),
        FilledButton.tonal(
          key: const Key('step3-nominate'),
          onPressed: _busy || _guardian == null ? null : _step3,
          child: const Text('File nomination as guardian'),
        ),
        if (_nomination != null)
          MessageCard(
            key: const Key('nomination-filed'),
            text: 'Nomination ${_nomination!.status}, due ${_nomination!.dueAt.toLocal().toString().substring(0, 10)}',
            icon: Icons.check_circle_outline,
          ),
      ]),
    );
  }
}
