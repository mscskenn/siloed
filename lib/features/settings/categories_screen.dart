import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/settings_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/app_dialog.dart';
import '../common/back_button_labeled.dart';
import '../common/category_label.dart';
import '../common/labeled_input.dart';
import '../common/plain_text_button.dart';
import '../common/primary_button.dart';
import '../common/secondary_button.dart';
import '../common/settings_list.dart';
import '../common/warn_box.dart';
import '../unlock/session_controller.dart';

/// Settings -> Kinds of documents: add, rename, and delete unused document
/// categories. A category currently used by any document (including Trash) or
/// the fallback `'other'` kind cannot be deleted.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  List<String> _categories = const [];
  Map<String, int> _usage = const {};
  bool _loaded = false;
  bool _busy = false;
  bool _failed = false;

  bool _alive(Object? services) =>
      mounted &&
      widget.session.isUnlocked &&
      identical(widget.session.services, services);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final services = widget.session.services;
    final vault = widget.session.vault;
    if (services == null || vault == null) return;
    try {
      final settings = await SettingsRepository(vault).load();
      final docs = await services.docs.loadAll();
      if (!_alive(services)) return;
      final counts = <String, int>{};
      for (final d in docs) {
        counts[d.category] = (counts[d.category] ?? 0) + 1;
      }
      setState(() {
        _categories = List<String>.of(settings.categories);
        _usage = counts;
        _loaded = true;
        _failed = false;
      });
    } catch (e) {
      debugPrint('Loading categories failed (${e.runtimeType})');
      if (_alive(services)) setState(() => _failed = true);
    }
  }

  bool _isDuplicate(
    AppLocalizations l10n,
    String candidate, {
    String? ignoreKey,
  }) {
    final lower = candidate.trim().toLowerCase();
    for (final key in _categories) {
      if (key == ignoreKey) continue;
      if (key.toLowerCase() == lower) return true;
      if (categoryLabel(l10n, key).toLowerCase() == lower) return true;
    }
    return false;
  }

  Future<void> _add() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final name = await showDialog<String>(
      context: context,
      barrierColor: AppTheme.barrier,
      builder: (_) => _CategoryNameDialog(
        title: l10n.addKind,
        confirmLabel: l10n.save,
        validate: (v) {
          final t = v.trim();
          if (t.isEmpty) return l10n.kindNameEmpty;
          if (_isDuplicate(l10n, t)) return l10n.kindNameDuplicate;
          return null;
        },
      ),
    );
    if (name == null || !mounted) return;
    final services = widget.session.services;
    final vault = widget.session.vault;
    if (services == null || vault == null) return;

    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final repo = SettingsRepository(vault, nowMs: widget.session.nowMs);
      final s = await repo.load();
      if (!_alive(services)) return;
      final trimmed = name.trim();
      if (!s.categories.any((c) => c.toLowerCase() == trimmed.toLowerCase())) {
        // Insert before 'other' when present so 'Other' stays last.
        final otherIdx = s.categories.indexOf('other');
        if (otherIdx >= 0) {
          s.categories.insert(otherIdx, trimmed);
        } else {
          s.categories.add(trimmed);
        }
        await repo.save(s);
      }
      if (_alive(services)) await _load();
    } catch (e) {
      debugPrint('Adding category failed (${e.runtimeType})');
      if (_alive(services)) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rename(String oldKey) async {
    if (_busy || oldKey == 'other') return;
    final l10n = AppLocalizations.of(context);
    final currentDisplay = categoryLabel(l10n, oldKey);
    final nextName = await showDialog<String>(
      context: context,
      barrierColor: AppTheme.barrier,
      builder: (_) => _CategoryNameDialog(
        title: l10n.renameKindTitle,
        initial: currentDisplay,
        confirmLabel: l10n.save,
        validate: (v) {
          final t = v.trim();
          if (t.isEmpty) return l10n.kindNameEmpty;
          if (_isDuplicate(l10n, t, ignoreKey: oldKey)) {
            return l10n.kindNameDuplicate;
          }
          return null;
        },
      ),
    );
    if (nextName == null || !mounted) return;
    final trimmed = nextName.trim();
    if (trimmed == oldKey || trimmed == currentDisplay) return;

    final services = widget.session.services;
    final vault = widget.session.vault;
    if (services == null || vault == null) return;

    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final repo = SettingsRepository(vault, nowMs: widget.session.nowMs);
      final s = await repo.load();
      if (!_alive(services)) return;
      final idx = s.categories.indexOf(oldKey);
      if (idx >= 0) {
        s.categories[idx] = trimmed;
        await repo.save(s);
      }
      // Update every document currently using oldKey so nothing is orphaned.
      final docs = await services.docs.loadAll();
      for (final d in docs) {
        if (!_alive(services)) return;
        if (d.category != oldKey) continue;
        await services.docs.update(d.id, (cur) {
          if (cur.category == oldKey) cur.category = trimmed;
        });
      }
      if (_alive(services)) await _load();
    } catch (e) {
      debugPrint('Renaming category failed (${e.runtimeType})');
      if (_alive(services)) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(String key) async {
    if (_busy || key == 'other' || (_usage[key] ?? 0) > 0) return;
    final l10n = AppLocalizations.of(context);
    final label = categoryLabel(l10n, key);
    final confirmed = await showConfirmDialog(
      context,
      icon: Icons.delete_outline_rounded,
      title: l10n.deleteKindTitle(label),
      body: l10n.deleteKindBody,
      confirmLabel: l10n.deleteKind,
      danger: true,
    );
    if (!confirmed || !mounted) return;
    final services = widget.session.services;
    final vault = widget.session.vault;
    if (services == null || vault == null) return;

    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      // Re-check document usage right before deleting.
      final docs = await services.docs.loadAll();
      if (!_alive(services)) return;
      if (docs.any((d) => d.category == key)) {
        await _load();
        return;
      }
      final repo = SettingsRepository(vault, nowMs: widget.session.nowMs);
      final s = await repo.load();
      if (!_alive(services)) return;
      s.categories.remove(key);
      await repo.save(s);
      if (_alive(services)) await _load();
    } catch (e) {
      debugPrint('Deleting category failed (${e.runtimeType})');
      if (_alive(services)) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.documentKinds,
                          style: AppText.pageTitle.copyWith(fontSize: 26),
                        ),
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
                    if (_failed) ...[
                      WarnBox(showIcon: true, child: Text(l10n.somethingWrong)),
                      const SizedBox(height: 16),
                    ],
                    PrimaryButton(
                      label: l10n.addKind,
                      icon: Icons.add_rounded,
                      onPressed: _busy ? null : _add,
                    ),
                    const SizedBox(height: 18),
                    if (_loaded)
                      SettingsList(
                        children: [
                          for (final key in _categories)
                            _CategoryRow(
                              label: categoryLabel(l10n, key),
                              count: _usage[key] ?? 0,
                              canRename: key != 'other',
                              canDelete:
                                  key != 'other' && (_usage[key] ?? 0) == 0,
                              busy: _busy,
                              onRename: () => unawaited(_rename(key)),
                              onDelete: () => unawaited(_delete(key)),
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

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.label,
    required this.count,
    required this.canRename,
    required this.canDelete,
    required this.busy,
    required this.onRename,
    required this.onDelete,
  });

  final String label;
  final int count;
  final bool canRename;
  final bool canDelete;
  final bool busy;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: AppText.bodyStrong),
          const SizedBox(height: 2),
          Text(
            count == 0 ? l10n.kindUnused : l10n.kindInUse(count),
            style: AppText.caption,
          ),
          if (canRename || canDelete)
            Wrap(
              spacing: 8,
              runSpacing: 0,
              children: [
                if (canRename)
                  PlainTextButton(
                    label: l10n.renameKind,
                    fontSize: 15,
                    onPressed: busy ? null : onRename,
                  ),
                if (canDelete)
                  PlainTextButton(
                    label: l10n.deleteKind,
                    color: AppColors.danger,
                    fontSize: 15,
                    onPressed: busy ? null : onDelete,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _CategoryNameDialog extends StatefulWidget {
  const _CategoryNameDialog({
    required this.title,
    required this.confirmLabel,
    required this.validate,
    this.initial = '',
  });

  final String title;
  final String initial;
  final String confirmLabel;
  final String? Function(String) validate;

  @override
  State<_CategoryNameDialog> createState() => _CategoryNameDialogState();
}

class _CategoryNameDialogState extends State<_CategoryNameDialog> {
  late final TextEditingController _ctl = TextEditingController(
    text: widget.initial,
  );
  String? _error;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _submit() {
    final err = widget.validate(_ctl.text);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.of(context).pop(_ctl.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppDialog(
      icon: Icons.label_outline_rounded,
      iconBackground: AppColors.greenTint,
      iconColor: AppColors.greenDark,
      title: widget.title,
      content: [
        LabeledInput(
          label: l10n.kindNameLabel,
          controller: _ctl,
          incognito: true,
          helper: _error,
          helperStyle: InputHelperStyle.warn,
          textInputAction: TextInputAction.done,
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _submit(),
        ),
      ],
      actions: [
        PrimaryButton(
          label: widget.confirmLabel,
          height: 56,
          onPressed: _submit,
        ),
        SecondaryButton(
          label: l10n.cancel,
          height: 56,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
