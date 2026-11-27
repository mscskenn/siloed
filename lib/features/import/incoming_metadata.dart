import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../details/details_change.dart';
import '../document_view/label_editor.dart';

const String incomingMetadataPrefix = 'siloed:v1 ';
const int _maxJsonLength = 4096;
const int _maxDecompressedObjStmBytes = 256 * 1024;
const int _maxSourceLength = 120;
const int _maxCategoryLength = 60;

final RegExp _controlCharsPattern = RegExp(r'[\x00-\x1F\x7F]');
final RegExp _datePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
final RegExp _xmlEntityPattern = RegExp(r'&(quot|amp|lt|gt|apos);');
final RegExp _xmpKeywordsPattern = RegExp(
  r'<pdf:Keywords(?:\s[^>]*)?>([\s\S]*?)</pdf:Keywords>',
);
final RegExp _objStmTypePattern = RegExp(r'/Type\s*/ObjStm(?=[\s/>\[<({%\]])');
final RegExp _flateFilterPattern = RegExp(
  r'/Filter\s*(?:/FlateDecode(?=[\s/>\[<({%\]])|\[\s*/FlateDecode\s*\])',
);
final RegExp _lengthPattern = RegExp(r'/Length\s+(\d+)(?=[\s/>\[<({%\]])');

class _ValidatedMetadata {
  const _ValidatedMetadata({
    this.source,
    this.total,
    this.category,
    this.documentDateMs,
  });

  final String? source;
  final String? total;
  final String? category;
  final int? documentDateMs;

  bool get isEmpty =>
      source == null &&
      total == null &&
      category == null &&
      documentDateMs == null;

  _ValidatedMetadata mergeFallback(_ValidatedMetadata fallback) {
    return _ValidatedMetadata(
      source: source ?? fallback.source,
      total: total ?? fallback.total,
      category: category ?? fallback.category,
      documentDateMs: documentDateMs ?? fallback.documentDateMs,
    );
  }
}

class _DecompressLimitException implements Exception {
  const _DecompressLimitException();
}

class _BoundedSink implements Sink<List<int>> {
  _BoundedSink(this.maxBytes);

  final int maxBytes;
  final BytesBuilder _builder = BytesBuilder(copy: false);
  int _total = 0;

  @override
  void add(List<int> data) {
    _total += data.length;
    if (_total > maxBytes) {
      throw const _DecompressLimitException();
    }
    _builder.add(data);
  }

  @override
  void close() {}

  Uint8List takeBytes() => _builder.takeBytes();
}

/// Parses `siloed:v1 {...}` metadata from [pdfBytes] (checking uncompressed
/// `/Keywords`, FlateDecode `/ObjStm` `/Keywords`, and XMP `<pdf:Keywords>`)
/// with [extraText] as a per-field fallback.
///
/// Returns `null` when no valid field is found. Never mutates [pdfBytes] and
/// never throws on malformed PDF, deflate, or JSON input.
DetailsChange? parseIncomingMetadata({
  required Uint8List pdfBytes,
  String? extraText,
  required int nowMs,
}) {
  final now = DateTime.fromMillisecondsSinceEpoch(nowMs);
  final todayMidnight = DateTime(now.year, now.month, now.day);

  var merged = const _ValidatedMetadata();

  if (pdfBytes.isNotEmpty) {
    final pdfText = String.fromCharCodes(pdfBytes);

    merged = _mergeFromKeywordTexts(
      merged,
      _extractKeywordsStrings(pdfText),
      todayMidnight,
    );

    for (final streamBytes in _extractObjStmStreams(pdfBytes, pdfText)) {
      final inflated = _inflateBounded(streamBytes, _maxDecompressedObjStmBytes);
      if (inflated == null || inflated.isEmpty) continue;
      final objStmText = String.fromCharCodes(inflated);
      merged = _mergeFromKeywordTexts(
        merged,
        _extractKeywordsStrings(objStmText),
        todayMidnight,
      );
    }

    for (final match in _xmpKeywordsPattern.allMatches(pdfText)) {
      final raw = match.group(1);
      if (raw == null || raw.isEmpty) continue;
      final unescaped = _unescapeXml(raw);
      merged = _mergeFromText(merged, unescaped, todayMidnight);
    }
  }

  if (extraText != null && extraText.isNotEmpty) {
    merged = _mergeFromText(merged, extraText, todayMidnight);
  }

  if (merged.isEmpty) return null;

  return DetailsChange(
    source: merged.source,
    total: merged.total,
    category: merged.category,
    documentDateMs: merged.documentDateMs,
  );
}

_ValidatedMetadata _mergeFromKeywordTexts(
  _ValidatedMetadata current,
  Iterable<String> texts,
  DateTime todayMidnight,
) {
  var result = current;
  for (final text in texts) {
    result = _mergeFromText(result, text, todayMidnight);
  }
  return result;
}

_ValidatedMetadata _mergeFromText(
  _ValidatedMetadata current,
  String text,
  DateTime todayMidnight,
) {
  final parsed = _extractAndValidateFromText(text, todayMidnight);
  if (parsed == null) return current;
  return current.mergeFallback(parsed);
}

List<String> _extractKeywordsStrings(String text) {
  final results = <String>[];
  const key = '/Keywords';
  var searchFrom = 0;

  while (searchFrom < text.length) {
    final idx = text.indexOf(key, searchFrom);
    if (idx < 0) break;
    searchFrom = idx + key.length;

    // Ensure '/Keywords' is a complete PDF name token.
    if (searchFrom < text.length && !_isPdfDelimiterOrSpace(text.codeUnitAt(searchFrom))) {
      continue;
    }

    var pos = searchFrom;
    while (pos < text.length && _isPdfWhitespace(text.codeUnitAt(pos))) {
      pos++;
    }
    if (pos >= text.length) break;

    final ch = text.codeUnitAt(pos);
    if (ch == 0x28 /* '(' */) {
      final decoded = _readPdfLiteralString(text, pos);
      if (decoded != null) results.add(decoded);
    } else if (ch == 0x3C /* '<' */) {
      if (pos + 1 < text.length && text.codeUnitAt(pos + 1) == 0x3C) {
        continue; // Dictionary '<<', not a hex string.
      }
      final decoded = _readPdfHexString(text, pos);
      if (decoded != null) results.add(decoded);
    }
  }

  return results;
}

String? _readPdfLiteralString(String text, int openParenIndex) {
  final bytes = <int>[];
  var depth = 1;
  var i = openParenIndex + 1;

  while (i < text.length && depth > 0) {
    final c = text.codeUnitAt(i);
    if (c == 0x5C /* '\' */) {
      i++;
      if (i >= text.length) break;
      final esc = text.codeUnitAt(i);
      switch (esc) {
        case 0x6E: // n
          bytes.add(0x0A);
          i++;
        case 0x72: // r
          bytes.add(0x0D);
          i++;
        case 0x74: // t
          bytes.add(0x09);
          i++;
        case 0x62: // b
          bytes.add(0x08);
          i++;
        case 0x66: // f
          bytes.add(0x0C);
          i++;
        case 0x0D: // CR or CRLF line continuation
          i++;
          if (i < text.length && text.codeUnitAt(i) == 0x0A) i++;
        case 0x0A: // LF line continuation
          i++;
        default:
          if (esc >= 0x30 && esc <= 0x37) {
            // Up to 3 octal digits.
            var val = esc - 0x30;
            i++;
            for (var k = 0; k < 2 && i < text.length; k++) {
              final d = text.codeUnitAt(i);
              if (d < 0x30 || d > 0x37) break;
              val = (val << 3) + (d - 0x30);
              i++;
            }
            bytes.add(val & 0xFF);
          } else {
            bytes.add(esc & 0xFF);
            i++;
          }
      }
    } else if (c == 0x28 /* '(' */) {
      depth++;
      bytes.add(c);
      i++;
    } else if (c == 0x29 /* ')' */) {
      depth--;
      if (depth > 0) {
        bytes.add(c);
      }
      i++;
    } else {
      bytes.add(c & 0xFF);
      i++;
    }
  }

  if (depth != 0) return null;
  return _decodePdfStringBytes(bytes);
}

String? _readPdfHexString(String text, int openAngleIndex) {
  final digits = StringBuffer();
  var i = openAngleIndex + 1;
  var closed = false;

  while (i < text.length) {
    final c = text.codeUnitAt(i);
    if (c == 0x3E /* '>' */) {
      closed = true;
      break;
    }
    if (_isPdfWhitespace(c)) {
      i++;
      continue;
    }
    if (_isHexDigit(c)) {
      digits.writeCharCode(c);
      i++;
      continue;
    }
    return null;
  }

  if (!closed) return null;

  var hex = digits.toString();
  if (hex.length.isOdd) {
    hex = '${hex}0';
  }
  final bytes = <int>[];
  for (var j = 0; j < hex.length; j += 2) {
    bytes.add(int.parse(hex.substring(j, j + 2), radix: 16));
  }
  return _decodePdfStringBytes(bytes);
}

String _decodePdfStringBytes(List<int> bytes) {
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    final codeUnits = <int>[];
    for (var i = 2; i + 1 < bytes.length; i += 2) {
      codeUnits.add((bytes[i] << 8) | bytes[i + 1]);
    }
    return String.fromCharCodes(codeUnits);
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

List<Uint8List> _extractObjStmStreams(Uint8List pdfBytes, String pdfText) {
  final streams = <Uint8List>[];

  for (final match in _objStmTypePattern.allMatches(pdfText)) {
    final dictStart = _findEnclosingDictStart(pdfText, match.start);
    if (dictStart < 0) continue;
    final dictEnd = _findEnclosingDictEnd(pdfText, dictStart);
    if (dictEnd < 0) continue;

    final dictText = pdfText.substring(dictStart, dictEnd + 2);
    if (!_flateFilterPattern.hasMatch(dictText)) continue;

    var pos = dictEnd + 2;
    while (pos < pdfText.length && _isPdfWhitespace(pdfText.codeUnitAt(pos))) {
      pos++;
    }
    if (!pdfText.startsWith('stream', pos)) continue;
    pos += 6; // 'stream'.length

    if (pos < pdfText.length && pdfText.codeUnitAt(pos) == 0x0D) {
      pos++;
      if (pos < pdfText.length && pdfText.codeUnitAt(pos) == 0x0A) {
        pos++;
      }
    } else if (pos < pdfText.length && pdfText.codeUnitAt(pos) == 0x0A) {
      pos++;
    } else {
      continue;
    }

    final streamStart = pos;
    var streamEnd = -1;

    final lengthMatch = _lengthPattern.firstMatch(dictText);
    if (lengthMatch != null) {
      final declaredLen = int.tryParse(lengthMatch.group(1)!);
      if (declaredLen != null &&
          declaredLen >= 0 &&
          streamStart + declaredLen <= pdfBytes.length) {
        var checkPos = streamStart + declaredLen;
        while (checkPos < pdfText.length &&
            _isPdfWhitespace(pdfText.codeUnitAt(checkPos))) {
          checkPos++;
        }
        if (pdfText.startsWith('endstream', checkPos)) {
          streamEnd = streamStart + declaredLen;
        }
      }
    }

    if (streamEnd < 0) {
      final endIdx = pdfText.indexOf('endstream', streamStart);
      if (endIdx < 0) continue;
      var trimmedEnd = endIdx;
      if (trimmedEnd > streamStart &&
          pdfText.codeUnitAt(trimmedEnd - 1) == 0x0A) {
        trimmedEnd--;
        if (trimmedEnd > streamStart &&
            pdfText.codeUnitAt(trimmedEnd - 1) == 0x0D) {
          trimmedEnd--;
        }
      } else if (trimmedEnd > streamStart &&
          pdfText.codeUnitAt(trimmedEnd - 1) == 0x0D) {
        trimmedEnd--;
      }
      streamEnd = trimmedEnd;
    }

    if (streamEnd <= streamStart) continue;
    streams.add(Uint8List.sublistView(pdfBytes, streamStart, streamEnd));
  }

  return streams;
}

int _findEnclosingDictStart(String text, int insidePos) {
  final limit = insidePos > 1024 ? insidePos - 1024 : 0;
  var depth = 0;
  var i = insidePos - 1;

  while (i >= limit) {
    final c = text.codeUnitAt(i);
    if (c == 0x3E /* '>' */ && i > limit && text.codeUnitAt(i - 1) == 0x3E) {
      depth++;
      i -= 2;
      continue;
    }
    if (c == 0x3C /* '<' */ && i > limit && text.codeUnitAt(i - 1) == 0x3C) {
      if (depth == 0) return i - 1;
      depth--;
      i -= 2;
      continue;
    }
    i--;
  }

  return -1;
}

int _findEnclosingDictEnd(String text, int dictStart) {
  final limit =
      dictStart + 1024 < text.length ? dictStart + 1024 : text.length;
  var depth = 0;
  var i = dictStart;

  while (i + 1 < limit) {
    final c = text.codeUnitAt(i);
    if (c == 0x3C && text.codeUnitAt(i + 1) == 0x3C) {
      depth++;
      i += 2;
      continue;
    }
    if (c == 0x3E && text.codeUnitAt(i + 1) == 0x3E) {
      depth--;
      if (depth == 0) return i;
      i += 2;
      continue;
    }
    i++;
  }

  return -1;
}

Uint8List? _inflateBounded(Uint8List compressed, int maxBytes) {
  final outSink = _BoundedSink(maxBytes);
  try {
    final inSink = ZLibDecoder().startChunkedConversion(outSink);
    const chunkSize = 4096;
    for (var offset = 0; offset < compressed.length; offset += chunkSize) {
      final end = offset + chunkSize < compressed.length
          ? offset + chunkSize
          : compressed.length;
      inSink.add(Uint8List.sublistView(compressed, offset, end));
    }
    inSink.close();
    return outSink.takeBytes();
  } on Object {
    return null;
  }
}

String _unescapeXml(String raw) {
  return raw.replaceAllMapped(
    _xmlEntityPattern,
    (m) => switch (m[1]) {
      'quot' => '"',
      'amp' => '&',
      'lt' => '<',
      'gt' => '>',
      'apos' => "'",
      _ => m[0]!,
    },
  );
}

_ValidatedMetadata? _extractAndValidateFromText(
  String text,
  DateTime todayMidnight,
) {
  var searchFrom = 0;

  while (searchFrom < text.length) {
    final prefixIdx = text.indexOf(incomingMetadataPrefix, searchFrom);
    if (prefixIdx < 0) break;
    searchFrom = prefixIdx + incomingMetadataPrefix.length;

    var jsonStart = searchFrom;
    while (jsonStart < text.length &&
        (text.codeUnitAt(jsonStart) == 0x20 ||
            text.codeUnitAt(jsonStart) == 0x09)) {
      jsonStart++;
    }
    if (jsonStart >= text.length || text.codeUnitAt(jsonStart) != 0x7B /* '{' */) {
      continue;
    }

    final jsonSlice = _extractBalancedJsonObject(text, jsonStart);
    if (jsonSlice == null) continue;

    final Map<String, dynamic> decoded;
    try {
      final value = jsonDecode(jsonSlice);
      if (value is! Map<String, dynamic>) continue;
      decoded = value;
    } on Object {
      continue;
    }

    return _validateMap(decoded, todayMidnight);
  }

  return null;
}

String? _extractBalancedJsonObject(String text, int start) {
  final limit =
      start + _maxJsonLength < text.length ? start + _maxJsonLength : text.length;
  var depth = 0;
  var inString = false;
  var escaped = false;

  for (var i = start; i < limit; i++) {
    final c = text.codeUnitAt(i);
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (c == 0x5C /* '\' */) {
        escaped = true;
      } else if (c == 0x22 /* '"' */) {
        inString = false;
      }
      continue;
    }

    if (c == 0x22 /* '"' */) {
      inString = true;
    } else if (c == 0x7B /* '{' */) {
      depth++;
    } else if (c == 0x7D /* '}' */) {
      depth--;
      if (depth == 0) {
        return text.substring(start, i + 1);
      }
    }
  }

  return null;
}

_ValidatedMetadata _validateMap(
  Map<String, dynamic> raw,
  DateTime todayMidnight,
) {
  return _ValidatedMetadata(
    source: _validateSanitizedString(raw['source'], _maxSourceLength),
    total: _validateTotal(raw['total']),
    category: _validateSanitizedString(raw['category'], _maxCategoryLength),
    documentDateMs: _validateDate(raw['date'], todayMidnight),
  );
}

String? _validateSanitizedString(Object? raw, int maxLength) {
  if (raw is! String) return null;
  final sanitized = raw.replaceAll(_controlCharsPattern, '').trim();
  if (sanitized.isEmpty) return null;
  if (sanitized.length <= maxLength) return sanitized;
  return sanitized.substring(0, maxLength);
}

String? _validateTotal(Object? raw) {
  if (raw is! String && raw is! num) return null;
  final normalized = normalizeTotal(raw.toString());
  if (normalized == null || normalized.isEmpty) return null;
  return normalized;
}

int? _validateDate(Object? raw, DateTime todayMidnight) {
  if (raw is! String) return null;
  final match = _datePattern.firstMatch(raw);
  if (match == null) return null;

  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);

  if (year < 1900 || month < 1 || month > 12 || day < 1 || day > 31) {
    return null;
  }

  final dt = DateTime(year, month, day);
  if (dt.year != year || dt.month != month || dt.day != day) {
    return null;
  }
  if (dt.isAfter(todayMidnight)) {
    return null;
  }

  return dt.millisecondsSinceEpoch;
}

bool _isPdfWhitespace(int c) =>
    c == 0x00 ||
    c == 0x09 ||
    c == 0x0A ||
    c == 0x0C ||
    c == 0x0D ||
    c == 0x20;

bool _isPdfDelimiterOrSpace(int c) =>
    _isPdfWhitespace(c) ||
    c == 0x28 || // (
    c == 0x29 || // )
    c == 0x3C || // <
    c == 0x3E || // >
    c == 0x5B || // [
    c == 0x5D || // ]
    c == 0x7B || // {
    c == 0x7D || // }
    c == 0x2F || // /
    c == 0x25; // %

bool _isHexDigit(int c) =>
    (c >= 0x30 && c <= 0x39) ||
    (c >= 0x41 && c <= 0x46) ||
    (c >= 0x61 && c <= 0x66);
