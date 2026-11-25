import 'dart:io';

import 'package:dockeeper/core/vault/vault.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/domain/settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Directory dir;
  late Vault vault;
  late SettingsRepository repo;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('settings_');
    vault = await openTestVault(dir);
    repo = SettingsRepository(vault, nowMs: () => 4242);
  });
  tearDown(() async => dir.delete(recursive: true));

  test('defaults when nothing is stored, and load does not write', () async {
    final s = await repo.load();
    expect(s.dateBasis, DateBasis.documentDate);
    expect(s.autoLockSeconds, 180);
    expect(s.lastBackupMs, isNull);
    expect(s.categories,
        ['receipt', 'bill', 'id', 'warranty', 'school', 'other']);
    expect(await vault.records.all(), isEmpty);
  });

  test('round trip', () async {
    final s = AppSettings(
      dateBasis: DateBasis.dateAdded,
      autoLockSeconds: 300,
      lastBackupMs: 99,
      categories: ['receipt', 'other'],
    );
    await repo.save(s);
    final r = await repo.load();
    expect(r.dateBasis, DateBasis.dateAdded);
    expect(r.autoLockSeconds, 300);
    expect(r.lastBackupMs, 99);
    expect(r.categories, ['receipt', 'other']);
    final rec = (await vault.records.get('settings'))!;
    expect(rec.kind, 'settings');
    expect(rec.deviceId, 'dev-test');
    expect(rec.updatedAtMs, 4242);
  });

  Future<void> putBody(Map<String, dynamic> body) =>
      vault.records.put(VaultRecord(
          id: 'settings',
          kind: 'settings',
          deviceId: 'dev-test',
          updatedAtMs: 1,
          body: body));

  test('non-positive autoLockSeconds clamps to default 180 on load', () async {
    await putBody({'v': 1, 'autoLockSeconds': 0});
    expect((await repo.load()).autoLockSeconds, 180);
    await putBody({'v': 1, 'autoLockSeconds': -30});
    expect((await repo.load()).autoLockSeconds, 180);
  });

  test('unknown enum names fall back to defaults', () async {
    await putBody({
      'v': 1,
      'dateBasis': 'whenever',
      'autoLockSeconds': 60,
      'biometricEnabled': false,
      'categories': ['bill'],
    });
    final s = await repo.load();
    expect(s.dateBasis, DateBasis.documentDate);
    expect(s.autoLockSeconds, 60);
    expect(s.categories, ['bill']);
  });

  test('an old biometricEnabled key is ignored, even a wrong-typed one', () async {
    for (final v in <Object?>[true, 'yes']) {
      await putBody({'v': 1, 'biometricEnabled': v, 'autoLockSeconds': 120});
      final s = await repo.load();
      expect(s.autoLockSeconds, 120);
      expect(s.toJson().containsKey('biometricEnabled'), isFalse);
    }
  });

  test('old settings with textSize and languageCode still load', () async {
    await putBody({
      'v': 1,
      'languageCode': 'tl',
      'textSize': 'extraLarge',
      'dateBasis': 'dateAdded',
      'autoLockSeconds': 300,
    });
    final s = await repo.load();
    expect(s.dateBasis, DateBasis.dateAdded);
    expect(s.autoLockSeconds, 300);
  });

  test('saved settings no longer contain textSize or languageCode', () {
    final json = AppSettings().toJson();
    expect(json.containsKey('textSize'), isFalse);
    expect(json.containsKey('languageCode'), isFalse);
  });

  test('wrong-typed field is FormatException', () async {
    await putBody({'v': 1, 'autoLockSeconds': 'x'});
    await expectLater(repo.load(), throwsFormatException);
  });
}
