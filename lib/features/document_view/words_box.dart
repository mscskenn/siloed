import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/info_box.dart';
import '../common/plain_text_button.dart';

/// "Words found on it" (handoff 6.7.2.5).
class WordsBox extends StatelessWidget {
  const WordsBox({
    super.key,
    required this.doc,
    required this.onCopy,
    required this.showAll,
    required this.onShowAll,
  });

  final KeeperDocument doc;
  final Future<void> Function(String text) onCopy;
  final bool showAll;
  final VoidCallback onShowAll;

  static const int _previewLines = 6;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final reading = doc.pages.any(
      (p) => p.thumbBlobId == null && p.processingError == null,
    );
    final text = [
      for (final p in doc.pages)
        if (p.ocrText.trim().isNotEmpty) p.ocrText.trimRight(),
    ].join('\n\n');
    final lines = text.split('\n');
    final cut = !showAll && lines.length > _previewLines;
    final shown = cut ? lines.take(_previewLines).join('\n') : text;
    final canCopy = !reading && text.isNotEmpty;
    return InfoBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(l10n.wordsFound, style: AppText.section),
                ),
              ),
              if (canCopy)
                PlainTextButton(
                  label: l10n.copy,
                  icon: Icons.content_copy_rounded,
                  fontSize: 16,
                  onPressed: () => unawaited(onCopy(text)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (reading)
            Text(l10n.stillReading, style: AppText.body)
          else if (text.isEmpty)
            Text(l10n.noWordsFound, style: AppText.body)
          else ...[
            Text(shown, style: AppText.mono),
            if (cut)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: PlainTextButton(
                  label: l10n.showAll,
                  fontSize: 16,
                  onPressed: onShowAll,
                ),
              ),
          ],
        ],
      ),
    );
  }
}
