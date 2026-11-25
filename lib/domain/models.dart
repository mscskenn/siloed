
/// Which date the list sorts and filters by.
enum DateBasis { documentDate, dateAdded }

/// Schema version written into every stored body.
const int schemaVersion = 1;

/// One page of a document: the untouched original plus its derived files.
class DocPage {
  String originalBlobId;
  String originalMime;
  String? cleanedBlobId;
  String? thumbBlobId;

  /// Null, or 8 numbers: x,y for TL,TR,BR,BL, each 0..1 of width/height.
  List<double>? corners;
  String ocrText;
  bool needsCornerCheck;

  /// Set when processing this page failed (exception type plus message); cleared
  /// by a later success.
  String? processingError;

  /// Clockwise quarter turns (0..3) baked into the cleaned copy after the EXIF
  /// orientation. Written by the importer when the page is created and
  /// afterwards only by the processing queue, together with the cleaned copy
  /// it made with that turn. Records from before Task 18d have none (= 0).
  int quarterTurns;

  DocPage({
    required this.originalBlobId,
    required this.originalMime,
    this.cleanedBlobId,
    this.thumbBlobId,
    this.corners,
    this.ocrText = '',
    this.needsCornerCheck = false,
    this.processingError,
    this.quarterTurns = 0,
  });

  Map<String, dynamic> toJson() => {
        'originalBlobId': originalBlobId,
        'originalMime': originalMime,
        'cleanedBlobId': cleanedBlobId,
        'thumbBlobId': thumbBlobId,
        'corners': corners,
        'ocrText': ocrText,
        'needsCornerCheck': needsCornerCheck,
        'processingError': processingError,
        'quarterTurns': quarterTurns,
      };

  factory DocPage.fromJson(Map<String, dynamic> j) => DocPage(
        originalBlobId: reqString(j, 'originalBlobId'),
        originalMime: reqString(j, 'originalMime'),
        cleanedBlobId: optString(j, 'cleanedBlobId'),
        thumbBlobId: optString(j, 'thumbBlobId'),
        corners: _corners(j['corners']),
        ocrText: reqString(j, 'ocrText'),
        needsCornerCheck: reqBool(j, 'needsCornerCheck'),
        processingError: optString(j, 'processingError'),
        quarterTurns: _quarterTurns(j['quarterTurns']),
      );

  static int _quarterTurns(Object? v) {
    if (v == null) return 0;
    if (v is! int || v < 0 || v > 3) {
      throw const FormatException('quarterTurns must be an integer 0..3');
    }
    return v;
  }

  static List<double>? _corners(Object? v) {
    if (v == null) return null;
    if (v is! List || v.length != 8) {
      throw const FormatException('corners must be 8 numbers');
    }
    final out = <double>[];
    for (final n in v) {
      if (n is! num || !(n >= 0 && n <= 1)) {
        throw const FormatException('corners must be numbers within 0..1');
      }
      out.add(n.toDouble());
    }
    return out;
  }
}

/// One document. Every document has at least one page (see the repository).
class KeeperDocument {
  final String id;
  List<DocPage> pages;
  String? sourcePdfBlobId;
  int? pdfPageCount;
  String source;
  String category;
  String total;
  int? documentDateMs;
  int addedAtMs;
  String? suggestedDateIso;

  /// The date as written on the paper ("8-1-25"), for the suggestion box.
  String? suggestedDateText;

  /// True when day and month of [suggestedDateIso] could be swapped; the UI warns.
  bool suggestedDateAmbiguous;
  int? deletedAtMs;

  KeeperDocument({
    required this.id,
    required this.pages,
    this.sourcePdfBlobId,
    this.pdfPageCount,
    required this.source,
    required this.category,
    required this.total,
    this.documentDateMs,
    required this.addedAtMs,
    this.suggestedDateIso,
    this.suggestedDateText,
    this.suggestedDateAmbiguous = false,
    this.deletedAtMs,
  });

  bool get isTrashed => deletedAtMs != null;

  Map<String, dynamic> toJson() => {
        'v': schemaVersion,
        'id': id,
        'pages': [for (final p in pages) p.toJson()],
        'sourcePdfBlobId': sourcePdfBlobId,
        if (pdfPageCount != null) 'pdfPageCount': pdfPageCount,
        'source': source,
        'category': category,
        'total': total,
        'documentDateMs': documentDateMs,
        'addedAtMs': addedAtMs,
        'suggestedDateIso': suggestedDateIso,
        'suggestedDateText': suggestedDateText,
        'suggestedDateAmbiguous': suggestedDateAmbiguous,
        'deletedAtMs': deletedAtMs,
      };

  factory KeeperDocument.fromJson(Map<String, dynamic> j) {
    checkVersion(j);
    final pages = j['pages'];
    if (pages is! List) throw const FormatException('pages must be a list');
    return KeeperDocument(
      id: reqString(j, 'id'),
      pages: [
        for (final p in pages)
          if (p is Map<String, dynamic>)
            DocPage.fromJson(p)
          else
            throw const FormatException('page must be an object')
      ],
      sourcePdfBlobId: optString(j, 'sourcePdfBlobId'),
      pdfPageCount: optInt(j, 'pdfPageCount'),
      source: reqString(j, 'source'),
      category: reqString(j, 'category'),
      total: reqString(j, 'total'),
      documentDateMs: optInt(j, 'documentDateMs'),
      addedAtMs: reqInt(j, 'addedAtMs'),
      suggestedDateIso: optString(j, 'suggestedDateIso'),
      suggestedDateText: optString(j, 'suggestedDateText'),
      suggestedDateAmbiguous: j['suggestedDateAmbiguous'] == null
          ? false
          : reqBool(j, 'suggestedDateAmbiguous'),
      deletedAtMs: optInt(j, 'deletedAtMs'),
    );
  }
}

/// `documentDate` gives the document date, or the date added if it has none.
int effectiveDateMs(KeeperDocument d, DateBasis basis) => switch (basis) {
      DateBasis.documentDate => d.documentDateMs ?? d.addedAtMs,
      DateBasis.dateAdded => d.addedAtMs,
    };

/// Every blob the document uses (originals, cleaned copies, thumbnails and
/// the source PDF), each id once.
Set<String> referencedBlobIds(KeeperDocument d) => {
      for (final p in d.pages) ...[
        p.originalBlobId,
        if (p.cleanedBlobId != null) p.cleanedBlobId!,
        if (p.thumbBlobId != null) p.thumbBlobId!,
      ],
      if (d.sourcePdfBlobId != null) d.sourcePdfBlobId!,
    };

/// App settings with their defaults.
class AppSettings {
  static const int defaultAutoLockSeconds = 180;
  static const List<int> autoLockOptionsSeconds = [30, 60, 180, 300];

  static const List<String> defaultCategories = [
    'receipt',
    'bill',
    'id',
    'warranty',
    'school',
    'other',
  ];

  DateBasis dateBasis;
  int autoLockSeconds;
  int? lastBackupMs;
  List<String> categories;

  AppSettings({
    this.dateBasis = DateBasis.documentDate,
    this.autoLockSeconds = defaultAutoLockSeconds,
    this.lastBackupMs,
    List<String>? categories,
  }) : categories = categories ?? List.of(defaultCategories);

  Map<String, dynamic> toJson() => {
        'v': schemaVersion,
        'dateBasis': dateBasis.name,
        'autoLockSeconds': autoLockSeconds,
        'lastBackupMs': lastBackupMs,
        'categories': categories,
      };

  /// A missing field takes its default and an unknown enum name
  /// falls back to the default; a field of the wrong type is a
  /// [FormatException]. Non-positive `autoLockSeconds` clamps to
  /// [defaultAutoLockSeconds]. Old `languageCode`, `textSize` (removed in
  /// Task 8a) and `biometricEnabled` (removed in Task 9: the fingerprint flag
  /// must be readable before unlock, so it lives in the plain prefs) keys are
  /// ignored.
  factory AppSettings.fromJson(Map<String, dynamic> j) {
    checkVersion(j);
    final d = AppSettings();
    final cats = j['categories'];
    if (cats != null && (cats is! List || cats.any((c) => c is! String))) {
      throw const FormatException('categories must be a list of strings');
    }
    final rawAutoLock = j.containsKey('autoLockSeconds')
        ? reqInt(j, 'autoLockSeconds')
        : d.autoLockSeconds;
    return AppSettings(
      dateBasis: _enum(DateBasis.values, j['dateBasis'], d.dateBasis),
      autoLockSeconds: rawAutoLock <= 0 ? defaultAutoLockSeconds : rawAutoLock,
      lastBackupMs: optInt(j, 'lastBackupMs'),
      categories: cats == null ? null : List<String>.from(cats as List),
    );
  }

  static T _enum<T extends Enum>(List<T> values, Object? name, T fallback) {
    if (name == null) return fallback;
    if (name is! String) throw const FormatException('enum must be a string');
    for (final v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }
}

// ---- JSON field helpers (shared by the repositories' parsing) ----

void checkVersion(Map<String, dynamic> j) {
  if (j['v'] != schemaVersion) {
    throw FormatException('Unsupported schema version: ${j['v']}');
  }
}

String reqString(Map<String, dynamic> j, String k) {
  final v = j[k];
  if (v is! String) throw FormatException('"$k" must be a string');
  return v;
}

String? optString(Map<String, dynamic> j, String k) {
  final v = j[k];
  if (v != null && v is! String) throw FormatException('"$k" must be a string');
  return v as String?;
}

int reqInt(Map<String, dynamic> j, String k) {
  final v = j[k];
  if (v is! int) throw FormatException('"$k" must be an integer');
  return v;
}

int? optInt(Map<String, dynamic> j, String k) {
  final v = j[k];
  if (v != null && v is! int) throw FormatException('"$k" must be an integer');
  return v as int?;
}

bool reqBool(Map<String, dynamic> j, String k) {
  final v = j[k];
  if (v is! bool) throw FormatException('"$k" must be true or false');
  return v;
}
