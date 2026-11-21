import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/secondary_button.dart';
import '../settings/fingerprint_setting.dart';
import '../unlock/session_controller.dart';

/// Stand-in for the documents list until Task 17 replaces it: a title and a
/// labelled Lock button.
class PlaceholderHome extends StatelessWidget {
  const PlaceholderHome({super.key, required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.documentsTitle, style: AppText.screenTitle),
              const Spacer(),
              // Temporary: Task 21 moves this into Settings > Security.
              FingerprintSetting(session: session),
              const SizedBox(height: 12),
              SecondaryButton(
                label: l10n.lock,
                icon: Icons.lock_outline_rounded,
                onPressed: session.lock,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
