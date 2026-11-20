import '../core/vault/vault.dart';
import 'models.dart';

/// Settings on top of the vault. One record, kind and id `settings`.
class SettingsRepository {
  static const String kind = 'settings';
  static const String recordId = 'settings';

  final Vault _vault;
  final int Function() _now;

  SettingsRepository(Vault vault, {int Function()? nowMs})
      : _vault = vault,
        _now = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  /// The stored settings, or the defaults when none are stored (nothing is
  /// written). A malformed record throws.
  Future<AppSettings> load() async {
    final r = await _vault.records.get(recordId);
    if (r == null || r.deletedAtMs != null) return AppSettings();
    if (r.kind != kind) throw const FormatException('Not a settings record');
    return AppSettings.fromJson(r.body);
  }

  Future<void> save(AppSettings s) => _vault.records.put(VaultRecord(
        id: recordId,
        kind: kind,
        deviceId: _vault.deviceId,
        updatedAtMs: _now(),
        body: s.toJson(),
      ));
}
