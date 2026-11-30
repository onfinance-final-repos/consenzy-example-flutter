// "Your privacy choices": the consent screen shown right after sign-in when the customer has never consented.
//
// ConsentSession.currentNotice(language:) with an English / Hindi switch (the API falls back to English), the
// itemised notice (title, body, each purpose with its description, data categories and retention), purpose switches
// that all start OFF (DPDP: no pre-ticked boxes), and ConsentSession.giveConsent for exactly the selected purposes
// (channel mobile_app, Idempotency-Key set by the SDK). "Not now" records nothing.
//
// A minor signed in as the child cannot consent (DPDP s.9): the screen says a parent or guardian must, and the API
// refuses with 422 (isGuardianRequired) if asked anyway. A guardian session gives consent for the child.

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:onfinance_consenzy/onfinance_consenzy.dart';

import '../app_state.dart';
import '../session/account.dart';
import '../theme/brand.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'main_shell.dart';

/// Languages offered by the switch.
const noticeLanguages = ['en', 'hi'];

class PrivacyChoicesScreen extends StatefulWidget {
  const PrivacyChoicesScreen({super.key, required this.account, this.firstRun = false});

  final Account account;

  /// Right after sign-in: done → the tabs. Otherwise the screen was pushed and pops when done.
  final bool firstRun;

  @override
  State<PrivacyChoicesScreen> createState() => _PrivacyChoicesScreenState();
}

class _PrivacyChoicesScreenState extends State<PrivacyChoicesScreen> {
  ConsentSession get _session => widget.account.session.session;

  String? _language;
  Notice? _notice;
  final Set<String> _selected = {}; // every purpose starts OFF: consent needs a clear affirmative action
  bool _expanded = false;
  bool _loading = true;
  bool _saving = false;
  bool _guardianRequired = false;
  Object? _error;

  bool get _blocked => widget.account.isMinorChild || _guardianRequired;

  @override
  void initState() {
    super.initState();
    _loadNotice(null);
  }

  // GET /v1/me/notice: the principal's preferred language first, then whatever the switch asks for.
  Future<void> _loadNotice(String? language) async {
    setState(() {
      _language = language ?? _language;
      _loading = true;
      _error = null;
    });
    try {
      final notice = await _session.currentNotice(language: language);
      if (!mounted) return;
      setState(() {
        _notice = notice;
        _language ??= notice.language;
        _selected.retainAll(notice.purposes.map((p) => p.id));
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // POST /v1/me/consents with only the purposes switched on.
  Future<void> _allow() async {
    final notice = _notice!;
    final ids = [
      for (final p in notice.purposes)
        if (_selected.contains(p.id)) p.id
    ];
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _session.giveConsent(notice.id, ids);
      if (mounted) await _done();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        // A child's own session gets 422: a verified guardian must give this consent (DPDP s.9).
        if (isGuardianRequired(e)) {
          _guardianRequired = true;
        } else {
          _error = e;
        }
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _done() async {
    final navigator = Navigator.of(context);
    if (widget.firstRun) {
      await navigator.pushReplacement(MaterialPageRoute<void>(builder: (_) => MainShell(account: widget.account)));
    } else {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final org = AppScope.of(context).organization;
    final notice = _notice;
    final title = account.isGuardian ? 'Privacy choices for ${account.firstName}' : 'Your privacy choices';
    final sub = account.isGuardian
        ? "You are giving consent as ${account.firstName}'s parent or guardian."
        : '${org.name} asks before using your data.';
    return Scaffold(
      appBar: widget.firstRun ? null : AppBar(),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, widget.firstRun ? 32 : 8, 20, 24),
          children: [
            const Align(alignment: Alignment.centerLeft, child: TintIcon(Icons.shield_outlined, size: 56)),
            const SizedBox(height: 16),
            Semantics(header: true, child: Text(title, style: AppText.title)),
            const SizedBox(height: 4),
            Text(sub, style: AppText.body.copyWith(color: Palette.secondary)),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  for (final l in noticeLanguages)
                    ButtonSegment(value: l, label: Text(languageName(l), key: Key('lang-$l'))),
                ],
                selected: {if (noticeLanguages.contains(_language)) _language!},
                emptySelectionAllowed: true,
                onSelectionChanged: _loading || _saving ? null : (s) => s.isEmpty ? null : _loadNotice(s.first),
              ),
            ),
            const SizedBox(height: 16),
            if (_loading && notice == null)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
            if (_loading && notice != null) const LinearProgressIndicator(minHeight: 2),
            if (notice != null) ...[
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(notice.title, style: AppText.headline, key: const Key('notice-title')),
                  const SizedBox(height: 8),
                  Text(
                    notice.body,
                    style: AppText.body.copyWith(color: Palette.secondary),
                    maxLines: _expanded ? null : 3,
                    overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    key: const Key('read-full-notice'),
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                    onPressed: () => setState(() => _expanded = !_expanded),
                    child: Text(_expanded ? 'Show less' : 'Read full notice'),
                  ),
                ]),
              ),
              if (_blocked) ...[
                const SizedBox(height: 12),
                WarningCard(account.guardianRequiredMessage, key: const Key('guardian-required')),
              ],
              for (final p in notice.purposes) ...[
                const SizedBox(height: 12),
                PurposeCard(
                  purpose: p,
                  selected: _blocked ? null : _selected.contains(p.id),
                  onChanged: _saving
                      ? null
                      : (on) => setState(() => on ? _selected.add(p.id) : _selected.remove(p.id)),
                ),
              ],
            ],
            if (_error != null) ErrorText(describeError(_error!)),
          ],
        ),
      ),
      bottomNavigationBar: notice == null && !_blocked
          ? null
          : _StickyActions(
              blocked: _blocked,
              selectedCount: _selected.length,
              saving: _saving,
              onAllow: _allow,
              onNotNow: _done,
            ),
    );
  }
}

/// One notice purpose: name, description, data categories, retention, and (unless [selected] is null) a switch.
class PurposeCard extends StatelessWidget {
  const PurposeCard({super.key, required this.purpose, required this.selected, required this.onChanged});

  final NoticePurpose purpose;
  final bool? selected;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final on = selected;
    final content = Padding(
      padding: const EdgeInsets.all(16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(purpose.name, style: AppText.headline),
            const SizedBox(height: 4),
            Text(purpose.description, style: AppText.body.copyWith(color: Palette.secondary)),
            if (purpose.dataCategories.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final c in purpose.dataCategories)
                  Pill(humanise(c), foreground: brand.primaryDark, background: brand.tint),
              ]),
            ],
            if (purpose.retentionDays != null) ...[
              const SizedBox(height: 8),
              Text(
                'Kept for ${purpose.retentionDays} days',
                style: AppText.caption.copyWith(color: Palette.secondary),
              ),
            ],
          ]),
        ),
        if (on != null) ...[
          const SizedBox(width: 12),
          Switch(key: Key('consent-switch-${purpose.code}'), value: on, onChanged: onChanged),
        ],
      ]),
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: on == null
          ? content
          : MergeSemantics(
              child: InkWell(onTap: onChanged == null ? null : () => onChanged!(!on), child: content),
            ),
    );
  }
}

class _StickyActions extends StatelessWidget {
  const _StickyActions({
    required this.blocked,
    required this.selectedCount,
    required this.saving,
    required this.onAllow,
    required this.onNotNow,
  });

  final bool blocked;
  final int selectedCount;
  final bool saving;
  final VoidCallback onAllow;
  final VoidCallback onNotNow;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          color: Palette.surface,
          border: Border(top: BorderSide(color: Palette.hairline)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (blocked)
                PrimaryButton(key: const Key('continue'), label: 'Continue', onPressed: onNotNow)
              else ...[
                PrimaryButton(
                  key: const Key('allow-selected'),
                  label: 'Allow selected ($selectedCount)',
                  busy: saving,
                  onPressed: selectedCount == 0 ? null : onAllow,
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    key: const Key('not-now'),
                    onPressed: saving ? null : onNotNow,
                    child: const Text('Not now'),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'You can change this anytime in Privacy.',
                  style: AppText.caption.copyWith(color: Palette.secondary),
                  textAlign: TextAlign.center,
                ),
              ],
            ]),
          ),
        ),
      );
}
