# Siloed — Maintenance & Handover Guide

This guide lets you build, sign, update, test, translate, and restore **Siloed** (`com.mscskenn.dockeeper`) on your Windows laptop without needing an AI assistant.

---

## 1. Development Environment & Toolchain (Windows)

| Tool | Expected version / location |
|---|---|
| Flutter / Dart | Flutter `3.50.1` (Dart `3.14`) |
| Android Studio + JBR | Bundled JBR at `C:\Program Files\Android\Android Studio\jbr` (JDK 25) |
| Android SDK | `%LOCALAPPDATA%\Android\Sdk` (with `platform-tools`, `cmdline-tools\latest`, `cmake;3.22.1`, NDK `28.2.13676358`) |
| JDK 17 (auto-managed) | Downloaded automatically by Gradle via the Foojay toolchain resolver in `android/settings.gradle.kts` (`biometric_storage` requires JDK 17) |
| Visual Studio C++ Build Tools | Required on Windows so `opencv_dart` and `pdfrx` compile for host `flutter test` |

### Set `JAVA_HOME` before running Gradle or release manifest tests

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
```

---

## 2. Edge-Detection Model File (Required Before Building)

The DocAligner ONNX model is **83 MB** and is **git-ignored** (`/assets/models/*.onnx`), but `pubspec.yaml` lists the exact path so a build without it fails immediately.

- **Model:** DocAligner (`fastvit_sa24_h_e_bifpn_256_fp32.onnx`), release `docaligner-1.1.1-fastvit-sa24-7f9f5a89` (DocsaidLab)
- **License:** Apache-2.0 (code and weights, `docsaid.org`)
- **Size:** `83,084,930` bytes
- **SHA-256:** `7f9f5a8935b2eb22b3ee0245d34996063f54562df390d34714af2d76928695bc`

If setting up on a fresh machine, copy the model into `assets/models/` and verify its hash:

```powershell
Copy-Item private\models_download\docaligner\fastvit_sa24_h_e_bifpn_256_fp32.onnx assets\models\
Get-FileHash assets\models\fastvit_sa24_h_e_bifpn_256_fp32.onnx -Algorithm SHA256
flutter test test/ai/model_asset_test.dart
```

---

## 3. Release Signing Key (CRITICAL — Read Before First Release)

> **WARNING:** Create your release signing keystore **ONCE** and back up BOTH the `.jks` file AND its passwords/alias in a safe place (e.g., an encrypted password manager + a USB drive away from this laptop).
>
> **Every future update to Siloed MUST be signed with this exact same key.** If you lose the keystore or sign an update with a different key, Android will refuse to install the update over the existing app (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`). The only way past that is uninstalling Siloed, which **permanently erases all documents on the phone** unless you have a `.siloed` encrypted backup.

### One-time keystore creation (store OUTSIDE the repo)

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
& "$env:JAVA_HOME\bin\keytool.exe" -genkey -v `
  -keystore C:\Users\Kenn\siloed-release.jks `
  -keyalg RSA -keysize 2048 -validity 10000 `
  -alias siloed
```

Then create **`android/key.properties`** (already listed in `.gitignore` — **never commit it**):

```properties
storePassword=YOUR_KEYSTORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=siloed
storeFile=C:\\Users\\Kenn\\siloed-release.jks
```

*(Note the doubled backslashes `\\` — or forward slashes `C:/Users/Kenn/siloed-release.jks` — required by Java `.properties` files.)*

`android/app/build.gradle.kts` reads `android/key.properties` automatically and refuses to build a release APK if `key.properties` is missing (so a release build can never accidentally be debug-signed).

---

## 4. Building & Installing Updates by USB

### Rule #1 before ANY update on a phone with real documents

1. Open **Siloed -> Settings -> Make a backup now** and save a fresh `.siloed` backup file to a USB drive or computer.
2. **Never** install a debug build or run `integration_test` on a phone holding a real vault.

### Build the signed arm64 release APK

Release builds target `arm64-v8a` only (matches the HONOR X9c and avoids ~55 MB of unused x86_64/armeabi-v7a native libs):

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
flutter build apk --release --target-platform android-arm64
```

Output: `build\app\outputs\flutter-apk\app-release.apk`

### Verify the release APK before installing

1. **Manifest security check** (offline, no backup, CAMERA only, minSdk 24, not debuggable):
   ```powershell
   cd android; .\gradlew.bat :app:processReleaseMainManifest; cd ..
   flutter test --tags release test/release/manifest_test.dart
   ```
   **Both** tests must execute and PASS (a skip counts as FAIL).
2. **OpenCV (`dartcv`) keep-list check:**
   Check that `lib/arm64-v8a/libdartcv.so` inside `app-release.apk` is ~9.46 MB (NOT ~757 KB):
   ```powershell
   Add-Type -AssemblyName System.IO.Compression.FileSystem
   $zip = [System.IO.Compression.ZipFile]::OpenRead("build\app\outputs\flutter-apk\app-release.apk")
   $zip.Entries | Where-Object { $_.FullName -like "*libdartcv.so" } | Select-Object FullName, Length
   $zip.Dispose()
   ```
   **Known trap (`docs/spike-results.md` row 9):** Running a profile or release build rewrites `.dart_tool\hooks_runner\shared\dartcv4\dartcv_keep.txt`. If a *later debug build* fails with `Failed to lookup symbol 'std_VecUChar_new'`, move `dartcv_keep.txt` out of `.dart_tool`, delete `.dart_tool\hooks_runner\dartcv4` cached `output.json`/stamps, touch a Dart file, and rebuild.
3. **CRLF check:** After `flutter build apk`, check `git status` and revert any CRLF-only diff in `lib/l10n/app_localizations*.dart`.

### Install over USB (preserves existing vault when signed with the same key)

```powershell
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
& $adb devices
& $adb install -r build\app\outputs\flutter-apk\app-release.apk
```

---

## 5. Backing Up & Restoring a Vault

- **Make a backup:** `Settings -> Make a backup now -> Save to phone or USB` (streams directly to a `.siloed` file in 64 KiB chunks; works even for 200+ MB vaults with low RAM). Keep the `.siloed` file on a USB drive or computer.
- **Restore on a fresh install / new phone:** On first-run Setup (`Step 1 of 2`), tap **Restore from a backup**, pick the `.siloed` file, and enter the master password or 26-character recovery key from that backup.
- **Restore over an existing vault:** `Settings -> Restore from a backup`. Siloed verifies the entire backup (header, every chunked ciphertext blob, and the AEAD-sealed SHA-256 manifest) in a staging folder *before* touching the existing vault. A wrong password or damaged file leaves the current vault completely untouched.
- **Defaults on fresh install:** Siloed starts in **English** at **1.0×** (`Normal`) text size. In `Settings`, you can switch **Language · Wika** (`English` / `Tagalog`) and **Text size** (`Normal` 1.0× / `Large` 1.3×) live at any time.

---

## 6. Demo Build (Screenshots Allowed — Sample Documents Only)

Normal debug and release builds set Android `FLAG_SECURE` natively in `MainActivity.onCreate` (blocks screenshots, screen recording, and blanks the recents card).

To create a **demo build** for portfolio screenshots (with **fake/sample documents only**):

```powershell
flutter build apk --debug --target-platform android-x64 --dart-define=ALLOW_SCREENSHOTS=true
```

A visible **`DEMO`** pill appears in the top-right corner **only** when `ALLOW_SCREENSHOTS=true` is defined. Never install a demo build on a phone with real documents.

---

## 7. Editing or Adding English & Tagalog Strings

1. Edit both files together:
   - `lib/l10n/app_en.arb` (template; include `@key` metadata descriptions)
   - `lib/l10n/app_tl.arb` (Tagalog)
2. **CRITICAL Tagalog rule:** **NEVER use ICU `plural` / `=1` / `one` in `app_tl.arb`.** Flutter's generated Tagalog plural rule maps 0, 1, 2, 3, 5, 7, 8, 10, 11, ... to `one`, which displays `"1 dokumento"` for 5 documents. Always use plain `{count}` forms (e.g., `"{count} dokumento"`). This is enforced automatically by `test/l10n/arb_parity_test.dart`.
3. Regenerate localization files and run tests:
   ```powershell
   flutter gen-l10n
   flutter test test/l10n
   ```

---

## 8. Running the Test Suite

Never run two `flutter` commands concurrently (pub lockfile contention).

```powershell
# Static analysis (must report 0 issues)
flutter analyze lib test integration_test

# Full host test suite (crypto, vault, models, OpenCV cleanup, PDF/pdfrx, export, backup, all UI screens & goldens)
flutter test --exclude-tags release,device

# Release manifest verification (after building the release APK + processReleaseMainManifest)
flutter test --tags release test/release/manifest_test.dart
```

---

## 9. Models, Fonts & Third-Party Licenses

| Component | Version / Release | License | Location |
|---|---|---|---|
| DocAligner (`fastvit_sa24_h_e_bifpn_256_fp32.onnx`) | `docaligner-1.1.1-fastvit-sa24-7f9f5a89` | Apache-2.0 | `assets/models/` (git-ignored) |
| ML Kit Latin Text Recognition (`google_mlkit_text_recognition` `1.0.3`, native `16.0.1`) | Bundled offline model | MIT wrapper; native SDK under Google ML Kit Terms (free, not open source) | Bundled in APK |
| `flutter_onnxruntime` `1.9.0` (ONNX Runtime Android `1.28.0`) | Pinned | MIT | `pubspec.yaml` |
| `opencv_dart` `2.2.2` (OpenCV `4.13.0`) | Pinned | Apache-2.0 | `pubspec.yaml` |
| `pdfrx` `3.1.0` (PDFium) | Pinned | MIT / BSD-3 / Apache-2.0 | `pubspec.yaml` |
| `cryptography` `2.9.0` + `cryptography_flutter` `2.3.4` | Pinned | Apache-2.0 | `pubspec.yaml` |
| `biometric_storage` `5.0.1`, `file_picker` `10.3.10` | Pinned | MIT | `pubspec.yaml` |
| `camera` `0.12.2` (`camera_android_camerax` `0.7.6+2`), `share_plus` `12.0.2`, `crypto` `3.0.8` | Pinned | BSD-3 | `pubspec.yaml` |
| `pdf` `3.13.1`, `printing` `5.15.1` | Pinned | Apache-2.0 | `pubspec.yaml` |
| Fonts: Source Serif 4 SemiBold, Atkinson Hyperlegible Regular/Bold, JetBrains Mono Medium | Bundled | SIL OFL 1.1 (registered at runtime via `registerFontLicenses()`) | `assets/fonts/` |

---

## 10. Known Deviation D1 & Deferred Features

### Deviation D1 (short-lived private cache files)

All vault documents are encrypted at rest (AES-256-GCM, 1 MiB chunked blobs). The only temporary files ever written to Android's private app cache are required by platform plugins and are deleted in `try/finally` immediately after use AND swept on every vault unlock:

- **Camera:** `<cache>/CAP<n>.jpg` (verified 0 left after capture).
- **File picker:** `<cache>/file_picker/<ms>/<name>` (verified 0 left after import).
- **Share a copy:** `<cache>/share_export/` and `<cache>/share_plus/` (verified 0 left after share returns/cancels).
- **Backup export:** `<cache>/backup_export/*.siloed` (ciphertext only, zero plaintext; verified 0 left after save/share).
- **OCR, PDF viewing, Printing:** 0 temporary files (all in memory).

### Deferred / Cut Features (Phase 2 & Phase 3)

See the design spec (`docs/superpowers/plans/2026-11-20-document-keeper-phase1-android.md` and `handoff/PROJECT-HISTORY.md`) for full details:

- **Windows desktop app** (Phase 2)
- **Local Wi-Fi phone ↔ PC sync** (Phase 3 — the Phase 1 data model already carries UUIDs, timestamps, `deviceId`, and 90-day tombstones needed by Phase 3)
- **AI 3** (automatic source/category/total extraction) & **AI 4** (semantic search)
- **Before/after toggle on Check corners** (intentionally removed per user decision; cleaned copy is viewed in Document view)
