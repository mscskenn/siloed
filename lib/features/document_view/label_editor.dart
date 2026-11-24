import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/category_label.dart';
import '../common/labeled_input.dart';
import '../common/plain_text_button.dart';
import '../common/primary_button.dart';

/// Up to [max] places the person used before on other documents that match
/// [typed] (handoff: "Used before"). [sourceCounts] maps each known source (a
/// trimmed, non-empty source of a document that is not in the trash) to how
/// many documents use it.
///
/// A source equal to the typed text (ignoring case) is left out. With no text:
/// the most used first, ties alphabetical. Otherwise the sources that contain
/// the text (ignoring case): those that start with it first, then by count,
/// then alphabetical.
List<String> sourceSuggestions(
  String typed,
  Map<String, int> sourceCounts, {
  int max = 5,
}) {
  final text = typed.trim().toLowerCase();
  int alphabetical(String a, String b) {
    final c = a.toLowerCase().compareTo(b.toLowerCase());
    return c != 0 ? c : a.compareTo(b);
  }

  final candidates = [
    for (final s in sourceCounts.keys)
      if (s.trim().isNotEmpty &&
          s.trim().toLowerCase() != text &&
          (text.isEmpty || s.toLowerCase().contains(text)))
        s,
  ];
  candidates.sort((a, b) {
    if (text.isNotEmpty) {
      final pa = a.toLowerCase().startsWith(text) ? 0 : 1;
      final pb = b.toLowerCase().startsWith(text) ? 0 : 1;
      if (pa != pb) return pa - pb;
    }
    final byCount = (sourceCounts[b] ?? 0) - (sourceCounts[a] ?? 0);
    return byCount != 0 ? byCount : alphabetical(a, b);
  });
  return candidates.take(max).toList();
}

/// The text a total is stored as: no peso sign, commas or spaces ("1,450.00"
/// is kept as "1450.00"). Null when [text] is not a plain number of 0 or more
/// (digits with an optional decimal point). Empty stays empty.
String? normalizeTotal(String text) {
  final t = text.replaceAll(RegExp(r'[₱,\s]'), '');
  if (t.isEmpty) return '';
  return RegExp(r'^(\d+\.?\d*|\.\d+)$').hasMatch(t) ? t : null;
}

/// The date picker for "Date on document": no date before 1900 and none after
/// [today] (a mistyped year would put the paper at the top of the library).
/// [initial] is moved into that range. Returns the chosen day at local
/// midnight, or null when cancelled.
Future<DateTime?> pickDocumentDate(
  BuildContext context, {
  required DateTime initial,
  required DateTime today,
}) {
  final first = DateTime(1900);
  final last = DateTime(today.year, today.month, today.day);
  var start = DateTime(initial.year, initial.month, initial.day);
  if (start.isAfter(last)) start = last;
  if (start.isBefore(first)) start = first;
  return showDatePicker(
    context: context,
    initialDate: start,
    firstDate: first,
    lastDate: last,
  );
}

/// Edits the source ("From"): an input and, under it, places used before.
/// Returns the trimmed text when "Save" is pressed (an empty source is
/// allowed), or null on cancel. Only "Save" saves.
Future<String?> editSource(
  BuildContext context, {
  required String current,
  required Map<String, int> sourceCounts,
}) {
  return _showSheet<String>(
    context,
    (context) => _SourceSheet(current: current, sourceCounts: sourceCounts),
  );
}

/// Edits the total. Returns the stored form (see [normalizeTotal]) when
/// "Save" is pressed, or null on cancel.
Future<String?> editTotal(BuildContext context, {required String current}) {
  return _showSheet<String>(
    context,
    (context) => _TotalSheet(current: current),
  );
}

/// Chooses the kind (category) from the person's [categories]; [current] is
/// added at the end when it is not in the list. Tapping a row chooses it and
/// closes. Returns the stored key, or null on cancel.
Future<String?> editCategory(
  BuildContext context, {
  required String current,
  required List<String> categories,
}) {
  return _showSheet<String>(
    context,
    (context) => _CategorySheet(current: current, categories: categories),
  );
}

Future<T?> _showSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    builder: builder,
  );
}

/// The sheet pattern of the design: drag handle, a title, the content, then
/// the buttons. Moves up with the keyboard and scrolls at large text.
class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          22 + MediaQuery.viewInsetsOf(context).bottom,
        ),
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
            Text(title, style: AppText.pageTitle.copyWith(fontSize: 26)),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _SourceSheet extends StatefulWidget {
  const _SourceSheet({required this.current, required this.sourceCounts});

  final String current;
  final Map<String, int> sourceCounts;

  @override
  State<_SourceSheet> createState() => _SourceSheetState();
}

class _SourceSheetState extends State<_SourceSheet> {
  late final TextEditingController _text = TextEditingController(
    text: widget.current,
  );
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final suggestions = sourceSuggestions(_text.text, widget.sourceCounts);
    return _SheetFrame(
      title: l10n.from,
      children: [
        LabeledInput(
          label: l10n.from,
          controller: _text,
          focusNode: _focus,
          incognito: true,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
        ),
        if (suggestions.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(l10n.usedBefore, style: AppText.bodyStrong),
          const SizedBox(height: 6),
          for (final s in suggestions)
            _SuggestionRow(
              label: s,
              onTap: () {
                _text.value = TextEditingValue(
                  text: s,
                  selection: TextSelection.collapsed(offset: s.length),
                );
                setState(() {});
              },
            ),
        ],
        const SizedBox(height: 16),
        PrimaryButton(
          label: l10n.save,
          onPressed: () => Navigator.of(context).pop(_text.text.trim()),
        ),
        const SizedBox(height: 8),
        PlainTextButton(
          label: l10n.cancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        button: true,
        excludeSemantics: true,
        label: label,
        onTap: onTap,
        child: Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.border, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Text(label, style: AppText.body),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TotalSheet extends StatefulWidget {
  const _TotalSheet({required this.current});

  final String current;

  @override
  State<_TotalSheet> createState() => _TotalSheetState();
}

class _TotalSheetState extends State<_TotalSheet> {
  late final TextEditingController _text = TextEditingController(
    text: widget.current,
  );
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final normalized = normalizeTotal(_text.text);
    return _SheetFrame(
      title: l10n.total,
      children: [
        LabeledInput(
          label: l10n.total,
          controller: _text,
          focusNode: _focus,
          incognito: true,
          helper: l10n.totalHelper,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: l10n.save,
          onPressed: normalized == null
              ? null
              : () => Navigator.of(context).pop(normalized),
        ),
        const SizedBox(height: 8),
        PlainTextButton(
          label: l10n.cancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _CategorySheet extends StatelessWidget {
  const _CategorySheet({required this.current, required this.categories});

  final String current;
  final List<String> categories;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final keys = [...categories, if (!categories.contains(current)) current];
    return _SheetFrame(
      title: l10n.kind,
      children: [
        for (final key in keys)
          _RadioRow(
            label: categoryLabel(l10n, key),
            selected: key == current,
            onTap: () => Navigator.of(context).pop(key),
          ),
        const SizedBox(height: 8),
        PlainTextButton(
          label: l10n.cancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _RadioRow extends StatelessWidget {
  const _RadioRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      excludeSemantics: true,
      label: label,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Row(
            children: [
              const SizedBox(width: 4),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? AppColors.green : AppColors.borderStrong,
                    width: 2,
                  ),
                ),
                child: selected
                    ? Center(
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: const BoxDecoration(
                            color: AppColors.green,
                            shape: BoxShape.circle,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    label,
                    style: selected ? AppText.bodyStrong : AppText.body,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
