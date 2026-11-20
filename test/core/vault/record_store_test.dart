import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/crypto/aead.dart';
import 'package:dockeeper/core/vault/record_store.dart';
import 'package:flutter_test/flutter_test.dart';

VaultRecord _rec(String id,
        {String kind = 'document', int at = 1000, Map<String, dynamic>? body}) =>
    VaultRecord(
        id: id,
        kind: kind,
        deviceId: 'dev-1',
        updatedAtMs: at,
        body: body ?? {'title': 'Passport', 'tags': ['id', 'travel'], 'n': 3});

Uint8List _aad(String id) => Uint8List.fromList(
    [...utf8.encode('dockeeper/record/v1'), 0, ...utf8.encode(id)]);

void main() {
  late Directory dir;
  late SecretKey key;
  late RecordStore store;

  File file(String name) => File('${dir.path}${Platform.pathSeparator}$name');

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('records_');
    key = await AesGcm.with256bits().newSecretKey();
    store = RecordStore(dir, key);
  });
  tearDown(() async => dir.delete(recursive: true));

  test('round trip keeps every field including body', () async {
    await store.put(_rec('r1'));
    final r = (await store.get('r1'))!;
    expect(r.id, 'r1');
    expect(r.kind, 'document');
    expect(r.deviceId, 'dev-1');
    expect(r.updatedAtMs, 1000);
    expect(r.deletedAtMs, isNull);
    expect(r.body, {'title': 'Passport', 'tags': ['id', 'travel'], 'n': 3});
  });

  test('get of an unknown id is null; put replaces', () async {
    expect(await store.get('nope'), isNull);
    await store.put(_rec('r1'));
    await store.put(_rec('r1', at: 2000, body: {'title': 'New'}));
    final r = (await store.get('r1'))!;
    expect(r.updatedAtMs, 2000);
    expect(r.body, {'title': 'New'});
  });

  test('disk holds only ciphertext: no title, no kind, no device id', () async {
    await store.put(_rec('r1', kind: 'secretkind'));
    final text = latin1.decode(file('r1').readAsBytesSync());
    expect(text, isNot(contains('Passport')));
    expect(text, isNot(contains('secretkind')));
    expect(text, isNot(contains('dev-1')));
  });

  test('exact AAD layout: record/v1 || 0 || id', () async {
    await store.put(_rec('r1'));
    final clear =
        await Aead.open(key, file('r1').readAsBytesSync(), aad: _aad('r1'));
    final json = jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
    expect(json.keys.toSet(), {
      'id', 'kind', 'deviceId', 'updatedAtMs', 'deletedAtMs', 'body' //
    });
    expect(json['id'], 'r1');
    expect(json['kind'], 'document');
    expect(json['deletedAtMs'], isNull);
  });

  test('wrong key throws AuthFailure', () async {
    await store.put(_rec('r1'));
    final other = RecordStore(dir, await AesGcm.with256bits().newSecretKey());
    await expectLater(other.get('r1'), throwsA(isA<AuthFailure>()));
  });

  test('a record file renamed to another id fails to open', () async {
    await store.put(_rec('r1'));
    file('r1').renameSync(file('r2').path);
    await expectLater(store.get('r2'), throwsA(isA<AuthFailure>()));
  });

  test('a bit flip fails with AuthFailure', () async {
    await store.put(_rec('r1'));
    final b = file('r1').readAsBytesSync();
    b[20] ^= 1;
    file('r1').writeAsBytesSync(b);
    await expectLater(store.get('r1'), throwsA(isA<AuthFailure>()));
  });

  test('JSON id that differs from the file id fails even if the AAD matches',
      () async {
    final json = jsonEncode({
      'id': 'other',
      'kind': 'document',
      'deviceId': 'd',
      'updatedAtMs': 1,
      'deletedAtMs': null,
      'body': {},
    });
    final sealed = await Aead.seal(key, Uint8List.fromList(utf8.encode(json)),
        aad: _aad('r1'));
    file('r1').writeAsBytesSync(sealed);
    await expectLater(store.get('r1'), throwsA(isA<AuthFailure>()));
  });

  test('tombstone keeps id and kind, sets times and device, empties body',
      () async {
    await store.put(_rec('r1', kind: 'document'));
    await store.tombstone('r1', nowMs: 5000, deviceId: 'dev-2');
    final r = (await store.get('r1'))!;
    expect(r.id, 'r1');
    expect(r.kind, 'document');
    expect(r.deletedAtMs, 5000);
    expect(r.updatedAtMs, 5000);
    expect(r.deviceId, 'dev-2');
    expect(r.body, isEmpty);
  });

  test('tombstone of an unknown id is a no-op; of a tombstone is unchanged',
      () async {
    await store.tombstone('ghost', nowMs: 1, deviceId: 'd');
    expect(file('ghost').existsSync(), isFalse);
    await store.put(_rec('r1'));
    await store.tombstone('r1', nowMs: 5000, deviceId: 'dev-2');
    await store.tombstone('r1', nowMs: 9000, deviceId: 'dev-3');
    final r = (await store.get('r1'))!;
    expect(r.deletedAtMs, 5000);
    expect(r.updatedAtMs, 5000);
    expect(r.deviceId, 'dev-2');
  });

  test('purgeTombstonesBefore removes only older tombstones', () async {
    await store.put(_rec('live'));
    await store.put(_rec('old'));
    await store.put(_rec('edge'));
    await store.put(_rec('new'));
    await store.tombstone('old', nowMs: 100, deviceId: 'd');
    await store.tombstone('edge', nowMs: 500, deviceId: 'd');
    await store.tombstone('new', nowMs: 900, deviceId: 'd');
    expect(await store.purgeTombstonesBefore(500), 1);
    expect(await store.get('old'), isNull);
    expect(await store.get('edge'), isNotNull); // not strictly older
    expect(await store.get('new'), isNotNull);
    expect((await store.get('live'))!.body['title'], 'Passport');
    expect(await store.purgeTombstonesBefore(500), 0);
  });

  test('crash leftover: a .tmp beside a target leaves the old record readable',
      () async {
    await store.put(_rec('r1'));
    file('r1.tmp').writeAsBytesSync([1, 2, 3]);
    file('r2.tmp').writeAsBytesSync([4, 5, 6]); // crash before the first rename
    expect((await store.get('r1'))!.body['title'], 'Passport');
    expect(await store.get('r2'), isNull);
    expect((await store.all()).map((r) => r.id), ['r1']);
  });

  test('all() returns every record, live and tombstoned', () async {
    await store.put(_rec('a'));
    await store.put(_rec('b', kind: 'folder'));
    await store.tombstone('a', nowMs: 1, deviceId: 'd');
    final all = await store.all();
    expect(all.map((r) => r.id).toList()..sort(), ['a', 'b']);
  });

  test('all() throws AuthFailure when one record is corrupt (never silent)',
      () async {
    await store.put(_rec('a'));
    await store.put(_rec('b'));
    final b = file('b').readAsBytesSync();
    b[b.length - 1] ^= 1;
    file('b').writeAsBytesSync(b);
    await expectLater(store.all(), throwsA(isA<AuthFailure>()));
  });

  test('ids that could escape the folder are rejected', () async {
    for (final bad in ['', '../x', 'a/b', r'a\b', 'a.b', 'x' * 65]) {
      await expectLater(store.put(_rec(bad)), throwsArgumentError, reason: bad);
      await expectLater(store.get(bad), throwsArgumentError, reason: bad);
      await expectLater(store.tombstone(bad, nowMs: 1, deviceId: 'd'),
          throwsArgumentError,
          reason: bad);
    }
  });
}
