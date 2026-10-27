// Copyright 2026 OnFinance. SPDX-License-Identifier: Apache-2.0

import 'package:flutter/foundation.dart';

/// Languages a notice can be published in: English plus the 22 languages of
/// the Eighth Schedule (DPDP Act s.5(3)).
const List<String> supportedNoticeLanguages = [
  'en', 'as', 'bn', 'brx', 'doi', 'gu', 'hi', 'kn', 'ks', 'kok', 'mai', 'ml', //
  'mni', 'mr', 'ne', 'or', 'pa', 'sa', 'sat', 'sd', 'ta', 'te', 'ur',
];

DateTime _date(Object? v) => DateTime.parse(v! as String);
DateTime? _dateOrNull(Object? v) => v == null ? null : DateTime.parse(v as String);
String? _isoOrNull(DateTime? v) => v?.toUtc().toIso8601String();
Map<String, Object?> _map(Object? v) => (v as Map).cast<String, Object?>();

/// Capabilities a principal session can hold (`MeOut.capabilities`). The
/// minting backend narrows a session to a subset of these; the server may add
/// new values, which the SDK keeps but does not interpret.
abstract final class SessionCapability {
  /// Give or withdraw consent (`POST /v1/me/consents`, `.../withdraw`).
  static const consentsWrite = 'consents:write';

  /// File a rights request (`POST /v1/me/data-requests`).
  static const requestsWrite = 'requests:write';

  /// List past rights requests (`GET /v1/me/data-requests`).
  static const requestsRead = 'requests:read';

  static const all = [consentsWrite, requestsWrite, requestsRead];
}

/// Who the principal session was minted for (`MeOut.acting_as`).
abstract final class ActingAs {
  static const dataPrincipal = 'data_principal';

  /// A parent or lawful guardian of a child or a person with disability
  /// (DPDP s.9, s.2(j)). Only such a session can give consent for them.
  static const guardian = 'guardian';
}

/// `GET /v1/me`: the Data Principal the session belongs to.
@immutable
class Me {
  const Me({
    required this.principalId,
    required this.externalRef,
    required this.preferredLanguage,
    required this.actsThroughGuardian,
    required this.guardianVerified,
    this.actingAs = ActingAs.dataPrincipal,
    this.capabilities = SessionCapability.all,
  });

  /// Tolerates servers that predate `acting_as` / `capabilities` (read as
  /// `data_principal` with every capability, which is what they enforced) and
  /// keeps unknown future values verbatim.
  factory Me.fromJson(Map<String, Object?> json) {
    final actingAs = json['acting_as'];
    final caps = json['capabilities'];
    return Me(
      principalId: json['principal_id']! as String,
      externalRef: json['external_ref']! as String,
      preferredLanguage: json['preferred_language']! as String,
      actsThroughGuardian: json['acts_through_guardian']! as bool,
      guardianVerified: json['guardian_verified']! as bool,
      actingAs: actingAs is String ? actingAs : ActingAs.dataPrincipal,
      capabilities: caps is List ? List.unmodifiable(caps.whereType<String>()) : SessionCapability.all,
    );
  }

  final String principalId;
  final String externalRef;
  final String preferredLanguage;

  /// True for a child or a person with disability (DPDP s.9, s.2(j)): consent
  /// is given by the lawful guardian.
  final bool actsThroughGuardian;
  final bool guardianVerified;

  /// `data_principal` or `guardian` (see [ActingAs]); unknown values are kept.
  final String actingAs;

  /// What this session may do (see [SessionCapability]). Reading the profile,
  /// notice and own consents needs no capability.
  final List<String> capabilities;

  bool get isActingAsGuardian => actingAs == ActingAs.guardian;

  /// Whether the session may give or withdraw consent (`consents:write`).
  bool get canGiveConsent => capabilities.contains(SessionCapability.consentsWrite);

  /// Whether the session may file rights requests (`requests:write`).
  bool get canFileRequests => capabilities.contains(SessionCapability.requestsWrite);

  /// Whether the session may list past rights requests (`requests:read`).
  bool get canReadRequests => capabilities.contains(SessionCapability.requestsRead);

  /// True when consent for this principal can only be given through a
  /// guardian session and this session is not one: a grant would get a 422.
  bool get needsGuardianSession => actsThroughGuardian && !isActingAsGuardian;

  Map<String, Object?> toJson() => {
        'principal_id': principalId,
        'external_ref': externalRef,
        'preferred_language': preferredLanguage,
        'acts_through_guardian': actsThroughGuardian,
        'guardian_verified': guardianVerified,
        'acting_as': actingAs,
        'capabilities': capabilities,
      };

  @override
  bool operator ==(Object other) =>
      other is Me &&
      other.principalId == principalId &&
      other.externalRef == externalRef &&
      other.preferredLanguage == preferredLanguage &&
      other.actsThroughGuardian == actsThroughGuardian &&
      other.guardianVerified == guardianVerified &&
      other.actingAs == actingAs &&
      listEquals(other.capabilities, capabilities);

  @override
  int get hashCode => Object.hash(
        principalId,
        externalRef,
        preferredLanguage,
        actsThroughGuardian,
        guardianVerified,
        actingAs,
        Object.hashAll(capabilities),
      );
}

/// One specified purpose listed on a notice.
@immutable
class NoticePurpose {
  const NoticePurpose({
    required this.id,
    required this.code,
    required this.name,
    required this.description,
    required this.dataCategories,
    this.retentionDays,
  });

  factory NoticePurpose.fromJson(Map<String, Object?> json) => NoticePurpose(
        id: json['id']! as String,
        code: json['code']! as String,
        name: json['name']! as String,
        description: json['description']! as String,
        dataCategories: List.unmodifiable((json['data_categories']! as List).cast<String>()),
        retentionDays: json['retention_days'] as int?,
      );

  final String id;
  final String code;
  final String name;
  final String description;
  final List<String> dataCategories;
  final int? retentionDays;

  Map<String, Object?> toJson() => {
        'id': id,
        'code': code,
        'name': name,
        'description': description,
        'data_categories': dataCategories,
        'retention_days': retentionDays,
      };

  @override
  bool operator ==(Object other) =>
      other is NoticePurpose && other.id == id && other.code == code && other.name == name;

  @override
  int get hashCode => Object.hash(id, code, name);
}

/// `GET /v1/me/notice`: the latest consent notice in a language.
@immutable
class Notice {
  const Notice({
    required this.id,
    required this.version,
    required this.language,
    required this.title,
    required this.body,
    required this.purposes,
  });

  factory Notice.fromJson(Map<String, Object?> json) => Notice(
        id: json['id']! as String,
        version: json['version']! as int,
        language: json['language']! as String,
        title: json['title']! as String,
        body: json['body']! as String,
        purposes: List.unmodifiable((json['purposes']! as List).map((p) => NoticePurpose.fromJson(_map(p)))),
      );

  final String id;
  final int version;

  /// The language actually served; the API falls back to English when the
  /// requested language has no published notice.
  final String language;
  final String title;
  final String body;

  /// Purposes that need consent (legitimate-use purposes are not listed).
  final List<NoticePurpose> purposes;

  Map<String, Object?> toJson() => {
        'id': id,
        'version': version,
        'language': language,
        'title': title,
        'body': body,
        'purposes': [for (final p in purposes) p.toJson()],
      };

  @override
  bool operator ==(Object other) =>
      other is Notice && other.id == id && other.version == version && other.language == language;

  @override
  int get hashCode => Object.hash(id, version, language);
}

/// A per-purpose consent artefact (`MeConsentOut`).
@immutable
class Consent {
  const Consent({
    required this.id,
    required this.principalId,
    required this.purposeId,
    required this.purposeCode,
    required this.noticeId,
    required this.status,
    required this.channel,
    required this.givenAt,
    required this.createdAt,
    required this.updatedAt,
    this.consentManagerRef,
    this.expiresAt,
    this.withdrawnAt,
    this.withdrawalReason,
  });

  factory Consent.fromJson(Map<String, Object?> json) => Consent(
        id: json['id']! as String,
        principalId: json['principal_id']! as String,
        purposeId: json['purpose_id']! as String,
        purposeCode: json['purpose_code']! as String,
        noticeId: json['notice_id']! as String,
        status: json['status']! as String,
        channel: json['channel']! as String,
        consentManagerRef: json['consent_manager_ref'] as String?,
        givenAt: _date(json['given_at']),
        expiresAt: _dateOrNull(json['expires_at']),
        withdrawnAt: _dateOrNull(json['withdrawn_at']),
        withdrawalReason: json['withdrawal_reason'] as String?,
        createdAt: _date(json['created_at']),
        updatedAt: _date(json['updated_at']),
      );

  final String id;
  final String principalId;
  final String purposeId;
  final String purposeCode;
  final String noticeId;

  /// `active`, `withdrawn` or `superseded`.
  final String status;
  final String channel;
  final String? consentManagerRef;
  final DateTime givenAt;
  final DateTime? expiresAt;
  final DateTime? withdrawnAt;
  final String? withdrawalReason;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isActive => status == 'active';

  Map<String, Object?> toJson() => {
        'id': id,
        'principal_id': principalId,
        'purpose_id': purposeId,
        'purpose_code': purposeCode,
        'notice_id': noticeId,
        'status': status,
        'channel': channel,
        'consent_manager_ref': consentManagerRef,
        'given_at': givenAt.toUtc().toIso8601String(),
        'expires_at': _isoOrNull(expiresAt),
        'withdrawn_at': _isoOrNull(withdrawnAt),
        'withdrawal_reason': withdrawalReason,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  @override
  bool operator ==(Object other) =>
      other is Consent && other.id == id && other.status == status && other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, status, updatedAt);
}

/// A filed Data Principal rights request (`DataRequestOut`).
@immutable
class DataRequestRecord {
  const DataRequestRecord({
    required this.id,
    required this.principalId,
    required this.requestType,
    required this.status,
    required this.details,
    required this.dueAt,
    required this.receivedAt,
    required this.createdAt,
    required this.updatedAt,
    this.response,
    this.assignedTo,
    this.closedAt,
    this.channel,
    this.channelReference,
  });

  factory DataRequestRecord.fromJson(Map<String, Object?> json) => DataRequestRecord(
        id: json['id']! as String,
        principalId: json['principal_id']! as String,
        requestType: json['request_type']! as String,
        status: json['status']! as String,
        channel: json['channel'] as String?,
        channelReference: json['channel_reference'] as String?,
        details: Map.unmodifiable(_map(json['details'] ?? const <String, Object?>{})),
        response: json['response'] == null ? null : Map.unmodifiable(_map(json['response'])),
        assignedTo: json['assigned_to'] as String?,
        dueAt: _date(json['due_at']),
        receivedAt: _date(json['received_at']),
        closedAt: _dateOrNull(json['closed_at']),
        createdAt: _date(json['created_at']),
        updatedAt: _date(json['updated_at']),
      );

  final String id;
  final String principalId;

  /// `access`, `correction`, `completion`, `updating`, `erasure`, `grievance`
  /// or `nomination`.
  final String requestType;

  /// `received`, `in_progress`, `awaiting_principal`, `completed`, `rejected`
  /// or `withdrawn`.
  final String status;

  /// Where the request came in: `app` or `web` when filed by the principal
  /// through a session, or `email`, `whatsapp`, `sms`, `phone`, `branch` or
  /// `other` when the organisation's backend recorded it. Null from servers
  /// older than this field.
  final String? channel;

  /// An opaque id from that channel (a message id or ticket number), if the
  /// organisation recorded one.
  final String? channelReference;
  final Map<String, Object?> details;
  final Map<String, Object?>? response;
  final String? assignedTo;

  /// Statutory response deadline.
  final DateTime dueAt;
  final DateTime receivedAt;
  final DateTime? closedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
        'id': id,
        'principal_id': principalId,
        'request_type': requestType,
        'status': status,
        if (channel != null) 'channel': channel,
        if (channel != null) 'channel_reference': channelReference,
        'details': details,
        'response': response,
        'assigned_to': assignedTo,
        'due_at': dueAt.toUtc().toIso8601String(),
        'received_at': receivedAt.toUtc().toIso8601String(),
        'closed_at': _isoOrNull(closedAt),
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  @override
  bool operator ==(Object other) =>
      other is DataRequestRecord && other.id == id && other.status == status && other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, status, updatedAt);
}

final RegExp _uuidPattern = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

/// True for a canonical, hyphenated UUID string.
bool isUuid(String value) => _uuidPattern.hasMatch(value);

/// A personal data breach intimation sent to the signed-in principal
/// (`GET /v1/me/breach-notices`, DPDP Rules r.7(1)).
///
/// [subject] and [body] are plain text written by the organisation. Show them
/// in a `Text` widget; never pass them to an HTML or Markdown renderer.
@immutable
class BreachNotice {
  const BreachNotice({
    required this.noticeId,
    required this.breachId,
    required this.language,
    required this.subject,
    required this.body,
    required this.dataCategories,
    required this.generatedAt,
    this.acknowledgedAt,
  });

  factory BreachNotice.fromJson(Map<String, Object?> json) => BreachNotice(
        noticeId: json['notice_id']! as String,
        breachId: json['breach_id']! as String,
        language: json['language']! as String,
        subject: json['subject']! as String,
        body: json['body']! as String,
        dataCategories: ((json['data_categories'] as List?) ?? const []).cast<String>(),
        generatedAt: _date(json['generated_at']),
        acknowledgedAt: _dateOrNull(json['acknowledged_at']),
      );

  final String noticeId;
  final String breachId;

  /// Language code the notice was written in (the principal's preferred language).
  final String language;
  final String subject;
  final String body;
  final List<String> dataCategories;
  final DateTime generatedAt;

  /// When the principal tapped "I have read this" (the server keeps the first time).
  final DateTime? acknowledgedAt;

  bool get isAcknowledged => acknowledgedAt != null;

  Map<String, Object?> toJson() => {
        'notice_id': noticeId,
        'breach_id': breachId,
        'language': language,
        'subject': subject,
        'body': body,
        'data_categories': dataCategories,
        'generated_at': generatedAt.toUtc().toIso8601String(),
        'acknowledged_at': _isoOrNull(acknowledgedAt),
      };

  @override
  bool operator ==(Object other) =>
      other is BreachNotice && other.noticeId == noticeId && other.acknowledgedAt == acknowledgedAt;

  @override
  int get hashCode => Object.hash(noticeId, acknowledgedAt);
}

/// Helpers for lists of [BreachNotice].
extension BreachNoticeList on Iterable<BreachNotice> {
  /// Newest [BreachNotice.generatedAt] first; ties broken by notice id.
  List<BreachNotice> sortedNewestFirst() {
    final list = toList();
    list.sort((a, b) {
      final byDate = b.generatedAt.compareTo(a.generatedAt);
      return byDate != 0 ? byDate : a.noticeId.compareTo(b.noticeId);
    });
    return list;
  }

  /// How many notices are not yet acknowledged, e.g. for a badge.
  int get unacknowledgedCount => where((n) => !n.isAcknowledged).length;
}
