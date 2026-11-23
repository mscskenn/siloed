import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import 'filter_contents.dart';
import 'library_controller.dart';

/// Width at which the library shows the sidebar instead of the Filters
/// button: Material's expanded breakpoint (840 dp).
const double sidebarBreakpoint = 840;

/// The Dates and Sources filters at the left of wide screens: the same
/// contents as the filters sheet, always visible.
class FilterSidebar extends StatelessWidget {
  const FilterSidebar({super.key, required this.controller});

  final LibraryController controller;

  static const double width = 320;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: const BoxDecoration(
        border: Border(right: BorderSide(color: AppColors.border)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilterHeader(controller: controller),
            const SizedBox(height: 8),
            FilterSections(controller: controller),
          ],
        ),
      ),
    );
  }
}
