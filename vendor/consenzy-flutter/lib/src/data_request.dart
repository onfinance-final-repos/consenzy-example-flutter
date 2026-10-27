// Copyright 2026 OnFinance. SPDX-License-Identifier: Apache-2.0

import 'package:flutter/foundation.dart';

final _fieldKey = RegExp(r'^[a-z][a-z0-9_]{0,63}$');
final _phone = RegExp(r'^\+[1-9][0-9]{6,14}$');
final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
final _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

String? _clean(String? v) {
  final t = v?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

void _maxLen(List<String> errors, String field, String? value, int max) {
  if (value != null && value.length > max) errors.add('$field must be at most $max characters');
}

/// A Data Principal rights request (DPDP Act ss.11-14), one subclass per
/// `request_type` with the details the API accepts for it (`DETAILS_BY_TYPE`).
///
/// Optional text fields that are blank are omitted from the payload.
@immutable
sealed class DataRequest {
  const DataRequest();

  /// The API's `request_type`.
  String get requestType;

  /// The typed `details` object.
  Map<String, Object?> detailsJson();

  /// Client-side checks that mirror the server's validation. Empty when valid.
  List<String> validate();

  Map<String, Object?> toJson() => {'request_type': requestType, 'details': detailsJson()};
}

/// s.11: a summary of the personal data processed and processing activities.
final class AccessRequest extends DataRequest {
  const AccessRequest({this.note});

  final String? note;

  @override
  String get requestType => 'access';

  @override
  Map<String, Object?> detailsJson() => {if (_clean(note) != null) 'note': _clean(note)};

  @override
  List<String> validate() {
    final errors = <String>[];
    _maxLen(errors, 'note', _clean(note), 1000);
    return errors;
  }
}

/// Which s.12(1)-(2) right a [CorrectionRequest] exercises.
enum CorrectionKind { correction, completion, updating }

/// s.12(1)-(2): correct, complete or update personal data.
///
/// [fields] maps a field name (`^[a-z][a-z0-9_]{0,63}$`, e.g. `address_line1`)
/// to its corrected value. Between 1 and 50 fields.
final class CorrectionRequest extends DataRequest {
  const CorrectionRequest({required this.fields, this.note, this.kind = CorrectionKind.correction});

  final Map<String, Object?> fields;
  final String? note;
  final CorrectionKind kind;

  @override
  String get requestType => kind.name;

  @override
  Map<String, Object?> detailsJson() => {
        'fields': Map<String, Object?>.of(fields),
        if (_clean(note) != null) 'note': _clean(note),
      };

  @override
  List<String> validate() {
    final errors = <String>[];
    if (fields.isEmpty) errors.add('at least one field is required');
    if (fields.length > 50) errors.add('at most 50 fields');
    for (final k in fields.keys) {
      if (!_fieldKey.hasMatch(k)) errors.add('invalid field name "$k" (use lower_snake_case)');
    }
    _maxLen(errors, 'note', _clean(note), 1000);
    return errors;
  }
}

/// s.12(3): erasure, unless retention is required for the purpose or by law.
final class ErasureRequest extends DataRequest {
  const ErasureRequest({this.reason});

  final String? reason;

  @override
  String get requestType => 'erasure';

  @override
  Map<String, Object?> detailsJson() => {if (_clean(reason) != null) 'reason': _clean(reason)};

  @override
  List<String> validate() {
    final errors = <String>[];
    _maxLen(errors, 'reason', _clean(reason), 1000);
    return errors;
  }
}

/// s.13: grievance redressal. [relatedRequestId] must be one of this
/// principal's own earlier requests.
final class GrievanceRequest extends DataRequest {
  const GrievanceRequest({required this.description, this.relatedRequestId});

  final String description;
  final String? relatedRequestId;

  @override
  String get requestType => 'grievance';

  @override
  Map<String, Object?> detailsJson() => {
        'description': description.trim(),
        if (_clean(relatedRequestId) != null) 'related_request_id': _clean(relatedRequestId),
      };

  @override
  List<String> validate() {
    final errors = <String>[];
    if (_clean(description) == null) errors.add('description is required');
    _maxLen(errors, 'description', _clean(description), 4000);
    final rel = _clean(relatedRequestId);
    if (rel != null && !_uuid.hasMatch(rel)) errors.add('related_request_id must be a UUID');
    return errors;
  }
}

/// s.14: nominate someone to exercise rights on death or incapacity.
/// At least one of [nomineeEmail] or [nomineePhone] (E.164, e.g.
/// `+919812345678`) is required.
final class NominationRequest extends DataRequest {
  const NominationRequest({
    required this.nomineeName,
    required this.relationship,
    this.nomineeEmail,
    this.nomineePhone,
  });

  final String nomineeName;
  final String relationship;
  final String? nomineeEmail;
  final String? nomineePhone;

  @override
  String get requestType => 'nomination';

  @override
  Map<String, Object?> detailsJson() => {
        'nominee_name': nomineeName.trim(),
        'relationship': relationship.trim(),
        if (_clean(nomineeEmail) != null) 'nominee_email': _clean(nomineeEmail),
        if (_clean(nomineePhone) != null) 'nominee_phone': _clean(nomineePhone),
      };

  @override
  List<String> validate() {
    final errors = <String>[];
    if (_clean(nomineeName) == null) errors.add('nominee_name is required');
    _maxLen(errors, 'nominee_name', _clean(nomineeName), 200);
    if (_clean(relationship) == null) errors.add('relationship is required');
    _maxLen(errors, 'relationship', _clean(relationship), 128);
    final email = _clean(nomineeEmail);
    final phone = _clean(nomineePhone);
    if (email == null && phone == null) errors.add('nominee_email or nominee_phone is required');
    if (email != null && !_email.hasMatch(email)) errors.add('nominee_email is not a valid email address');
    if (phone != null && !_phone.hasMatch(phone)) {
      errors.add('nominee_phone must be in E.164 format, e.g. +919812345678');
    }
    return errors;
  }
}
