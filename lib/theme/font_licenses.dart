import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The bundled fonts: family name (shown on the licences page) and the
/// asset holding that family's licence text.
const Map<String, String> fontLicenseAssets = {
  'Source Serif 4': 'assets/fonts/SourceSerif4-LICENSE.md',
  'Atkinson Hyperlegible': 'assets/fonts/AtkinsonHyperlegible-OFL.txt',
  'JetBrains Mono': 'assets/fonts/JetBrainsMono-OFL.txt',
};

/// Adds one licence entry per bundled font family to Flutter's
/// [LicenseRegistry] (handoff hard rule 6). Call once from `main()`.
void registerFontLicenses({AssetBundle? bundle}) {
  final source = bundle ?? rootBundle;
  fontLicenseAssets.forEach((family, asset) {
    LicenseRegistry.addLicense(() async* {
      final text = await source.loadString(asset);
      yield LicenseEntryWithLineBreaks(<String>[family], text);
    });
  });
}
