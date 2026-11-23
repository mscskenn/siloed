import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/primary_button.dart';
import 'filter_contents.dart';
import 'library_controller.dart';

/// Opens the filters bottom sheet (handoff 6.5): about 82% of the screen
/// high, a drag handle, "Filters" with "Clear all", the year, month and place
/// choices, and a button that shows the result. Choices apply at once; the
/// button, a drag down and a tap on the dim background all just close it.
Future<void> showFilterSheet(
  BuildContext context,
  LibraryController controller,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    builder: (context) => FilterSheet(controller: controller),
  );
}

class FilterSheet extends StatelessWidget {
  const FilterSheet({super.key, required this.controller});

  final LibraryController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final height = MediaQuery.sizeOf(context).height * 0.82;
    return SizedBox(
      height: height,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
          child: Column(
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
              FilterHeader(controller: controller),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  child: FilterSections(controller: controller),
                ),
              ),
              const SizedBox(height: 16),
              ListenableBuilder(
                listenable: controller,
                builder: (context, _) {
                  final n = controller.results.length;
                  return PrimaryButton(
                    label: n == 0 ? l10n.noDocsMatch : l10n.showNDocs(n),
                    onPressed: n == 0
                        ? null
                        : () => Navigator.of(context).pop(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
