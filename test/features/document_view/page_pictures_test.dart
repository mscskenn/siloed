// Task 18c carry m9: a disposed PagePictures hands out nothing and caches
// nothing (real vault, real blobs).
import 'package:dockeeper/features/document_view/page_pictures.dart';
import 'package:flutter_test/flutter_test.dart';

import 'document_support.dart';

void main() {
  late DocRig rig;

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  testWidgets('after dispose, cleaned and originalPreview return null', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await rig.unlock();
      final d = await rig.addDoc('d1', pages: 1);
      final page = d.pages.first;
      final pictures = PagePictures(
        blobs: rig.vault.blobs,
        heic: FakeHeic(rig.pics['d1']!.first.original),
      );
      // Before: both are made.
      expect(await pictures.cleaned(page.cleanedBlobId!), isNotNull);
      expect(await pictures.originalPreview(page, full: false), isNotNull);
      pictures.dispose();
      // After: nothing is decrypted or kept, even for a blob it had before.
      expect(await pictures.cleaned(page.cleanedBlobId!), isNull);
      expect(await pictures.originalPreview(page, full: false), isNull);
      expect(await pictures.originalPreview(page, full: true), isNull);
    });
  });

  testWidgets('a load that finishes after dispose is not kept', (tester) async {
    await tester.runAsync(() async {
      await rig.unlock();
      final d = await rig.addDoc('d1', pages: 1);
      final page = d.pages.first;
      final pictures = PagePictures(
        blobs: rig.vault.blobs,
        heic: FakeHeic(rig.pics['d1']!.first.original),
      );
      final started = pictures.originalPreview(page, full: false);
      pictures.dispose();
      expect(await started, isNull);
    });
  });
}
