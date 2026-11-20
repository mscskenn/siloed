import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;

import 'app_localizations.dart';

/// Delegates for the app.
///
/// With Flutter 3.50 Material lives in `material_ui`, which has its own
/// `GlobalMaterialLocalizations` (including Tagalog). The copy inside
/// `flutter_localizations` (used by the generated
/// `AppLocalizations.localizationsDelegates`) targets the old, separate
/// Material and Cupertino types, so MaterialApp would warn for `tl`. Cupertino
/// comes from `cupertino_ui` for the same reason.
const List<LocalizationsDelegate<dynamic>> appLocalizationsDelegates =
    <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
];
