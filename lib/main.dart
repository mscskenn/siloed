import 'package:material_ui/material_ui.dart';

import 'l10n/app_delegates.dart';
import 'l10n/app_localizations.dart';
import 'l10n/locale_resolution.dart';
import 'theme/app_theme.dart';
import 'theme/font_licenses.dart';

void main() {
  registerFontLicenses();
  runApp(const DocKeeperApp());
}

/// Minimal shell. Real screens arrive in later tasks (8c wires the saved
/// language choice; for now: phone language).
class DocKeeperApp extends StatelessWidget {
  const DocKeeperApp({super.key, this.locale});

  /// Forces a language (used by tests). Normally null: follow the phone.
  final Locale? locale;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.warmPaper(),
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
