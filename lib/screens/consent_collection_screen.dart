// Journey 1: consent collection.
//
// Tab "Custom screen" uses the SDK headlessly: ConsentSession.currentNotice(language:) with an en / hi switch (plus
// a language with no published notice to show the English fallback), the itemised notice (title, body, each purpose
// with description, data categories and retention), purpose switches that all start OFF, and
// ConsentSession.giveConsent for exactly the selected purposes.
// Tab "SDK sheet" opens the drop-in ConsentSheet.show(context, controller).

import 'package:flutter/material.dart';
import 'package:onfinance_consenzy/onfinance_consenzy.dart';

import '../session/app_session.dart';
import '../widgets/common.dart';

/// Languages offered by the switch. Tamil has no published demo notice, so it shows the API's English fallback.
const noticeLanguages = {'en': 'English', 'hi': 'हिन्दी', 'ta': 'தமிழ் (fallback)'};

class ConsentCollectionScreen extends StatelessWidget {
  const ConsentCollectionScreen({super.key, required this.appSession});

  final AppSession appSession;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Consent collection'),
          bottom: const TabBar(tabs: [Tab(text: 'Custom screen'), Tab(text: 'SDK sheet')]),
        ),
        body: TabBarView(children: [
          HeadlessConsentForm(appSession: appSession),
          _SdkSheetTab(appSession: appSession),
        ]),
      ),
    );
  }
}

class HeadlessConsentForm extends StatefulWidget {
  const HeadlessConsentForm({super.key, required this.appSession});

  final AppSession appSession;

  @override
  State<HeadlessConsentForm> createState() => _HeadlessConsentFormState();
}

class _HeadlessConsentFormState extends State<HeadlessConsentForm> {
  ConsentSession get _session => widget.appSession.session;

  String _language = 'en';
  Notice? _notice;
  final Set<String> _selected = {}; // every purpose starts OFF: consent needs a clear affirmative action
  List<Consent> _granted = const [];
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadNotice('en');
  }

  // GET /v1/me/notice?language=…: the API serves English when the language has no published notice.
  Future<void> _loadNotice(String language) async {
    setState(() {
      _language = language;
      _busy = true;
      _error = null;
    });
    try {
      final notice = await _session.currentNotice(language: language);
      if (!mounted) return;
      setState(() {
        _notice = notice;
        _selected.retainAll(notice.purposes.map((p) => p.id));
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // POST /v1/me/consents with only the purposes switched on (channel mobile_app, Idempotency-Key set by the SDK).
  Future<void> _recordConsent() async {
    final notice = _notice!;
    final ids = [
      for (final p in notice.purposes)
        if (_selected.contains(p.id)) p.id
    ];
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final granted = await _session.giveConsent(notice.id, ids);
      if (!mounted) return;
      setState(() => _granted = granted);
    } on ConsentApiException catch (e) {
      // A child's own session gets 422: a verified guardian must give this consent (DPDP s.9).
      if (mounted) setState(() => _error = e.isGuardianRequired ? _GuardianRequired(e) : e);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = _notice;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<String>(
          segments: [
            for (final e in noticeLanguages.entries)
              ButtonSegment(value: e.key, label: Text(e.value, key: Key('lang-${e.key}'))),
          ],
          selected: {_language},
          onSelectionChanged: _busy ? null : (s) => _loadNotice(s.first),
        ),
        if (_busy) const LinearProgressIndicator(),
        if (notice != null && notice.language != _language)
          MessageCard(
            key: const Key('notice-fallback'),
            text: 'No notice is published in "$_language"; the API served the ${notice.language} notice instead.',
          ),
        if (notice != null) ...[
          SectionTitle(notice.title),
          Text('Notice v${notice.version} · language ${notice.language}', style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          Text(notice.body),
          const SectionTitle('Purposes'),
          for (final p in notice.purposes)
            Card(
              child: Column(children: [
                SwitchListTile(
                  key: Key('purpose-${p.code}'),
                  value: _selected.contains(p.id),
                  onChanged: (on) => setState(() => on ? _selected.add(p.id) : _selected.remove(p.id)),
                  title: Text(p.name),
                  subtitle: Text(p.description),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final c in p.dataCategories) Chip(label: Text(c), visualDensity: VisualDensity.compact),
                    ]),
                    if (p.retentionDays != null)
                      Text('Kept for ${p.retentionDays} days', style: theme.textTheme.bodySmall),
                  ]),
                ),
              ]),
            ),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('record-consent'),
            onPressed: _busy || _selected.isEmpty ? null : _recordConsent,
            child: Text('Record consent for ${_selected.length} purpose(s)'),
          ),
        ],
        if (_error != null)
          MessageCard(text: '${_error is _GuardianRequired ? _error : describeError(_error!)}', error: true),
        if (_granted.isNotEmpty) ...[
          const SectionTitle('Recorded'),
          for (final c in _granted)
            Card(
              key: Key('granted-${c.purposeCode}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  KeyValue('purpose_code', c.purposeCode),
                  KeyValue('consent id', c.id),
                  KeyValue('status', c.status),
                  KeyValue('channel', c.channel),
                  KeyValue('given at', formatDate(c.givenAt)),
                ]),
              ),
            ),
        ],
      ],
    );
  }
}

class _GuardianRequired {
  const _GuardianRequired(this.e);

  final ConsentApiException e;

  @override
  String toString() => 'A parent or guardian must give this consent (DPDP s.9). ${e.message}';
}

class _SdkSheetTab extends StatelessWidget {
  const _SdkSheetTab({required this.appSession});

  final AppSession appSession;

  // ConsentSheet.show: the SDK's modal with the notice, OFF-by-default switches and equally weighted
  // "Accept selected" / "Reject all". Resolves with a ConsentDecision, or null when dismissed.
  Future<void> _openSheet(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final decision = await ConsentSheet.show(context, appSession.controller);
    if (decision == null) return;
    messenger.showSnackBar(SnackBar(
      content: Text(decision.rejected
          ? 'Rejected: nothing was recorded'
          : 'Recorded: ${decision.consents.map((c) => c.purposeCode).join(', ')}'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text(
        'The drop-in ConsentSheet does the same with one call. It loads the notice and the session\'s capabilities, '
        'offers English and Hindi, and sends only the purposes switched on.',
      ),
      const SizedBox(height: 16),
      FilledButton(
        key: const Key('open-consent-sheet'),
        onPressed: () => _openSheet(context),
        child: const Text('Open the SDK consent sheet'),
      ),
    ]);
  }
}
