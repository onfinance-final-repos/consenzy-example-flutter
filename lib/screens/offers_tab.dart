// Offers: personalised offers only with consent. On open and on pull-to-refresh the backend checks `marketing`
// consent (POST /consent-check → Consenzy POST /v1/consents/check). Allowed → the offers, with the ledger hash the
// backend would store with the use of data. Not allowed → a locked state with "Turn on offers". Any error → offers
// stay off (fail closed).

import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../banking/content.dart';
import '../session/account.dart';
import '../session/backend.dart';
import '../theme/brand.dart';
import '../widgets/common.dart';
import 'home_tab.dart' show marketingPurposeCode;

class OffersTab extends StatefulWidget {
  const OffersTab({super.key, required this.account});

  final Account account;

  @override
  State<OffersTab> createState() => _OffersTabState();
}

class _OffersTabState extends State<OffersTab> {
  ConsentCheckResult? _result;
  Object? _error;
  bool _loading = true;
  bool _turningOn = false;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    setState(() => _loading = true);
    try {
      final result = await widget.account.session.checkConsent(marketingPurposeCode);
      if (!mounted) return;
      setState(() {
        _result = result;
        _error = null;
      });
    } catch (e) {
      // Fail closed: an error means "do not use the data for offers".
      if (mounted) {
        setState(() {
          _result = null;
          _error = e;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _turnOn() async {
    setState(() => _turningOn = true);
    try {
      await widget.account.session.giveConsentFor([marketingPurposeCode]);
      await _check();
    } catch (e) {
      if (mounted) showToast(context, isGuardianRequired(e) ? widget.account.guardianRequiredMessage : describeError(e));
    } finally {
      if (mounted) setState(() => _turningOn = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final org = AppScope.of(context).organization;
    final content = bankingContentFor(org.reType, firstName: widget.account.firstName);
    final result = _result;
    return RefreshIndicator(
      onRefresh: _check,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            const ScreenTitle('Offers'),
            if (_loading && result == null && _error == null)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
            else if (_error != null && result == null)
              _CenteredState(
                minHeight: constraints.maxHeight - 120,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const TintIcon(Icons.cloud_off_outlined, size: 64, iconSize: 30),
                  const SizedBox(height: 16),
                  Text(
                    'Could not check your consent. Offers stay off.',
                    key: const Key('offers-error'),
                    style: AppText.body.copyWith(color: Palette.secondary),
                    textAlign: TextAlign.center,
                  ),
                ]),
              )
            else if (result != null && result.allowed) ...[
              for (final o in content.offers) ...[
                _OfferCard(offer: o),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 4),
              Text(
                result.ledgerHash == null
                    ? 'Personalised with your consent'
                    : 'Personalised with your consent · ledger ${_short(result.ledgerHash!)}…',
                key: const Key('offers-ledger'),
                style: AppText.caption.copyWith(color: Palette.secondary),
                textAlign: TextAlign.center,
              ),
            ] else
              _CenteredState(
                minHeight: constraints.maxHeight - 120,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const TintIcon(Icons.lock_outline, size: 64, iconSize: 30),
                  const SizedBox(height: 16),
                  const Text('Personalised offers are off', style: AppText.headline, textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  Text(
                    'We use your data for offers only if you agree (DPDP Act s.6). '
                    'You can turn this off again anytime.',
                    style: AppText.body.copyWith(color: Palette.secondary),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  PrimaryButton(
                    key: const Key('turn-on-offers'),
                    label: 'Turn on offers',
                    busy: _turningOn,
                    onPressed: _turnOn,
                  ),
                ]),
              ),
          ],
        ),
      ),
    );
  }

  static String _short(String hash) => hash.length <= 10 ? hash : hash.substring(0, 10);
}

class _CenteredState extends StatelessWidget {
  const _CenteredState({required this.minHeight, required this.child});

  final double minHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight < 0 ? 0 : minHeight),
        child: Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: child)),
      );
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.offer});

  final Offer offer;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TintIcon(offer.icon, size: 44, iconSize: 22, square: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(offer.title, style: AppText.headline),
                const SizedBox(height: 4),
                Text(offer.text, style: AppText.body.copyWith(color: Palette.secondary)),
              ]),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(left: 48),
            child: TextButton(
              onPressed: () => showDemoOnly(context, offer.title),
              child: const Text('View offer'),
            ),
          ),
        ]),
      );
}
