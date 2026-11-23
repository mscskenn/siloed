import '../../l10n/app_localizations.dart';

/// The six built-in category keys with their display label in the active
/// language. The stored key always stays English.
Map<String, String> categoryLabels(AppLocalizations l10n) => {
  'receipt': l10n.categoryReceipt,
  'bill': l10n.categoryBill,
  'id': l10n.categoryId,
  'warranty': l10n.categoryWarranty,
  'school': l10n.categorySchool,
  'other': l10n.categoryOther,
};

/// The label of the category [key]; a key that is not one of the six (a
/// category the person made) is shown as it is.
String categoryLabel(AppLocalizations l10n, String key) =>
    categoryLabels(l10n)[key] ?? key;
