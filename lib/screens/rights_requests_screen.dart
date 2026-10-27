// Journey 4: Data Principal rights requests (DPDP ss.11-13) and status tracking.
//
// Tab "File & track" is headless: buildRightsRequest() turns the form into the SDK's typed DataRequest subclasses
// (AccessRequest, CorrectionRequest, ErasureRequest, GrievanceRequest), ConsentSession.fileDataRequest files it
// (validated on the device first, Idempotency-Key set by the SDK), and ConsentSession.listDataRequests tracks every
// request with status, channel (including ones that came in on WhatsApp) and the statutory due date.
// Tab "SDK form" is the drop-in RightsRequestForm(controller:, showPastRequests: true).

import 'package:flutter/material.dart';
import 'package:onfinance_consenzy/onfinance_consenzy.dart';

import '../session/app_session.dart';
import '../widgets/common.dart';

/// The request types this screen files headlessly (nomination is in the guardian journey).
enum RightsRequestKind { access, correction, erasure, grievance }

/// Builds the SDK's typed request from the form values.
DataRequest buildRightsRequest(
  RightsRequestKind kind, {
  String? note,
  String fieldName = '',
  String fieldValue = '',
  String? reason,
  String description = '',
  String? relatedRequestId,
}) =>
    switch (kind) {
      RightsRequestKind.access => AccessRequest(note: note),
      RightsRequestKind.correction => CorrectionRequest(fields: {fieldName.trim(): fieldValue.trim()}, note: note),
      RightsRequestKind.erasure => ErasureRequest(reason: reason),
      RightsRequestKind.grievance => GrievanceRequest(description: description, relatedRequestId: relatedRequestId),
    };

const channelLabels = {
  'app': 'this app',
  'web': 'the website',
  'whatsapp': 'WhatsApp',
  'email': 'email',
  'sms': 'SMS',
  'phone': 'phone',
  'branch': 'a branch',
  'other': 'another channel',
};

class RightsRequestsScreen extends StatelessWidget {
  const RightsRequestsScreen({super.key, required this.appSession});

  final AppSession appSession;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('My data rights'),
          bottom: const TabBar(tabs: [Tab(text: 'File & track'), Tab(text: 'SDK form')]),
        ),
        body: TabBarView(children: [
          FileAndTrackRequests(appSession: appSession),
          Builder(
            builder: (context) => RightsRequestForm(
              controller: appSession.controller,
              showPastRequests: true,
              onSubmitted: (r) => ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Request received, due ${r.dueAt.toLocal().toString().substring(0, 10)}')),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class FileAndTrackRequests extends StatefulWidget {
  const FileAndTrackRequests({super.key, required this.appSession});

  final AppSession appSession;

  @override
  State<FileAndTrackRequests> createState() => _FileAndTrackRequestsState();
}

class _FileAndTrackRequestsState extends State<FileAndTrackRequests> {
  ConsentSession get _session => widget.appSession.session;

  RightsRequestKind _kind = RightsRequestKind.access;
  final _note = TextEditingController(text: 'Please send a summary of my data');
  final _fieldName = TextEditingController(text: 'address_line1');
  final _fieldValue = TextEditingController(text: '12 MG Road');
  final _reason = TextEditingController(text: 'Closing my account');
  final _description = TextEditingController(text: 'My erasure request has not been completed');
  String? _relatedRequestId;

  List<DataRequestRecord> _requests = const [];
  Object? _error;
  String? _notice;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    for (final c in [_note, _fieldName, _fieldValue, _reason, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  // GET /v1/me/data-requests: newest first, including requests the bank recorded from other channels.
  Future<void> _refresh() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final requests = await _session.listDataRequests();
      if (mounted) setState(() => _requests = requests);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // POST /v1/me/data-requests. Throws ArgumentError before any network call when the details are invalid.
  Future<void> _file() async {
    final request = buildRightsRequest(
      _kind,
      note: _note.text,
      fieldName: _fieldName.text,
      fieldValue: _fieldValue.text,
      reason: _reason.text,
      description: _description.text,
      relatedRequestId: _relatedRequestId,
    );
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final record = await _session.fileDataRequest(request);
      if (!mounted) return;
      setState(() => _notice = 'Filed ${record.requestType} request ${record.id.substring(0, 8)}…, '
          'due ${record.dueAt.toLocal().toString().substring(0, 10)}');
      await _refresh();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String label, String key, {int maxLines = 1}) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextField(
          key: Key(key),
          controller: c,
          maxLines: maxLines,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        const SectionTitle('File a request'),
        SegmentedButton<RightsRequestKind>(
          segments: [
            for (final k in RightsRequestKind.values)
              ButtonSegment(value: k, label: Text(k.name, key: Key('kind-${k.name}'))),
          ],
          selected: {_kind},
          onSelectionChanged: (s) => setState(() => _kind = s.first),
        ),
        ...switch (_kind) {
          RightsRequestKind.access => [_field(_note, 'Note (optional)', 'note')],
          RightsRequestKind.correction => [
              _field(_fieldName, 'Field (lower_snake_case)', 'field-name'),
              _field(_fieldValue, 'Corrected value', 'field-value'),
            ],
          RightsRequestKind.erasure => [_field(_reason, 'Reason (optional)', 'reason')],
          RightsRequestKind.grievance => [
              _field(_description, 'What went wrong?', 'description', maxLines: 3),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: InputDecorator(
                  decoration:
                      const InputDecoration(labelText: 'About request (optional)', border: OutlineInputBorder()),
                  child: DropdownButton<String?>(
                    key: const Key('related-request'),
                    value: _relatedRequestId,
                    isExpanded: true,
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('None')),
                      for (final r in _requests)
                        DropdownMenuItem(value: r.id, child: Text('${r.requestType} · ${r.id.substring(0, 8)}')),
                    ],
                    onChanged: (v) => setState(() => _relatedRequestId = v),
                  ),
                ),
              ),
            ],
        },
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('file-request'),
          onPressed: _busy ? null : _file,
          child: Text('File ${_kind.name} request'),
        ),
        if (_notice != null) MessageCard(key: const Key('filed'), text: _notice!, icon: Icons.check_circle_outline),
        if (_error != null) MessageCard(text: describeError(_error!), error: true),
        Row(children: [
          const Expanded(child: SectionTitle('Your requests')),
          OutlinedButton(
              key: const Key('refresh-requests'), onPressed: _busy ? null : _refresh, child: const Text('Refresh')),
        ]),
        if (_busy) const LinearProgressIndicator(),
        for (final r in _requests)
          Card(
            key: Key('request-${r.id}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(r.requestType, style: theme.textTheme.titleSmall)),
                  Chip(label: Text(r.status.replaceAll('_', ' ')), visualDensity: VisualDensity.compact),
                ]),
                Text('Received via ${channelLabels[r.channel] ?? r.channel ?? 'this app'}'
                    '${r.channelReference == null ? '' : ' (ref ${r.channelReference})'}'),
                Text('Received ${formatDate(r.receivedAt)} · due ${r.dueAt.toLocal().toString().substring(0, 10)}'),
                if (r.closedAt != null) Text('Closed ${formatDate(r.closedAt!)}'),
                if (r.response?['summary'] != null) Text('${r.response!['summary']}', style: theme.textTheme.bodySmall),
              ]),
            ),
          ),
        if (_requests.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Demo requests move to in_progress after 20 s and completed after 60 s. Refresh to see it.',
                style: theme.textTheme.bodySmall),
          ),
      ]),
    );
  }
}
