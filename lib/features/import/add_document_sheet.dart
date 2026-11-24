import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/plain_text_button.dart';
import '../common/primary_button.dart';
import '../common/secondary_button.dart';

/// What the user chose in the add-document sheet: "Take a photo" (primary)
/// or "Choose from phone".
///
enum AddDocumentChoice { takePhoto, fromPhone }

/// The add-document bottom sheet (handoff 8.1). Null when dismissed or
/// cancelled. [title] is "Add document" unless the caller says otherwise (the
/// Pages screen uses "Add page").
Future<AddDocumentChoice?> showAddDocumentSheet(
  BuildContext context, {
  String? title,
}) {
  return showModalBottomSheet<AddDocumentChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    builder: (context) => _AddDocumentSheet(title: title),
  );
}

class _AddDocumentSheet extends StatelessWidget {
  const _AddDocumentSheet({this.title});

  final String? title;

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
              title ?? l10n.addDocument,
              style: AppText.pageTitle.copyWith(fontSize: 26),
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: l10n.takePhoto,
              icon: Icons.photo_camera_outlined,
              onPressed: () =>
                  Navigator.of(context).pop(AddDocumentChoice.takePhoto),
            ),
            const SizedBox(height: 12),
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
