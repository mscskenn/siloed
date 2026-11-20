# Document Keeper, Phase 1 (Android) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Execution method (chosen by John, 2026-11-20): subagent-driven development.** Use `superpowers:subagent-driven-development`.

**Goal:** Ship a complete, secure, offline Android app (Flutter) that keeps John's dad's documents encrypted on his phone, with camera capture, never-alter cleanup, text search, English and Tagalog, and an encrypted backup file, before November 30, 2026.

**Architecture:** Flutter/Dart app, Android only. A random 256-bit data key encrypts every file and every record individually (AES-256-GCM). The data key is wrapped three ways: by the master password (Argon2id), by a printed recovery key, and by an Android Keystore key that needs a fingerprint. Metadata lives as one encrypted record file per object (ID, device ID, timestamps, tombstones), which keeps Phase 3 background sync possible without a rewrite. On unlock, records load into an in-memory index used for search and filtering. AI runs on-device from bundled models.

**Tech Stack:** Flutter (stable), Dart, `cryptography` + `cryptography_flutter`, `biometric_storage`, `opencv_dart`, `tflite_flutter`, `google_mlkit_text_recognition` (bundled Latin model), `pdfrx`, `pdf`, `camera`, `file_picker`, `share_plus`, Flutter gen-l10n. Exact versions: latest stable at implementation time, then pinned by committing `pubspec.lock`. Every package choice is confirmed or replaced in Task 1.

**Spec:** `docs/superpowers/specs/2026-11-20-document-keeper-design.md` (approved by John on 2026-11-20). Executors read it together with this plan.

## Global Constraints

Every task's requirements include these. Values are copied from the spec.

- **Platform:** Android only in this plan. Flutter, one codebase. `minSdk` 24 and `applicationId` `com.mscskenn.dockeeper` are my calls (builder-level).
- **Offline:** no network access of any kind. The release manifest must not contain `android.permission.INTERNET`. No telemetry, crash reporting, analytics or update checks. Models ship inside the APK; nothing downloads at runtime.
- **Original is sacred:** originals are stored byte-for-byte as imported or captured and never modified.
- **Cleaned copy, allowed operations only:** crop to detected edges, perspective correction, rotation, and global brightness/contrast. **Forbidden:** any AI/generative operation on pixels (upscaling, denoising, enhance, inpainting, text re-rendering), local or regional retouching, black-and-white binarization, JBIG2-style lossy schemes. AI may only read and suggest, never write pixels.
- **PDFs:** no image cleanup, only text reading.
- **Text reading languages:** English and Filipino.
- **Suggestions never save on their own:** every auto-read value is shown for the user to confirm or edit.
- **Encryption:** everything at rest is encrypted (originals, cleaned copies, thumbnails, OCR text, labels). Master password through a memory-hard KDF.
- **Decrypted data never written to disk** except an explicit export. Known unavoidable deviation D1 (below) is recorded and reported to John.
- **Biometrics must cryptographically protect the key** (Android Keystore). A yes/no prompt guarding a stored key is not acceptable.
- **Auto-lock:** after about 1–2 minutes unused (default 90 seconds, changeable in settings).
- **Screenshots and screen recording blocked** (`FLAG_SECURE`), including the recents thumbnail. A demo build may allow them.
- **Recovery:** (1) trusted device: fingerprint unlock, then set a new master password; (2) printed recovery key shown once at setup; (3) optional password hint, with a warning that anyone opening the app can read it. No security questions.
- **Layout C** main screen: Dates (year, expandable to months, with counts) and Sources (with counts) work together; thumbnail grid shows source, date and total; on the phone the sidebar collapses into a filter button.
- **Date shown and sorted:** default is the **date on the document**; a setting switches to **date added**; a document without a readable date falls back to date added. Both dates are always stored.
- **Trash:** deleted documents stay 30 days, then are removed permanently.
- **Export:** original or cleaned; separate page files or one PDF holding the page images unchanged; every export shows the "unprotected copy" warning.
- **Encrypted backup file** included in this phase; monthly reminder.
- **Languages:** English and Tagalog, switch in settings. Default follows the phone language if it is Tagalog or English, otherwise English. All warnings exist in both.
- **Style "warm paper":** cream `#FBF7F0`, deep green `#2F6B4F`, dark brown text `#33281C`, white cards with `#E6DCCB` borders, sidebar `#F2EADD`, serif headings. Body text at least 16 px with a larger-text setting; every button has a text label; strong contrast; tap targets at least 48 dp.
- **Categories (initial):** Receipt, Bill, ID, Warranty, School, Other. Editable.
- **File types:** JPG, PNG, HEIC and PDF get full handling; other files are stored and shown as plain files with no cleanup or text reading.

**Known deviation D1:** the camera plugin, the file picker, the share sheet and (possibly) the OCR plugin hand over files, not memory. Those files go in the app's private cache folder (not the gallery, not readable by other apps), are deleted in a `finally` block immediately after use, and are never left behind at startup (a sweep at launch deletes any leftovers). Do not add other disk writes of decrypted data. Report this to John in the final summary.

## Review Focus

Each line has a test in the task named in brackets.

1. The app goes to the background for the camera or file picker during an import, and must not lock or lose the in-progress work, yet must still lock after real inactivity. [Task 7]
2. A receipt photo with a hard phone shadow across a corner or an off-white table (the supplied Fung's Garment photos have both): edge detection must not crop inside the paper; on low confidence it falls back to the full frame with a "check corners" flag. The shadow stays in the cleaned copy (global adjustments only). [Task 12]
3. A handwritten date like "8-1-25" is ambiguous (Aug 1 or Jan 8); a date is never saved automatically, and the suggestion defaults to month-day-year, as the series "8-15-24" shows. [Task 13]
4. Storage full or app killed halfway through an import: no half-made document appears, and leftover encrypted files are cleaned up. [Task 4, Task 15]
5. Wrong master password typed repeatedly: the app slows down further attempts but never wipes data. [Task 7]

---

## File Structure (project root = the folder John adds in the desktop app)

- `lib/main.dart`, `lib/app.dart`: startup, routing, theme and locale wiring.
- `lib/theme/app_theme.dart`: warm paper theme, text scale.
- `lib/l10n/app_en.arb`, `lib/l10n/app_tl.arb`: all user-visible text.
- `lib/core/crypto/`: `aead.dart`, `kdf.dart`, `recovery_key.dart`, `vault_header.dart`, `key_hierarchy.dart`.
- `lib/core/vault/`: `atomic_file.dart`, `vault_files.dart`, `blob_store.dart`, `record_store.dart`, `vault.dart`.
- `lib/core/security/`: `app_lock_controller.dart`, `biometric_unlock.dart`, `screen_guard.dart`.
- `lib/domain/`: `models.dart`, `document_repository.dart`, `library_index.dart`, `settings_repository.dart`.
- `lib/ai/`: `edge_detector.dart`, `cleanup_engine.dart`, `ocr_service.dart`, `date_suggester.dart`, `processing_queue.dart`.
- `lib/features/`: `onboarding/`, `unlock/`, `library/`, `document_view/`, `capture/`, `import/`, `export/`, `backup/`, `settings/`.
- `android/app/src/main/kotlin/com/mscskenn/dockeeper/MainActivity.kt`: `FLAG_SECURE`, window channel.
- `assets/models/`, `assets/fonts/`, `test/**` mirroring `lib/**`, `test/fixtures/` (John's 3 sample receipts plus others from Task 1; keep the repo private, never push it publicly).
- `docs/HANDOVER.md`, `docs/spike-results.md`.

---

### Task 0: Project scaffold, toolchain, offline enforcement

**Files:**
- Create: Flutter project (Android only), `.gitignore`, `docs/superpowers/specs/…`, `docs/superpowers/plans/…` (copies), `test/release/manifest_test.dart`
- Modify: `android/app/src/main/AndroidManifest.xml`, `android/app/build.gradle(.kts)`

**Interfaces:**
- Produces: a buildable app named `dockeeper`, `applicationId com.mscskenn.dockeeper`, `minSdk 24`, and `test/release/manifest_test.dart` (tag `release`) that Task 22 runs on the release APK.

- [ ] **Step 1: Check the toolchain.** Run `flutter doctor -v`. Expected: Flutter, Android toolchain and a connected Android device all show no issues. Install what is missing (Flutter SDK, Android Studio or command-line tools, JDK 17). Confirm `adb devices` lists the USB phone.
- [ ] **Step 2: Create the project.** `flutter create --org com.mscskenn --project-name dockeeper --platforms android .` in the project root, `git init`, copy the spec and this plan into `docs/superpowers/`, commit.
- [ ] **Step 3: Write the failing test** `manifest_test.dart`: runs `apkanalyzer manifest print build/app/outputs/flutter-apk/app-release.apk`; asserts the output does **not** contain `android.permission.INTERNET`, **does** contain `android:allowBackup="false"`, and does **not** contain `android:debuggable="true"`. Skipped unless the APK exists.
- [ ] **Step 4: Configure.** In the main manifest add `tools:node="remove"` entries for `android.permission.INTERNET` and `android.permission.ACCESS_NETWORK_STATE` (library manifests, such as ML Kit's, may add them; removal wins in the merge), set `android:allowBackup="false"`, and add `android:dataExtractionRules` and `android:fullBackupContent` that exclude everything (otherwise Google's automatic backup would upload app data). Set `minSdk 24`.
- [ ] **Step 5: Verify.** `flutter build apk --release`, then `flutter test test/release/manifest_test.dart`. Expected: PASS. Note: debug builds still carry INTERNET for hot reload, which is expected; only release is checked.
- [ ] **Step 6: Commit** `chore: scaffold android app with offline manifest`.

### Task 1: Library spike on the real phone (gate for all AI and security work)

**Files:**
- Create: `spike/` (throwaway app or tests, never shipped), `docs/spike-results.md`, `test/fixtures/` (the 3 sample receipts; ask John for at least 7 more photos of different documents, including a bill, a multi-page document and one taken on a dark table)

**Interfaces:**
- Produces: `docs/spike-results.md` stating the chosen package or model for each item below, its version and license, and measured numbers. Later tasks use only what this file confirms.

- [ ] **Step 1: Check each item on the real Android phone, in airplane mode, and record pass or fail with numbers:**
  1. `cryptography` + `cryptography_flutter`: AES-256-GCM seal and open of a 20 MB buffer takes **under 2 s**; Argon2id with `KdfParams.standard` (below) finishes **under 3 s** on the phone. If slower, lower to memory 19456 KiB, iterations 2, parallelism 1 (the OWASP minimum) and record it.
  2. `biometric_storage`: creates a store with authentication required; reading triggers the fingerprint prompt; **adding a new fingerprint to the phone invalidates or blocks it** (or the behavior is documented). Fallback if it fails: `biometric_vault`.
  3. `opencv_dart`: builds for arm64 Android, `warpPerspective` on a 12-megapixel photo takes **under 3 s**, JPEG encode with quality 95 and 4:4:4 chroma works. Fallback if it fails: native `android.graphics.Matrix.setPolyToPoly` through a method channel.
  4. Document-edge model (John's guidance: use free pretrained models; training our own is out of scope before November 30): try candidate A, M-LSD tiny (LiteRT, about 1.4 MB, line segments turned into a quadrilateral), and look for candidate B, any permissively licensed (Apache-2.0, MIT or BSD) document corner or segmentation TFLite model. **Pass:** license permissive, file under 10 MB, runs offline through `tflite_flutter` in **under 1.5 s**, corners within **3% of the image diagonal** of hand-marked corners on at least 9 of the 10 fixtures. **If no model passes, stop and tell John before substituting a non-trained method** (the spec requires a trained model).
  5. `google_mlkit_text_recognition` with the **bundled** Latin model: recognizes printed text on the fixtures with no network, and the merged release manifest still has no INTERNET after Task 0's removal. Record whether an in-memory NV21 input works (preferred) or a cache file is needed (deviation D1).
  6. `pdfrx`: opens a PDF from memory bytes (no temp file), renders a page to an image, and extracts text when a text layer exists.
  7. `camera`: captures at full resolution; the photo does not appear in the gallery (check MediaStore).
  8. `pdf`: embeds a JPEG byte array **unchanged** (`PdfImage.jpeg`); confirm by extracting the stream and comparing hashes.
- [ ] **Step 2: Commit** `docs: record library spike results` and show John a short summary of any substitutions.

### Task 2: Theme, localization, text size

**Files:**
- Create: `lib/theme/app_theme.dart`, `lib/l10n/app_en.arb`, `lib/l10n/app_tl.arb`, `l10n.yaml`, `assets/fonts/NotoSerif-*.ttf` (bundled, OFL license), `test/theme/app_theme_test.dart`, `test/l10n/arb_parity_test.dart`
- Modify: `pubspec.yaml`, `lib/main.dart`

**Interfaces:**
- Produces: `ThemeData AppTheme.warmPaper({double textScale = 1.0})`; `const double AppTheme.minBodyPx = 16`; `enum TextSizeChoice { normal(1.0), large(1.15), extraLarge(1.3) }` with `final double scale`; `Locale resolveLocale(Locale? device, String? saved)` (saved `'en'` or `'tl'` wins; else device language `tl` or `en`; else `en`); generated `AppLocalizations`.

- [ ] **Step 1: Write the failing tests.** `app_theme_test`: every text/background pair used by the theme has WCAG contrast **≥ 4.5:1** (`#33281C` on `#FBF7F0`, white on `#2F6B4F`, `#5E5141` on `#FBF7F0`); body style font size ≥ 16; `materialTapTargetSize` is `padded` and button `minimumSize.height ≥ 48`. `arb_parity_test`: the set of keys in `app_en.arb` equals the set in `app_tl.arb`, and no value in `app_tl.arb` is empty. `resolve_locale` cases: `(fr, null) → en`, `(tl, null) → tl`, `(fr, 'tl') → tl`.
- [ ] **Step 2: Run** `flutter test test/theme test/l10n` → FAIL.
- [ ] **Step 3: Implement** as in Interfaces. Serif headings use the bundled Noto Serif; body text uses the platform sans font. Add every string used by later tasks to both ARB files as each task needs it (a task that adds a string adds both languages in the same commit). Tagalog text is my draft and gets reviewed by John or his dad (Task 22).
- [ ] **Step 4: Run** the same command → PASS.
- [ ] **Step 5: Commit** `feat: warm paper theme, en/tl localization`.

### Task 3: Crypto core

**Files:**
- Create: `lib/core/crypto/{aead,kdf,recovery_key,vault_header,key_hierarchy}.dart`, `test/core/crypto/*_test.dart`

**Interfaces:**
- Produces:
  - `class AuthFailure implements Exception`
  - `class Aead { static Future<Uint8List> seal(SecretKey key, Uint8List plaintext, {Uint8List? aad}); static Future<Uint8List> open(SecretKey key, Uint8List sealed, {Uint8List? aad}); }` (sealed = 12-byte random nonce ‖ ciphertext ‖ 16-byte tag; `open` throws `AuthFailure` on any tamper or wrong key)
  - `class KdfParams { final int memoryKiB, iterations, parallelism; static const standard = KdfParams(65536, 3, 1); toJson/fromJson }` (values per Task 1 results)
  - `class RecoveryKey { static String generate(); static String normalize(String input); }` (128 random bits, Crockford base32, 26 characters shown in groups of 4; `normalize` ignores case, spaces and dashes and maps `O→0`, `I,L→1`, throws `FormatException` for bad length or characters)
  - `class VaultHeader { int version; String deviceId; KdfParams kdf; Uint8List passwordSalt; Uint8List wrappedByPassword; Uint8List wrappedByRecovery; String? hint; toJson/fromJson }`
  - `class NewVault { final VaultHeader header; final String recoveryKey; final SecretKey dataKey; }`
  - `class KeyHierarchy { static Future<NewVault> create(String masterPassword, {String? hint}); static Future<SecretKey> unlockWithPassword(VaultHeader h, String password); static Future<SecretKey> unlockWithRecoveryKey(VaultHeader h, String recoveryKey); static Future<VaultHeader> rewrapPassword(VaultHeader h, SecretKey dataKey, String newPassword); static Future<({VaultHeader header, String recoveryKey})> rotateRecoveryKey(VaultHeader h, SecretKey dataKey); static void validateNewPassword(String password, {String? hint}); }`
  - `validateNewPassword` throws `ArgumentError` when the password is shorter than 8 characters or the hint contains the password (case-insensitive).

- [ ] **Step 1: Write the failing tests.** `aead_test`: round trip equals input; flipping any one byte of `sealed` makes `open` throw `AuthFailure`; wrong key throws; two `seal` calls of the same plaintext give different outputs; AAD mismatch throws. `recovery_key_test`: `generate()` has 26 characters from the Crockford alphabet; `normalize('abcd-efgh …')` equals the uppercase unspaced form; `O` and `0` normalize equal. `key_hierarchy_test`: `create` then `unlockWithPassword` returns a key equal to `dataKey`; wrong password throws `AuthFailure`; `unlockWithRecoveryKey` returns the same key; after `rewrapPassword` the new password works and the old one throws, and data sealed earlier still opens; after `rotateRecoveryKey` the old recovery key throws and the new one works; the serialized header JSON contains neither the password, the recovery key nor the data key bytes; `validateNewPassword('short')` throws; a hint that contains the password throws.
- [ ] **Step 2: Run** `flutter test test/core/crypto` → FAIL.
- [ ] **Step 3: Implement.** Data key: 32 random bytes. Password KEK: Argon2id over the password with a random 16-byte salt. Recovery KEK: HKDF-SHA256 over the normalized recovery key bytes. Wrap by `Aead.seal(kek, dataKeyBytes)`. All randomness from a secure random source.
- [ ] **Step 4: Run** → PASS. Also run the Task 1 timing as a test tagged `device` and record the value.
- [ ] **Step 5: Commit** `feat: key hierarchy with password, recovery key, aead`.

### Task 4: Vault storage (blobs and records, atomic)

**Files:**
- Create: `lib/core/vault/{atomic_file,vault_files,blob_store,record_store,vault}.dart`, `test/core/vault/*_test.dart`

**Interfaces:**
- Consumes: `Aead`, `VaultHeader`.
- Produces:
  - `class AtomicFile { static Future<void> write(File target, Uint8List bytes); }` (writes `target.tmp`, flushes, renames)
  - `class VaultFiles { VaultFiles(Directory root); bool get exists; Future<VaultHeader> readHeader(); Future<void> writeHeader(VaultHeader h); }` (`root/vault.json`)
  - `class BlobStore { Future<String> put(Uint8List plaintext); Future<Uint8List> get(String blobId); Future<void> delete(String blobId); Future<List<String>> listIds(); }` (random UUID ids; files under `root/blobs/`; AAD = blob id)
  - `class VaultRecord { final String id, kind, deviceId; final int updatedAtMs; final int? deletedAtMs; final Map<String, dynamic> body; }`
  - `class RecordStore { Future<void> put(VaultRecord r); Future<VaultRecord?> get(String id); Future<List<VaultRecord>> all(); Future<void> tombstone(String id, {required int nowMs, required String deviceId}); Future<int> purgeTombstonesBefore(int cutoffMs); }` (one file per record under `root/records/`; AAD = id ‖ kind)
  - `class Vault { static Vault open(Directory root, SecretKey dataKey, {required String deviceId}); final BlobStore blobs; final RecordStore records; Future<int> deleteOrphanBlobs(Set<String> referencedIds, {required Duration minAge}); }`

- [ ] **Step 1: Write the failing tests** (temp directory): blob round trip; the bytes on disk contain none of the plaintext; a blob opened with a different key throws `AuthFailure`; a blob renamed to another id fails to open (AAD); record round trip keeps `body`; `tombstone` keeps the record id with `deletedAtMs` set, an updated `updatedAtMs` and an **empty body** (the content is gone, the marker stays for later sync); `purgeTombstonesBefore` removes only older tombstones; a simulated crash (a `.tmp` file exists, no target) leaves the previous record readable and `all()` ignores `.tmp`; `deleteOrphanBlobs` deletes unreferenced blobs older than `minAge` and keeps newer or referenced ones. **(Review Focus 4)**
- [ ] **Step 2: Run** `flutter test test/core/vault` → FAIL.
- [ ] **Step 3: Implement** as in Interfaces. Reject blobs over 100 MB with a typed `FileTooLarge` exception (message localized by the UI).
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: encrypted blob and record stores`.

### Task 5: Domain model and repositories

**Files:**
- Create: `lib/domain/{models,document_repository,settings_repository}.dart`, `test/domain/*_test.dart`

**Interfaces:**
- Consumes: `Vault`, `VaultRecord`.
- Produces:
  - `class DocPage { String originalBlobId; String originalMime; String? cleanedBlobId; String? thumbBlobId; List<double>? corners; /* 8 numbers: x,y for TL,TR,BR,BL, each 0..1 of image width/height */ String ocrText; bool needsCornerCheck; }`
  - `class KeeperDocument { final String id; List<DocPage> pages; String? sourcePdfBlobId; String source; String category; String total; int? documentDateMs; int addedAtMs; String? suggestedDateIso; int? deletedAtMs; }`
  - `enum DateBasis { documentDate, dateAdded }`
  - `int effectiveDateMs(KeeperDocument d, DateBasis basis)` (`documentDate` → `d.documentDateMs ?? d.addedAtMs`; `dateAdded` → `d.addedAtMs`)
  - `class DocumentRepository { DocumentRepository(Vault vault); Future<List<KeeperDocument>> loadAll(); Future<void> save(KeeperDocument d); Future<void> moveToTrash(String id); Future<void> restore(String id); Future<int> purgeTrash({required int nowMs}); /* for documents trashed ≥ 30 days ago: deletes their blobs and replaces the record with a tombstone */ }` (trash = `KeeperDocument.deletedAtMs` set in the document body; the record is a tombstone only after the purge; tombstones themselves are removed with `RecordStore.purgeTombstonesBefore` once 90 days old, run at unlock)
  - `class AppSettings { String? languageCode; TextSizeChoice textSize; DateBasis dateBasis; int autoLockSeconds; bool biometricEnabled; int? lastBackupMs; List<String> categories; }` with defaults (`autoLockSeconds` 90, `dateBasis` documentDate, categories `receipt, bill, id, warranty, school, other`)
  - `class SettingsRepository { SettingsRepository(Vault vault); Future<AppSettings> load(); Future<void> save(AppSettings s); }`

- [ ] **Step 1: Write the failing tests:** document save/load round trip including multiple pages; `moveToTrash` hides it from `loadAll` active list and `restore` brings it back; `purgeTrash(nowMs)` removes a document trashed 31 days ago together with its blobs and keeps one trashed 29 days ago; `effectiveDateMs` for both bases, including the fallback when `documentDateMs` is null; settings defaults and round trip.
- [ ] **Step 2: Run** `flutter test test/domain` → FAIL.
- [ ] **Step 3: Implement.** Record kinds: `doc`, `settings`. `deviceId` comes from the vault header.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: document and settings repositories`.

### Task 6: Library index (search, filter, counts)

**Files:**
- Create: `lib/domain/library_index.dart`, `test/domain/library_index_test.dart`

**Interfaces:**
- Consumes: `KeeperDocument`, `DateBasis`, `effectiveDateMs`.
- Produces: `class LibraryQuery { int? year; int? month; String? source; String text; }`; `class LibraryIndex { LibraryIndex(List<KeeperDocument> docs, DateBasis basis); List<KeeperDocument> search(LibraryQuery q); /* newest effective date first */ Map<int, int> yearCounts(); Map<int, int> monthCounts(int year); Map<String, int> sourceCounts(); }`

- [ ] **Step 1: Write the failing tests:** year and source filters combine (the overlap only); month counts sum to the year count; text search is case-insensitive, matches `source`, `category`, `total`, and every page's `ocrText`, and matches a receipt number like `20409` inside OCR text; switching `basis` re-groups the same documents (a document dated 2024 on its page but added in 2025 appears under 2024 for `documentDate` and 2025 for `dateAdded`); a document without `documentDateMs` appears under its added year in both bases; trashed documents are excluded.
- [ ] **Step 2: Run** `flutter test test/domain/library_index_test.dart` → FAIL.
- [ ] **Step 3: Implement** with a lowercase text blob per document built once; years and months in the device's local time zone.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: library index with combined filters`.

### Task 7: App lock controller (auto-lock, throttling)

**Files:**
- Create: `lib/core/security/app_lock_controller.dart`, `test/core/security/app_lock_controller_test.dart`

**Interfaces:**
- Produces: `enum LockState { locked, unlocked }`; `class AppLockController extends ChangeNotifier { AppLockController({required int Function() nowMs, required int Function() autoLockSeconds}); LockState get state; void unlocked(); void lock(); void touch(); /* any user activity */ void onLifecycle(AppLifecycleState s); int get failedAttempts; int msUntilNextAttempt(); void recordFailure(); void recordSuccess(); }`
- Behavior: after `autoLockSeconds` without `touch`, `state` becomes locked at the next check (on resume or on a periodic tick). Failure delays: attempts 1–4 no delay, 5th and later: 30 seconds, doubling each further failure, capped at 10 minutes. **Never wipes data.**

- [ ] **Step 1: Write the failing tests (fake clock):** inactivity past the timeout locks; activity inside the timeout does not; **a pause (backgrounded for a camera or picker) of 20 seconds followed by resume stays unlocked, while a pause of 120 seconds then resume locks (Review Focus 1)**; `touch()` resets the timer; failures 1–4 give `msUntilNextAttempt() == 0`, the 5th gives 30000, the 6th 60000, and the delay never exceeds 600000; `recordSuccess` resets the counter; nothing in the controller references deleting data **(Review Focus 5)**.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: auto-lock and attempt throttling`.

### Task 8: Onboarding, unlock, recovery, password change screens

**Files:**
- Create: `lib/features/onboarding/*`, `lib/features/unlock/*`, `lib/app.dart` routing, `test/features/onboarding/*_test.dart`, `test/features/unlock/*_test.dart`
- Modify: `lib/l10n/app_en.arb`, `lib/l10n/app_tl.arb`

**Interfaces:**
- Consumes: `KeyHierarchy`, `VaultFiles`, `Vault`, `AppLockController`, `AppLocalizations`.
- Produces: `class SessionController extends ChangeNotifier { Vault? get vault; SecretKey? get dataKey; Future<void> createVault(String password, {String? hint}); /* returns after the recovery key is confirmed */ Future<void> unlock(String password); Future<void> unlockWithRecoveryKey(String key); Future<void> unlockWithDataKey(SecretKey dataKey); Future<void> changePassword(String currentPassword, String newPassword); Future<void> resetPasswordUnlocked(String newPassword); /* after fingerprint or recovery key */ Future<String> newRecoveryKey(String currentPassword); void lock(); }`; screens `SetupFlow`, `UnlockScreen`, `ForgotPasswordScreen`.

- [ ] **Step 1: Write the failing widget tests:**
  - Setup: password under 8 characters shows an error and does not continue; mismatched confirmation shows an error; the recovery key screen shows 26 characters in groups, **cannot be skipped until the box "I wrote it down" is ticked and the last group is typed back correctly**, and appears only once (re-entering the flow later never shows it again); the hint step shows the warning text in both languages (assert the English and Tagalog strings render for each locale); a hint containing the password is rejected.
  - Unlock: wrong password shows an error and calls `recordFailure`; the 5th wrong attempt shows the wait message and disables the button until the wait ends; correct password unlocks; the hint (if set) shows under a "Show hint" button, with the lock screen's own warning.
  - Forgot password: "Use fingerprint" leads, after a successful fingerprint, to a new-password screen; "Use recovery key" accepts a key typed in lowercase with dashes or spaces.
  - Change password in settings requires the current password.
  - After every successful unlock the session runs the housekeeping once: `DocumentRepository.purgeTrash`, `RecordStore.purgeTombstonesBefore(now − 90 days)`, `Vault.deleteOrphanBlobs(referencedIds, minAge: 1 hour)`, and deletes any leftover image or PDF files in the app cache folder (deviation D1). Assert each is called, with the fake clock.
- [ ] **Step 2: Run** `flutter test test/features/onboarding test/features/unlock` → FAIL.
- [ ] **Step 3: Implement.** Use large inputs, a visible "show password" toggle, and clear localized error text (no raw exception text). Keep the vault open only inside `SessionController`; `lock()` drops the key and the in-memory index.
- [ ] **Step 4: Run** → PASS. Then on the phone: complete setup, lock, unlock with a wrong then a right password.
- [ ] **Step 5: Commit** `feat: setup, unlock and recovery screens`.

### Task 9: Biometric unlock (Keystore-bound key)

**Files:**
- Create: `lib/core/security/biometric_unlock.dart`, `test/core/security/biometric_unlock_test.dart`
- Modify: `android/app/src/main/kotlin/.../MainActivity.kt` (extend `FlutterFragmentActivity`, as the package requires), `lib/features/unlock/*`, `lib/features/settings/*` hooks

**Interfaces:**
- Consumes: `biometric_storage` (or the Task 1 fallback), `SessionController`.
- Produces: `abstract class BiometricUnlock { Future<bool> isAvailable(); Future<void> enable(SecretKey dataKey); /* stores the data key bytes behind a Keystore key that requires authentication */ Future<SecretKey?> unlock(); /* shows the fingerprint prompt, returns null on cancel or failure */ Future<void> disable(); }`; `class KeystoreBiometricUnlock implements BiometricUnlock`; `class FakeBiometricUnlock implements BiometricUnlock` for tests.

- [ ] **Step 1: Write the failing tests (with the fake):** enabling stores and `unlock()` returns a key equal to the data key; `unlock()` returns null after `disable()`; the unlock screen shows the fingerprint button only when `isAvailable()` and enabled; a null result leaves the app locked and shows the password field; after fingerprint success `SessionController.unlockWithDataKey` opens the vault. Add a `device`-tagged integration test for the real phone: enable, background and relaunch, fingerprint opens the vault; **after adding a new fingerprint in Android settings, `unlock()` no longer succeeds and the password still works** (record the outcome in `docs/spike-results.md`).
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** The stored secret is the data key; the Keystore key must require user authentication on every use. **Step 4: Run** → PASS, then run the device test.
- [ ] **Step 5: Commit** `feat: keystore-bound fingerprint unlock`.

### Task 10: Screen guard (screenshots and recording blocked)

**Files:**
- Create: `lib/core/security/screen_guard.dart`, `test/core/security/screen_guard_test.dart`
- Modify: `android/app/src/main/kotlin/.../MainActivity.kt`

**Interfaces:**
- Produces: `class ScreenGuard { static const bool allowScreenshots = bool.fromEnvironment('ALLOW_SCREENSHOTS'); static Future<void> apply(); }` (channel `dockeeper/window`, method `setSecure(bool)`); `MainActivity` sets `FLAG_SECURE` in `onCreate` by default, so the flag also returns after the activity is recreated.

- [ ] **Step 1: Write the failing tests:** with a mocked channel, `apply()` calls `setSecure(true)` when `allowScreenshots` is false and `setSecure(false)` only when the define is set; it is called on app start and on every `resumed` lifecycle event.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement** (Kotlin and Dart). **Step 4: Run** → PASS.
- [ ] **Step 5: On the phone:** take a screenshot inside the app (expect a black or blocked result), open the recents screen (expect a blank card), and confirm a build with `--dart-define=ALLOW_SCREENSHOTS=true` allows screenshots (demo build for portfolio images, with sample documents only).
- [ ] **Step 6: Commit** `feat: block screenshots with FLAG_SECURE`.

### Task 11: Cleanup engine (deterministic, never-alter)

**Files:**
- Create: `lib/ai/cleanup_engine.dart`, `test/ai/cleanup_engine_test.dart`

**Interfaces:**
- Produces: `class Corners { final List<double> xy; /* 8 numbers TL,TR,BR,BL in source pixels */ const Corners(this.xy); static Corners fullFrame(int width, int height); List<double> toNormalized(int width, int height); /* 8 numbers, 0..1, as stored in DocPage.corners */ static Corners fromNormalized(List<double> n, int width, int height); }`; `class GlobalAdjust { final double lowPercentile; final double highPercentile; final bool enabled; static const gentle = GlobalAdjust(0.5, 99.5, true); static const off = GlobalAdjust(0, 100, false); }`; `class CleanupEngine { Future<Uint8List> clean(Uint8List sourceImageBytes, Corners corners, {GlobalAdjust adjust = GlobalAdjust.gentle}); }` returns JPEG quality 95, 4:4:4. There is **no** method that takes a mask, region or model output; the type surface itself forbids regional edits.
- Behavior: perspective warp to a rectangle whose size comes from the measured quad edges (never upscaled beyond the source pixel density); adjustment is **one identical linear map applied to all three channels** (levels stretch from luminance percentiles), no white balance (it would turn pink receipts gray) and no binarization.

- [ ] **Step 1: Write the failing tests with synthetic images:** (a) full-frame corners with `GlobalAdjust.off` return pixels equal to the decoded source within JPEG tolerance (mean absolute error ≤ 1.5); (b) the same input and corners give byte-identical output twice (deterministic); (c) a synthetic skewed page with a known quad warps to a rectangle whose corner pixels sit within 2 px of the expected content; (d) **color preserved:** a pink synthetic page keeps mean hue within 2° and is not turned gray (saturation drop ≤ 10%); (e) **not binarized:** the output keeps more than 64 distinct colors on a gradient-with-text image, and a red stamp stays red; (f) the adjustment never changes the output size; (g) the source bytes are not modified (hash before = hash after); (h) `toNormalized` then `fromNormalized` returns the same pixel corners within 1e-6.
- [ ] **Step 2: Run** `flutter test test/ai/cleanup_engine_test.dart` → FAIL. **Step 3: Implement** with the Task 1 imaging library, in a background isolate. **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: deterministic cleanup engine`.

### Task 12: Edge detector (AI 1) and low-confidence fallback

**Files:**
- Create: `lib/ai/edge_detector.dart`, `assets/models/<model from Task 1>`, `test/ai/edge_detector_test.dart`, `test/ai/quad_fit_test.dart`
- Modify: `pubspec.yaml` (assets)

**Interfaces:**
- Consumes: `Corners`, the Task 1 model.
- Produces: `class EdgeDetection { final Corners corners; final double confidence; /* 0..1 */ final bool usedFallback; }`; `abstract class EdgeDetector { Future<EdgeDetection> detect(Uint8List imageBytes); }`; `class TfliteEdgeDetector implements EdgeDetector`; `Corners fitQuad(List<Segment> segments, int width, int height)` (only if the chosen model outputs line segments; pure geometry, unit-testable); constant `edgeConfidenceThreshold = 0.5` (tuned in Step 4).
- Behavior: below the threshold or with no quad found, return `Corners.fullFrame` with `usedFallback: true`.

- [ ] **Step 1: Write the failing tests:** `quad_fit_test` with synthetic segments (four border lines plus noise lines inside the page) returns the outer quad within 1% of the diagonal; **fallback:** an all-white or blank image returns `usedFallback: true` and full-frame corners; **fixtures (device-tagged):** each fixture in `test/fixtures` has hand-marked corners in `test/fixtures/corners.json`; detection lands every corner within 3% of the diagonal on at least 9 of 10 fixtures, **including the three Fung's Garment photos whose bottom-right shadow darkens the page (Review Focus 2)**; and the detector never returns corners that cut inside the marked paper by more than 3%.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement** with `tflite_flutter` on a background isolate; resize only for model input, report corners in source pixels. **Step 4: Run** → PASS; tune the threshold on the fixtures and record it.
- [ ] **Step 5: Commit** `feat: on-device document edge detection`.

### Task 13: OCR (AI 2) and date suggestion

**Files:**
- Create: `lib/ai/ocr_service.dart`, `lib/ai/date_suggester.dart`, `test/ai/date_suggester_test.dart`, `test/ai/ocr_service_test.dart`

**Interfaces:**
- Produces: `class OcrResult { final String text; }`; `abstract class OcrService { Future<OcrResult> readImage(Uint8List imageBytes); Future<OcrResult> readPdf(Uint8List pdfBytes); }`; `class MlKitOcrService implements OcrService` (bundled Latin model; `readPdf` uses the PDF text layer when present, else renders each page and reads it); `class DateSuggestion { final DateTime date; final bool ambiguous; }`; `DateSuggestion? suggestDate(String ocrText, {required DateTime today})`.
- Rules for `suggestDate`: accepts `M-D-YY`, `M/D/YYYY`, `Aug 15, 2024`, `15 Aug 2024`; two-digit years mean 20xx; a candidate in the future beyond `today` is rejected; if both day and month are ≤ 12 the result is `ambiguous: true` and defaults to **month-day-year**; if one number is above 12 it is the day, `ambiguous: false`; returns null when nothing matches.

- [ ] **Step 1: Write the failing tests:** `suggestDate('Date: 8-15-24')` → 15 Aug 2024, not ambiguous; `'8-1-25'` → 1 Aug 2025, `ambiguous: true` **(Review Focus 3)**; `'Aug 15, 2024'` and `'15 Aug 2024'` agree; `'31/12/2024'` → 31 Dec 2024; a future date and `'no date here'` → null; tests of `ocr_service` (device-tagged) read the printed `FUNG'S GARMENT`, `SERVICE RECEIPT` and receipt number `20409` from the first fixture with the phone in airplane mode; an assertion that **no `.jpg` or `.png` file remains in the app cache** afterwards (deviation D1).
- [ ] **Step 2: Run** `flutter test test/ai/date_suggester_test.dart` → FAIL. **Step 3: Implement.** Handwriting is read unreliably; the OCR text is only used for search and for suggestions. **Step 4: Run** → PASS; run the device tests.
- [ ] **Step 5: Commit** `feat: offline text reading and date suggestions`.

### Task 14: Processing queue (thumbnails, cleanup, OCR, one at a time)

**Files:**
- Create: `lib/ai/processing_queue.dart`, `test/ai/processing_queue_test.dart`

**Interfaces:**
- Consumes: `DocumentRepository`, `Vault`, `EdgeDetector`, `CleanupEngine`, `OcrService`, `suggestDate`.
- Produces: `class ProcessingQueue { ProcessingQueue({required Vault vault, required DocumentRepository docs, required EdgeDetector edges, required CleanupEngine cleanup, required OcrService ocr}); void enqueue(String documentId); Stream<QueueStatus> get status; Future<void> idle(); Future<void> reprocessPage(String documentId, int pageIndex, {Corners? corners}); }`; `class QueueStatus { final int pending; final String? currentDocumentId; }`.
- Behavior: **concurrency exactly 1**; per page: decode, detect edges (skip when `corners` given), `CleanupEngine.clean`, store the cleaned blob, generate a thumbnail (long edge 400 px, JPEG quality 85) from the cleaned copy, run OCR on the cleaned copy, set `needsCornerCheck` when detection used the fallback; for PDFs, thumbnail of page 1 and OCR text only. It sets `suggestedDateIso` only if `documentDateMs` is null; it **never sets `documentDateMs`, `source`, `category` or `total`**.

- [ ] **Step 1: Write the failing tests (fakes):** never more than one job runs at once with 5 enqueued; a processed page gets `cleanedBlobId`, `thumbBlobId` and `ocrText`; the original blob is untouched (same id, same bytes); `documentDateMs` stays null after processing while `suggestedDateIso` is set; a failure in one document (fake throws) is recorded on that page and the queue continues with the next; `reprocessPage` with new corners replaces the cleaned and thumb blobs and deletes the old ones; a fallback detection sets `needsCornerCheck` true.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: sequential background processing queue`.

### Task 15: Import (images, PDFs, other files, multi-page)

**Files:**
- Create: `lib/features/import/{import_service,import_screen}.dart`, `test/features/import/import_service_test.dart`

**Interfaces:**
- Consumes: `Vault`, `DocumentRepository`, `ProcessingQueue`, `file_picker`.
- Produces: `class ImportService { ImportService(this._vault, this._docs, this._queue, {required int Function() nowMs}); Future<List<String>> importFiles(List<PickedFile> files, {bool asOneDocument = false}); }`; `class PickedFile { final String name; final Uint8List bytes; }`.
- Behavior: each file becomes one document (or all files become the pages of one document when `asOneDocument`); an image's original is stored as picked (same bytes, MIME from content sniffing, not the extension); a PDF's original is stored byte-for-byte and referenced by `sourcePdfBlobId`; other files are stored as-is with no pages processed; the record is saved **after** its blobs, so a failure never leaves a document without its originals; on any failure the blobs written for that document are deleted; files over 100 MB are refused with `FileTooLarge`; after import the picker's cache copy is deleted (deviation D1).

- [ ] **Step 1: Write the failing tests:** the stored original's SHA-256 equals the picked bytes' SHA-256 **for a JPEG, a PNG and a PDF** (never-alter); `asOneDocument` with 3 images yields 1 document with 3 pages in the picked order; 3 images without it yield 3 documents; a `BlobStore` that throws on the second page leaves **no document record and no orphan blob** **(Review Focus 4)**; a 101 MB input throws `FileTooLarge`; each imported document is enqueued once; `addedAtMs` equals the injected clock; the document's `source` and `category` start empty and `other`.
- [ ] **Step 2: Run** `flutter test test/features/import` → FAIL. **Step 3: Implement**, including the import screen (pick, choose "one document" or "separate", progress, a note after import that copies in the phone gallery or Google Photos stay there until the user deletes them). **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: import images and pdfs with byte-exact originals`.

### Task 16: Camera capture and corner adjustment

**Files:**
- Create: `lib/features/capture/{capture_screen,corner_adjust_screen,corner_handles}.dart`, `test/features/capture/*_test.dart`
- Modify: `AndroidManifest.xml` (CAMERA permission only)

**Interfaces:**
- Consumes: `camera`, `EdgeDetector`, `CleanupEngine`, `ImportService` (`importFiles` with `asOneDocument: true`), `ProcessingQueue.reprocessPage`.
- Produces: `class CornerAdjustScreen` taking `Uint8List image`, initial `Corners`, returning the final `Corners` (uses `Corners.toNormalized` and `fromNormalized` from Task 11 when saving).

- [ ] **Step 1: Write the failing tests:** dragging a handle in a widget test changes only that corner and clamps it inside the image; "Retake" discards the shot with no document created; "Add another page" keeps captured pages in memory in order and "Done" creates exactly one document with N pages; permission denied shows the localized explanation and a button to open settings.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** Flow: capture at full resolution, show a review screen with the proposed corners and a before/after toggle for the gentle adjustment, buttons "Retake", "Add another page", "Done"; the camera photo goes straight into the vault (the plugin's cache file is deleted right after reading, deviation D1), never to the gallery. Large handles (at least 48 dp touch area). Bulk-imported documents flagged `needsCornerCheck` get an "Check corners" badge that opens this same screen later. **Step 4: Run** → PASS.
- [ ] **Step 5: On the phone:** capture a 2-page document; confirm the gallery app shows no new photo; confirm the cache folder holds no leftover photo (via `adb shell run-as com.mscskenn.dockeeper ls cache`, debug build only).
- [ ] **Step 6: Commit** `feat: camera capture with corner adjustment`.

### Task 17: Library screen (layout C)

**Files:**
- Create: `lib/features/library/{library_screen,filter_sidebar,filter_sheet,doc_card}.dart`, `test/features/library/*_test.dart`
- Modify: `lib/l10n/*.arb`

**Interfaces:**
- Consumes: `LibraryIndex`, `LibraryQuery`, `DocumentRepository`, `SettingsRepository`, `ProcessingQueue.status`, thumbnails from `BlobStore`.
- Produces: `class LibraryController extends ChangeNotifier { LibraryQuery query; List<KeeperDocument> get results; void setYear(int? y); void setMonth(int? m); void setSource(String? s); void setText(String t); Future<void> reload(); }`; `class LibraryScreen`.

- [ ] **Step 1: Write the failing widget tests:** at phone width (360 dp) no sidebar is visible and a "Filters" button opens a bottom sheet with Dates and Sources; at tablet width the sidebar shows; selecting 2025 then "Fung's Garment" shows only the overlap and the labeled counts; a card shows source, date (in the active basis) and total, and a "Needs checking" badge when `needsCornerCheck`; the empty library shows an invitation with an "Add document" button; the date basis from settings changes the card date; typing in search filters live; a "Reading documents… (3 left)" indicator follows `ProcessingQueue.status`; every actionable element has a text label (assert no `IconButton` without a `tooltip`/label).
- [ ] **Step 2: Run** `flutter test test/features/library` → FAIL. **Step 3: Implement** with lazy thumbnail loading and an in-memory LRU of 200 thumbnails (dropped on lock). **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: library screen with combined filters`.

### Task 18: Document view, editing, trash

**Files:**
- Create: `lib/features/document_view/{document_screen,page_viewer,label_editor,trash_screen}.dart`, `test/features/document_view/*_test.dart`

**Interfaces:**
- Consumes: `DocumentRepository`, `BlobStore`, `ProcessingQueue.reprocessPage`, `pdfrx`, `DateSuggestion`.
- Produces: `class DocumentScreen(String documentId)`, `class TrashScreen`.

- [ ] **Step 1: Write the failing widget tests:** the cleaned copy shows by default and a "Show original" switch shows the original; pages swipe in order; pages can be reordered, removed (the page's blobs are deleted, and the last remaining page cannot be removed) and added (from the camera or from import, using `asOneDocument` semantics appended to this document); editing source, category, total and date persists; **a suggested date appears as a suggestion chip ("Use 15 Aug 2024?") and does nothing until tapped; an ambiguous suggestion shows both readings and asks which**; the read text can be shown and copied, and the clipboard is cleared 60 seconds after copying; "Delete" asks for confirmation, then the document leaves the library and appears in Trash; "Restore" brings it back; Trash shows the days left; PDFs open from memory bytes (no temp file); "Adjust corners" reopens the corner screen and calls `reprocessPage`.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** The source field offers existing sources as suggestions (AI 3 is deferred, so labels are typed by the user). **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: document view, labels, trash`.

### Task 19: Export

**Files:**
- Create: `lib/features/export/{export_service,export_sheet}.dart`, `test/features/export/export_service_test.dart`

**Interfaces:**
- Consumes: `BlobStore`, `KeeperDocument`, `pdf`, `share_plus`, `file_picker`.
- Produces: `enum ExportVersion { original, cleaned }`; `enum ExportShape { separateFiles, onePdf }`; `class ExportService { Future<List<ExportFile>> build(KeeperDocument d, ExportVersion v, ExportShape s); }`; `class ExportFile { final String name; final Uint8List bytes; final String mime; }`.

- [ ] **Step 1: Write the failing tests:** `original` + `separateFiles` yields files whose SHA-256 equals the stored originals; `onePdf` of 3 pages produces a 3-page PDF in which each embedded JPEG image stream is **byte-identical** to the source JPEG (extract and compare hashes); a PNG or HEIC original in `onePdf` is embedded losslessly (decoded pixels equal); a PDF original exports as the same bytes; file names are derived from the source and date label without path separators; the export sheet shows the "unprotected copy" warning in English and in Tagalog and requires a confirm tap; temp files created for sharing are deleted after the share returns or fails (deviation D1).
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement** both "Save to Files" (system file saver with bytes) and "Share". **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: export with unprotected-copy warning`.

### Task 20: Encrypted backup and restore

**Files:**
- Create: `lib/features/backup/{backup_service,backup_screen}.dart`, `test/features/backup/backup_service_test.dart`

**Interfaces:**
- Consumes: `Vault`, `VaultFiles`, `VaultHeader`, `KeyHierarchy`, `SettingsRepository`.
- Produces: `class BackupService { Future<void> create(File destination, {void Function(double)? onProgress}); Future<void> restore(File source, String masterPasswordOrRecoveryKey, Directory freshVaultRoot); }`; `bool backupReminderDue(int? lastBackupMs, int nowMs)` (true when never made or at least 30 days ago).
- Format: one container file with a magic header, version, the `VaultHeader` JSON (which holds only wrapped keys, the KDF salt and the hint), then every record and blob **as the same ciphertext already on disk**, streamed with a manifest of ids and SHA-256 values, the manifest itself sealed with the data key. No second layer is needed: the file is readable only with the master password or the recovery key. The fingerprint wrapper is device-bound and is not included; biometrics are turned on again after restore.

- [ ] **Step 1: Write the failing tests:** create then restore into an empty directory, with the master password: every document, page, setting and blob is byte-equal; restore with the recovery key works; a wrong password throws `AuthFailure` and leaves the target directory empty; flipping one byte in the middle of the backup file is detected (`AuthFailure` or manifest mismatch) and the restore aborts without leaving a partial vault; the backup file contains none of the plaintext of a test document (search for known strings); `backupReminderDue(null, now)` true, 29 days false, 30 days true; creating a backup updates `lastBackupMs`; a backup of 200 MB does not need more than about 50 MB of memory (stream in chunks; assert via chunk size, not a profiler).
- [ ] **Step 2: Run** `flutter test test/features/backup` → FAIL. **Step 3: Implement** the service, the screen (save to Files or share, restore from a picked file, a banner on the library screen when the reminder is due, localized). **Step 4: Run** → PASS.
- [ ] **Step 5: On the phone:** make a backup, uninstall the app (this proves recovery), reinstall, restore, confirm all documents and the three sample receipts return.
- [ ] **Step 6: Commit** `feat: encrypted backup file and restore`.

### Task 21: Settings screen

**Files:**
- Create: `lib/features/settings/settings_screen.dart`, `test/features/settings/settings_screen_test.dart`

**Interfaces:**
- Consumes: `SettingsRepository`, `SessionController`, `BiometricUnlock`, `BackupService`, `TextSizeChoice`, `DateBasis`.
- Produces: `class SettingsScreen`.

- [ ] **Step 1: Write the failing widget tests:** switching language to Tagalog changes visible labels immediately (assert a known string in each language) and persists after restart; text size choices scale the text; "Date shown: on the document / when added" updates the library; auto-lock choices 1, 1.5, 2 minutes persist and drive `AppLockController`; the fingerprint switch calls `enable` or `disable`; "Change password" needs the current password; "Make a new recovery key" needs the password, then shows the key once with the same confirmation step as setup; categories can be added and renamed, and a category in use cannot be deleted; "Back up now" opens the backup screen.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: settings screen`.

### Task 22: Handover, release build, acceptance on the dad's phone

**Files:**
- Create: `docs/HANDOVER.md`, `docs/ACCEPTANCE.md`
- Modify: `android/app/build.gradle(.kts)` (release signing from `key.properties`, not committed), `.gitignore`

- [ ] **Step 1: Write `docs/HANDOVER.md`** so John can maintain the app without Claude: install the toolchain; build and install by USB (`flutter build apk --release`, `flutter install`); **create the release signing key once, keep it and its password somewhere safe: every update must use the same key, otherwise Android refuses to install over the old app and the only way is uninstalling, which erases all documents unless a backup exists**; always make a backup before updating; how to restore; how to turn on the demo build; how to add or fix a Tagalog string (the two ARB files); how to run all tests; where the models are and their licenses; the list of cut or deferred features (Windows app, sync, AI 3, AI 4) pointing to the spec.
- [ ] **Step 2: Tagalog review.** Give John the full list of Tagalog strings (export from `app_tl.arb`) for him or his dad to correct, especially the recovery key and export warnings. Apply the corrections.
- [ ] **Step 3: Release build and automated checks.** Build the signed release APK; run `flutter test` (all pass) and `flutter test --tags release test/release/manifest_test.dart` (no INTERNET, backup disabled).
- [ ] **Step 4: Acceptance on the phone, written as a checklist in `docs/ACCEPTANCE.md` with a pass or fail per line, all in airplane mode:** first-run setup and printed recovery key; unlock by password and by fingerprint; auto-lock after the chosen time; 5 wrong passwords slow the next attempt; "forgot password" by fingerprint and by recovery key; screenshot blocked and recents blank; import the 3 sample receipts and 5 more photos, 1 PDF and 1 Word file; each original's hash unchanged (compare through an export); cleaned copies look right with no regional or color changes (side-by-side with the original, John signs off); camera capture of a 2-page document with nothing in the gallery; search by receipt number `20409` and by a printed word; layout C filters; the date basis switch; trash and restore; export one page and one PDF, hashes of embedded images match; backup, uninstall, reinstall, restore; reminder banner after changing the clock 31 days ahead (then reset the clock); Tagalog and English throughout; text size large; a full day of normal use with no crash. Fix failures; do not mark done with a failing line.
- [ ] **Step 5: Hand over.** Install the release build on the dad's phone with John, walk him through setup, the recovery key (write it down and store it with his important papers) and a first backup. Commit `docs: handover and acceptance results`.

---

## Schedule and cut line (deadline: November 30)

| Days | Tasks |
|---|---|
| Nov 21–22 | 0, 1, 2, 3 |
| Nov 23–24 | 4, 5, 6, 7, 8, 9, 10 |
| Nov 25–26 | 11, 12, 13, 14, 15, 16 |
| Nov 27 | 17, 18 |
| Nov 28 | 19, 20, 21 |
| Nov 29 | 22 (acceptance on the dad's phone) |

If time runs short, cut in this order and tell John each time: (1) the demo screenshot flag, (2) category editing in settings, (3) "one PDF" export shape (keep separate files), (4) before/after toggle on the corner screen. **Never cut:** encryption, key protection, recovery, screenshot blocking, original-preserved, encrypted backup, or acceptance testing. Tasks 1 and 12 are the largest risks (the edge model and the on-device libraries); if Task 1 finds that no trained model passes, stop and decide with John the same day.

## Self-review notes (already applied)

Spec coverage: every Phase 1 item in spec section 14 maps to a task: security (3, 7, 8, 9, 10), import and multi-page (15), camera (16), cleanup and AI 1 (11, 12), AI 2 (13), layout C, date setting, search (6, 17), document view and trash (18), export (19), backup (20), languages and style (2, 21), handover (22). Deferred as stated in the spec: Windows app, sync, AI 3, AI 4; the data model carries the IDs, timestamps and tombstones that Phase 3 needs. Interfaces cross-checked: `Corners` (pixels, with `toNormalized` and `fromNormalized` for `DocPage.corners`), `GlobalAdjust`, `SessionController`, `AppSettings.dateBasis`, trash versus tombstone behavior (Task 4 and Task 5).
