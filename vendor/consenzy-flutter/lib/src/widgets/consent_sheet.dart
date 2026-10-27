// Copyright 2026 OnFinance. SPDX-License-Identifier: Apache-2.0

import 'package:flutter/material.dart';

import '../controller.dart';
import '../exceptions.dart';
import '../models.dart';
import 'strings.dart';

/// Shows the current notice with one switch per purpose.
///
/// DPDP-aligned defaults: every switch starts OFF (consent needs a clear
/// affirmative action), "Accept selected" and "Reject all" have identical
/// styling and size, and only the switched-on purposes are sent to the API.
class ConsentSheet extends StatefulWidget {
  const ConsentSheet({
    super.key,
    required this.controller,
    this.onDecision,
    this.languages = const ['en', 'hi'],
    this.principalName,
  });

  final ConsentController controller;

  /// Name of the child / person with disability shown in the "acting as
  /// guardian" line of a guardian session. Defaults to their external ref.
  final String? principalName;

  /// Called after the customer accepts (with the recorded consents) or rejects.
  final ValueChanged<ConsentDecision>? onDecision;

  /// Languages offered by the picker (notice languages; chrome is en/hi).
  final List<String> languages;

  /// Presents the sheet as a modal bottom sheet and resolves with the decision,
  /// or null if dismissed.
  static Future<ConsentDecision?> show(BuildContext context, ConsentController controller) {
    return showModalBottomSheet<ConsentDecision>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.9,
        child: ConsentSheet(controller: controller, onDecision: (d) => Navigator.of(ctx).pop(d)),
      ),
    );
  }

  @override
  State<ConsentSheet> createState() => _ConsentSheetState();
}

class _ConsentSheetState extends State<ConsentSheet> {
  final Set<String> _selected = {};

  /// Set when the API refused a grant because a guardian must give it.
  bool _guardianRequired = false;

  ConsentController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.ensureMe();
    if (_c.notice == null) _load();
  }

  Future<void> _load({String? language}) async {
    try {
      final notice = await _c.loadNotice(language: language);
      if (!mounted) return;
      final ids = {for (final p in notice.purposes) p.id};
      setState(() => _selected.retainAll(ids));
    } on ConsentException {
      // Shown from controller.error.
    }
  }

  Future<void> _accept() async {
    try {
      // Iterate the notice order so the request is deterministic.
      final ids = [
        for (final p in _c.notice!.purposes)
          if (_selected.contains(p.id)) p.id
      ];
      final granted = await _c.accept(ids);
      widget.onDecision?.call(ConsentDecision.accepted(granted));
    } on ConsentException catch (e) {
      if (e is ConsentApiException && e.isGuardianRequired) {
        if (mounted) setState(() => _guardianRequired = true);
        _snack(ConsentStrings.of(_c.language)['guardianRequired']);
      } else if (e is ConsentApiException && e.isForbidden) {
        _snack(ConsentStrings.of(_c.language)['consentReadOnly']);
      } else {
        _snack(e is ConsentApiException ? e.message : e.toString());
      }
    }
  }

  void _reject() {
    setState(_selected.clear);
    _c.rejectAll();
    widget.onDecision?.call(const ConsentDecision.rejected());
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final s = ConsentStrings.of(_c.language);
        final theme = Theme.of(context);
        final notice = _c.notice;
        final error = _c.error;
        final me = _c.me;
        final canWrite = _c.canGiveConsent;
        final guardianRequired = _guardianRequired || (me?.needsGuardianSession ?? false);

        Widget content;
        if (notice == null && error != null) {
          content = Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(error is ConsentApiException ? error.message : '$error', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: Text(s['retry'])),
            ]),
          );
        } else if (notice == null) {
          content = const Center(child: CircularProgressIndicator());
        } else {
          content = ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              if (me != null && me.isActingAsGuardian)
                _banner(
                  const Key('cdm-acting-as-guardian'),
                  s.format('actingAsGuardian', {'name': widget.principalName ?? me.externalRef}),
                  Icons.family_restroom,
                  theme,
                ),
              if (guardianRequired)
                _banner(const Key('cdm-guardian-required'), s['guardianRequired'], Icons.info_outline, theme),
              if (!canWrite)
                _banner(const Key('cdm-consent-read-only'), s['consentReadOnly'], Icons.lock_outline, theme),
              Semantics(header: true, child: Text(notice.title, style: theme.textTheme.titleLarge)),
              const SizedBox(height: 8),
              Text(notice.body, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 8),
              Text(s['chooseHint'], style: theme.textTheme.bodySmall),
              const SizedBox(height: 8),
              for (final p in notice.purposes) _purposeTile(p, s, theme),
            ],
          );
        }

        final busy = _c.busy;
        final buttonStyle = FilledButton.styleFrom(minimumSize: const Size.fromHeight(48));
        return Material(
          color: theme.colorScheme.surface,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(children: [
                Text(s['language'], style: theme.textTheme.labelLarge),
                const SizedBox(width: 12),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: [
                        for (final l in widget.languages)
                          ButtonSegment(value: l, label: Text(ConsentStrings.languageNames[l] ?? l)),
                      ],
                      selected: {_c.language},
                      onSelectionChanged: busy ? null : (v) => _load(language: v.first),
                    ),
                  ),
                ),
              ]),
            ),
            Expanded(child: content),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(children: [
                Expanded(
                  child: Semantics(
                    button: true,
                    label: s['rejectSemantics'],
                    excludeSemantics: true,
                    child: FilledButton.tonal(
                      key: const Key('cdm-reject-all'),
                      style: buttonStyle,
                      onPressed: notice == null || busy ? null : _reject,
                      child: Text(s['rejectAll']),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    button: true,
                    label: s.format('acceptSemantics', {'n': _selected.length}),
                    excludeSemantics: true,
                    child: FilledButton.tonal(
                      key: const Key('cdm-accept-selected'),
                      style: buttonStyle,
                      onPressed:
                          notice == null || busy || _selected.isEmpty || !canWrite || guardianRequired ? null : _accept,
                      child: Text(s['acceptSelected']),
                    ),
                  ),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(s['footer'], style: theme.textTheme.labelSmall),
            ),
          ]),
        );
      },
    );
  }

  Widget _banner(Key key, String text, IconData icon, ThemeData theme) => Padding(
        key: key,
        padding: const EdgeInsets.only(bottom: 8),
        child: Card(
          margin: EdgeInsets.zero,
          color: theme.colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Icon(icon, color: theme.colorScheme.onSecondaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(text,
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSecondaryContainer)),
              ),
            ]),
          ),
        ),
      );

  Widget _purposeTile(NoticePurpose p, ConsentStrings s, ThemeData theme) {
    final on = _selected.contains(p.id);
    return Semantics(
      label: s.format('purposeSemantics', {'name': p.name}),
      toggled: on,
      child: SwitchListTile(
        key: Key('cdm-purpose-${p.code}'),
        contentPadding: EdgeInsets.zero,
        value: on,
        onChanged: _c.busy || !_c.canGiveConsent
            ? null
            : (v) => setState(() => v ? _selected.add(p.id) : _selected.remove(p.id)),
        title: Text(p.name),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p.description),
          if (p.dataCategories.isNotEmpty)
            Text(s.format('dataUsed', {'x': p.dataCategories.join(', ')}), style: theme.textTheme.bodySmall),
          if (p.retentionDays != null)
            Text(s.format('retention', {'n': p.retentionDays!}), style: theme.textTheme.bodySmall),
        ]),
      ),
    );
  }
}
