# Siloed — Real-Phone Acceptance & Handover Checklist

**Target device:** Dad's HONOR X9c (`BRP-NX1`, Android 16, `arm64-v8a`, no screen lock)  
**Mode:** Airplane mode ON, Wi-Fi OFF throughout every acceptance check  
**Build under test:** Signed `arm64-v8a` release APK (`build/app/outputs/flutter-apk/app-release.apk`, commit `5151edc`)  
**Date:** 2026-11-26 / 2026-11-27

---

## 0. Pre-Release Automated Verification (Laptop)

| # | Check | Status | Notes |
|---|---|---|---|
| 0.1 | `flutter analyze lib test integration_test` = 0 issues | **PASS** | Verified 2026-11-26 at `5151edc` |
| 0.2 | `flutter test --exclude-tags release,device` = all pass, 0 fail | **PASS** | All host tests passing (0 failed) at `5151edc` |
| 0.3 | Signed arm64 release APK built (`flutter build apk --release --target-platform android-arm64`) | **PASS** | `app-release.apk` = 150.6 MB (`157,884,904` B), signed with `CN=Siloed, OU=Siloed, O=Personal, C=PH` (`e48464c3...`) |
| 0.4 | `flutter test --tags release test/release/manifest_test.dart` — **BOTH** tests RUN (0 skipped) & PASS (CAMERA present; no INTERNET / ACCESS_NETWORK_STATE / RECORD_AUDIO / storage; `allowBackup="false"`; `dataExtractionRules` present; `minSdkVersion="24"`; not debuggable) | **PASS** | `+2: All tests passed!` (0 skipped) at `5151edc` |
| 0.5 | `lib/arm64-v8a/libdartcv.so` inside `app-release.apk` is ~9.46 MB (dartcv keep-list check) and only `arm64-v8a` ABI is packaged | **PASS** | `libdartcv.so` = `9,459,824` B; `arm64-v8a` only; DocAligner `.onnx` = `83,084,930` B; R8 `mapping.txt` confirmed `<init>()` kept on all 3 ML Kit `ComponentRegistrar` classes |
| 0.6 | Release keystore (`.jks`) + passwords backed up safely outside the laptop | **PASS** | Confirmed by John 2026-11-26 |

---

## 1. Pre-Acceptance Cleanup on Dad's HONOR X9c

> **Important:** Because the test phone IS dad's phone, uninstall old spike/debug builds BEFORE installing the signed release APK. Once dad's real vault exists, NEVER install debug builds or run integration tests on it.

| # | Step | Status | Notes |
|---|---|---|---|
| 1.1 | Uninstall spike app `com.mscskenn.dockeeper.spike` (removes 21 spike photo copies) | **PASS** | `adb uninstall` -> `Success` (2026-11-26) |
| 1.2 | Uninstall debug app `com.mscskenn.dockeeper` (removes TEST vault & `files/fixtures`) | **PASS** | `adb uninstall` -> `Success` (2026-11-26) |
| 1.3 | Delete `/data/local/tmp/dk` on the phone | **PASS** | Verified absent via `adb shell` (2026-11-26) |
| 1.4 | Install signed release APK (`adb install build\app\outputs\flutter-apk\app-release.apk`) | **PASS** | `Performing Streamed Install` -> `Success` (2026-11-26; upgraded in-place to `5151edc`) |
| 1.5 | Turn **Airplane mode ON** and **Wi-Fi OFF** | **PASS** | Verified via `adb`: `airplane_mode_on=1`, `wifi_on=0` |

---

## 2. Airplane-Mode Acceptance Checklist (Real Phone)

Do NOT mark Task 22 done with any FAIL line.

| # | Check | Status | Notes |
|---|---|---|---|
| 2.1 | **Defaults on fresh launch:** App opens in **English** at **1.0× (Normal)** text size, named **Siloed**, with NO `DEMO` corner badge | **PASS** | Verified 2026-11-26 |
| 2.2 | **First-run setup & recovery key:** Choose master password (>= 8 chars) + hint; verify Finish stays disabled until checkbox ticked AND last 6 characters typed; tap **Print key** (1-page PDF preview renders cleanly) | **PASS** | Verified 2026-11-26 |
| 2.3 | **No screen lock handling (HONOR X9c state):** In Settings -> Security, fingerprint unlock row is **hidden** and app works normally with master password + recovery key | **PASS** | Verified 2026-11-26 |
| 2.4 | **Lock confirmation & password unlock:** Tap **Lock** in Library -> "Lock Siloed?" confirmation appears (Cancel stays unlocked; Lock locks); unlock with master password | **PASS** | Verified 2026-11-26 |
| 2.5 | **Auto-lock & idle notice:** Default is `3 minutes`; switch to `30 seconds`, wait 35 s idle -> Unlock screen shows automatic-lock notice; switch back to `3 minutes` | **PASS** | Verified 2026-11-26 |
| 2.6 | **Wrong-password throttling:** Enter 5 wrong passwords -> 30 s cooldown activates and persists if app is closed and reopened; correct password resets counter | **PASS** | Verified 2026-11-26 |
| 2.7 | **Forgot password via recovery key:** Tap "Forgot? Use recovery key" -> enter 26-char key -> set new master password -> unlock with new password | **PASS** | Verified 2026-11-26 |
| 2.8 | **Screen guard (`FLAG_SECURE`):** Hardware screenshot blocked; Android Recents preview is blank; `adb exec-out screencap` returns black/refused | **PASS** | Verified 2026-11-26: hardware screenshot blocked, Recents blank, `adb shell screencap -p` refused (`exit=1`, `Failed to take take screenshot. Capturing failed.`) |
| 2.9 | **Import & original integrity:** Import the 3 sample receipts + 5 more photos + 1 PDF + 1 Word (`.docx`) file; export each original via "Share a copy -> Original photos" and confirm SHA-256 equals original source file | **PASS** | Added offline **"Save to phone or USB"** (`ACTION_CREATE_DOCUMENT`), import confirmation screen with file list + Cancel, and `.docx`/`.doc` MIME preservation (`5151edc`). Exact SHA-256 verified via `adb` for GCash JPGs, Komo JPGs, PDF, and `.docx`; HEICs byte-identical except 50 EXIF GPS bytes zeroed by Android 16 picker redaction (`ACCESS_MEDIA_LOCATION`). |
| 2.10 | **Cleaned copies & R8 ONNX check:** First DocAligner model load runs in release build (confirms R8 keep rule for `ai.onnxruntime.**`); record model load time & responsiveness; John inspects cleaned copies side-by-side with originals (no regional or color distortion) | **PASS** | DocAligner ONNX ran cleanly in release; side-by-side cleaned copies approved by John. Also caught & fixed AGP 9 R8 Full Mode stripping `<init>()` on ML Kit `ComponentRegistrar` classes (`proguard-rules.pro` in `5151edc`); photo OCR verified working in release. |
| 2.11 | **Camera capture (2-page doc) & rotation:** Capture a 2-page document; confirm 0 new photos in Android Gallery; verify HONOR camera EXIF orientation renders upright; rotate 1 page in Document view and confirm cleaned copy, Library thumbnail, and Original photo view all turn the same way | **PASS** | Verified 2026-11-26; `/sdcard/DCIM/Camera` count stayed 27 -> 27 (0 new Gallery photos). Check corners made optional inside Document view (`5151edc`, no nagging card badge). |
| 2.12 | **Search, Filters (Layout C), Date basis:** Search `20409` and a printed word; filter by year, month, and multiple sources; switch "Date on the document" vs "Date added to the app" in Settings and verify Library updates | **PASS** | Verified 2026-11-26 after R8 ML Kit OCR fix (`5151edc`) |
| 2.13 | **Trash & Restore:** Move a document to Trash -> confirm gone from Library -> open Settings -> Trash -> Bring back -> confirm back in Library | **PASS** | Verified 2026-11-26 |
| 2.14 | **Export & Print:** Share a copy (confirm unprotected-copy warning in English & Tagalog); Print dialog (cleaned vs original, page picker, Canon PIXMA E410 USB note); export a multi-page PDF of originals and confirm embedded JPEG stream hashes match stored originals | **PASS** | Verified 2026-11-26: all 3 embedded JPEG streams in `Gcash-Meralco_2026-11-25.pdf` (`26986fd7...`, `9603a57f...`, `4af6e871...`) matched stored originals byte-for-byte via `adb`. |
| 2.15 | **Encrypted backup, uninstall, reinstall, restore:** Make a `.siloed` backup to Downloads/USB -> **uninstall Siloed** -> reinstall signed release APK -> Setup -> **Restore from a backup** -> confirm all documents and the 3 sample receipts return intact | **PASS** | Verified 2026-11-26/27: 39 MB `siloed-backup-2026-11-26.siloed` created, uninstalled, reinstalled, and restored cleanly with all docs & 3 receipts intact. |
| 2.16 | **30-day backup reminder banner:** Advance phone date 31 days ahead -> open Library -> backup reminder banner appears (Later dismisses for session) -> reset phone date back to automatic | **PASS** | Verified 2026-11-27 |
| 2.17 | **Tagalog & English + Large text (1.3×):** Switch Language to **Tagalog** and Text size to **Large (1.3×)** in Settings -> verify Unlock, Library, Document view, Backup, and Settings look clean with no clipping/overflow and persist across restart -> switch back to **English** and **Normal (1.0×)** | **PASS** | Verified 2026-11-27 (including Tagalog Share warning & `"I-save sa telepono o USB"`) |
| 2.18 | **Full day of normal use:** Use Siloed normally for a full day with no crashes or unexpected lockouts | PENDING | |

---

## 3. Final Handover to Dad

| # | Step | Status | Notes |
|---|---|---|---|
| 3.1 | Clear acceptance test vault (uninstall & fresh reinstall of signed release APK) so dad starts completely clean | **PASS** | Completed 2026-11-27: removed `/sdcard/Download/siloed_export` & `sample-letter.docx`, uninstalled test vault, fresh-installed signed release APK (`5151edc`). |
| 3.2 | Walk dad through Setup: choose a memorable master password + safe hint | PENDING | |
| 3.3 | Print or carefully write down dad's **26-character recovery key** and store it with his important paper documents (away from the phone) | PENDING | |
| 3.4 | Add first real document(s) together and make dad's **first encrypted `.siloed` backup** onto USB/computer | PENDING | |
| 3.5 | Turn **USB debugging OFF** on dad's phone (and remove any temporary test PIN/fingerprint if added during testing) | PENDING | Also turn Airplane mode OFF / Wi-Fi ON for normal phone use |
| 3.6 | Delete any `C:\dkt` test leftovers on the laptop by hand | PENDING | Confirmed `C:\dkt` exists on laptop |

---

## 4. Final Summary of Known Deviation D1 & Package Substitutions

- **Deviation D1 (short-lived private cache files):** Camera (`<cache>/CAP<n>.jpg`), file picker (`<cache>/file_picker/`), share sheet (`<cache>/share_export/` + `<cache>/share_plus/`), and encrypted backup export (`<cache>/backup_export/`, ciphertext only) are deleted immediately in `try/finally` and swept on every unlock (all measured 0 leftover files). ML Kit OCR, `pdfrx`, and `pdf`/`printing` write 0 cache files.
- **Key substitutions from Task 1–22 (full table in `docs/spike-results.md` rows 1–32):** DocAligner ONNX (`flutter_onnxruntime`, threshold 0.70, 17/21 with 0 cuts >3%) instead of TFLite; 1 MiB chunked AES-256-GCM blobs; HEIC decoded via Android `ImageDecoder`; `camera` audio/storage permissions stripped via `tools:node="remove"`; streaming `ACTION_CREATE_DOCUMENT` backup saver (`dockeeper/backup`) for 200 MB low-RAM backups; arm64-only release builds; default English + 1.0× text size on release with in-app Settings switches for Tagalog and Large (1.3×) text; 3-minute default auto-lock with inactivity notice and Lock confirmation dialog; Tagalog strings avoid ICU `plural` (`arb_parity_test.dart`).
