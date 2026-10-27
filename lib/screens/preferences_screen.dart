// Journey 3: preferences centre. DPDP s.6(4): withdrawing must be as easy as giving consent.
//
// Tab "My consents" is headless: ConsentSession.listConsents(activeOnly: true), then a confirmation dialog with an
// optional reason and ConsentSession.withdrawConsent(id, reason:).
// Tab "SDK widget" is the drop-in ConsentManagerView(controller:, onWithdrawn:).

import 'package:flutter/material.dart';
import 'package:onfinance_consenzy/onfinance_consenzy.dart';

import '../session/app_session.dart';
import '../widgets/common.dart';

class PreferencesScreen extends StatelessWidget {
  const PreferencesScreen({super.key, required this.appSession});

  final AppSession appSession;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Preferences centre'),
          bottom: const TabBar(tabs: [Tab(text: 'My consents'), Tab(text: 'SDK widget')]),
        ),
        body: TabBarView(children: [
          ActiveConsentsList(appSession: appSession),
          Builder(
            builder: (context) => ConsentManagerView(
              controller: appSession.controller,
              onWithdrawn: (c) =>
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Withdrawn: ${c.purposeCode}'))),
            ),
          ),
        ]),
      ),
    );
  }
}

class ActiveConsentsList extends StatefulWidget {
  const ActiveConsentsList({super.key, required this.appSession});

  final AppSession appSession;

  @override
  State<ActiveConsentsList> createState() => _ActiveConsentsListState();
}

class _ActiveConsentsListState extends State<ActiveConsentsList> {
  ConsentSession get _session => widget.appSession.session;

  List<Consent>? _active;
  Map<String, String> _purposeNames = const {};
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final active = await _session.listConsents(activeOnly: true); // GET /v1/me/consents?active_only=true
      final notice = await _session.currentNotice(); // purpose names for display
      if (!mounted) return;
      setState(() {
        _active = active;
        _purposeNames = {for (final p in notice.purposes) p.id: p.name};
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Confirm, then POST /v1/me/consents/{id}/withdraw. Never retried automatically by the SDK.
  Future<void> _withdraw(Consent consent) async {
    final name = _purposeNames[consent.purposeId] ?? consent.purposeCode;
    final reason = await showDialog<String>(context: context, builder: (_) => WithdrawDialog(purposeName: name));
    if (reason == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final updated = await _session.withdrawConsent(consent.id, reason: reason);
      messenger.showSnackBar(SnackBar(content: Text('Withdrawn: $name (${updated.status})')));
      await _refresh();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _active;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          const Expanded(child: Text('Active consents')),
          OutlinedButton(onPressed: _busy ? null : _refresh, child: const Text('Refresh')),
        ]),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null) MessageCard(text: describeError(_error!), error: true),
        if (active != null && active.isEmpty)
          const MessageCard(key: Key('no-active-consents'), text: 'No active consents. Give one in journey 1.'),
        for (final c in active ?? const <Consent>[])
          Card(
            key: Key('active-${c.purposeCode}'),
            child: ListTile(
              title: Text(_purposeNames[c.purposeId] ?? c.purposeCode),
              subtitle: Text('Given ${formatDate(c.givenAt)} via ${c.channel}'),
              trailing: OutlinedButton(
                key: Key('withdraw-${c.purposeCode}'),
                onPressed: _busy ? null : () => _withdraw(c),
                child: const Text('Withdraw'),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Confirmation with an optional reason. Pops with the reason ('' when blank), or null when cancelled.
class WithdrawDialog extends StatefulWidget {
  const WithdrawDialog({super.key, required this.purposeName});

  final String purposeName;

  @override
  State<WithdrawDialog> createState() => _WithdrawDialogState();
}

class _WithdrawDialogState extends State<WithdrawDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Withdraw consent for ${widget.purposeName}?'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Demo Bank will stop using your data for this purpose.'),
        const SizedBox(height: 12),
        TextField(
          key: const Key('withdraw-reason'),
          controller: _reason,
          maxLength: 500,
          decoration: const InputDecoration(labelText: 'Reason (optional)', border: OutlineInputBorder()),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          key: const Key('confirm-withdraw'),
          onPressed: () => Navigator.of(context).pop(_reason.text.trim()),
          child: const Text('Withdraw'),
        ),
      ],
    );
  }
}
