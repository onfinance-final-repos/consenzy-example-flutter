// Copyright 2026 OnFinance. SPDX-License-Identifier: Apache-2.0

import 'package:flutter/material.dart';

import '../controller.dart';
import '../exceptions.dart';
import '../models.dart';
import 'strings.dart';

/// Lists the personal data breach notices sent to the customer (DPDP Rules
/// r.7(1)), newest first, each with an "I have read this" button until it is
/// acknowledged. Subject and body are shown in plain [Text] widgets exactly as
/// the server sent them; nothing is parsed as HTML or Markdown.
class BreachNoticesView extends StatefulWidget {
  const BreachNoticesView({super.key, required this.controller, this.onAcknowledged});

  final ConsentController controller;
  final ValueChanged<BreachNotice>? onAcknowledged;

  @override
  State<BreachNoticesView> createState() => _BreachNoticesViewState();
}

class _BreachNoticesViewState extends State<BreachNoticesView> {
  ConsentController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      await _c.refreshBreachNotices();
    } on ConsentException {
      // Surfaced via controller.error.
    }
  }

  Future<void> _acknowledge(BreachNotice notice) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final updated = await _c.acknowledgeBreachNotice(notice.breachId);
      if (updated != null) widget.onAcknowledged?.call(updated);
    } on ConsentException catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(e is ConsentApiException ? e.message : '$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final s = ConsentStrings.of(_c.language);
        final theme = Theme.of(context);
        final loc = MaterialLocalizations.of(context);
        final notices = _c.breachNotices;
        final error = _c.error;
        final anyInFlight = notices.any((n) => _c.isAcknowledging(n.breachId));

        if (notices.isEmpty && _c.busy) {
          return Center(child: CircularProgressIndicator(semanticsLabel: s['breachTitle']));
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Semantics(header: true, child: Text(s['breachTitle'], style: theme.textTheme.titleLarge)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(s['breachIntro'], style: theme.textTheme.bodySmall),
            ),
            if (error != null && notices.isEmpty)
              ListTile(
                title: Text(error is ConsentApiException ? error.message : '$error'),
                trailing: TextButton(onPressed: _refresh, child: Text(s['retry'])),
              )
            else if (notices.isEmpty)
              ListTile(title: Text(s['noBreachNotices'])),
            for (final n in notices)
              Card(
                key: Key('cdm-breach-${n.breachId}'),
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (!n.isAcknowledged)
                      Text(
                        s['breachUnread'],
                        style: theme.textTheme.labelMedium
                            ?.copyWith(color: theme.colorScheme.error, fontWeight: FontWeight.bold),
                      ),
                    Semantics(header: true, child: Text(n.subject, style: theme.textTheme.titleMedium)),
                    const SizedBox(height: 4),
                    Text(
                      s.format('breachReceivedOn', {'d': loc.formatMediumDate(n.generatedAt.toLocal())}),
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Text(n.body, key: Key('cdm-breach-body-${n.breachId}')),
                    if (n.dataCategories.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        s.format('breachDataAffected', {'x': n.dataCategories.join(', ')}),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (n.isAcknowledged)
                      Text(
                        s.format('breachAcknowledgedOn', {'d': loc.formatMediumDate(n.acknowledgedAt!.toLocal())}),
                        key: Key('cdm-breach-acknowledged-${n.breachId}'),
                        style: theme.textTheme.bodySmall,
                      )
                    else
                      Semantics(
                        container: true,
                        button: true,
                        label: s.format('breachAcknowledgeSemantics', {'subject': n.subject}),
                        excludeSemantics: true,
                        child: FilledButton(
                          key: Key('cdm-breach-ack-${n.breachId}'),
                          onPressed: anyInFlight ? null : () => _acknowledge(n),
                          child: _c.isAcknowledging(n.breachId)
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : Text(s['breachAcknowledge']),
                        ),
                      ),
                  ]),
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

/// A small count pill for a menu item or tab, e.g.
/// `BreachNoticesBadge(count: controller.unacknowledgedBreachNoticeCount)`.
/// Renders nothing when [count] is 0 and shows "99+" above 99. Screen readers
/// hear "N unread data breach notices" in [language] (English or Hindi).
class BreachNoticesBadge extends StatelessWidget {
  const BreachNoticesBadge({super.key, required this.count, this.language = 'en'});

  final int count;
  final String language;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final s = ConsentStrings.of(language);
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: count == 1 ? s['breachBadgeOne'] : s.format('breachBadgeMany', {'n': count}),
      excludeSemantics: true,
      child: Container(
        key: const Key('cdm-breach-badge'),
        constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: scheme.error, borderRadius: BorderRadius.circular(10)),
        child: Text(
          count > 99 ? '99+' : '$count',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onError),
        ),
      ),
    );
  }
}
