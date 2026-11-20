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
  group('contrast (WCAG >= 4.5:1)', () {
    final theme = AppTheme.warmPaper();
    final scheme = theme.colorScheme;

    final pairs = <String, (Color, Color)>{
      'brown on cream': (AppTheme.brown, AppTheme.cream),
      'white on green': (AppTheme.white, AppTheme.green),
      'muted on cream': (AppTheme.mutedText, AppTheme.cream),
      'green text on cream': (AppTheme.green, AppTheme.cream),
      'brown on white card': (AppTheme.brown, AppTheme.white),
      'muted on white card': (AppTheme.mutedText, AppTheme.white),
      'green text on white card': (AppTheme.green, AppTheme.white),
      'brown on sidebar': (AppTheme.brown, AppTheme.sidebar),
      'muted on sidebar': (AppTheme.mutedText, AppTheme.sidebar),
      'scheme onPrimary/primary': (scheme.onPrimary, scheme.primary),
      'scheme onSurface/surface': (scheme.onSurface, scheme.surface),
      'scheme onSurfaceVariant/surface':
          (scheme.onSurfaceVariant, scheme.surface),
      'scheme onSecondary/secondary': (scheme.onSecondary, scheme.secondary),
      'scheme onError/error': (scheme.onError, scheme.error),
      'scaffold bg with onSurface':
          (scheme.onSurface, theme.scaffoldBackgroundColor),
      'scheme primary on surface': (scheme.primary, scheme.surface),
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

  group('text sizes', () {
    for (final choice in TextSizeChoice.values) {
      test('every text style is >= minBodyPx x scale at ${choice.name}', () {
        final t = AppTheme.warmPaper(textScale: choice.scale).textTheme;
        final styles = <String, TextStyle?>{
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
        styles.forEach((name, s) {
          expect(s, isNotNull, reason: name);
          expect(s!.fontSize,
              greaterThanOrEqualTo(AppTheme.minBodyPx * choice.scale - 0.001),
              reason: name);
        });
      });
    }

    test('minBodyPx is 16', () {
      expect(AppTheme.minBodyPx, 16);
    });

    test('scale values are 1.0, 1.15, 1.3', () {
      expect(TextSizeChoice.normal.scale, 1.0);
      expect(TextSizeChoice.large.scale, 1.15);
      expect(TextSizeChoice.extraLarge.scale, 1.3);
    });

    test('scale multiplies body size', () {
      final base = AppTheme.warmPaper().textTheme.bodyMedium!.fontSize!;
      final big =
          AppTheme.warmPaper(textScale: 1.3).textTheme.bodyMedium!.fontSize!;
      expect(big, closeTo(base * 1.3, 0.001));
    });

    test('headings use the bundled serif, body uses platform font', () {
      final t = AppTheme.warmPaper().textTheme;
      expect(t.headlineMedium!.fontFamily, 'NotoSerif');
      expect(t.titleLarge!.fontFamily, 'NotoSerif');
      expect(t.bodyMedium!.fontFamily, isNot('NotoSerif'));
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

  test('palette values from the spec', () {
    expect(AppTheme.cream, const Color(0xFFFBF7F0));
    expect(AppTheme.green, const Color(0xFF2F6B4F));
    expect(AppTheme.brown, const Color(0xFF33281C));
    expect(AppTheme.cardBorder, const Color(0xFFE6DCCB));
    expect(AppTheme.sidebar, const Color(0xFFF2EADD));
    expect(AppTheme.mutedText, const Color(0xFF5E5141));
    expect(AppTheme.warmPaper().scaffoldBackgroundColor, AppTheme.cream);
    expect(AppTheme.warmPaper().colorScheme.primary, AppTheme.green);
  });
}
