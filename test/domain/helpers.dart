import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/vault/vault.dart';
import 'package:dockeeper/domain/models.dart';

Future<Vault> openTestVault(Directory dir) async =>
    Vault.open(dir, await AesGcm.with256bits().newSecretKey(),
        deviceId: 'dev-test');

KeeperDocument sampleDoc(String id,
        {List<DocPage>? pages, int addedAtMs = 1000, int? deletedAtMs}) =>
    KeeperDocument(
      id: id,
      pages: pages ??
          [
            DocPage(originalBlobId: 'o1', originalMime: 'image/jpeg'),
          ],
      source: 'camera',
      category: 'receipt',
      total: '12.50',
      addedAtMs: addedAtMs,
      deletedAtMs: deletedAtMs,
    );
