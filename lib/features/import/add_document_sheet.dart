import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/plain_text_button.dart';
import '../common/secondary_button.dart';

/// What the user chose in the add-document sheet.
///
/// Task 16 adds `takePhoto` here and a primary "Take a photo" button above
/// "Choose from phone" in [showAddDocumentSheet].
enum AddDocumentChoice { fromPhone }

/// The add-document bottom sheet (handoff 8.1). Null when dismissed or
/// cancelled.
Future<AddDocumentChoice?> showAddDocumentSheet(BuildContext context) {
  return showModalBottomSheet<AddDocumentChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    builder: (context) => const _AddDocumentSheet(),
  );
}

class _AddDocumentSheet extends StatelessWidget {
  const _AddDocumentSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: AppColors.borderStrong,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.addDocument,
              style: AppText.pageTitle.copyWith(fontSize: 26),
            ),
            const SizedBox(height: 16),
            // Task 16: the primary "Take a photo" button goes here.
            SecondaryButton(
              label: l10n.chooseFromPhone,
              icon: Icons.image_outlined,
              onPressed: () =>
                  Navigator.of(context).pop(AddDocumentChoice.fromPhone),
            ),
            const SizedBox(height: 8),
            PlainTextButton(
              label: l10n.cancel,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
