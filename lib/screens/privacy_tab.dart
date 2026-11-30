// Privacy centre. DPDP s.6(4): withdrawing must be as easy as giving consent.
//
// "Your consents": one switch per purpose in the current notice (ConsentSession.currentNotice), on when
// ConsentSession.listConsents(activeOnly: true) has an active consent for it. On → giveConsent(noticeId, [id]);
// off → a confirmation with an optional reason, then withdrawConsent(id, reason:).
// "Your rights": the rights request forms (rights_requests_screen.dart). "My requests": listDataRequests().

import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:onfinance_consenzy/onfinance_consenzy.dart';

import '../app_state.dart';
import '../session/account.dart';
import '../theme/brand.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'privacy_choices_screen.dart' show PurposeCard, noticeLanguages;
import 'rights_requests_screen.dart';

class PrivacyTab extends StatefulWidget {
  const PrivacyTab({super.key, required this.account, this.scrollToRequests = false});

  final Account account;

  /// Opened from Profile → "Help and support": scroll to "My requests" once loaded.
  final bool scrollToRequests;

  @override
  State<PrivacyTab> createState() => _PrivacyTabState();
}

class _PrivacyTabState extends State<PrivacyTab> {
  ConsentSession get _session => widget.account.session.session;

  final _requestsKey = GlobalKey();
  Notice? _notice;
  Map<String, Consent> _activeByCode = const {};
  List<DataRequestRecord>? _requests;
  final Map<String, bool> _pending = {}; // purpose code → the value being saved
  Object? _error;
  Object? _requestsError;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load(scroll: widget.scrollToRequests));
  }

  Future<void> _load({bool scroll = false}) async {
    try {
      final notice = await _session.currentNotice(); // GET /v1/me/notice (preferred language)
      final active = await _session.listConsents(activeOnly: true); // GET /v1/me/consents?active_only=true
      if (!mounted) return;
      setState(() {
        _notice = notice;
        _activeByCode = {for (final c in active) c.purposeCode: c};
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
    await _loadRequests();
    if (mounted) setState(() => _loading = false);
    if (scroll && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _requestsKey.currentContext;
        if (ctx != null) unawaited(Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300)));
      });
    }
  }

  // GET /v1/me/data-requests: newest first, including requests the organisation recorded from other channels.
  Future<void> _loadRequests() async {
    try {
      final requests = await _session.listDataRequests();
      if (mounted) {
        setState(() {
          _requests = requests;
          _requestsError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _requestsError = e);
    }
  }

  Future<void> _toggle(NoticePurpose purpose, bool on) async {
    final notice = _notice!;
    final consent = _activeByCode[purpose.code];
    String? reason;
    if (!on) {
      if (consent == null) return;
      reason = await showDialog<String>(
        context: context,
        builder: (_) => TurnOffDialog(purposeName: purpose.name, orgName: AppScope.read(context).organization.name),
      );
      if (reason == null || !mounted) return; // cancelled
    }
    setState(() => _pending[purpose.code] = on);
    try {
      if (on) {
        await _session.giveConsent(notice.id, [purpose.id]); // POST /v1/me/consents
      } else {
        await _session.withdrawConsent(consent!.id, reason: reason); // POST /v1/me/consents/{id}/withdraw
      }
      await _load();
    } catch (e) {
      if (mounted) showToast(context, isGuardianRequired(e) ? widget.account.guardianRequiredMessage : describeError(e));
    } finally {
      if (mounted) setState(() => _pending.remove(purpose.code));
    }
  }

  Future<void> _openRight(PrivacyRight right) async {
    final record = await showRightsRequestSheet(context, widget.account, right);
    if (record == null || !mounted) return;
    showToast(context, 'Request sent. We reply within 90 days.');
    await _loadRequests();
  }

  Future<void> _openNotice() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => NoticeSheet(session: _session, initial: _notice),
      );

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final notice = _notice;
    final requests = _requests;
    return RefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const ScreenTitle('Privacy'),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            decoration: BoxDecoration(color: brand.tint, borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const TintIcon(Icons.shield_outlined, size: 44, iconSize: 22, background: Palette.surface),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Your data, your choice', style: AppText.headline),
                    if (notice != null)
                      Text(
                        'Notice v${notice.version} · ${languageName(notice.language)}',
                        style: AppText.caption.copyWith(color: Palette.text),
                      ),
                  ]),
                ),
              ]),
              const SizedBox(height: 4),
              TextButton(
                key: const Key('read-privacy-notice'),
                onPressed: _openNotice,
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
                child: const Text('Read privacy notice'),
              ),
            ]),
          ),
          const SectionTitle('Your consents'),
          if (_loading && notice == null)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (notice != null)
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (final (i, p) in notice.purposes.indexed) ...[
                  if (i > 0) const RowDivider(),
                  _ConsentRow(
                    purpose: p,
                    consent: _activeByCode[p.code],
                    pending: _pending[p.code],
                    onChanged: _pending.isEmpty ? (on) => _toggle(p, on) : null,
                  ),
                ],
              ]),
            ),
          if (_error != null) ErrorText(describeError(_error!)),
          const SectionTitle('Your rights'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final (i, r) in PrivacyRight.values.indexed) ...[
                if (i > 0) const RowDivider(indent: 64),
                _RightRow(right: r, onTap: () => _openRight(r)),
              ],
            ]),
          ),
          SectionTitle('My requests', key: _requestsKey),
          if (requests == null && _requestsError == null)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (requests != null && requests.isEmpty)
            AppCard(
              child: Text(
                'No requests yet.',
                key: const Key('no-requests'),
                style: AppText.body.copyWith(color: Palette.secondary),
              ),
            )
          else if (requests != null)
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (final (i, r) in requests.indexed) ...[
                  if (i > 0) const RowDivider(),
                  RequestRow(key: Key('request-${r.id}'), request: r),
                ],
              ]),
            ),
          if (_requestsError != null) ErrorText(describeError(_requestsError!)),
        ]),
      ),
    );
  }
}

class _ConsentRow extends StatelessWidget {
  const _ConsentRow({required this.purpose, required this.consent, required this.pending, required this.onChanged});

  final NoticePurpose purpose;
  final Consent? consent;
  final bool? pending;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final on = pending ?? consent != null;
    final c = consent;
    final caption = pending != null
        ? 'Saving…'
        : c != null
            ? 'On since ${formatDay(c.givenAt)}'
            : 'Off';
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!on),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(purpose.name, style: AppText.body.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(caption, style: AppText.caption.copyWith(color: Palette.secondary)),
              ]),
            ),
            const SizedBox(width: 12),
            Switch(key: Key('privacy-switch-${purpose.code}'), value: on, onChanged: onChanged),
          ]),
        ),
      ),
    );
  }
}

class _RightRow extends StatelessWidget {
  const _RightRow({required this.right, required this.onTap});

  final PrivacyRight right;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: InkWell(
          key: Key('rights-${right.name}'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(children: [
              TintIcon(right.icon, size: 36, iconSize: 18),
              const SizedBox(width: 12),
              Expanded(child: Text(right.label, style: AppText.body.copyWith(fontWeight: FontWeight.w500))),
              const Icon(Icons.chevron_right, color: Palette.secondary),
            ]),
          ),
        ),
      );
}

/// "Turn off <name>?" with an optional reason. Pops with the reason ('' when blank), or null when cancelled.
class TurnOffDialog extends StatefulWidget {
  const TurnOffDialog({super.key, required this.purposeName, required this.orgName});

  final String purposeName;
  final String orgName;

  @override
  State<TurnOffDialog> createState() => _TurnOffDialogState();
}

class _TurnOffDialogState extends State<TurnOffDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Turn off ${widget.purposeName}?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            '${widget.orgName} will stop using your data for this. This is recorded in your consent history.',
            style: AppText.body,
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('withdraw-reason'),
            controller: _reason,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Reason (optional)'),
          ),
        ]),
        actions: [
          TextButton(
            key: const Key('cancel-turn-off'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm-turn-off'),
            style: FilledButton.styleFrom(backgroundColor: Palette.danger, minimumSize: const Size(64, 44)),
            onPressed: () => Navigator.of(context).pop(_reason.text.trim()),
            child: const Text('Turn off'),
          ),
        ],
      );
}

/// The full privacy notice with the English / Hindi switch.
class NoticeSheet extends StatefulWidget {
  const NoticeSheet({super.key, required this.session, this.initial});

  final ConsentSession session;
  final Notice? initial;

  @override
  State<NoticeSheet> createState() => _NoticeSheetState();
}

class _NoticeSheetState extends State<NoticeSheet> {
  late Notice? _notice = widget.initial;
  late String? _language = widget.initial?.language;
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    if (_notice == null) unawaited(_load(null));
  }

  Future<void> _load(String? language) async {
    setState(() {
      _language = language ?? _language;
      _loading = true;
      _error = null;
    });
    try {
      final notice = await widget.session.currentNotice(language: language);
      if (mounted) setState(() => _notice = notice);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = _notice;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                for (final l in noticeLanguages)
                  ButtonSegment(value: l, label: Text(languageName(l), key: Key('notice-lang-$l'))),
              ],
              selected: {if (noticeLanguages.contains(_language)) _language!},
              emptySelectionAllowed: true,
              onSelectionChanged: _loading ? null : (s) => s.isEmpty ? null : _load(s.first),
            ),
          ),
          const SizedBox(height: 16),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (_error != null) ErrorText(describeError(_error!)),
          if (notice != null) ...[
            Semantics(header: true, child: Text(notice.title, style: AppText.title, key: const Key('notice-sheet-title'))),
            const SizedBox(height: 4),
            Text(
              'Version ${notice.version} · ${languageName(notice.language)}',
              style: AppText.caption.copyWith(color: Palette.secondary),
            ),
            const SizedBox(height: 12),
            Text(notice.body, style: AppText.body),
            const SectionTitle('What we use your data for'),
            for (final p in notice.purposes) ...[
              PurposeCard(purpose: p, selected: null, onChanged: null),
              const SizedBox(height: 12),
            ],
          ],
        ],
      ),
    );
  }
}
