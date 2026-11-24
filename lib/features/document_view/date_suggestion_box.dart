import 'package:material_ui/material_ui.dart';

import '../../ai/date_suggester.dart';
import '../../domain/models.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/warn_box.dart';
import '../library/library_format.dart';

/// The date suggestion box (handoff 6.7.2.3). Shown only while the document
/// has no date of its own. Nothing here saves on its own: a date is saved only
/// when the person taps one of the buttons ([onUse] / [onPickAnother]).
class DateSuggestionBox extends StatelessWidget {
  const DateSuggestionBox({
    super.key,
    required this.doc,
    required this.today,
    required this.onUse,
    required this.onPickAnother,
  });

  final KeeperDocument doc;
  final DateTime today;

  /// The person chose one of the suggested readings.
  final void Function(DateTime day) onUse;

  /// The person wants to pick another date; [start] is the suggestion.
  final void Function(DateTime start) onPickAnother;

  @override
  Widget build(BuildContext context) {
    final d = doc;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final suggested = DateTime.tryParse(d.suggestedDateIso!);
    if (suggested == null) return const SizedBox.shrink();
    final day = DateTime(suggested.year, suggested.month, suggested.day);
    final other = d.suggestedDateAmbiguous
        ? otherReading(day, today: today)
        : null;
    final raw = d.suggestedDateText;
    final style = AppText.body.copyWith(fontSize: 16, color: AppColors.warnInk);
    String show(DateTime x) => formatDocDate(locale, x.millisecondsSinceEpoch);

    Widget sentence() {
      if (raw == null || raw.isEmpty) {
        return Text(l10n.dateSuggestNoText, style: style);
      }
      final full = l10n.dateSuggest(raw);
      final at = full.indexOf(raw);
      if (at < 0) return Text(full, style: style);
      return Text.rich(
        TextSpan(
          style: style,
          children: [
            TextSpan(text: full.substring(0, at)),
            TextSpan(
              text: raw,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: full.substring(at + raw.length)),
          ],
        ),
      );
    }

    return WarnBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sentence(),
          if (other != null) ...[
            const SizedBox(height: 10),
            Text(l10n.dateTwoReadings, style: style),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _DateBoxButton(
                label: l10n.useDate(show(day)),
                filled: true,
                onPressed: () => onUse(day),
              ),
              if (other != null)
                _DateBoxButton(
                  label: l10n.useDate(show(other)),
                  filled: false,
                  onPressed: () => onUse(other),
                ),
              _DateBoxButton(
                label: l10n.pickAnotherDate,
                filled: false,
                onPressed: () => onPickAnother(day),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DateBoxButton extends StatelessWidget {
  const _DateBoxButton({
    required this.label,
    required this.filled,
    required this.onPressed,
  });

  final String label;
  final bool filled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final text = AppText.button.copyWith(fontSize: 17);
    const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 8);
    final child = Text(label, textAlign: TextAlign.center);
    return filled
        ? FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.green,
              foregroundColor: AppColors.onGreen,
              minimumSize: const Size(48, 48),
              padding: padding,
              shape: shape,
              textStyle: text,
            ),
            child: child,
          )
        : OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.warnInk,
              minimumSize: const Size(48, 48),
              padding: padding,
              shape: shape,
              side: const BorderSide(color: AppColors.warnInk, width: 1.5),
              textStyle: text,
            ),
            child: child,
          );
  }
}
