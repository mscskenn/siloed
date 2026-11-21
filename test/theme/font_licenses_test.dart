import 'package:dockeeper/theme/font_licenses.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('registers one licence per bundled font family', () async {
    registerFontLicenses();
    final entries = await LicenseRegistry.licenses.toList();
    final byPackage = <String, String>{};
    for (final e in entries) {
      for (final p in e.packages) {
        byPackage[p] = e.paragraphs.map((x) => x.text).join('\n');
      }
    }
    for (final family in fontLicenseAssets.keys) {
      expect(byPackage[family], contains('SIL Open Font License'),
          reason: family);
    }
  });
}
