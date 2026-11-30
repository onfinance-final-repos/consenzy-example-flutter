// The app's look: one theme per kind of regulated entity (re_type), with shared neutrals and type scale.
// Colours and sizes come from the shared design spec (DESIGN.md, section 1) so all four example apps match.

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Neutrals shared by every organisation.
abstract final class Palette {
  static const background = Color(0xFFF4F6F9);
  static const surface = Color(0xFFFFFFFF);
  static const text = Color(0xFF0F172A);
  static const secondary = Color(0xFF5B6B80);
  static const hairline = Color(0xFFE2E8F0);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFB45309);
  static const warningBg = Color(0xFFFEF3C7);
  static const danger = Color(0xFFDC2626);

  // Text in "success" and "danger" colours on light fills: darker inks of the same hues, because #16A34A text is
  // only 3.3:1 on white and the spec asks for at least 4.5:1.
  static const successText = Color(0xFF15803D);
  static const successBg = Color(0xFFDCFCE7);
  static const dangerText = Color(0xFFB91C1C);
  static const dangerBg = Color(0xFFFEE2E2);
}

/// Type scale (system font).
abstract final class AppText {
  static const display = TextStyle(fontSize: 30, fontWeight: FontWeight.w700, height: 1.2, letterSpacing: -0.5);
  static const title = TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.25);
  static const headline = TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.3);
  static const body = TextStyle(fontSize: 15, fontWeight: FontWeight.w400, height: 1.4);
  static const label = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.3);
  static const caption = TextStyle(fontSize: 12, fontWeight: FontWeight.w400, height: 1.35);
  static const button = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
}

/// The kind of regulated entity an organisation is (`re_type` from `GET /organization`).
enum ReType {
  bank('Bank'),
  nbfc('NBFC'),
  insurer('Insurer'),
  amc('AMC'),
  payments('Payments');

  const ReType(this.wire);

  final String wire;

  /// Unknown or null → Bank.
  static ReType parse(Object? raw) {
    final s = raw is String ? raw.trim().toLowerCase() : '';
    for (final t in values) {
      if (t.wire.toLowerCase() == s) return t;
    }
    return ReType.bank;
  }
}

class Brand {
  const Brand({required this.primary, required this.primaryDark, required this.tint, required this.tagline});

  factory Brand.of(ReType type) => switch (type) {
        ReType.bank => const Brand(
            primary: Color(0xFF1D4ED8),
            primaryDark: Color(0xFF1E3A8A),
            tint: Color(0xFFEFF4FF),
            tagline: 'Banking that respects your data',
          ),
        ReType.nbfc => const Brand(
            primary: Color(0xFF0F766E),
            primaryDark: Color(0xFF134E4A),
            tint: Color(0xFFE8FAF6),
            tagline: 'Loans in minutes, on your terms',
          ),
        ReType.insurer => const Brand(
            primary: Color(0xFF15803D),
            primaryDark: Color(0xFF14532D),
            tint: Color(0xFFECFBF1),
            tagline: 'Cover for every stage of life',
          ),
        ReType.amc => const Brand(
            primary: Color(0xFF6D28D9),
            primaryDark: Color(0xFF4C1D95),
            tint: Color(0xFFF4EFFF),
            tagline: 'Invest with clarity',
          ),
        ReType.payments => const Brand(
            primary: Color(0xFFC2410C),
            primaryDark: Color(0xFF7C2D12),
            tint: Color(0xFFFFF3EC),
            tagline: 'Pay anyone, instantly',
          ),
      };

  final Color primary;
  final Color primaryDark;

  /// Light background in the brand hue (icon circles, banners, chips).
  final Color tint;
  final String tagline;
}

/// The brand colours, reachable from any widget: `BrandColors.of(context).tint`.
@immutable
class BrandColors extends ThemeExtension<BrandColors> {
  const BrandColors({required this.primary, required this.primaryDark, required this.tint});

  static BrandColors of(BuildContext context) => Theme.of(context).extension<BrandColors>()!;

  final Color primary;
  final Color primaryDark;
  final Color tint;

  @override
  BrandColors copyWith({Color? primary, Color? primaryDark, Color? tint}) => BrandColors(
        primary: primary ?? this.primary,
        primaryDark: primaryDark ?? this.primaryDark,
        tint: tint ?? this.tint,
      );

  @override
  BrandColors lerp(BrandColors? other, double t) => other == null
      ? this
      : BrandColors(
          primary: Color.lerp(primary, other.primary, t)!,
          primaryDark: Color.lerp(primaryDark, other.primaryDark, t)!,
          tint: Color.lerp(tint, other.tint, t)!,
        );
}

ThemeData buildTheme(Brand brand) {
  final scheme = ColorScheme.fromSeed(seedColor: brand.primary).copyWith(
    primary: brand.primary,
    onPrimary: Colors.white,
    primaryContainer: brand.tint,
    onPrimaryContainer: brand.primaryDark,
    secondary: brand.primary,
    onSecondary: Colors.white,
    secondaryContainer: brand.tint,
    onSecondaryContainer: brand.primaryDark,
    surface: Palette.surface,
    onSurface: Palette.text,
    onSurfaceVariant: Palette.secondary,
    surfaceContainerLowest: Palette.surface,
    surfaceContainerLow: Palette.surface,
    surfaceContainer: Palette.surface,
    surfaceContainerHigh: Palette.surface,
    surfaceContainerHighest: Palette.background,
    surfaceTint: Colors.transparent,
    outline: Palette.secondary,
    outlineVariant: Palette.hairline,
    error: Palette.danger,
    onError: Colors.white,
  );
  final rounded12 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Palette.hairline),
  );

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: Palette.background,
    canvasColor: Palette.surface,
    dividerColor: Palette.hairline,
    extensions: [BrandColors(primary: brand.primary, primaryDark: brand.primaryDark, tint: brand.tint)],
    textTheme: const TextTheme(
      displaySmall: AppText.display,
      titleLarge: AppText.title,
      titleMedium: AppText.headline,
      bodyLarge: AppText.body,
      bodyMedium: AppText.body,
      bodySmall: AppText.caption,
      labelLarge: AppText.label,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Palette.background,
      foregroundColor: Palette.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Palette.text),
    ),
    cardTheme: CardThemeData(
      color: Palette.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Palette.hairline),
      ),
    ),
    dividerTheme: const DividerThemeData(color: Palette.hairline, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: rounded12,
        textStyle: AppText.button,
        disabledBackgroundColor: Palette.hairline,
        disabledForegroundColor: Palette.secondary,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(44, 44), shape: rounded12, textStyle: AppText.button),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: rounded12,
        textStyle: AppText.button,
        side: const BorderSide(color: Palette.hairline),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        textStyle: const WidgetStatePropertyAll(AppText.label),
        side: const WidgetStatePropertyAll(BorderSide(color: Palette.hairline)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? brand.tint : Palette.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? brand.primaryDark : Palette.text,
        ),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : Palette.secondary,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? brand.primary : Palette.hairline,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.transparent : Palette.secondary,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Palette.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: brand.tint,
      elevation: 0,
      height: 68,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? brand.primary : Palette.secondary),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => AppText.caption.copyWith(
          fontWeight: FontWeight.w600,
          color: s.contains(WidgetState.selected) ? brand.primary : Palette.secondary,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Palette.surface,
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(borderSide: BorderSide(color: brand.primary, width: 2)),
      errorBorder: field.copyWith(borderSide: const BorderSide(color: Palette.danger)),
      labelStyle: AppText.body.copyWith(color: Palette.secondary),
      helperStyle: AppText.caption.copyWith(color: Palette.secondary),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Palette.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Palette.hairline,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titleTextStyle: AppText.headline.copyWith(color: Palette.text),
      contentTextStyle: AppText.body.copyWith(color: Palette.text),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Palette.text,
      contentTextStyle: AppText.body.copyWith(color: Colors.white),
      shape: rounded12,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: brand.primary),
  );
}
