// Task 18b (Global Constraints, never break 2): nothing decrypted is written
// to disk by the document view. The folder must not use a path-based PDF
// open, make files, or write bytes.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lib/features/document_view/ never opens a PDF from a path or writes a file', () {
    final dir = Directory('lib/features/document_view');
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);
    // Path-based opening, file objects, and every kind of write.
    final forbidden = [
      'openFile',
      'File(',
      'writeAsBytes',
      'writeAsString',
      'dart:io',
      'openAsset',
      'getTemporaryDirectory',
    ];
    for (final f in files) {
      final text = f.readAsStringSync();
      for (final word in forbidden) {
        expect(
          text.contains(word),
          isFalse,
          reason: '${f.path} contains "$word"',
        );
      }
    }
  });
}
