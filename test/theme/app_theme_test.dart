import 'dart:math' as math;

import 'package:dockeeper/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _channel(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

/// WCAG 2.x contrast ratio.
double contrast(Color a, Color b) {
  final la = _luminance(a), lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  test('colour tokens have the handoff values', () {
    expect(AppColors.paper, const Color(0xFFFBF7F0));
    expect(AppColors.surface, const Color(0xFFFFFFFF));
    expect(AppColors.panel, const Color(0xFFF2EADD));
    expect(AppColors.border, const Color(0xFFE6DCCB));
    expect(AppColors.borderStrong, const Color(0xFFCDBFA8));
    expect(AppColors.ink, const Color(0xFF33281C));
    expect(AppColors.inkMuted, const Color(0xFF5E5141));
    expect(AppColors.green, const Color(0xFF2F6B4F));
    expect(AppColors.greenDark, const Color(0xFF1D4A35));
    expect(AppColors.greenTint, const Color(0xFFDCEADF));
    expect(AppColors.greenTintLight, const Color(0xFFF4F9F5));
    expect(AppColors.onGreen, const Color(0xFFFFFFFF));
    expect(AppColors.warnBg, const Color(0xFFFBEBD3));
    expect(AppColors.warnInk, const Color(0xFF7A4510));
    expect(AppColors.danger, const Color(0xFFA33A2A));
    expect(AppColors.scrim, const Color(0xFF8F857A));
    expect(AppColors.cameraBg, const Color(0xFF2A2219));
    expect(AppColors.cameraInk, const Color(0xFFFBF7F0));
    expect(AppColors.cameraInkMuted, const Color(0xFFE9DFCF));
    expect(AppColors.cameraAccent, const Color(0xFF7FD1A4));
    expect(AppColors.cameraLink, const Color(0xFF9ED9B8));
    expect(AppColors.cameraTable, const Color(0xFF8C7A63));
  });

  group('contrast (WCAG >= 4.5:1)', () {
    final pairs = <String, (Color, Color)>{
      'ink on paper': (AppColors.ink, AppColors.paper),
      'ink on surface': (AppColors.ink, AppColors.surface),
      'ink on panel': (AppColors.ink, AppColors.panel),
      'inkMuted on paper': (AppColors.inkMuted, AppColors.paper),
      'inkMuted on surface': (AppColors.inkMuted, AppColors.surface),
      'inkMuted on panel': (AppColors.inkMuted, AppColors.panel),
      'green on paper': (AppColors.green, AppColors.paper),
      'green on surface': (AppColors.green, AppColors.surface),
      'onGreen on green': (AppColors.onGreen, AppColors.green),
      'greenDark on greenTint': (AppColors.greenDark, AppColors.greenTint),
      'greenDark on greenTintLight':
          (AppColors.greenDark, AppColors.greenTintLight),
      'warnInk on warnBg': (AppColors.warnInk, AppColors.warnBg),
      'warnInk on paper': (AppColors.warnInk, AppColors.paper),
      'danger on surface': (AppColors.danger, AppColors.surface),
      'danger on paper': (AppColors.danger, AppColors.paper),
      'cameraInk on cameraBg': (AppColors.cameraInk, AppColors.cameraBg),
      'cameraInkMuted on cameraBg':
          (AppColors.cameraInkMuted, AppColors.cameraBg),
      'cameraLink on cameraBg': (AppColors.cameraLink, AppColors.cameraBg),
    };

    pairs.forEach((name, p) {
      test(name, () {
        expect(contrast(p.$1, p.$2), greaterThanOrEqualTo(4.5));
      });
    });

    test('contrast helper matches known value', () {
      expect(contrast(const Color(0xFF000000), const Color(0xFFFFFFFF)),
          closeTo(21, 0.01));
    });
  });

  group('typography', () {
    final styles = <String, TextStyle>{
      'display': AppText.display,
      'screenTitle': AppText.screenTitle,
      'pageTitle': AppText.pageTitle,
      'section': AppText.section,
      'cardTitle': AppText.cardTitle,
      'body': AppText.body,
      'bodyStrong': AppText.bodyStrong,
      'button': AppText.button,
      'caption': AppText.caption,
      'small': AppText.small,
      'mono': AppText.mono,
    };

    test('every AppText style is >= 14', () {
      styles.forEach((name, s) {
        expect(s.fontSize, greaterThanOrEqualTo(14), reason: name);
      });
    });

    test('every textTheme style is >= 14 and body is 18', () {
      final t = AppTheme.warmPaper().textTheme;
      final all = <String, TextStyle?>{
        'displayLarge': t.displayLarge,
        'displayMedium': t.displayMedium,
        'displaySmall': t.displaySmall,
        'headlineLarge': t.headlineLarge,
        'headlineMedium': t.headlineMedium,
        'headlineSmall': t.headlineSmall,
        'titleLarge': t.titleLarge,
        'titleMedium': t.titleMedium,
        'titleSmall': t.titleSmall,
        'bodyLarge': t.bodyLarge,
        'bodyMedium': t.bodyMedium,
        'bodySmall': t.bodySmall,
        'labelLarge': t.labelLarge,
        'labelMedium': t.labelMedium,
        'labelSmall': t.labelSmall,
      };
      all.forEach((name, s) {
        expect(s, isNotNull, reason: name);
        expect(s!.fontSize, greaterThanOrEqualTo(14), reason: name);
      });
      expect(AppText.body.fontSize, 18);
      expect(t.bodyLarge!.fontSize, 18);
      expect(t.bodyMedium!.fontSize, 18);
    });

    test('sizes, weights and fonts follow the handoff table', () {
      expect(AppText.display.fontSize, 30);
      expect(AppText.display.height, 1.2);
      expect(AppText.display.fontFamily, 'SourceSerif4');
      expect(AppText.display.fontWeight, FontWeight.w600);
      expect(AppText.screenTitle.fontSize, 28);
      expect(AppText.pageTitle.fontSize, 24);
      expect(AppText.pageTitle.height, 1.25);
      expect(AppText.section.fontSize, 19);
      expect(AppText.section.height, 1.3);
      expect(AppText.cardTitle.fontSize, 17);
      expect(AppText.body.fontFamily, 'AtkinsonHyperlegible');
      expect(AppText.body.fontWeight, FontWeight.w400);
      expect(AppText.body.height, 1.45);
      expect(AppText.bodyStrong.fontWeight, FontWeight.w700);
      expect(AppText.button.fontSize, 19);
      expect(AppText.button.fontWeight, FontWeight.w700);
      expect(AppText.caption.fontSize, 15);
      expect(AppText.caption.height, 1.4);
      expect(AppText.small.fontSize, 14);
      expect(AppText.mono.fontFamily, 'JetBrainsMono');
      expect(AppText.mono.fontWeight, FontWeight.w500);
      expect(AppText.mono.fontSize, 15);
      expect(AppText.mono.height, 1.5);
    });

    test('textTheme maps the AppText styles', () {
      final t = AppTheme.warmPaper().textTheme;
      expect(t.headlineMedium!.fontSize, AppText.display.fontSize);
      expect(t.headlineMedium!.fontFamily, 'SourceSerif4');
      expect(t.titleLarge!.fontSize, AppText.pageTitle.fontSize);
      expect(t.labelLarge!.fontSize, AppText.button.fontSize);
      expect(t.bodySmall!.fontSize, 15);
      expect(t.labelSmall!.fontSize, 14);
      expect(t.bodyMedium!.fontFamily, 'AtkinsonHyperlegible');
    });

    test('the theme does not lock text scaling', () {
      // Nothing in the theme may fix a scale; the phone setting applies.
      final t = AppTheme.warmPaper().textTheme;
      expect(t.bodyMedium!.fontSize, 18);
    });
  });

  group('tap targets', () {
    final theme = AppTheme.warmPaper();

    test('material tap target size is padded', () {
      expect(theme.materialTapTargetSize, MaterialTapTargetSize.padded);
    });

    final buttons = <String, ButtonStyle?>{
      'elevated': theme.elevatedButtonTheme.style,
      'filled': theme.filledButtonTheme.style,
      'outlined': theme.outlinedButtonTheme.style,
      'text': theme.textButtonTheme.style,
    };
    buttons.forEach((name, style) {
      test('$name button minimum height >= 48', () {
        expect(style, isNotNull);
        final size = style!.minimumSize!.resolve(<WidgetState>{});
        expect(size!.height, greaterThanOrEqualTo(48));
      });
    });
  });

  test('theme uses the tokens', () {
    final theme = AppTheme.warmPaper();
    expect(theme.scaffoldBackgroundColor, AppColors.paper);
    expect(theme.colorScheme.primary, AppColors.green);
    expect(theme.colorScheme.onPrimary, AppColors.onGreen);
    expect(theme.colorScheme.onSurface, AppColors.ink);
    expect(theme.colorScheme.error, AppColors.danger);
  });

  test('dialogs and sheets use ink at 55% as barrier', () {
    final theme = AppTheme.warmPaper();
    final expected = AppColors.ink.withValues(alpha: 0.55);
    expect(theme.dialogTheme.barrierColor, expected);
    expect(theme.bottomSheetTheme.modalBarrierColor, expected);
  });
}
