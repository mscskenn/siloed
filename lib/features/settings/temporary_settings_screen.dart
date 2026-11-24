import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/back_button_labeled.dart';
import '../common/settings_list.dart';
import '../document_view/trash_screen.dart';
import '../unlock/session_controller.dart';
import 'fingerprint_setting.dart';

/// TEMPORARY settings screen (Task 17): the app bar of the final design, the
/// fingerprint row and, from Task 18, the Trash row. Task 21 replaces it with
/// the real Settings screen and moves the Trash row there.
class TemporarySettingsScreen extends StatefulWidget {
  const TemporarySettingsScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<TemporarySettingsScreen> createState() =>
      _TemporarySettingsScreenState();
}

class _TemporarySettingsScreenState extends State<TemporarySettingsScreen> {
  /// How many documents are in the trash, or null until it is read.
  int? _trashCount;

  bool _alive(Object? services) =>
      mounted &&
      widget.session.isUnlocked &&
      identical(widget.session.services, services);

  @override
  void initState() {
    super.initState();
    unawaited(_readCount());
  }

  Future<void> _readCount() async {
    final services = widget.session.services;
    if (services == null) return;
    try {
      final all = await services.docs.loadAll();
      if (!_alive(services)) return;
      setState(() => _trashCount = all.where((d) => d.isTrashed).length);
    } catch (e) {
      debugPrint('Counting the trash failed (${e.runtimeType})');
    }
  }

  Future<void> _openTrash() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => TrashScreen(session: widget.session)),
    );
    // Something may have been brought back or deleted.
    if (mounted) await _readCount();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final count = _trashCount;
    final countText = count == null ? null : l10n.docCount(count);
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BackButtonLabeled(
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Text(
                        l10n.settings,
                        style: AppText.pageTitle.copyWith(fontSize: 26),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FingerprintSetting(session: widget.session),
                    const SizedBox(height: 14),
                    SettingsList(
                      children: [
                        Semantics(
                          button: true,
                          excludeSemantics: true,
                          label: countText == null
                              ? l10n.trash
                              : '${l10n.trash}, $countText',
                          onTap: _openTrash,
                          child: InkWell(
                            onTap: _openTrash,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 60),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        l10n.trash,
                                        style: AppText.bodyStrong,
                                      ),
                                    ),
                                    if (countText != null) ...[
                                      const SizedBox(width: 10),
                                      Flexible(
                                        child: Text(
                                          countText,
                                          style: AppText.body.copyWith(
                                            color: AppColors.inkMuted,
                                          ),
                                          textAlign: TextAlign.end,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(width: 6),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      color: AppColors.inkMuted,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
