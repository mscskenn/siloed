import 'package:material_ui/material_ui.dart';

/// Colour tokens of the approved UI design (docs/UI-HANDOFF.md, section 3).
/// Use these names everywhere; never write a colour literal in a screen.
class AppColors {
  AppColors._();

  /// Screen background.
  static const Color paper = Color(0xFFFBF7F0);

  /// Cards, inputs, lists.
  static const Color surface = Color(0xFFFFFFFF);

  /// Soft boxes (processing bar, "words found", hint boxes).
  static const Color panel = Color(0xFFF2EADD);

  /// Card and list borders, dividers.
  static const Color border = Color(0xFFE6DCCB);

  /// Input borders, unselected chips, segmented controls.
  static const Color borderStrong = Color(0xFFCDBFA8);

  /// Main text.
  static const Color ink = Color(0xFF33281C);

  /// Secondary text, captions, counts.
  static const Color inkMuted = Color(0xFF5E5141);

  /// Primary buttons, links, selected segments, focused input border.
  static const Color green = Color(0xFF2F6B4F);

  /// Text on [greenTint], pressed green.
  static const Color greenDark = Color(0xFF1D4A35);

  /// Selected chips, icon circles.
  static const Color greenTint = Color(0xFFDCEADF);

  /// Selected row background in lists.
  static const Color greenTintLight = Color(0xFFF4F9F5);

  /// Text on [green].
  static const Color onGreen = Color(0xFFFFFFFF);

  /// Warnings, "Needs checking" badge, date suggestion box.
  static const Color warnBg = Color(0xFFFBEBD3);

  /// Text and icons on [warnBg]; "Not set yet".
  static const Color warnInk = Color(0xFF7A4510);

  /// "Move to trash" text and border.
  static const Color danger = Color(0xFFA33A2A);

  /// Flat tone of the screen behind a sheet or dialog in the mockups. The app
  /// uses [ink] at 55% as the real barrier (see [AppTheme.barrier]).
  static const Color scrim = Color(0xFF8F857A);

  /// Check-corners screen.
  static const Color cameraBg = Color(0xFF2A2219);
  static const Color cameraInk = Color(0xFFFBF7F0);
  static const Color cameraInkMuted = Color(0xFFE9DFCF);
  static const Color cameraAccent = Color(0xFF7FD1A4);
  static const Color cameraLink = Color(0xFF9ED9B8);
  static const Color cameraTable = Color(0xFF8C7A63);

  /// Background of the document view's page box while it shows the cleaned copy.
  static const Color viewerPaper = Color(0xFFEFE7DA);

  /// Card thumbnail tile (the paper look behind a picture, and the tile for a
  /// document that has no picture yet) and its 1 dp border.
  static const Color thumbPaper = Color(0xFFFFFDF8);
  static const Color thumbBorder = Color(0xFFEDE4D4);
}

/// Text styles of the approved UI design (docs/UI-HANDOFF.md, section 3).
/// Where the handoff gives a range, the first value is used; a screen
/// overrides the size with `copyWith` where the handoff names another one.
/// Nothing here fixes a text scale: the phone's text-size setting applies.
class AppText {
  AppText._();

  static const String serif = 'SourceSerif4';
  static const String sans = 'AtkinsonHyperlegible';
  static const String monoFont = 'JetBrainsMono';

  static const TextStyle display = TextStyle(
    fontFamily: serif,
    fontWeight: FontWeight.w600,
    fontSize: 30,
    height: 1.2,
    color: AppColors.ink,
  );

  static const TextStyle screenTitle = TextStyle(
    fontFamily: serif,
    fontWeight: FontWeight.w600,
    fontSize: 28,
    height: 1.2,
    color: AppColors.ink,
  );

  static const TextStyle pageTitle = TextStyle(
    fontFamily: serif,
    fontWeight: FontWeight.w600,
    fontSize: 24,
    height: 1.25,
    color: AppColors.ink,
  );

  static const TextStyle section = TextStyle(
    fontFamily: serif,
    fontWeight: FontWeight.w600,
    fontSize: 19,
    height: 1.3,
    color: AppColors.ink,
  );

  static const TextStyle cardTitle = TextStyle(
    fontFamily: serif,
    fontWeight: FontWeight.w600,
    fontSize: 17,
    height: 1.3,
    color: AppColors.ink,
  );

  static const TextStyle body = TextStyle(
    fontFamily: sans,
    fontWeight: FontWeight.w400,
    fontSize: 18,
    height: 1.45,
    color: AppColors.ink,
  );

  static const TextStyle bodyStrong = TextStyle(
    fontFamily: sans,
    fontWeight: FontWeight.w700,
    fontSize: 18,
    height: 1.45,
    color: AppColors.ink,
  );

  /// 19 for the primary full-width button; others use 17 to 18, small text
  /// buttons 16 (override with `copyWith`).
  static const TextStyle button = TextStyle(
    fontFamily: sans,
    fontWeight: FontWeight.w700,
    fontSize: 19,
    height: 1.3,
    color: AppColors.ink,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: sans,
    fontWeight: FontWeight.w400,
    fontSize: 15,
    height: 1.4,
    color: AppColors.inkMuted,
  );

  /// Badge text, page thumbnail labels (the minimum size). Regular weight;
  /// use `copyWith(fontWeight: FontWeight.w700)` for the bold form.
  static const TextStyle small = TextStyle(
    fontFamily: sans,
    fontWeight: FontWeight.w400,
    fontSize: 14,
    height: 1.4,
    color: AppColors.ink,
  );

  /// Text read from documents (15) and the recovery key (override to 24).
  static const TextStyle mono = TextStyle(
    fontFamily: monoFont,
    fontWeight: FontWeight.w500,
    fontSize: 15,
    height: 1.5,
    color: AppColors.ink,
  );
}

/// The "warm paper" look from the approved UI design. Fonts are bundled
/// (Source Serif 4, Atkinson Hyperlegible, JetBrains Mono); nothing is
/// downloaded at runtime.
class AppTheme {
  AppTheme._();

  /// Barrier behind dialogs and bottom sheets: [AppColors.ink] at 55%.
  static final Color barrier = AppColors.ink.withValues(alpha: 0.55);

  static const double _minTapHeight = 48;

  static ThemeData warmPaper() {
    const scheme = ColorScheme.light(
      primary: AppColors.green,
      onPrimary: AppColors.onGreen,
      secondary: AppColors.green,
      onSecondary: AppColors.onGreen,
      error: AppColors.danger,
      onError: AppColors.onGreen,
      surface: AppColors.paper,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.inkMuted,
      outline: AppColors.border,
      outlineVariant: AppColors.border,
    );

    final textTheme = _textTheme();

    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    const buttonPadding = EdgeInsets.symmetric(horizontal: 24, vertical: 12);
    const buttonMin = Size(64, _minTapHeight);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.paper,
      canvasColor: AppColors.paper,
      fontFamily: AppText.sans,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.paper,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.border, width: 1.5),
        ),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.border, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.paper,
        barrierColor: barrier,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.paper,
        modalBackgroundColor: AppColors.paper,
        modalBarrierColor: barrier,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.green,
          foregroundColor: AppColors.onGreen,
          minimumSize: buttonMin,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.green,
          foregroundColor: AppColors.onGreen,
          minimumSize: buttonMin,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.green,
          minimumSize: buttonMin,
          padding: buttonPadding,
          shape: buttonShape,
          side: const BorderSide(color: AppColors.green, width: 1.5),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.green,
          minimumSize: buttonMin,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
    );
  }

  static TextTheme _textTheme() {
    return TextTheme(
      displayLarge: AppText.display,
      displayMedium: AppText.screenTitle,
      displaySmall: AppText.pageTitle,
      headlineLarge: AppText.screenTitle,
      headlineMedium: AppText.display,
      headlineSmall: AppText.section,
      titleLarge: AppText.pageTitle,
      titleMedium: AppText.cardTitle,
      titleSmall: AppText.bodyStrong,
      bodyLarge: AppText.body,
      bodyMedium: AppText.body,
      bodySmall: AppText.caption,
      labelLarge: AppText.button,
      labelMedium: AppText.button.copyWith(fontSize: 16),
      labelSmall: AppText.small,
    );
  }
}
