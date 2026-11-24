import 'package:material_ui/material_ui.dart';

/// Up to [max] places the person used before on other documents that match
/// [typed] (handoff: "Used before"). [sourceCounts] maps each known source (a
/// trimmed, non-empty source of a document that is not in the trash) to how
/// many documents use it.
///
/// A source equal to the typed text (ignoring case) is left out. With no text:
/// the most used first, ties alphabetical. Otherwise the sources that contain
/// the text (ignoring case): those that start with it first, then by count,
/// then alphabetical.
List<String> sourceSuggestions(
  String typed,
  Map<String, int> sourceCounts, {
  int max = 5,
}) {
  final text = typed.trim().toLowerCase();
  int alphabetical(String a, String b) {
    final c = a.toLowerCase().compareTo(b.toLowerCase());
    return c != 0 ? c : a.compareTo(b);
  }

  final candidates = [
    for (final s in sourceCounts.keys)
      if (s.trim().isNotEmpty &&
          s.trim().toLowerCase() != text &&
          (text.isEmpty || s.toLowerCase().contains(text)))
        s,
  ];
  candidates.sort((a, b) {
    if (text.isNotEmpty) {
      final pa = a.toLowerCase().startsWith(text) ? 0 : 1;
      final pb = b.toLowerCase().startsWith(text) ? 0 : 1;
      if (pa != pb) return pa - pb;
    }
    final byCount = (sourceCounts[b] ?? 0) - (sourceCounts[a] ?? 0);
    return byCount != 0 ? byCount : alphabetical(a, b);
  });
  return candidates.take(max).toList();
}

/// The text a total is stored as: no peso sign, commas or spaces ("1,450.00"
/// is kept as "1450.00"). Null when [text] is not a plain number of 0 or more
/// (digits with an optional decimal point). Empty stays empty.
String? normalizeTotal(String text) {
  final t = text.replaceAll(RegExp(r'[₱,\s]'), '');
  if (t.isEmpty) return '';
  return RegExp(r'^(\d+\.?\d*|\.\d+)$').hasMatch(t) ? t : null;
}

/// The date picker for "Date on document": no date before 1900 and none after
/// [today] (a mistyped year would put the paper at the top of the library).
/// [initial] is moved into that range. Returns the chosen day at local
/// midnight, or null when cancelled.
Future<DateTime?> pickDocumentDate(
  BuildContext context, {
  required DateTime initial,
  required DateTime today,
}) {
  final first = DateTime(1900);
  final last = DateTime(today.year, today.month, today.day);
  var start = DateTime(initial.year, initial.month, initial.day);
  if (start.isAfter(last)) start = last;
  if (start.isBefore(first)) start = first;
  return showDatePicker(
    context: context,
    initialDate: start,
    firstDate: first,
    lastDate: last,
  );
}
