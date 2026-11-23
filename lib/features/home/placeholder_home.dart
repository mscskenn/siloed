import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/primary_button.dart';
import '../capture/camera_port.dart';
import '../capture/capture_flow.dart';
import '../common/secondary_button.dart';
import '../import/add_document_sheet.dart';
import '../import/file_picker_port.dart';
import '../import/import_screen.dart';
import '../settings/fingerprint_setting.dart';
import '../unlock/session_controller.dart';

/// Stand-in for the documents list until Task 17 replaces it: a title, an
/// "Add document" button and a labelled Lock button.
class PlaceholderHome extends StatelessWidget {
  const PlaceholderHome({
    super.key,
    required this.session,
    required this.picker,
    required this.cameraFactory,
  });

  final SessionController session;
  final FilePickerPort picker;
  final CameraPortFactory cameraFactory;

  Future<void> _add(BuildContext context) async {
    final choice = await showAddDocumentSheet(context);
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case AddDocumentChoice.takePhoto:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => CaptureFlowScreen(
              session: session,
              cameraFactory: cameraFactory,
            ),
          ),
        );
      case AddDocumentChoice.fromPhone:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ImportScreen(session: session, picker: picker),
          ),
        );
    }
  }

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
              const SizedBox(height: 18),
              // Temporary: Task 17's library screen replaces this button.
              PrimaryButton(
                label: l10n.addDocument,
                icon: Icons.add_rounded,
                onPressed: () => _add(context),
              ),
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
