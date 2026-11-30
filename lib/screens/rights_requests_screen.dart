// Data Principal rights (DPDP ss.11-14): the forms behind Privacy → "Your rights", and the rows of "My requests".
//
// Each form builds the SDK's typed request (AccessRequest, CorrectionRequest, ErasureRequest, GrievanceRequest,
// NominationRequest) and files it with ConsentSession.fileDataRequest (validated on the device first,
// Idempotency-Key set by the SDK). ConsentSession.listDataRequests tracks status, the channel the request came in on
// (including WhatsApp) and the statutory reply date.

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:onfinance_consenzy/onfinance_consenzy.dart';

import '../session/account.dart';
import '../theme/brand.dart';
import '../util/format.dart';
import '../widgets/common.dart';

/// The request types filed with [buildRightsRequest] (nomination has its own form fields).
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

/// The rows under Privacy → "Your rights".
enum PrivacyRight {
  access('Get a copy of my data', Icons.download_outlined),
  correction('Correct my details', Icons.edit_outlined),
  erasure('Erase my data', Icons.delete_outline),
  grievance('Raise a grievance', Icons.support_agent_outlined),
  nomination('Nominate someone', Icons.person_add_alt_1_outlined);

  const PrivacyRight(this.label, this.icon);

  final String label;
  final IconData icon;
}

const requestTypeLabels = {
  'access': 'Access request',
  'correction': 'Correction request',
  'completion': 'Completion request',
  'updating': 'Update request',
  'erasure': 'Erasure request',
  'grievance': 'Grievance',
  'nomination': 'Nomination',
};

const channelLabels = {
  'app': 'app',
  'web': 'web',
  'whatsapp': 'WhatsApp',
  'email': 'email',
  'sms': 'SMS',
  'phone': 'phone',
  'branch': 'branch',
  'other': 'another channel',
};

/// Opens the form for [right]. Resolves with the filed request, or null when dismissed.
Future<DataRequestRecord?> showRightsRequestSheet(BuildContext context, Account account, PrivacyRight right) =>
    showModalBottomSheet<DataRequestRecord>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => RightsRequestSheet(account: account, right: right),
    );

class RightsRequestSheet extends StatefulWidget {
  const RightsRequestSheet({super.key, required this.account, required this.right});

  final Account account;
  final PrivacyRight right;

  @override
  State<RightsRequestSheet> createState() => _RightsRequestSheetState();
}

class _RightsRequestSheetState extends State<RightsRequestSheet> {
  final _form = GlobalKey<FormState>();
  final _a = TextEditingController(); // note / field name / reason / description / nominee name
  final _b = TextEditingController(); // new value / relationship
  final _c = TextEditingController(); // nominee email
  final _d = TextEditingController(); // nominee phone
  bool _sending = false;
  Object? _error;

  @override
  void dispose() {
    for (final c in [_a, _b, _c, _d]) {
      c.dispose();
    }
    super.dispose();
  }

  DataRequest _request() => switch (widget.right) {
        PrivacyRight.access => buildRightsRequest(RightsRequestKind.access, note: _a.text),
        PrivacyRight.correction => buildRightsRequest(
            RightsRequestKind.correction,
            fieldName: toFieldKey(_a.text), // "Address line 1" → address_line_1
            fieldValue: _b.text,
          ),
        PrivacyRight.erasure => buildRightsRequest(RightsRequestKind.erasure, reason: _a.text),
        PrivacyRight.grievance => buildRightsRequest(RightsRequestKind.grievance, description: _a.text),
        PrivacyRight.nomination => NominationRequest(
            nomineeName: _a.text,
            relationship: _b.text,
            nomineeEmail: _c.text,
            nomineePhone: toE164(_d.text),
          ),
      };

  // POST /v1/me/data-requests. The SDK throws ArgumentError before any network call when the details are invalid.
  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final record = await widget.account.session.session.fileDataRequest(_request());
      if (mounted) Navigator.of(context).pop(record);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

  Widget _field(
    TextEditingController c,
    String label,
    String key, {
    bool required = false,
    int maxLines = 1,
    String? hint,
    String? helper,
    TextInputType? keyboard,
    String? Function(String?)? validator,
  }) =>
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextFormField(
          key: Key(key),
          controller: c,
          minLines: maxLines > 1 ? 3 : 1,
          maxLines: maxLines,
          keyboardType: keyboard,
          textCapitalization: keyboard == null ? TextCapitalization.sentences : TextCapitalization.none,
          autocorrect: keyboard == null,
          validator: validator ?? (required ? _required : null),
          decoration: InputDecoration(labelText: label, hintText: hint, helperText: helper, helperMaxLines: 2),
        ),
      );

  String? _nomineeContact(String? _) {
    if (_c.text.trim().isEmpty && _d.text.trim().isEmpty) return 'Add an email or a phone number';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final right = widget.right;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              TintIcon(right.icon, size: 40, iconSize: 20),
              const SizedBox(width: 12),
              Expanded(child: Semantics(header: true, child: Text(right.label, style: AppText.headline))),
            ]),
            const SizedBox(height: 4),
            ...switch (right) {
              PrivacyRight.access => [_field(_a, 'Note (optional)', 'access-note', maxLines: 4)],
              PrivacyRight.correction => [
                  _field(_a, 'Field name', 'correction-field', required: true, hint: 'e.g. Address'),
                  _field(_b, 'New value', 'correction-value', required: true),
                ],
              PrivacyRight.erasure => [
                  const SizedBox(height: 12),
                  const WarningCard(
                    'Some data must be kept by law, e.g. KYC records.',
                    key: Key('erasure-warning'),
                    icon: Icons.info_outline,
                  ),
                  _field(_a, 'Reason (optional)', 'erasure-reason', maxLines: 3),
                ],
              PrivacyRight.grievance => [
                  _field(_a, 'Description', 'grievance-description', required: true, maxLines: 5),
                ],
              PrivacyRight.nomination => [
                  _field(_a, 'Nominee name', 'nominee-name', required: true),
                  _field(_b, 'Relationship', 'nominee-relationship', required: true, hint: 'e.g. Sister'),
                  _field(_c, 'Email (optional)', 'nominee-email', keyboard: TextInputType.emailAddress),
                  _field(
                    _d,
                    'Phone (optional)',
                    'nominee-phone',
                    keyboard: TextInputType.phone,
                    helper: 'We need an email or a phone number to reach your nominee.',
                    validator: _nomineeContact,
                  ),
                ],
            },
            if (_error != null) ErrorText('Not sent. ${describeError(_error!)}'),
            const SizedBox(height: 20),
            PrimaryButton(key: const Key('send-request'), label: 'Send request', busy: _sending, onPressed: _send),
          ]),
        ),
      ),
    );
  }
}

/// One row of "My requests": type, channel, reply date and a status pill.
class RequestRow extends StatelessWidget {
  const RequestRow({super.key, required this.request});

  final DataRequestRecord request;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final channel = channelLabels[r.channel] ?? r.channel ?? 'app';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              requestTypeLabels[r.requestType] ?? humanise(r.requestType),
              style: AppText.body.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Text(
              'via $channel · Reply due ${formatDay(r.dueAt)}',
              style: AppText.caption.copyWith(color: Palette.secondary),
            ),
          ]),
        ),
        const SizedBox(width: 12),
        StatusPill(status: r.status),
      ]),
    );
  }
}

/// Received = neutral, In progress = warning, Completed = success, Rejected/Withdrawn = danger.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) => switch (status) {
        'received' => const Pill('Received', foreground: Palette.text, background: Palette.hairline),
        'in_progress' => const Pill.warning('In progress'),
        'awaiting_principal' => const Pill.warning('Waiting for you'),
        'completed' => const Pill('Completed', foreground: Palette.successText, background: Palette.successBg),
        'rejected' => const Pill('Rejected', foreground: Palette.dangerText, background: Palette.dangerBg),
        'withdrawn' => const Pill('Withdrawn', foreground: Palette.dangerText, background: Palette.dangerBg),
        _ => Pill(humanise(status), foreground: Palette.text, background: Palette.hairline),
      };
}
