// Copyright 2026 OnFinance. SPDX-License-Identifier: Apache-2.0

import 'package:flutter/foundation.dart';

import 'client.dart';
import 'data_request.dart';
import 'models.dart';

/// The customer's decision on a [Notice], reported by `ConsentSheet`.
@immutable
class ConsentDecision {
  const ConsentDecision.accepted(this.consents) : rejected = false;
  const ConsentDecision.rejected()
      : consents = const [],
        rejected = true;

  /// Consents recorded by the API (empty when [rejected]).
  final List<Consent> consents;

  /// True when the customer chose "Reject all". Nothing is sent to the API:
  /// under DPDP no consent exists unless it was affirmatively given.
  final bool rejected;
}

/// State holder shared by the bundled widgets.
class ConsentController extends ChangeNotifier {
  ConsentController({required this.session, String language = 'en'}) : _language = language;

  final ConsentSession session;

  String _language;
  Notice? _notice;
  List<Consent> _consents = const [];
  List<DataRequestRecord> _dataRequests = const [];
  List<BreachNotice> _breachNotices = const [];
  final Set<String> _acknowledging = {};
  int _pending = 0;
  Object? _error;
  ConsentDecision? _lastDecision;
  bool _disposed = false;

  /// Language requested for the notice and widget chrome.
  String get language => _language;
  Notice? get notice => _notice;

  /// The session's principal, once [loadMe] or [ensureMe] has completed.
  Me? get me => _me;
  Me? _me;
  Future<Me?>? _meFuture;

  /// Whether the session may give or withdraw consent. True until [me] is
  /// known (the server enforces it either way); the widgets call [ensureMe].
  bool get canGiveConsent => _me?.canGiveConsent ?? true;

  /// Whether the session may file rights requests (see [canGiveConsent]).
  bool get canFileRequests => _me?.canFileRequests ?? true;

  /// Whether the session may list past rights requests (see [canGiveConsent]).
  bool get canReadRequests => _me?.canReadRequests ?? true;

  /// True when the session acts for a child / person with disability as their
  /// guardian; widgets show this as context.
  bool get isActingAsGuardian => _me?.isActingAsGuardian ?? false;

  /// Loads [me] (`GET /v1/me`), surfacing errors like every other operation.
  Future<Me> loadMe() => _run(() async {
        final me = await session.me();
        _me = me;
        return me;
      });

  /// Loads [me] once, without touching [busy] or [error]. Returns null when it
  /// cannot be loaded; capability checks then stay permissive and the API
  /// remains the authority (a 403 is surfaced as usual).
  Future<Me?> ensureMe() {
    if (_me != null) return Future.value(_me);
    return _meFuture ??= session.me().then<Me?>((me) {
      _me = me;
      _notify();
      return me;
    }, onError: (Object _) {
      _meFuture = null;
      return null;
    });
  }

  /// All consents last loaded (newest first).
  List<Consent> get consents => _consents;
  List<Consent> get activeConsents => _consents.where((c) => c.isActive).toList(growable: false);
  List<DataRequestRecord> get dataRequests => _dataRequests;
  bool get busy => _pending > 0;

  /// Personal data breach notices last loaded, newest first.
  List<BreachNotice> get breachNotices => _breachNotices;

  /// Notices not yet acknowledged, for a badge (see `BreachNoticesBadge`).
  int get unacknowledgedBreachNoticeCount => _breachNotices.unacknowledgedCount;

  /// True while the notice for [breachId] is being acknowledged.
  bool isAcknowledging(String breachId) => _acknowledging.contains(breachId);

  /// The last error raised by an operation, cleared when the next one starts.
  Object? get error => _error;
  ConsentDecision? get lastDecision => _lastDecision;

  /// The purpose on the current notice with [purposeId], if loaded.
  NoticePurpose? purposeFor(String purposeId) {
    for (final p in _notice?.purposes ?? const <NoticePurpose>[]) {
      if (p.id == purposeId) return p;
    }
    return null;
  }

  /// Loads the latest notice, optionally switching [language].
  Future<Notice> loadNotice({String? language}) => _run(() async {
        if (language != null) _language = language;
        return _notice = await session.currentNotice(language: _language);
      });

  /// Reloads [consents].
  Future<List<Consent>> refreshConsents() => _run(() async => _consents = await session.listConsents());

  /// Reloads [dataRequests]. When [me] is known and the session lacks
  /// `requests:read`, returns an empty list without calling the API.
  Future<List<DataRequestRecord>> refreshDataRequests() async {
    if (!canReadRequests) return _dataRequests = const [];
    return _run(() async => _dataRequests = await session.listDataRequests());
  }

  /// Records consent for exactly [purposeIds] on the current notice.
  Future<List<Consent>> accept(Iterable<String> purposeIds) => _run(() async {
        final notice = _notice ?? (throw StateError('loadNotice() must complete before accept()'));
        final granted = await session.giveConsent(notice.id, purposeIds.toList());
        final ids = {for (final c in granted) c.id};
        _consents = [...granted, ..._consents.where((c) => !ids.contains(c.id))];
        _lastDecision = ConsentDecision.accepted(granted);
        return granted;
      });

  /// Records a "Reject all" decision locally. No API call is made.
  void rejectAll() {
    _lastDecision = const ConsentDecision.rejected();
    _notify();
  }

  /// Withdraws one consent and updates [consents] in place.
  Future<Consent> withdraw(String consentId, {String? reason}) => _run(() async {
        final updated = await session.withdrawConsent(consentId, reason: reason);
        _consents = [for (final c in _consents) c.id == updated.id ? updated : c];
        return updated;
      });

  /// Files a rights request and prepends it to [dataRequests].
  Future<DataRequestRecord> fileRequest(DataRequest request) => _run(() async {
        final record = await session.fileDataRequest(request);
        _dataRequests = [record, ..._dataRequests.where((r) => r.id != record.id)];
        return record;
      });

  /// Reloads [breachNotices] (`GET /v1/me/breach-notices`).
  Future<List<BreachNotice>> refreshBreachNotices() =>
      _run(() async => _breachNotices = await session.listBreachNotices());

  /// "I have read this" for the notice of [breachId]. Returns the notice
  /// without calling the API when it is already acknowledged, and ignores a
  /// second tap while the first request is in flight (returns null). Throws
  /// [ArgumentError] unless [breachId] is a UUID.
  Future<BreachNotice?> acknowledgeBreachNotice(String breachId) async {
    if (!isUuid(breachId)) throw ArgumentError.value(breachId, 'breachId', 'must be a UUID');
    for (final n in _breachNotices) {
      if (n.breachId == breachId && n.isAcknowledged) return n;
    }
    if (!_acknowledging.add(breachId)) return null;
    try {
      return await _run(() async {
        final updated = await session.acknowledgeBreachNotice(breachId);
        _breachNotices =
            [for (final n in _breachNotices) n.breachId == updated.breachId ? updated : n].sortedNewestFirst();
        return updated;
      });
    } finally {
      _acknowledging.remove(breachId);
      _notify();
    }
  }

  Future<T> _run<T>(Future<T> Function() op) async {
    _pending++;
    _error = null;
    _notify();
    try {
      return await op();
    } catch (e) {
      _error = e;
      rethrow;
    } finally {
      _pending--;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
