import 'package:flutter/material.dart';

enum AppAccent { green, blue, purple }

AppAccent accentFromId(String id) {
  return AppAccent.values.firstWhere(
    (accent) => accent.name == id,
    orElse: () => AppAccent.blue,
  );
}

class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.bg,
    required this.card,
    required this.text,
    required this.muted,
    required this.cta,
    required this.ctaText,
    required this.premium,
    required this.premiumText,
    required this.line,
    required this.nav,
    required this.danger,
    required this.hidden,
    required this.review,
    required this.iconBlock,
    required this.accentSoft,
    required this.isDark,
  });

  final Color bg;
  final Color card;
  final Color text;
  final Color muted;
  final Color cta;
  final Color ctaText;
  final Color premium;
  final Color premiumText;
  final Color line;
  final Color nav;
  final Color danger;
  final Color hidden;
  final Color review;
  /// Rounded square behind list/tile icons.
  final Color iconBlock;
  /// Lighter accent for icons, rings and small labels (readable on navy).
  final Color accentSoft;
  final bool isDark;

  /// Shared brand blue — identical to Android (#2563EB) in both modes.
  static const brandBlue = Color(0xFF2563EB);
  static const brandBlueSoft = Color(0xFF60A5FA);

  static AppPalette resolve(Brightness brightness, AppAccent accent) {
    final cta = switch (accent) {
      AppAccent.green => const Color(0xFF1DBF73),
      AppAccent.blue => brandBlue,
      AppAccent.purple => const Color(0xFF8B5CF6),
    };
    if (brightness == Brightness.dark) {
      // "Navy + Blue"
      return AppPalette(
        bg: const Color(0xFF0E1726),
        card: const Color(0xFF18233A),
        text: Colors.white,
        muted: const Color(0xFFA9B4C8),
        cta: cta,
        ctaText: accent == AppAccent.green ? const Color(0xFF07281A) : Colors.white,
        // One-accent design: Premium uses the blue too (no gold).
        premium: accent == AppAccent.blue ? brandBlueSoft : cta,
        premiumText: accent == AppAccent.green ? const Color(0xFF07281A) : Colors.white,
        line: const Color(0xFF2C3B5A),
        nav: const Color(0xFF18233A),
        danger: const Color(0xFFFF6B6B),
        hidden: brandBlueSoft,
        review: const Color(0xFF93B4E8),
        iconBlock: const Color(0xFF22304C),
        accentSoft: accent == AppAccent.blue ? brandBlueSoft : cta,
        isDark: true,
      );
    }
    // "White + Blue"
    return AppPalette(
      bg: const Color(0xFFF5F6FA),
      card: Colors.white,
      text: const Color(0xFF111827),
      muted: const Color(0xFF4B5563),
      cta: cta,
      ctaText: Colors.white,
      premium: cta,
      premiumText: Colors.white,
      line: const Color(0xFFE2E6EF),
      nav: Colors.white,
      danger: const Color(0xFFD92D20),
      hidden: brandBlueSoft,
      review: const Color(0xFF93B4E8),
      iconBlock: accent == AppAccent.blue
          ? const Color(0xFFE8EFFD)
          : cta.withValues(alpha: 0.12),
      accentSoft: cta,
      isDark: false,
    );
  }

  /// Soft shadow used under cards in light mode only.
  List<BoxShadow> get cardShadow => isDark
      ? const []
      : const [
          BoxShadow(
              color: Color(0x14111827), blurRadius: 18, offset: Offset(0, 6)),
        ];

  static AppPalette of(BuildContext context) {
    return Theme.of(context).extension<AppPalette>() ??
        resolve(Theme.of(context).brightness, AppAccent.blue);
  }

  @override
  AppPalette copyWith({
    Color? bg,
    Color? card,
    Color? text,
    Color? muted,
    Color? cta,
    Color? ctaText,
    Color? premium,
    Color? premiumText,
    Color? line,
    Color? nav,
    Color? danger,
    Color? hidden,
    Color? review,
    Color? iconBlock,
    Color? accentSoft,
    bool? isDark,
  }) {
    return AppPalette(
      bg: bg ?? this.bg,
      card: card ?? this.card,
      text: text ?? this.text,
      muted: muted ?? this.muted,
      cta: cta ?? this.cta,
      ctaText: ctaText ?? this.ctaText,
      premium: premium ?? this.premium,
      premiumText: premiumText ?? this.premiumText,
      line: line ?? this.line,
      nav: nav ?? this.nav,
      danger: danger ?? this.danger,
      hidden: hidden ?? this.hidden,
      review: review ?? this.review,
      iconBlock: iconBlock ?? this.iconBlock,
      accentSoft: accentSoft ?? this.accentSoft,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      bg: Color.lerp(bg, other.bg, t)!,
      card: Color.lerp(card, other.card, t)!,
      text: Color.lerp(text, other.text, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      cta: Color.lerp(cta, other.cta, t)!,
      ctaText: Color.lerp(ctaText, other.ctaText, t)!,
      premium: Color.lerp(premium, other.premium, t)!,
      premiumText: Color.lerp(premiumText, other.premiumText, t)!,
      line: Color.lerp(line, other.line, t)!,
      nav: Color.lerp(nav, other.nav, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      hidden: Color.lerp(hidden, other.hidden, t)!,
      review: Color.lerp(review, other.review, t)!,
      iconBlock: Color.lerp(iconBlock, other.iconBlock, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

ThemeData buildAppTheme(Brightness brightness, AppAccent accent) {
  final palette = AppPalette.resolve(brightness, accent);
  final scheme = ColorScheme.fromSeed(
    seedColor: palette.cta,
    brightness: brightness,
  ).copyWith(
    primary: palette.cta,
    onPrimary: palette.ctaText,
    surface: palette.card,
    error: palette.danger,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: palette.bg,
    canvasColor: palette.bg,
    splashFactory: InkSparkle.splashFactory,
    dividerColor: palette.line,
    appBarTheme: AppBarTheme(
      backgroundColor: palette.bg,
      foregroundColor: palette.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.nav,
      indicatorColor: palette.cta,
      height: 76,
      indicatorShape: const StadiumBorder(),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
          color: selected ? palette.accentSoft : palette.muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
            size: 24, color: selected ? palette.ctaText : palette.muted);
      }),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: palette.card,
      contentTextStyle: TextStyle(color: palette.text),
      behavior: SnackBarBehavior.floating,
    ),
    textTheme: _boldText(Typography.material2021().englishLike
        .apply(bodyColor: palette.text, displayColor: palette.text)),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.cta,
        foregroundColor: palette.ctaText,
        minimumSize: const Size.fromHeight(58),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: palette.cta,
        foregroundColor: palette.ctaText,
        elevation: 0,
        minimumSize: const Size.fromHeight(58),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.text,
        backgroundColor: palette.iconBlock,
        side: BorderSide.none,
        minimumSize: const Size.fromHeight(58),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: palette.accentSoft,
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? Colors.white : palette.muted),
      trackColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? palette.cta : palette.iconBlock),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      side: BorderSide(color: palette.muted, width: 2.5),
      fillColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? palette.cta : Colors.transparent),
      checkColor: WidgetStateProperty.all(palette.ctaText),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: palette.cta,
      linearTrackColor: palette.iconBlock,
      circularTrackColor: palette.iconBlock,
    ),
    extensions: [palette],
  );
}

/// Heavier type scale ("thick" UI) — mirrors Android Type.kt.
TextTheme _boldText(TextTheme t) => t.copyWith(
      displayLarge: t.displayLarge?.copyWith(fontWeight: FontWeight.w800),
      displayMedium: t.displayMedium
          ?.copyWith(fontWeight: FontWeight.w800, fontSize: 34),
      headlineLarge: t.headlineLarge
          ?.copyWith(fontWeight: FontWeight.w800, fontSize: 28),
      headlineMedium: t.headlineMedium
          ?.copyWith(fontWeight: FontWeight.w800, fontSize: 24),
      headlineSmall: t.headlineSmall
          ?.copyWith(fontWeight: FontWeight.w800, fontSize: 20),
      titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      titleSmall: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      labelLarge: t.labelLarge?.copyWith(fontWeight: FontWeight.w800),
      labelMedium: t.labelMedium?.copyWith(fontWeight: FontWeight.w700),
    );
