import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/plain_text_button.dart';
import 'library_controller.dart';
import 'library_format.dart';

/// The title row of the filters: "Filters" and "Clear all". Used by the sheet
/// and the sidebar.
class FilterHeader extends StatelessWidget {
  const FilterHeader({super.key, required this.controller});

  final LibraryController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            l10n.filters,
            style: AppText.pageTitle.copyWith(fontSize: 26),
          ),
        ),
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => PlainTextButton(
            label: l10n.clearAll,
            onPressed: controller.activeFilterCount == 0
                ? null
                : controller.clearFilters,
          ),
        ),
      ],
    );
  }
}

/// Year chips, month chips and the places list (handoff 6.5), one widget for
/// the bottom sheet and the sidebar. Every choice changes the controller at
/// once; the counts follow the other filters (ruling 2).
class FilterSections extends StatefulWidget {
  const FilterSections({super.key, required this.controller});

  final LibraryController controller;

  @override
  State<FilterSections> createState() => _FilterSectionsState();
}

class _FilterSectionsState extends State<FilterSections> {
  static const int _topPlaces = 4;
  bool _allPlaces = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final c = widget.controller;
        final q = c.query;
        final locale = Localizations.localeOf(context);

        // Years: every year with documents (for the chosen places and words),
        // newest first; the chosen year always stays so it can be cleared.
        final yearCounts = {...c.yearCounts};
        final years = {...yearCounts.keys, ?q.year}.toList()
          ..sort((a, b) => b.compareTo(a));

        final monthCounts = {...c.monthCounts};
        final months = [
          if (q.year != null) ...{...monthCounts.keys, ?q.month},
        ]..sort((a, b) => b.compareTo(a));

        // Places: the ones with documents for the chosen year, month and
        // words, most documents first; chosen ones always stay.
        final counts = c.sourceCounts;
        final names =
            {
              for (final e in counts.entries)
                if (e.value > 0) e.key,
              ...q.sources,
            }.toList()..sort((a, b) {
              final byCount = (counts[b] ?? 0).compareTo(counts[a] ?? 0);
              return byCount != 0 ? byCount : a.compareTo(b);
            });
        final shown = _allPlaces || names.length <= _topPlaces
            ? names
            : [
                ...names.take(_topPlaces),
                ...names.skip(_topPlaces).where(q.sources.contains),
              ];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (years.isNotEmpty) ...[
              _Heading(l10n.year),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final y in years)
                    FilterChipButton(
                      label: '$y',
                      count: yearCounts[y] ?? 0,
                      selected: q.year == y,
                      onTap: () => c.toggleYear(y),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            if (q.year != null) ...[
              _Heading(l10n.monthIn(q.year!)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChipButton(
                    label: l10n.allMonths,
                    selected: q.month == null,
                    onTap: () => c.setMonth(null),
                  ),
                  for (final m in months)
                    FilterChipButton(
                      label: formatMonthShort(locale, m),
                      count: monthCounts[m] ?? 0,
                      selected: q.month == m,
                      onTap: () => c.toggleMonth(m),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            if (names.isNotEmpty) ...[
              _Heading(l10n.whereFrom),
              const SizedBox(height: 10),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  border: Border.all(color: AppColors.border, width: 1.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10.5),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < shown.length; i++)
                        _SourceRow(
                          name: shown[i].trim().isEmpty
                              ? l10n.unnamedSource
                              : shown[i],
                          count: counts[shown[i]] ?? 0,
                          checked: q.sources.contains(shown[i]),
                          last: i == shown.length - 1,
                          onTap: () => c.toggleSource(shown[i]),
                        ),
                    ],
                  ),
                ),
              ),
              if (!_allPlaces && names.length > _topPlaces)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: PlainTextButton(
                    label: l10n.showAllPlaces(names.length),
                    onPressed: () => setState(() => _allPlaces = true),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: AppText.section.copyWith(fontSize: 20)),
  );
}

/// A year or month chip (handoff 4, `Chip`): at least 48 dp tall, round.
/// Selected: green tint, green border, bold dark-green text, check icon.
class FilterChipButton extends StatelessWidget {
  const FilterChipButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
  });

  final String label;

  /// Shown as "label · count"; null shows only the label.
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = selected
        ? Text(
            count == null ? label : '$label · $count',
            style: AppText.button.copyWith(
              fontSize: 17,
              color: AppColors.greenDark,
            ),
          )
        : Text.rich(
            TextSpan(
              style: AppText.body.copyWith(fontSize: 17),
              children: [
                TextSpan(text: label),
                if (count != null)
                  TextSpan(
                    text: ' · $count',
                    style: const TextStyle(color: AppColors.inkMuted),
                  ),
              ],
            ),
          );
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: count == null ? label : '$label, $count',
      onTap: onTap,
      child: Material(
        color: selected ? AppColors.greenTint : AppColors.surface,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? AppColors.green : AppColors.borderStrong,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (selected) ...[
                    const Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: AppColors.greenDark,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Flexible(child: text),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One place: checkbox, name, count. A chosen row has a light green
/// background and a bold name.
class _SourceRow extends StatelessWidget {
  const _SourceRow({
    required this.name,
    required this.count,
    required this.checked,
    required this.last,
    required this.onTap,
  });

  final String name;
  final int count;
  final bool checked;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: checked,
      inMutuallyExclusiveGroup: false,
      label: '$name, $count',
      excludeSemantics: true,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: checked ? AppColors.greenTintLight : AppColors.surface,
          border: last
              ? null
              : const Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: IgnorePointer(
                      child: Checkbox(
                        value: checked,
                        onChanged: (_) {},
                        activeColor: AppColors.green,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      name,
                      style: checked ? AppText.bodyStrong : AppText.body,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$count',
                    style: AppText.body.copyWith(color: AppColors.inkMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
