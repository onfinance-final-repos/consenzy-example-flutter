// Copyright 2026 OnFinance. SPDX-License-Identifier: Apache-2.0

import 'package:flutter/material.dart';

import '../controller.dart';
import '../data_request.dart';
import '../exceptions.dart';
import '../models.dart';
import 'strings.dart';

/// A form for filing a Data Principal rights request (DPDP ss.11-14). The
/// fields shown follow the selected request type.
///
/// The form is replaced by a short message when the session lacks
/// `requests:write`; the optional past-requests list needs `requests:read`
/// and is hidden (and never fetched) without it.
class RightsRequestForm extends StatefulWidget {
  const RightsRequestForm({super.key, required this.controller, this.onSubmitted, this.showPastRequests = false});

  final ConsentController controller;
  final ValueChanged<DataRequestRecord>? onSubmitted;

  /// Also list the customer's past requests below the form.
  final bool showPastRequests;

  /// The `channel` values a filed request can carry (see [DataRequestRecord.channel]).
  static const channels = ['app', 'web', 'email', 'whatsapp', 'sms', 'phone', 'branch', 'other'];

  static const requestTypes = ['access', 'correction', 'completion', 'updating', 'erasure', 'grievance', 'nomination'];

  @override
  State<RightsRequestForm> createState() => _RightsRequestFormState();
}

class _RightsRequestFormState extends State<RightsRequestForm> {
  final _formKey = GlobalKey<FormState>();
  String _type = 'access';
  final _text = <String, TextEditingController>{};
  final _fields = <(TextEditingController, TextEditingController)>[];

  TextEditingController _ctl(String name) => _text.putIfAbsent(name, TextEditingController.new);
  String? _val(String name) => _text[name]?.text;

  @override
  void initState() {
    super.initState();
    _addField();
    _init();
  }

  Future<void> _init() async {
    final c = widget.controller;
    await c.ensureMe();
    if (!widget.showPastRequests || !mounted) return;
    try {
      await c.refreshDataRequests();
    } on ConsentException {
      // Surfaced via controller.error.
    }
  }

  void _addField() => setState(() => _fields.add((TextEditingController(), TextEditingController())));

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    for (final (k, v) in _fields) {
      k.dispose();
      v.dispose();
    }
    super.dispose();
  }

  DataRequest _build() => switch (_type) {
        'access' => AccessRequest(note: _val('note')),
        'correction' || 'completion' || 'updating' => CorrectionRequest(
            kind: CorrectionKind.values.byName(_type),
            fields: {
              for (final (k, v) in _fields)
                if (k.text.trim().isNotEmpty) k.text.trim(): v.text.trim(),
            },
            note: _val('note'),
          ),
        'erasure' => ErasureRequest(reason: _val('reason')),
        'grievance' => GrievanceRequest(description: _val('description') ?? '', relatedRequestId: _val('related')),
        _ => NominationRequest(
            nomineeName: _val('nomineeName') ?? '',
            relationship: _val('relationship') ?? '',
            nomineeEmail: _val('nomineeEmail'),
            nomineePhone: _val('nomineePhone'),
          ),
      };

  Future<void> _submit(ConsentStrings s) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final request = _build();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final errors = request.validate();
    if (errors.isNotEmpty) {
      messenger?.showSnackBar(SnackBar(content: Text(errors.join('\n'))));
      return;
    }
    try {
      final record = await widget.controller.fileRequest(request);
      messenger?.showSnackBar(SnackBar(content: Text(s.format('submitted', {'id': record.id}))));
      widget.onSubmitted?.call(record);
    } on ConsentException catch (e) {
      final text = switch (e) {
        ConsentApiException(isForbidden: true) => s['requestsUnavailable'],
        ConsentApiException() => e.message,
        _ => '$e',
      };
      messenger?.showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Widget _field(String name, String label,
      {int maxLines = 1, int? maxLength, bool required = false, ConsentStrings? s, TextInputType? keyboard}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        key: Key('cdm-field-$name'),
        controller: _ctl(name),
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: keyboard,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        validator: required ? (v) => (v == null || v.trim().isEmpty) ? s!['required'] : null : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final s = ConsentStrings.of(widget.controller.language);
        final busy = widget.controller.busy;
        final fields = <Widget>[
          switch (_type) {
            'access' => _field('note', s['note'], maxLines: 3, maxLength: 1000),
            'erasure' => _field('reason', s['reason'], maxLines: 3, maxLength: 1000),
            'grievance' => Column(children: [
                _field('description', s['description'], maxLines: 5, maxLength: 4000, required: true, s: s),
                _field('related', s['relatedRequest']),
              ]),
            'nomination' => Column(children: [
                _field('nomineeName', s['nomineeName'], maxLength: 200, required: true, s: s),
                _field('relationship', s['relationship'], maxLength: 128, required: true, s: s),
                _field('nomineeEmail', s['nomineeEmail'], keyboard: TextInputType.emailAddress),
                _field('nomineePhone', s['nomineePhone'], keyboard: TextInputType.phone),
              ]),
            _ => Column(children: [
                for (final (i, (k, v)) in _fields.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(children: [
                      Expanded(
                        child: TextFormField(
                          key: Key('cdm-fieldname-$i'),
                          controller: k,
                          decoration: InputDecoration(labelText: s['fieldName'], border: const OutlineInputBorder()),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          key: Key('cdm-fieldvalue-$i'),
                          controller: v,
                          decoration: InputDecoration(labelText: s['fieldValue'], border: const OutlineInputBorder()),
                        ),
                      ),
                      if (_fields.length > 1)
                        IconButton(
                          tooltip: s['removeField'],
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () => setState(() {
                            final (rk, rv) = _fields.removeAt(i);
                            rk.dispose();
                            rv.dispose();
                          }),
                        ),
                    ]),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _fields.length >= 50 ? null : _addField,
                    icon: const Icon(Icons.add),
                    label: Text(s['addField']),
                  ),
                ),
                _field('note', s['note'], maxLines: 3, maxLength: 1000),
              ]),
          },
        ];

        final c = widget.controller;
        final theme = Theme.of(context);
        final loc = MaterialLocalizations.of(context);
        return Form(
          key: _formKey,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            if (c.isActingAsGuardian)
              ListTile(
                key: const Key('cdm-acting-as-guardian'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.family_restroom),
                title: Text(s.format('actingAsGuardian', {'name': c.me!.externalRef})),
              ),
            if (c.canFileRequests)
              ..._formFields(s, busy, fields)
            else
              ListTile(
                key: const Key('cdm-requests-unavailable'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.lock_outline),
                title: Text(s['requestsUnavailable']),
              ),
            if (widget.showPastRequests && c.canReadRequests) ...[
              const SizedBox(height: 16),
              Semantics(header: true, child: Text(s['pastRequests'], style: theme.textTheme.titleMedium)),
              if (c.dataRequests.isEmpty) ListTile(contentPadding: EdgeInsets.zero, title: Text(s['noPastRequests'])),
              for (final r in c.dataRequests)
                ListTile(
                  key: Key('cdm-past-request-${r.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(s['type.${r.requestType}']),
                  subtitle: Text([
                    s.format('requestStatus', {
                      'd': loc.formatMediumDate(r.receivedAt.toLocal()),
                      'status': r.status.replaceAll('_', ' '),
                    }),
                    if (r.channel != null)
                      s[RightsRequestForm.channels.contains(r.channel) ? 'channel.${r.channel}' : 'channel.other'],
                  ].join(' · ')),
                ),
            ],
            const SizedBox(height: 12),
            Center(child: Text(s['footer'], style: theme.textTheme.labelSmall)),
          ]),
        );
      },
    );
  }

  List<Widget> _formFields(ConsentStrings s, bool busy, List<Widget> fields) => [
        DropdownButtonFormField<String>(
          key: const Key('cdm-request-type'),
          // `initialValue` replaces this only from Flutter 3.33; keep 3.22+ support.
          // ignore: deprecated_member_use
          value: _type,
          decoration: InputDecoration(labelText: s['requestType'], border: const OutlineInputBorder()),
          items: [
            for (final t in RightsRequestForm.requestTypes) DropdownMenuItem(value: t, child: Text(s['type.$t'])),
          ],
          onChanged: busy ? null : (v) => setState(() => _type = v!),
        ),
        const SizedBox(height: 16),
        ...fields,
        FilledButton(
          key: const Key('cdm-submit-request'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: busy ? null : () => _submit(s),
          child: Text(s['submit']),
        ),
      ];
}
