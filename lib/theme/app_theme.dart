import 'package:material_ui/material_ui.dart';

/// The three text sizes the user can pick (Task 21 adds the setting).
enum TextSizeChoice {
  normal(1.0),
  large(1.15),
  extraLarge(1.3);

  const TextSizeChoice(this.scale);

  final double scale;
}

/// The "warm paper" look: cream background, deep green buttons, dark brown
/// text, serif headings (bundled Noto Serif) and the platform sans font for
/// body text. Nothing here is downloaded at runtime.
class AppTheme {
  AppTheme._();

  static const Color cream = Color(0xFFFBF7F0);
  static const Color green = Color(0xFF2F6B4F);
  static const Color brown = Color(0xFF33281C);
  static const Color white = Color(0xFFFFFFFF);
  static const Color cardBorder = Color(0xFFE6DCCB);
  static const Color sidebar = Color(0xFFF2EADD);
  static const Color mutedText = Color(0xFF5E5141);
  static const Color error = Color(0xFFA32A1D);

  /// Smallest text size in logical pixels at the "normal" text-size setting.
  static const double minBodyPx = 16;

  static const double _minTapHeight = 48;
  static const String _serif = 'NotoSerif';

  static ThemeData warmPaper({double textScale = 1.0}) {
    final scheme = ColorScheme.light(
      primary: green,
      onPrimary: white,
      secondary: green,
      onSecondary: white,
      error: error,
      onError: white,
      surface: cream,
      onSurface: brown,
      onSurfaceVariant: mutedText,
      outline: cardBorder,
      outlineVariant: cardBorder,
    );

    final textTheme = _textTheme(textScale);

    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    const buttonPadding = EdgeInsets.symmetric(horizontal: 24, vertical: 12);
    const buttonMin = Size(64, _minTapHeight);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: cream,
      canvasColor: cream,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      appBarTheme: AppBarTheme(
        backgroundColor: cream,
        foregroundColor: brown,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: cardBorder),
        ),
      ),
      dividerTheme: const DividerThemeData(color: cardBorder),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: green,
          foregroundColor: white,
          minimumSize: buttonMin,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: green,
          foregroundColor: white,
          minimumSize: buttonMin,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: green,
          minimumSize: buttonMin,
          padding: buttonPadding,
          shape: buttonShape,
          side: const BorderSide(color: green, width: 1.5),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: green,
          minimumSize: buttonMin,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
    );
  }

  static TextTheme _textTheme(double scale) {
    TextStyle sans(double size, {FontWeight weight = FontWeight.w400}) =>
        TextStyle(
          fontSize: size * scale,
          fontWeight: weight,
          color: brown,
          height: 1.4,
        );

    TextStyle serif(double size) => TextStyle(
          fontFamily: _serif,
          fontSize: size * scale,
          fontWeight: FontWeight.w700,
          color: brown,
          height: 1.25,
        );

    return TextTheme(
      displayLarge: serif(40),
      displayMedium: serif(36),
      displaySmall: serif(32),
      headlineLarge: serif(30),
      headlineMedium: serif(26),
      headlineSmall: serif(22),
      titleLarge: serif(20),
      titleMedium: sans(18, weight: FontWeight.w600),
      titleSmall: sans(16, weight: FontWeight.w600),
      bodyLarge: sans(18),
      bodyMedium: sans(minBodyPx),
      bodySmall: sans(minBodyPx).copyWith(color: mutedText),
      labelLarge: sans(18, weight: FontWeight.w600),
      labelMedium: sans(minBodyPx, weight: FontWeight.w600),
      labelSmall: sans(minBodyPx, weight: FontWeight.w600),
    );
  }
}
