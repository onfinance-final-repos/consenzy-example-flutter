// Home: greeting, the balance card, quick actions, recent activity (all fake, lib/banking/content.dart) and, when
// the backend's consent check says marketing is not allowed, a nudge to turn on marketing messages.
//
// The check is the backend's (POST /consent-check → Consenzy POST /v1/consents/check), never the app's own state.
// "Turn on" records consent for the marketing purpose only (ConsentSession.giveConsent), then checks again.

import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:onfinance_consenzy/onfinance_consenzy.dart' show ConsentApiException;

import '../app_state.dart';
import '../banking/content.dart';
import '../session/account.dart';
import '../session/backend.dart';
import '../theme/brand.dart';
import '../util/format.dart';
import '../widgets/common.dart';

const marketingPurposeCode = 'marketing';

class HomeTab extends StatefulWidget {
  const HomeTab({super.key, required this.account});

  final Account account;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  bool _hidden = false;
  ConsentCheckResult? _marketing;
  bool _turningOn = false;

  @override
  void initState() {
    super.initState();
    unawaited(_checkMarketing());
  }

  Future<void> _checkMarketing() async {
    try {
      final result = await widget.account.session.checkConsent(marketingPurposeCode);
      if (mounted) setState(() => _marketing = result);
    } catch (_) {
      // Fail closed and quietly: no nudge, no personalised offers.
      if (mounted) setState(() => _marketing = null);
    }
  }

  Future<void> _turnOnMarketing() async {
    setState(() => _turningOn = true);
    try {
      await widget.account.session.giveConsentFor([marketingPurposeCode]);
      await _checkMarketing(); // allowed now: the nudge goes away
    } on ConsentApiException catch (e) {
      if (mounted) showToast(context, isGuardianRequired(e) ? widget.account.guardianRequiredMessage : describeError(e));
    } catch (e) {
      if (mounted) showToast(context, describeError(e));
    } finally {
      if (mounted) setState(() => _turningOn = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final org = AppScope.of(context).organization;
    final content = bankingContentFor(org.reType, firstName: account.firstName);
    final showNudge = _marketing != null && !_marketing!.allowed;
    return RefreshIndicator(
      onRefresh: _checkMarketing,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Row(children: [
            Avatar(account.initials),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '${greetingFor(DateTime.now())}, ${account.firstName}',
                style: AppText.headline,
                key: const Key('greeting'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: 'Notifications',
              icon: const Icon(Icons.notifications_none),
              onPressed: () => showDemoOnly(context, 'Notifications'),
            ),
          ]),
          if (account.isGuardian) ...[
            const SizedBox(height: 12),
            _GuardianBanner(childName: account.firstName),
          ],
          const SizedBox(height: 16),
          _HeroCard(
            label: content.heroLabel,
            amount: content.heroAmount,
            sub: content.heroSub,
            hidden: _hidden,
            onToggle: () => setState(() => _hidden = !_hidden),
          ),
          const SizedBox(height: 20),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final a in content.actions) Expanded(child: _QuickActionButton(action: a)),
          ]),
          if (showNudge) ...[
            const SizedBox(height: 20),
            _OffersNudge(busy: _turningOn, onTurnOn: _turnOnMarketing),
          ],
          const SectionTitle('Recent activity'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final (i, a) in content.activity.indexed) ...[
                if (i > 0) const RowDivider(indent: 64),
                ActivityRow(activity: a),
              ],
            ]),
          ),
        ],
      ),
    );
  }
}

class _GuardianBanner extends StatelessWidget {
  const _GuardianBanner({required this.childName});

  final String childName;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return Container(
      key: const Key('guardian-banner'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: brand.tint, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Icon(Icons.family_restroom, size: 18, color: brand.primaryDark),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            "Managing $childName's account as guardian",
            style: AppText.label.copyWith(color: brand.primaryDark),
          ),
        ),
      ]),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.label,
    required this.amount,
    required this.sub,
    required this.hidden,
    required this.onToggle,
  });

  final String label;
  final String amount;
  final String sub;
  final bool hidden;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final white80 = Colors.white.withValues(alpha: 0.8);
    return Container(
      key: const Key('hero-card'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: BrandColors.of(context).primary, borderRadius: BorderRadius.circular(20)),
      child: Stack(children: [
        const Positioned(right: -60, top: -80, child: _Circle(size: 200, alpha: 0.08)),
        const Positioned(right: 24, top: -36, child: _Circle(size: 110, alpha: 0.12)),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(label, style: AppText.label.copyWith(color: white80))),
              IconButton(
                key: const Key('toggle-balance'),
                tooltip: hidden ? 'Show amount' : 'Hide amount',
                onPressed: onToggle,
                color: Colors.white,
                visualDensity: VisualDensity.compact,
                icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20),
              ),
            ]),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                hidden ? '••••••' : amount,
                key: const Key('hero-amount'),
                style: AppText.display.copyWith(color: Colors.white),
              ),
            ),
            const SizedBox(height: 6),
            Text(sub, style: AppText.caption.copyWith(color: white80)),
          ]),
        ),
      ]),
    );
  }
}

class _Circle extends StatelessWidget {
  const _Circle({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: alpha), shape: BoxShape.circle),
      );
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({required this.action});

  final QuickAction action;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: action.label,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => showDemoOnly(context, action.label),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Column(children: [
              TintIcon(action.icon, size: 52, iconSize: 24),
              const SizedBox(height: 8),
              Text(action.label, style: AppText.caption, textAlign: TextAlign.center, maxLines: 2),
            ]),
          ),
        ),
      );
}

class _OffersNudge extends StatelessWidget {
  const _OffersNudge({required this.busy, required this.onTurnOn});

  final bool busy;
  final VoidCallback onTurnOn;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return Container(
      key: const Key('offers-nudge'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: brand.tint, borderRadius: BorderRadius.circular(16)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const TintIcon(Icons.auto_awesome, size: 40, background: Palette.surface),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Offers picked for you', style: AppText.headline),
            const SizedBox(height: 4),
            const Text('Turn on marketing messages to see personalised offers.', style: AppText.body),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('home-turn-on'),
              onPressed: busy ? null : onTurnOn,
              style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
              child: busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Turn on'),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// One row of recent activity: tint icon (credit, debit or event), title, when, signed amount.
class ActivityRow extends StatelessWidget {
  const ActivityRow({super.key, required this.activity});

  final Activity activity;

  @override
  Widget build(BuildContext context) {
    final amount = activity.amountText;
    final icon = amount == null
        ? Icons.calendar_today_outlined
        : activity.credit
            ? Icons.south_west
            : Icons.north_east;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        TintIcon(icon, size: 36, iconSize: 18),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(activity.title, style: AppText.body.copyWith(fontWeight: FontWeight.w500)),
            const SizedBox(height: 2),
            Text(activity.when, style: AppText.caption.copyWith(color: Palette.secondary)),
          ]),
        ),
        if (amount != null) ...[
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                amount,
                style: AppText.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: activity.credit ? Palette.successText : Palette.text,
                ),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}
