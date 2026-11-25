# Library spike results (Task 1)

Date: 2026-11-20. This file is the contract for Tasks 2 to 22: later tasks may only use the packages, models and numbers confirmed here. Raw evidence: `spike/results/1A.md` (libraries) and `spike/results/1C.md` (edge models, three rounds). Where this file says "John's decision", it is binding, not a proposal.

All device numbers were measured on the real phone in airplane mode with Wi-Fi off (checked with adb before each run), median of 3 runs unless noted. Timings are from profile builds (crypto) or debug builds (the rest) as stated in the raw files.

## Device and environment

| Item | Value |
|---|---|
| Phone | HONOR X9c, model BRP-NX1, Android 16 (API 36), arm64, about 12 GB RAM. John's father has the same model. |
| Google Play services | Present on this phone (so ML Kit without GMS was not tested). |
| Laptop | Windows 11, 16 GB RAM (upgraded from 8 GB during Task 15), Flutter 3.50.1 (Dart 3.14), AGP 9.3.1 |
| CMake | SDK `cmake;3.22.1` (with Ninja 1.10.2), found automatically by the opencv_dart build hook. `sdkmanager` install of cmake 4.1.2 fails with "Failed to connect to remote repository" on this machine. |
| NDK | 28.2.13676358 (installed by hand, see CLAUDE.md) |
| JDK | Only JDK 25 (Android Studio JBR) is installed. biometric_storage needs JDK 17, so the spike used the foojay toolchain resolver in `settings.gradle.kts` to auto-download JDK 17. `JAVA_HOME` = `C:\Program Files\Android\Android Studio\jbr` (JDK 25, Android Studio's bundled JBR). It is used by apkanalyzer, sdkmanager and Gradle; the root app's `test/release/manifest_test.dart` falls back to it. |
| Host tests | Pure Dart, `cryptography`, `opencv_dart`, and `pdfrx` all run on the laptop after Visual Studio C++ Build Tools were installed on 2026-11-21 (R4 amended). Only `flutter_onnxruntime`, ML Kit OCR, camera, and Keystore biometrics are device-only. |
| First OpenCV build | About 20 min per build mode when first compiled from source. |

## Fixtures

21 photos (f01 to f21) plus 2 National ID screenshots, all in `private/` (git-ignored). `test/fixtures/corners.json` (coordinates only) was approved by John. Corner convention: a cut, rounded or hidden corner is marked where the paper's straight edges meet; paper running past the photo edge uses the photo edge. The plan's "9 of 10" bar became 90%, i.e. 19 of 21 plus both IDs full frame.

## Packages and versions

| Package | Version | License |
|---|---|---|
| cryptography | 2.9.0 | Apache-2.0 |
| cryptography_flutter | 2.3.4 | Apache-2.0 |
| biometric_storage | 5.0.1 | MIT |
| opencv_dart (dartcv4 2.3.1, OpenCV 4.13.0) | 2.2.2 | Apache-2.0 |
| google_mlkit_text_recognition (+ google_mlkit_commons 1.0.3) | 1.0.3 | MIT wrapper. Native SDK `com.google.mlkit:text-recognition:16.0.1` is under Google's ML Kit terms (free, not open source). |
| pdfrx (pdfrx_engine 0.9.6, pdfium_dart 0.4.4, pdfium_flutter 0.4.4) | 3.1.0 | MIT (PDFium binary BSD-3/Apache-2.0) |
| pdf | 3.13.1 | Apache-2.0 |
| printing | 5.15.1 | Apache-2.0 (added Task 19) |
| share_plus | 12.0.2 | BSD-3 (added Task 19) |
| file_picker | 10.3.10 | MIT (added Task 15) |
| camera (camera_android_camerax 0.7.6+2) | 0.12.2 | BSD-3 |
| crypto | 3.0.8 | BSD-3 |
| flutter_onnxruntime (ONNX Runtime Android 1.28.0) | 1.9.0 | MIT (masic.ai; ONNX Runtime MIT) |
| tflite_flutter | 0.12.1 | Apache-2.0. **Not used by the app** (only M-LSD needed it). |

## Results per brief item

### 1. Encryption and key derivation (cryptography + cryptography_flutter)

| Check | Measured | Threshold | Result |
|---|---|---|---|
| AES-256-GCM seal+open, one 20 MB buffer | 6627, 6596, 6591 ms, median **6596 ms** (encrypt 3236 + decrypt 3242). Same for BackgroundAesGcm and DartAesGcm. | under 2000 ms | **FAIL** |
| AES-256-GCM seal+open, 20 x 1 MiB pieces (native, each own nonce and MAC) | 426, 416, 406 ms, median **416 ms** | under 2000 ms (informational) | PASS |
| Argon2id 65536 KiB, 3 iterations, parallelism 1 (`KdfParams.standard`) | 1183, 1146, 1220 ms, median **1183 ms** (pure Dart implementation) | under 3000 ms | **PASS** |
| Argon2id 19456 KiB, 2, 1 (OWASP minimum, extra) | median 224 ms | not needed | info |

Decision (John): keep `KdfParams.standard` (65536, 3, 1). Store **every blob as 1 MiB pieces**, each sealed with AES-256-GCM, with the AAD binding blob id, piece index and a last-piece flag, so pieces cannot be reordered, dropped or truncated unnoticed. The `Aead` interface itself stays unchanged. Use the platform (`FlutterAesGcm`) implementation. `FlutterCryptography.enable()` is deprecated (the plugin enables itself) but still works.

### 2. biometric_storage 5.0.1

Evidence: `spike/results/1B.md` (run on the phone 2026-11-20 19:23 to 19:29, raw DKSPIKE log lines quoted there).

| Check | Result |
|---|---|
| Store with authentication required, fingerprint-bound key | **PASS** on John's phone |
| Reading triggers the fingerprint prompt | PASS |
| Adding a new fingerprint | Key becomes unusable: reads return **null with no prompt** |
| `canAuthenticate()` with 0 fingerprints enrolled | Returned success, then key creation threw "At least one biometric must be enrolled" |

Decision (John): fingerprint unlock stays **optional**. It is shown only when it really works. His father has the hardware but uses no screen lock, so on his phone the app unlocks by master password only, and recovery is the printed recovery key (plus hint). Task 9 must treat null-without-prompt as "fingerprints changed".

#### Task 9 phone session (2026-11-21, John's phone, debug APK of `ae36c9c`, airplane mode on, Wi-Fi off)

| Check | Result |
|---|---|
| No screen lock and 0 fingerprints (same state as the father's phone): "Unlock with fingerprint" row | **Hidden** (new native check: `KeyguardManager.isDeviceSecure` and `BiometricManager.canAuthenticate(BIOMETRIC_STRONG)`; sensor reports strength 15 = Strong) |
| After adding a PIN and a fingerprint: row | Shown |
| Device test `integration_test/biometric_unlock_test.dart` (store, read back, remove) | **PASS** (1/1, 6 s; same 32 bytes read back; after remove, `FingerprintKeyGone`) |
| Turning it on | Asks for the master password, then the fingerprint prompt; switch on. PASS |
| Lock, then fingerprint | Prompt opens by itself once; fingerprint opens Documents. PASS |
| Cancel ("Use password") | Prompt closes; password still works. PASS |
| Close from recents and reopen | Prompt opens by itself; fingerprint opens Documents. PASS |
| Home, wait more than 2 minutes, reopen | App locked; prompt opens exactly once, on return. PASS |
| Add a second fingerprint in Android settings | Fingerprint no longer opens the app; the "fingerprints on this phone changed" note shows; password works; switch is off. PASS |

Note: the first device-test run failed at `isAvailable()` because the phone had no screen lock and no fingerprints at the time. That was the correct answer, not a bug.

Build workarounds needed (from 1A): JDK 17 toolchain (foojay resolver), force `compileSdk = 36` on library subprojects (the plugin's `androidx.biometric:1.2.0-alpha05` needs 33+), `MainActivity` extends `FlutterFragmentActivity`, styles use `Theme.AppCompat.*.NoActionBar`.

### 3. opencv_dart 2.2.2 (OpenCV 4.13.0)

| Check | Measured | Threshold | Result |
|---|---|---|---|
| Builds for arm64 Android | builds (also armeabi-v7a, x86_64) | builds | **PASS** |
| `warpPerspective` 4032x3024 to 3800x2800 | 102, 86, 85 ms, median **86 ms** | under 3000 ms | **PASS** |
| `imdecode` of the 12 MP JPEG (10.9 MB), separate | median 201 ms | info | info |
| JPEG encode q95, 4:4:4 (`IMWRITE_JPEG_SAMPLING_FACTOR_444` = 0x111111) | 188, 182, 187 ms, median 187 ms; SOF shows all components 1x1 (proved by parsing), 13,591,348 bytes | works | **PASS** |
| Default q95 (control) | 4:2:0, 9,994,378 bytes | | info |
| EXIF orientation | Default `imdecode(IMREAD_COLOR)` **applies** EXIF rotation (400x300 stored with Orientation=6 gives 300x400). `IMREAD_COLOR \| IMREAD_IGNORE_ORIENTATION` gives the stored frame. | | info |

Decision (John): keep opencv_dart; the fallback (`Matrix.setPolyToPoly` through a method channel) is not needed. Later code must choose deliberately between the rotated and the stored frame; corner coordinates are in the stored frame (use `IGNORE_ORIENTATION` or rotate explicitly).

### 4. Document edge detection (gate outcome)

Tried in CLAUDE.md order. All three failed the plan's bar (19 of 21 plus both IDs full frame); John then chose DocAligner and set a new bar.

| | M-LSD tiny 512 fp16 (utils params, thr 0.94) | u2netp (thr 0.75) | **DocAligner fastvit_sa24 (thr 0.70, John's choice)** |
|---|---|---|---|
| Pass /21 | 13 | 18 | **17** |
| IDs full frame | 1/2 | 1/2 | 1/2 |
| Cuts into the paper by more than 3% | 4 (f05, f16, f17, f20) | 1 (f18, 5.87%) | **0** (worst 1.90%, f21) |
| Median ms (phone, debug, decode excluded) | 256 | 568 | **211** (max 284) |
| Model file | 1.28 MB | 4.57 MB | 83.08 MB |
| Runtime | tflite_flutter 0.12.1 | flutter_onnxruntime 1.9.0 | flutter_onnxruntime 1.9.0 |
| License | Apache-2.0 | rembg MIT, U-2-Net code Apache-2.0, weights license not stated separately | Apache-2.0 (code and weights, docsaid.org) |
| Gate vs plan | FAIL | FAIL | FAIL, accepted by John under the new bar |

**John's decision: DocAligner.**
- File `fastvit_sa24_h_e_bifpn_256_fp32.onnx`, 83,084,930 bytes, SHA-256 `7f9f5a8935b2eb22b3ee0245d34996063f54562df390d34714af2d76928695bc`, release `docaligner-1.1.1-fastvit-sa24-7f9f5a89`.
- The plan's "under 10 MB" limit is waived for it (the spec accepts a 1 to 2 GB app).
- Runtime: flutter_onnxruntime 1.9.0 (MIT), CPU, 4 intra-op threads. ONNX Runtime adds about **28.7 MB per ABI** (`libonnxruntime.so` 28,637,280 B + `libonnxruntime4j_jni.so` 83,224 B).
- The 17 passes: 4 misses are f10 (quad too big, includes stacked sheets) and full-frame fallbacks f17, f18, f19 (a corner was not found; safe). IDs: ID 1 full frame, ID 2 returns an inner rectangle (confident, so this is not caught).
- Accepted bar: **17 of 21 with zero cuts into the paper**, at the global threshold **0.70** (John's choice). M-LSD and u2netp are dropped. The "zero cuts" result relies on the threshold keeping f07-type full-frame receipts out: f07 has 4 confident-looking corners at confidence 0.666 whose quad would cut 7.37% into the paper, and ID 1 sits at 0.663. The nearest values are 0.666 (f07) below 0.70 and 0.735 (f16) above it; the scorer at 0.70 gives the same 17/21, 0 cuts over 3%, IDs 1/2 as at 0.67 (the old 0.67 left only 0.004 margin).
- **No screenshot rule:** DocAligner runs on every image, including screenshots. A screenshot may be cropped to an inner rectangle (the ID 2 case). The original is always kept and corners can be set by hand. (No fixture file has camera make/model EXIF, so a "no camera info" rule would have skipped every import; John also declined a shape-based rule.)
- Model files go in `assets/models/` in Task 12. Whether the model file is git-tracked is decided in Task 12 (the model is public, Apache-2.0).

DocAligner technical contract (from 1C round 3; Task 12 must follow it exactly):
- Tensors: input `img` float32 `[-1, 3, 256, 256]`, output `heatmap` float32 `[-1, 4, 128, 128]`. No "document present" output. Channel order 0..3 = TL, TR, BR, BL (identity mapping to `corners.json`). The order was not taken on trust from the README: it was confirmed against the hand-marked corners on every fixture where 4 corners were found (16 fixtures: f01-f04, f07-f16, f20, f21; plus both ID screenshots), where the identity mapping gives errors of 0.24 to 4.16% of the diagonal.
- Pre-processing: image in **BGR**, resize to 256x256 with `INTER_LINEAR` (aspect not kept), HWC to CHW, float32 / 255. Decode in the stored frame.
- Post-processing: per channel, bilinear resize of the 128x128 heatmap to the full photo size, set values under 0.3 to 0, `uint8(x * 255)`, Otsu threshold, external contours (at least 3 vertices), centroid (`m10/(m00+1e-5)`) of the single largest-area contour. A channel with a tied largest area gives no corner.
- Our rules: fewer than 4 corners gives full frame. Confidence = the weakest channel's heatmap peak. Below threshold **0.70** (John's choice, see below) gives full frame. Fallbacks are full frame and set `needsCornerCheck` (the "Check corners" badge).
- Cost: session creation 436 ms, first inference 262 ms plus 112 ms post. Peak process memory (VmHWM) 671,348 kB, about 320 MB above the level before the model was loaded.

New acceptance for Task 12 (replaces the plan's "9 of 10 within 3%"): on the 21 fixtures, **at least 17 within 3% of the image diagonal with no result cutting more than 3% inside the paper**, at global threshold 0.70 (no cuts relies on that threshold rejecting f07-type receipts); fallbacks are full frame with `needsCornerCheck`.

### 5. ML Kit text recognition (bundled Latin)

| Check | Result |
|---|---|
| Recognizes printed text offline (f06) | **PASS**: found "FUNG'S GARMENT", "SERVICE RECEIPT" and "20409" (inside a noisy line); handwriting is read poorly, as expected |
| In-memory NV21 (`InputImage.fromBytes`) | works, 452 ms (single run), no cache file |
| In-memory RGBA (`InputImage.fromBitmap`) | works, 353 ms (single run) |
| File path | works, 216 ms (single run) (not needed) |
| Image files in app cache before/after | 0 / 0, so **no D1 for OCR** |
| Release manifest | no INTERNET, no ACCESS_NETWORK_STATE (see Substitutions) |
| Model in the APK | yes, 35 entries under `assets/mlkit-google-ocr-models/`, 1,486,803 bytes, plus `libmlkit_google_ocr_pipeline.so` (11.1 MB arm64) |
| Without Google Play services | **Not tested** (this phone has GMS) |

Note: the three OCR timings above are single runs, kept as printed in 1A.md (the raw file gives one number per path, not three). The native SDK is under Google's ML Kit terms, not open source.

### 6. pdfrx 3.1.0

| Check | Result |
|---|---|
| `PdfDocument.openData(bytes)` from memory | 60 ms, 2 pages; needs `pdfrxFlutterInitialize()` first |
| Render page 1 | 1191x1684 px (2x), 8,022,576 bytes BGRA, 24 ms, not blank |
| `page.loadText()` | returns the text layer, contains "20409" |
| Files added to cache/support/documents dirs | **0** |
| Result | **PASS** (no temp file) |

### 7. camera 0.12.2

Evidence: `spike/results/1B.md` (run 2026-11-20 19:31).


| Check | Result |
|---|---|
| Full resolution capture | **3000x4000 (12 MP)**, the phone's standard maximum output via CameraX. The 108 MP mode is not exposed; John accepted this. |
| Photo in the gallery | No: MediaStore count 785 before and after |
| Temp file | Written to the private cache, deleted afterwards |
| Result | **PASS** |

The plugin adds `RECORD_AUDIO`, `READ_EXTERNAL_STORAGE` and `WRITE_EXTERNAL_STORAGE`; remove them in Task 16.

### 8. pdf 3.13.1: JPEG embedded unchanged

| Check | Result |
|---|---|
| `PdfImage.jpeg(doc, image: bytes)` | `/Filter/DCTDecode`, `/Length 301360`; extracted stream SHA-256 `711e989c...f440` equals the source (301,360 bytes, progressive 2048x1906) |
| `pw.MemoryImage(bytes)` in `pw.Image` | identical stream, same hash |
| Result | **PASS** |

Note: `PdfImage.jpeg` reads the JPEG's EXIF orientation and applies it through a transform (f06 has orientation 1).

### HEIC

| Check | Result |
|---|---|
| Android `ImageDecoder.decodeBitmap` on a HEIC made on the phone | ok (640x480) |
| `BitmapFactory.decodeFile` | ok |
| `opencv_dart.imdecode` on HEIC | **returns an empty Mat** (cannot decode) |
| HeifWriter (androidx.heifwriter 1.1.0) | created a 7224-byte HEIC (hardware encoder present); needs minSdk 28 (spike used `tools:overrideLibrary`; not needed by the app) |

Decision (John): decode HEIC through Android `ImageDecoder` (API 28+) before cleanup.

### Host-test viability (Windows laptop, `flutter test`)

> **Update (2026-11-21, R4 amended):** The table below records the initial Task 1 spike before Visual Studio C++ tools were installed. After installing Visual Studio C++ Build Tools, `opencv_dart` and `pdfrx` both build and pass in `flutter test` on the Windows laptop; only `flutter_onnxruntime`, ML Kit OCR, camera, and Keystore biometrics remain device-only.

| Package | Initial Task 1 result | Current (with VS C++ tools) |
|---|---|---|
| cryptography (AES-GCM + Argon2id 1024 KiB) | **PASS** (pure Dart) | **PASS** |
| opencv_dart | FAIL (needed VS C++ tools) | **PASS** |
| pdfrx | FAIL (pdfium hook needed C compiler) | **PASS** |
| tflite_flutter | FAIL (`libtensorflowlite_c-win.dll` not found) | Unused (dropped) |
| flutter_onnxruntime | Device-only | Device-only |

## Release manifest and size (committed spike, release, debug-signed)

- Permissions in the merged release manifest: CAMERA, USE_FINGERPRINT, USE_BIOMETRIC, RECORD_AUDIO, WRITE_EXTERNAL_STORAGE, READ_EXTERNAL_STORAGE. **No INTERNET, no ACCESS_NETWORK_STATE.**
- Our `tools:node="remove"` removed (merger report: REJECTED) the INTERNET/ACCESS_NETWORK_STATE that `com.google.android.datatransport:transport-backend-cct:2.3.3` tried to add (both), and the ACCESS_NETWORK_STATE that `androidx.media3:media3-common:1.9.0` and `transport-runtime:2.2.6` tried to add. opencv_dart added none.
- Fat APK (3 ABIs): 127,707,769 bytes. opencv_dart `libdartcv.so` arm64 9,460,736 B (armeabi-v7a 6,427,608, x86_64 13,796,072). Other arm64 libs: libflutter 11.3 MB, ML Kit OCR 11.1 MB (+1.5 MB model), pdfium 6.6 MB, libapp 4.6 MB. ONNX Runtime adds about 28.7 MB per ABI on top (measured in a debug APK). The DocAligner model (83 MB) is an asset on top of that.
- Release build needs R8 rules: `-dontwarn` for the optional ML Kit non-Latin classes (`spike/android/app/proguard-rules.pro`, from `missing_rules.txt`) and `-keep class ai.onnxruntime.** { *; }`. (The ONNX keep rule was added but no release build with it was made.)

## Substitutions and changes to the plan

| # | Plan text | Change | Tasks affected |
|---|---|---|---|
| 1 | Edge model is a TFLite model run through `tflite_flutter` (M-LSD/other), under 10 MB, 9 of 10 within 3% | **DocAligner** (ONNX, 83 MB) via **flutter_onnxruntime 1.9.0**. `tflite_flutter` is not used. New Task 12 acceptance as in item 4 (17 of 21 within 3%, no cut over 3%, fallback full frame plus "Check corners"). No screenshot rule. | 12 |
| 2 | AES-256-GCM on whole blobs | Store every blob as **1 MiB pieces**, each AES-256-GCM, AAD = blob id + piece index + last-piece flag. One 20 MB buffer took 6.6 s (fail), 0.42 s as pieces. `Aead` interface unchanged. Argon2id stays at `KdfParams.standard`. | 3, 4, 20 |
| 3 | HEIC import | opencv cannot decode HEIC. Decode via Android `ImageDecoder` (method channel, API 28+) before cleanup. | 11, 14, 15 |
| 4 | Camera plugin permissions | Remove `RECORD_AUDIO`, `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE` with `tools:node="remove"`. The camera temp file must be deleted in `try/finally` (D1). Captures are 12 MP (3000x4000), accepted. | 16 |
| 5 | Biometric unlock | Optional. Show only when it really works (`canAuthenticate()` can report success with 0 fingerprints; key creation then throws). A read returning null without a prompt means "fingerprints changed". Father's phone has no screen lock, so password plus printed recovery key. | 9 |
| 6 | Build targets | **arm64 only** (`--target-platform android-arm64` / split-per-abi). Both phones are HONOR X9c. | 22, all builds |
| 7 | Tests for native packages | Device-only integration tests (ruling R4). Host tests only for pure Dart and `cryptography`. | all builds |
| 8 | pdfrx in the app | Adding pdfrx (or opencv_dart) breaks plain `flutter test` on this laptop. **Decision deferred to Task 13, ask John.** | 13, 14, 18 |
| 9 | dartcv keep-list | Trap: any profile/release build rewrites `.dart_tool/hooks_runner/shared/dartcv4/dartcv_keep.txt` from the symbols that build uses, and later debug builds link a 757 KB `libdartcv.so` that fails with `Failed to lookup symbol 'std_VecUChar_new'`. Fix: move the keep-list out of `.dart_tool`, delete the hook's cached `output.json` and build stamps, change a Dart file so Gradle reruns the hook. Check `libdartcv.so` arm64 is about 9.46 MB. | 11, 12, 22 |
| 10 | Remove INTERNET | ML Kit pulls in `datatransport` (INTERNET and ACCESS_NETWORK_STATE). `tools:node="remove"` removes them from the merged manifest. The datatransport library **must stay**: excluding it crashes ML Kit (`NoClassDefFoundError: CCTDestination`). It cannot send anything with no INTERNET. John asked to try the exclusion; recorded as failed. The release test must keep checking the merged manifest. | 0, 22 |
| 11 | Camera resolution | 12 MP, not 108 MP | 16 |
| 12 | Image decode orientation | opencv default decode applies EXIF; stored-frame corners need `IMREAD_IGNORE_ORIENTATION` | 11, 12 |
| 13 | OCR input | In-memory NV21 or RGBA works; no cache file, no D1 for OCR. R8 `-dontwarn` rules needed for release. | 13, 22 |
| 14 | Build setup for biometric_storage | JDK 17 toolchain resolver, `compileSdk = 36` on library subprojects, `FlutterFragmentActivity`, AppCompat NoActionBar styles | 9, all builds |
| 15 | Cleanup brightness/contrast stretch uses luminance percentiles (ruling 6) | The stretch ends come from the darkest and brightest colour channel of each pixel instead of luminance, because luminance made the red channel clip on pink paper (hue shifted 13.8 degrees). The map is skipped when the page's luminance spread is under 16 (a flat coloured page is not contrast), and its slope is capped at 2x so a tinted page with faint marks is not turned hot pink. Still one map, identical on all three channels. John's choice, 2026-11-22. | 11 |
| 16 | No auto-lock while the file picker or camera is open | No auto-lock while the file picker or camera is open (John, 2026-11-23); the timer restarts on return. `AppLockController.duringExternalActivity`: while it runs, the idle check and a resume never lock; `detached` still locks; a plain background pause of 120 s still locks. Task 16 (camera) reuses it. | 15, 16 |
| 17 | Check corners has a before/after toggle for the gentle adjustment (plan Task 16) | Check corners has no before/after toggle (John, 2026-11-23); the cleaned copy is shown in the Document view. The capture flow does not run the cleanup engine: it saves the photo as the original with the corners the person set, and the processing queue makes the cleaned copy afterwards (and, for pages that already have stored corners, does not run the edge detector). | 16, 18 |
| 18 | camera 0.12.2 with camera_android_camerax 0.7.6+1 | The lockfile resolves camera_android_camerax 0.7.6+2 (only change: no repeated flash-mode call on takePicture). The plugin writes its temporary photo straight into the app cache folder as `<cache>/CAP<n>.jpg` (ImageCaptureProxyApi.takePicture); the app reads and deletes it in a try/finally, and the unlock-time cache sweep (every .jpg in the cache folder) removes a leftover. Debug builds print the number of `CAP*.jpg` files before and after each shot. This plugin version no longer adds READ_EXTERNAL_STORAGE (the merge warns the remove rule matches nothing); RECORD_AUDIO and the storage permissions stay removed with `tools:node=remove`. | 16 |
| 19 | The photo is shown as the image codec decodes it (EXIF applied) | The Check corners photo and thumbnails are an upright JPEG made in memory with OpenCV (which applies the EXIF orientation), 1400 px long edge, no orientation tag, so what is shown never depends on how Flutter's codec treats EXIF. Corners are edited in the upright frame and saved in the stored frame (orientations 1 to 8, `lib/ai/exif_orientation.dart`). The original bytes are never changed. The phone check must confirm the HONOR camera's orientation tag. | 16 |
| 20 | Retake replaces the current page (ruling 11) | Retake discards the current photo at once and opens the camera for the same page position; cancelling that camera returns to the remaining pages (or leaves, if none). No flash button (plugin default). Cancel on Check corners always asks first. | 16 |
| 21 | Library filters: one source at a time (plan Task 17 `setSource`) | Library: several sources can be ticked at once (John, 2026-11-23). `LibraryQuery.sources` is a `Set<String>` (empty = no source filter): a document matches when its source is ANY ticked source, AND the chosen year/month, AND the search words. The controller has `toggleSource` and `clearSources`. Filter counts follow the other filters (`LibraryIndex.yearCountsFor`, `monthCountsFor`, `sourceCountsFor`). | 17 |
| 22 | Tagalog counts use no ICU plural (`docCount`, `showNDocs`) | Tagalog nouns do not change with the number, and Flutter's `=1{...}` plural branch is generated as the CLDR category `one`, which in Tagalog (`tl`/`fil`) also covers 2, 3, 5, 11, 12 ... so "5 dokumento" would show as "1 dokumento". The two library strings are plain `{count} dokumento` in `app_tl.arb`. The same pattern exists in older Tagalog strings (`importDoneCount`, `discardPhotosTitle`, `importSkippedTooBig`): reported to the controller, not changed in Task 17. | 17 |
| 23 | Date suggester reads English month names only (Task 13 ruling 7i) | Date suggester reads Tagalog month names, full and short (John, 2026-11-23): Enero, Pebrero, Marso, Abril, Mayo, Hunyo, Hulyo, Agosto, Setyembre, Oktubre, Nobyembre, Disyembre and ene, peb, abr, hun, hul, ago, set, okt, nob, dis (mar and may as in English). Both orders, any case, never ambiguous, same word-boundary rule. Added in Task 18a. "set" and "dis" are read only when followed by a 4-digit year, so "1 SET 20.00" is not a date (John, 2026-11-24), Task 18c. | 18a |
| 24 | Library header (handoff 6.4.1): title, Settings and an outlined Lock on one row; Filters under the search box | Library header: the title alone on top, then Settings at the left edge and Lock at the right edge, Lock borderless like Settings; the Filters button sits on the search box's row and moves under it only at very large text (about 1.6x); the search hint is shortened to "Search words" / "Maghanap ng salita" so it fits beside Filters; active filter chips scroll in one horizontal row; tighter Add bar padding (8/10 vertical) (John, 2026-11-24). | 18d-1 |
| 25 | Document view page box 270 dp tall; the app is named "Document Keeper" until Task 21 | The page box is 360 dp tall (John, 2026-11-24). The app is named Siloed (home-screen name and every user-facing name), pulled forward from Task 21 (John). | 18d-1 |
| 26 | Pages cannot be rotated | Pages can be rotated a quarter turn clockwise in the document view and on Check corners: a per-page `quarterTurns` (0..3) applied to the cleaned copy after the EXIF orientation, re-made from the original; corners stay in the stored frame; the original bytes never change and the Original photo view is only displayed turned; PDFs are not rotated. On Capture Review, Rotate and Use whole photo share the row above the pages row and Tagalog `addPage` is shortened to "Magdagdag" so nothing overlaps at 1.3x (John, 2026-11-24). | 18d-2 |
| 27 | Document view has an Edit button on each detail row (handoff 6.7.2.4); adding goes straight to the done screen or document view | A details form (From, Date on document, Total, Kind, all optional, Skip for now) follows each import or camera save, shared by every document of the batch, with the read date offered only for a one-document batch; the document view shows read-only details and one Edit details button instead of an Edit button per row (John, 2026-11-24). | 18d-3 |
| 28 | Library document cards show thumbnail, source, date and total only (handoff 6.4.6) | Library document cards for photo documents and PDFs show their page count (`1 page` / `N pages`; Tagalog `{count} pahina`) as a caption line under the date/total (`KeeperDocument.pdfPageCount` recorded when the processing queue reads a PDF); other non-photo/non-PDF files omit it (John, 2026-11-25). | 18d-3, 19 |
| 29 | Export / Print / Share a copy (Task 19) | Pinned `printing 5.15.1` and `share_plus 12.0.2` alongside `pdf 3.13.1`. Document view has a compact fixed bottom bar (`Print` + `Share a copy`, 48 dp tall, 15 sp text, 8/10 vertical padding; `Print` hidden for non-image/non-PDF files) and `RecoveryKeyScreen` has `Print key` (one-page in-memory PDF). When printing rotated original photos, the PDF page transform applies EXIF + `quarterTurns` with zero pixel changes to the stored JPEG bytes (John, 2026-11-25). Share temp files live under `<cache>/share_export/` and `share_plus` also copies into `<cache>/share_plus/` on Android; both folders are cleared in `try/finally` and swept on unlock (D1). | 19 |
| 30 | Encrypted backup save via `file_picker.saveFile` (plan Task 20) | `file_picker 10.3.10`'s `saveFile` on Android requires passing the entire `Uint8List` in memory over the platform channel, which violates the 200 MB streaming / <50 MB memory bound. Added a streaming `ACTION_CREATE_DOCUMENT` method channel (`dockeeper/backup`, `saveFileFromPath`) in `MainActivity.kt` that copies the encrypted `.siloed` file in 64 KiB chunks to the chosen destination (phone storage or USB drive). Short-lived `.siloed` ciphertext files live under `<cache>/backup_export/`, deleted in `try/finally` and swept on unlock (zero plaintext). | 20 |
| 31 | Auto-lock default 90 s (plan) / 30 s, 1 m, 5 m (handoff); direct Lock tap | Default auto-lock is **3 minutes** (180 s), with picker choices **30 seconds, 1 minute, 3 minutes, 5 minutes**; locking due to inactivity shows an explanatory notice on the Unlock screen; tapping **Lock** / **I-lock** asks for confirmation first to prevent accidental locking; Settings includes a **Kinds of documents** row to add, rename, and delete unused categories (John, 2026-11-26). | 21 |
| 32 | Follow phone locale and system text scale on fresh start (Tasks 2, 8a) | On release, Siloed always starts in **English (`en`)** at **1.0×** text size (`Normal`), with an in-app **Text size** switch in Settings (**Normal** 1.0× / **Large** 1.3×) persisted in `prefs.json` so Unlock and all screens reflect the choice immediately and across restarts (John, 2026-11-26). | 22 |

Not needed by the app: `tflite_flutter` (and the Gradle JVM-target workaround it needed), `androidx.heifwriter`.

## Known deviation D1 (short-lived decrypted cache files)

Rule: decrypted data is never written to disk, except private, short-lived cache files for plugins that need a path, deleted right after use (in `try/finally`), plus explicit exports.

| Plugin | Writes a cache file? |
|---|---|
| camera | **Yes** (measured on HONOR X9c in Task 16: temp JPEG `<cache>/CAP<n>.jpg` in private cache root; deleted in `try/finally` right after reading — 4 shots all 0 before / 0 after — and swept on unlock) |
| file picker | **Yes** (measured on HONOR X9c in Task 15: one copy per picked file in `<cache>/file_picker/<n>/`; deleted in `try/finally` right after reading, then `FilePicker.clearTemporaryFiles` — 1 before / 0 after — and swept on unlock) |
| share | **Yes** (measured on Android emulator in Task 19: `PluginSharePort` writes into `<cache>/share_export/<run>/` and `share_plus 12.0.2` copies into `<cache>/share_plus/`; both folders are deleted in `try/finally` right after share returns or fails — 1 before / 0 after — and swept on unlock) |
| backup export | **Ciphertext only** (measured on Android emulator in Task 20: `<cache>/backup_export/` holds a temporary `.siloed` encrypted backup while saving/sharing, zero plaintext, deleted in `try/finally` — 0 after — and swept on unlock) |
| ML Kit OCR | **No** (in-memory NV21/RGBA, measured 0/0 on HONOR X9c in Task 13) |
| pdfrx | **No** (0 files, opened from memory bytes) |
| pdf / printing | **No** (built in memory and passed directly to `Printing.layoutPdf`) |

## Open questions (status at Task 22)

1. **pdfrx vs laptop host tests (Task 13):** Resolved (2026-11-21) — Visual Studio C++ Build Tools installed; `opencv_dart` and `pdfrx` both pass in host `flutter test`.
2. **Auto-lock length (Task 21):** Resolved (2026-11-26) — default 3 minutes (180 s), picker options 30 s / 1 min / 3 min / 5 min, inactivity notice on Unlock screen, and Lock confirmation dialog.
3. **ML Kit on a phone without Google Play services:** Not tested (target HONOR X9c has GMS; low risk).
4. **Tagalog strings:** Reviewed in Task 22 with John; all ICU `plural` branches removed from `app_tl.arb` and guarded by `test/l10n/arb_parity_test.dart`.
