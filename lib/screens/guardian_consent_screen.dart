// Guardian consent for a minor (DPDP s.9), customer CUST-DEMO-CHILD-7.
//
// In the app: tapping the minor on the sign-in screen asks who is using the app (showMinorSignInChoice). As the
// child, the session is minted with acting_as=data_principal and giveConsent is refused with 422
// (ConsentApiException.isGuardianRequired), so the consent screen says a parent or guardian must consent. As the
// parent or guardian, your backend authenticates them and mints the session with acting_as=guardian; the same
// giveConsent call then records consent, and the guardian can file a nomination (s.14) from Privacy.
//
// The helpers below run the same journey headlessly (test/journeys_test.dart).

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:onfinance_consenzy/onfinance_consenzy.dart';

import '../session/app_session.dart';
import '../session/backend.dart';
import '../theme/brand.dart';

const minorExternalRef = 'CUST-DEMO-CHILD-7';

/// Asks who is signing in for a minor. Resolves with [ActingAs.dataPrincipal] (the child), [ActingAs.guardian], or
/// null when dismissed.
Future<String?> showMinorSignInChoice(BuildContext context, {required String firstName}) =>
    showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              key: const Key('continue-as-child'),
              minTileHeight: 56,
              leading: Icon(Icons.child_care, color: BrandColors.of(context).primary),
              title: Text('Continue as $firstName (child)', style: AppText.body.copyWith(fontWeight: FontWeight.w600)),
              onTap: () => Navigator.of(context).pop(ActingAs.dataPrincipal),
            ),
            ListTile(
              key: const Key('continue-as-guardian'),
              minTileHeight: 56,
              leading: Icon(Icons.family_restroom, color: BrandColors.of(context).primary),
              title: Text('Continue as parent or guardian', style: AppText.body.copyWith(fontWeight: FontWeight.w600)),
              onTap: () => Navigator.of(context).pop(ActingAs.guardian),
            ),
          ]),
        ),
      ),
    );

/// Step 1: returns the API's refusal, or null if (unexpectedly) consent was recorded.
Future<ConsentApiException?> tryConsentAsChild(ExampleBackend backend, List<String> purposeCodes) async {
  final child = await AppSession.start(backend, externalRef: minorExternalRef, actingAs: ActingAs.dataPrincipal);
  try {
    final me = await child.session.me(); // me.needsGuardianSession is true: acts through a guardian, not one
    assert(me.actsThroughGuardian);
    final notice = await child.session.currentNotice();
    await child.session.giveConsent(notice.id, _ids(notice, purposeCodes));
    return null;
  } on ConsentApiException catch (e) {
    if (e.isGuardianRequired) return e;
    rethrow;
  } finally {
    await child.logout();
  }
}

/// Step 2: a guardian session (acting_as=guardian) records the consent.
Future<(AppSession, List<Consent>)> consentAsGuardian(ExampleBackend backend, List<String> purposeCodes) async {
  final guardian = await AppSession.start(backend, externalRef: minorExternalRef, actingAs: ActingAs.guardian);
  try {
    final me = await guardian.session.me();
    assert(me.isActingAsGuardian);
    final notice = await guardian.session.currentNotice();
    final granted = await guardian.session.giveConsent(notice.id, _ids(notice, purposeCodes));
    return (guardian, granted);
  } catch (_) {
    await guardian.logout();
    rethrow;
  }
}

/// Step 3: the guardian nominates someone to exercise the child's rights (s.14).
Future<DataRequestRecord> fileNomination(AppSession guardian, NominationRequest nomination) =>
    guardian.session.fileDataRequest(nomination);

List<String> _ids(Notice notice, List<String> codes) => [
      for (final p in notice.purposes)
        if (codes.contains(p.code)) p.id
    ];
