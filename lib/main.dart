import 'package:material_ui/material_ui.dart';

import 'l10n/app_delegates.dart';
import 'l10n/app_localizations.dart';
import 'l10n/locale_resolution.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const DocKeeperApp());
}

/// Minimal shell. Real screens arrive in later tasks; Task 21 adds the saved
/// language and text-size settings (for now: phone language, normal size).
class DocKeeperApp extends StatelessWidget {
  const DocKeeperApp({super.key, this.locale});

  /// Forces a language (used by tests). Normally null: follow the phone.
  final Locale? locale;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.warmPaper(textScale: TextSizeChoice.normal.scale),
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      localeResolutionCallback: (device, supported) =>
          resolveLocale(device, null),
      home: const _PlaceholderHome(),
    );
  }
}

class _PlaceholderHome extends StatelessWidget {
  const _PlaceholderHome();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: Center(
        child: Text(
          l10n.appTitle,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
      ),
    );
  }
}
