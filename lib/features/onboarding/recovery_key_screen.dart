import 'dart:async';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/crypto/recovery_key.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/back_button_labeled.dart';
import '../common/labeled_input.dart';
import '../common/primary_button.dart';
import '../common/secondary_button.dart';
import '../common/warn_box.dart';
import '../export/export_ports.dart';
import '../export/export_service.dart';
import '../library/library_format.dart';

/// Setup step 2 (handoff 6.2): shows the recovery key once. The key is plain
/// text: not selectable and never copied to the clipboard.
///
/// [onResult] is called exactly once: true on "Finish setup", false on the
/// Back button, the system back gesture, or if this screen is removed any
/// other way. The caller is waiting for it, so it must always arrive.
class RecoveryKeyScreen extends StatefulWidget {
  const RecoveryKeyScreen({
    super.key,
    required this.recoveryKey,
    required this.onResult,
    this.printer = const PluginPrintPort(),
    this.nowMs,
    this.backLabel,
    this.finishLabel,
  });

  /// The display form: groups of 4 letters and numbers joined by dashes.
  final String recoveryKey;
  final void Function(bool finished) onResult;
  final PrintPort printer;
  final int Function()? nowMs;
  final String? backLabel;
  final String? finishLabel;

  @override
  State<RecoveryKeyScreen> createState() => _RecoveryKeyScreenState();
}

class _RecoveryKeyScreenState extends State<RecoveryKeyScreen> {
  static const int _typeBackLength = 6;

  final _typeBack = TextEditingController();
  bool _saved = false;
  bool _decided = false;
  bool _printing = false;

  late final String _expectedEnd = () {
    final canonical = RecoveryKey.clean(widget.recoveryKey);
    return canonical.substring(canonical.length - _typeBackLength);
  }();

  @override
  void dispose() {
    _decide(false);
    _typeBack.dispose();
    super.dispose();
  }

  void _decide(bool finished) {
    if (_decided) return;
    _decided = true;
    widget.onResult(finished);
  }

  String get _typed => RecoveryKey.clean(_typeBack.text);
  bool get _typeBackOk => _typed == _expectedEnd;
  bool get _typeBackWrong =>
      _typed.length >= _typeBackLength && _typed != _expectedEnd;

  void _back() {
    _decide(false);
    Navigator.of(context).pop();
  }

  void _finish() {
    if (!(_saved && _typeBackOk)) return;
    _decide(true);
    Navigator.of(context).pop();
  }

  Future<void> _printKey() async {
    if (_printing) return;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final ms = (widget.nowMs ?? () => DateTime.now().millisecondsSinceEpoch)();
    final dateLabel = formatDocDate(locale, ms);
    setState(() => _printing = true);
    try {
      final bodyFont = pw.Font.ttf(
        await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf'),
      );
      final boldFont = pw.Font.ttf(
        await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Bold.ttf'),
      );
      final monoFont = pw.Font.ttf(
        await rootBundle.load('assets/fonts/JetBrainsMono-Medium.ttf'),
      );
      final bytes = await buildRecoveryKeyPdf(
        appName: l10n.appName,
        title: l10n.recoveryTitle,
        intro: l10n.recoveryIntro,
        recoveryKey: widget.recoveryKey,
        warning: l10n.recoveryWarning,
        dateLabel: dateLabel,
        bodyFont: bodyFont,
        boldFont: boldFont,
        monoFont: monoFont,
      );
      if (!mounted) return;
      await widget.printer.printPdf(
        name: 'siloed-recovery-key.pdf',
        buildPdf: () => bytes,
      );
    } catch (e) {
      debugPrint('Printing the recovery key failed (${e.runtimeType})');
      if (mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(l10n.somethingWrong)));
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final groups = widget.recoveryKey.split('-');

    String? helper = l10n.typeBackHelper;
    var style = InputHelperStyle.normal;
    if (_typeBackOk) {
      helper = l10n.bothMatch;
      style = InputHelperStyle.ok;
    } else if (_typeBackWrong) {
      helper = l10n.typeBackMismatch;
      style = InputHelperStyle.warn;
    }

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _decide(false);
      },
      child: Scaffold(
        body: SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      BackButtonLabeled(
                        onPressed: _back,
                        label: widget.backLabel ?? l10n.setupStep2Back,
                      ),
                      const SizedBox(height: 18),
                      Text(l10n.recoveryTitle, style: AppText.display),
                      const SizedBox(height: 8),
                      Text(
                        l10n.recoveryIntro,
                        style: AppText.body.copyWith(color: AppColors.inkMuted),
                      ),
                      const SizedBox(height: 18),
                      _KeyBox(groups: groups),
                      const SizedBox(height: 14),
                      SecondaryButton(
                        label: _printing ? l10n.pleaseWait : l10n.printKey,
                        icon: Icons.print_outlined,
                        height: 52,
                        onPressed: _printing ? null : () => unawaited(_printKey()),
                      ),
                      const SizedBox(height: 18),
                      WarnBox(
                        showIcon: true,
                        child: Text(l10n.recoveryWarning),
                      ),
                      const SizedBox(height: 18),
                      const Spacer(),
                      _CheckRow(
                        label: l10n.recoverySaved,
                        value: _saved,
                        onChanged: (v) => setState(() => _saved = v),
                      ),
                      const SizedBox(height: 12),
                      LabeledInput(
                        label: l10n.typeBackLabel,
                        controller: _typeBack,
                        plainText: true,
                        uppercase: true,
                        showCheck: _typeBackOk,
                        helper: helper,
                        helperStyle: style,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 18),
                      PrimaryButton(
                        label: widget.finishLabel ?? l10n.finishSetup,
                        onPressed: (_saved && _typeBackOk) ? _finish : null,
                      ),
                    ],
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

/// The key as a two-column grid of groups, in a dashed box.
class _KeyBox extends StatelessWidget {
  const _KeyBox({required this.groups});

  final List<String> groups;

  @override
  Widget build(BuildContext context) {
    final style = AppText.mono.copyWith(fontSize: 24, letterSpacing: 1);
    final rows = <Widget>[];
    for (var i = 0; i < groups.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 12));
      rows.add(
        Row(
          children: [
            Expanded(
              child: Text(groups[i], textAlign: TextAlign.center, style: style),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: i + 1 < groups.length
                  ? Text(
                      groups[i + 1],
                      textAlign: TextAlign.center,
                      style: style,
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
    }
    return CustomPaint(
      painter: _DashedBorderPainter(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(children: rows),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const width = 2.0;
    final paint = Paint()
      ..color = AppColors.borderStrong
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final rrect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(width / 2),
      const Radius.circular(14),
    );
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 8), paint);
        d += 14;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => false;
}

/// A 26 dp checkbox with its text; the whole row is the tap target.
class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: value,
      label: label,
      onTap: () => onChanged(!value),
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 26,
                  height: 26,
                  child: FittedBox(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: Checkbox(
                        value: value,
                        activeColor: AppColors.green,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        onChanged: (v) => onChanged(v ?? false),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(label, style: AppText.body)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
