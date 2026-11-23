import 'dart:async';
import 'dart:typed_data';

import 'package:dockeeper/features/library/thumbnail_cache.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List bytes(int n) => Uint8List.fromList([n]);

void main() {
  test(
    'holds at most 200 pictures; the least recently used goes first',
    () async {
      final cache = ThumbnailCache();
      expect(cache.capacity, 200);
      for (var i = 0; i < 250; i++) {
        await cache.get('b$i', () async => bytes(i));
      }
      expect(cache.length, 200);
      expect(cache.contains('b0'), isFalse);
      expect(cache.contains('b49'), isFalse);
      expect(cache.contains('b50'), isTrue);
      expect(cache.contains('b249'), isTrue);
    },
  );

  test('a picture that was used again stays; the next one goes', () async {
    final cache = ThumbnailCache(capacity: 3);
    for (final k in ['a', 'b', 'c']) {
      await cache.get(k, () async => bytes(k.codeUnitAt(0)));
    }
    expect(cache.peek('a'), isNotNull); // a is now the newest
    await cache.get('d', () async => bytes(1));
    expect(cache.contains('b'), isFalse);
    expect(cache.contains('a'), isTrue);
    expect(cache.contains('c'), isTrue);
    expect(cache.contains('d'), isTrue);
  });

  test('a cached picture is not loaded again', () async {
    final cache = ThumbnailCache();
    var loads = 0;
    Future<Uint8List?> load() async {
      loads++;
      return bytes(1);
    }

    await cache.get('a', load);
    await cache.get('a', load);
    expect(loads, 1);
  });

  test('cards that ask at the same time share one load', () async {
    final cache = ThumbnailCache();
    final gate = Completer<Uint8List?>();
    var loads = 0;
    Future<Uint8List?> load() {
      loads++;
      return gate.future;
    }

    final f1 = cache.get('a', load);
    final f2 = cache.get('a', load);
    gate.complete(bytes(7));
    expect(await f1, bytes(7));
    expect(await f2, bytes(7));
    expect(loads, 1);
  });

  test('a failed or empty load gives null and is not remembered', () async {
    final cache = ThumbnailCache();
    expect(await cache.get('a', () async => throw StateError('x')), isNull);
    expect(await cache.get('b', () async => null), isNull);
    expect(cache.length, 0);
    expect(await cache.get('a', () async => bytes(1)), bytes(1));
  });

  test('clear drops everything', () async {
    final cache = ThumbnailCache();
    await cache.get('a', () async => bytes(1));
    await cache.get('b', () async => bytes(2));
    cache.clear();
    expect(cache.length, 0);
    expect(cache.peek('a'), isNull);
  });

  test(
    'a picture that finishes decrypting after a clear is not stored',
    () async {
      final cache = ThumbnailCache();
      final gate = Completer<Uint8List?>();
      final pending = cache.get('a', () => gate.future);
      cache.clear(); // the app locks while the picture is being read
      gate.complete(bytes(9));
      expect(await pending, isNull);
      expect(cache.length, 0);
      expect(cache.contains('a'), isFalse);
    },
  );
}
