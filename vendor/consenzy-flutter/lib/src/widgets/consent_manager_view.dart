// Copyright 2026 OnFinance. SPDX-License-Identifier: Apache-2.0

import 'package:flutter/material.dart';

import '../controller.dart';
import '../exceptions.dart';
import '../models.dart';
import 'strings.dart';

/// Lists the customer's active consents, each with a "Withdraw" action behind
/// a confirmation dialog (DPDP s.6(4): withdrawal as easy as giving consent).
/// "Withdraw" is disabled when the session lacks `consents:write`.
class ConsentManagerView extends StatefulWidget {
  const ConsentManagerView({super.key, required this.controller, this.onWithdrawn, this.principalName});

  final ConsentController controller;
  final ValueChanged<Consent>? onWithdrawn;

  /// Shown in the "acting as guardian" line of a guardian session; defaults to
  /// the principal's external ref.
  final String? principalName;

  @override
  State<ConsentManagerView> createState() => _ConsentManagerViewState();
}

class _ConsentManagerViewState extends State<ConsentManagerView> {
  ConsentController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      await Future.wait([
        _c.ensureMe(),
        _c.refreshConsents(),
        if (_c.notice == null) _c.loadNotice(),
      ]);
    } on ConsentException {
      // Surfaced via controller.error.
    }
  }

  String _name(Consent c) => _c.purposeFor(c.purposeId)?.name ?? c.purposeCode;

  Future<void> _withdraw(Consent consent) async {
    final s = ConsentStrings.of(_c.language);
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => _WithdrawDialog(strings: s, purposeName: _name(consent)),
    );
    if (reason == null || !mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final updated = await _c.withdraw(consent.id, reason: reason);
      messenger?.showSnackBar(SnackBar(content: Text(s['withdrawn'])));
      widget.onWithdrawn?.call(updated);
    } on ConsentException catch (e) {
      final text = switch (e) {
        ConsentApiException(isForbidden: true) => s['consentReadOnly'],
        ConsentApiException() => e.message,
        _ => '$e',
      };
      messenger?.showSnackBar(SnackBar(content: Text(text)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final s = ConsentStrings.of(_c.language);
        final theme = Theme.of(context);
        final active = _c.activeConsents;
        final loc = MaterialLocalizations.of(context);
        final error = _c.error;
        final canWrite = _c.canGiveConsent;

        if (active.isEmpty && _c.busy) return const Center(child: CircularProgressIndicator());
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Semantics(header: true, child: Text(s['yourConsents'], style: theme.textTheme.titleLarge)),
            ),
            if (_c.isActingAsGuardian)
              ListTile(
                key: const Key('cdm-acting-as-guardian'),
                leading: const Icon(Icons.family_restroom),
                title: Text(s.format('actingAsGuardian', {'name': widget.principalName ?? _c.me!.externalRef})),
              ),
            if (!canWrite)
              ListTile(
                key: const Key('cdm-consent-read-only'),
                leading: const Icon(Icons.lock_outline),
                title: Text(s['consentReadOnly']),
              ),
            if (error != null && active.isEmpty)
              ListTile(
                title: Text(error is ConsentApiException ? error.message : '$error'),
                trailing: TextButton(onPressed: _refresh, child: Text(s['retry'])),
              )
            else if (active.isEmpty)
              ListTile(title: Text(s['noActiveConsents'])),
            for (final c in active)
              ListTile(
                key: Key('cdm-consent-${c.id}'),
                title: Text(_name(c)),
                subtitle: Text(s.format('givenOn', {'d': loc.formatMediumDate(c.givenAt.toLocal())})),
                trailing: Semantics(
                  button: true,
                  label: s.format('withdrawSemantics', {'name': _name(c)}),
                  excludeSemantics: true,
                  child: OutlinedButton(
                    key: Key('cdm-withdraw-${c.id}'),
                    onPressed: _c.busy || !canWrite ? null : () => _withdraw(c),
                    child: Text(s['withdraw']),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(s['footer'], style: theme.textTheme.labelSmall, textAlign: TextAlign.center),
            ),
          ]),
        );
      },
    );
  }
}

/// Confirmation dialog; pops with the (possibly empty) reason, or null on cancel.
class _WithdrawDialog extends StatefulWidget {
  const _WithdrawDialog({required this.strings, required this.purposeName});

  final ConsentStrings strings;
  final String purposeName;

  @override
  State<_WithdrawDialog> createState() => _WithdrawDialogState();
}

class _WithdrawDialogState extends State<_WithdrawDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    return AlertDialog(
      title: Text(s['withdrawTitle']),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(s.format('withdrawBody', {'name': widget.purposeName})),
          const SizedBox(height: 12),
          TextField(
            key: const Key('cdm-withdraw-reason'),
            controller: _reason,
            maxLength: 1000,
            decoration: InputDecoration(labelText: s['reasonOptional']),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(s['cancel'])),
        FilledButton(
          key: const Key('cdm-confirm-withdraw'),
          onPressed: () => Navigator.of(context).pop(_reason.text),
          child: Text(s['confirmWithdraw']),
        ),
      ],
    );
  }
}
