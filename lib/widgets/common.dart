// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:onfinance_consenzy/onfinance_consenzy.dart';

import '../session/backend.dart';
import '../theme/brand.dart';

/// One line for any error the example can hit.
String describeError(Object e) => switch (e) {
      ConsentApiException() => 'Consenzy API ${e.status}: ${e.message}',
      ConsentNetworkException() => 'Network error: ${e.cause}',
      InvalidSessionTokenException() => e.message,
      BackendException() => e.status == 0 ? e.message : 'Server said ${e.status}: ${e.message}',
      ArgumentError() => 'Please check the details: ${e.message}',
      StateError() => e.message,
      _ => '$e',
    };

/// A child's own session was refused: a verified parent or guardian must give this consent (DPDP s.9).
bool isGuardianRequired(Object e) => e is ConsentApiException && e.isGuardianRequired;

/// A short snackbar.
void showToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Quick actions and offer buttons have no real flow behind them.
void showDemoOnly(BuildContext context, String action) => showToast(context, 'Demo only: $action');

/// White card with the hairline border and radius 16.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Card(
        color: color,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      );
}

/// An icon in a tint circle (or rounded square).
class TintIcon extends StatelessWidget {
  const TintIcon(
    this.icon, {
    super.key,
    this.size = 36,
    this.iconSize,
    this.square = false,
    this.background,
    this.color,
  });

  final IconData icon;
  final double size;
  final double? iconSize;
  final bool square;
  final Color? background;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? brand.tint,
        shape: square ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: square ? BorderRadius.circular(12) : null,
      ),
      child: Icon(icon, size: iconSize ?? size * 0.5, color: color ?? brand.primary),
    );
  }
}

/// The organisation's logo: a 56×56 rounded-16 square in primary with white initials.
class OrgLogo extends StatelessWidget {
  const OrgLogo({super.key, required this.initials});

  final String initials;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: ExcludeSemantics(
          child: Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: BrandColors.of(context).primary,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              initials,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: 0.5),
            ),
          ),
        ),
      );
}

/// Initials in a tint circle with primary text.
class Avatar extends StatelessWidget {
  const Avatar(this.initials, {super.key, this.size = 40});

  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: brand.tint, shape: BoxShape.circle),
        child: Text(
          initials,
          style: TextStyle(fontSize: size * 0.4, fontWeight: FontWeight.w700, color: brand.primary),
        ),
      ),
    );
  }
}

/// A fully rounded label.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.foreground, required this.background});

  /// `Minor · guardian consent`, `In progress`: warning text on the warning fill.
  const Pill.warning(this.text, {super.key})
      : foreground = Palette.warning,
        background = Palette.warningBg;

  final String text;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: AppText.caption.copyWith(color: foreground, fontWeight: FontWeight.w600)),
      );
}

/// Section title above a card ("Recent activity", "Your consents").
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.top = 24});

  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top, bottom: 12),
        child: Semantics(header: true, child: Text(text, style: AppText.headline)),
      );
}

/// A screen title inside a tab (the tabs have no app bar).
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 16),
        child: Semantics(header: true, child: Text(text, style: AppText.title)),
      );
}

/// Red inline message.
class ErrorText extends StatelessWidget {
  const ErrorText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.error_outline, size: 18, color: Palette.danger),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: AppText.body.copyWith(color: Palette.danger))),
        ]),
      );
}

/// Warning card, e.g. "A parent or guardian must give consent…".
class WarningCard extends StatelessWidget {
  const WarningCard(this.message, {super.key, this.icon = Icons.family_restroom});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Palette.warningBg, borderRadius: BorderRadius.circular(16)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: Palette.warning),
          const SizedBox(width: 12),
          Expanded(
            child: Text(message, style: AppText.body.copyWith(color: Palette.warning, fontWeight: FontWeight.w600)),
          ),
        ]),
      );
}

/// Hairline between rows inside a card, inset past the leading icon.
class RowDivider extends StatelessWidget {
  const RowDivider({super.key, this.indent = 16});

  final double indent;

  @override
  Widget build(BuildContext context) => Divider(indent: indent, height: 1);
}

/// Full-width primary button.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.onPressed, this.busy = false});

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: busy ? null : onPressed,
          child: busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: Palette.secondary),
                )
              : Text(label),
        ),
      );
}
