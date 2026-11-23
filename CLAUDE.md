# Document Keeper (dockeeper): instructions for Claude Code

## What this is
An offline, encrypted document keeper for Android, built in Flutter. It is for John's dad (30-60 age range, Android phone). John Kenneth Moscosa is the developer and decides everything that is not already decided in the spec. **Hard deadline: it must work on his dad's phone before November 30, 2026** (John's Claude subscription ends then). Acceptance test on the dad's phone is planned for Nov 29.

## Read these first
- Design (approved by John): `docs/superpowers/specs/2026-11-20-document-keeper-design.md`
- Plan (23 tasks, Tasks 0 to 22): `docs/superpowers/plans/2026-11-20-document-keeper-phase1-android.md`
- Execution method chosen by John: **subagent-driven development** (use the `superpowers:subagent-driven-development` skill). Follow the plan task by task, in order. The plan's Global Constraints and Review Focus apply to every task.

## Rules that must never be broken
1. **Original is sacred.** Originals are stored byte-for-byte and never modified. The cleaned copy may only use crop, perspective correction, rotation and one global brightness/contrast change. No AI or generative operation on pixels, no regional retouching, no black-and-white binarization.
2. **Fully offline.** The release manifest must not contain `android.permission.INTERNET`. No telemetry, analytics or crash reporting. Models ship inside the APK.
3. **Everything at rest is encrypted** (AES-256-GCM). Decrypted data is never written to disk, except the known deviation D1 in the plan (short-lived private cache files for camera, picker, share and OCR plugins, deleted right after use) and explicit exports.
4. **Auto-read values never save on their own.** John confirms or edits every suggestion.
5. **No guessing.** If a requirement is unclear or a result is surprising, stop and ask John in plain language. Do not substitute silently.
6. **Edge detection model gate (Task 1):** use free, pretrained, permissively licensed models only (Apache-2.0, MIT or BSD). Candidates, in order: M-LSD tiny (LiteRT), U2-Net small (u2netp), DocAligner by DocsaidLab (needs conversion). If no model passes the Task 1 test, **stop and tell John the same day**. Do not switch to a classical Hough/contour detector without his agreement.
   - Outcome (2026-11-20): all three missed the 19/21 bar. **John chose DocAligner** (fastvit_sa24 ONNX via `flutter_onnxruntime`, global threshold 0.70), accepting 17/21 with zero crops cutting into the paper, and no screenshot rule. Details are in `docs/spike-results.md`.
7. Tagalog strings are drafts. John reviews them before release.

## Current state (2026-11-23, paused): Tasks 0 to 11 done; Tasks 12 to 14 built and reviewed, phone tests pending; Task 15 built, review found 1 fix
- **Checkpoint:** read the ledger's **last** "RESUME HERE" section (2026-11-23, after the Task 15 review) and every line after it. Next: Task 15 fix round 1 (findings in `task-15-fix1-findings.md`: stop a running import when the app locks; pass `compressionQuality: 0` to file_picker), then Task 16.
- **John decided (2026-11-23):** no auto-lock while the file picker or camera is open (the timer restarts on return; closing the app still locks). Phone is available by Task 16: one phone session after Task 16 covers every pending phone test. Before each task, say whether it depends on a pending phone test.
- **Task 15 (import):** `bd33e74`. file_picker pinned at 10.3.10 (11.x needs a Gradle Kotlin setting change).
- **PENDING PHONE TESTS (John has no phone on 2026-11-23; remind him after EVERY task until they pass):** Task 12 edge-detector device test (`tool/push_fixtures.sh`, then `integration_test/edge_detector_device_test.dart`), Task 13 OCR device test (`integration_test/ocr_service_device_test.dart`), Task 14 HEIC device test (needs a HEIC photo from John's camera at `files/fixtures/sample.heic`). Tasks 12-14 count as complete only after these pass. Batch them in one phone session.
- **Task 12 (edge detector):** `2ed1f16` + fix `6a135ed`. Detector never throws except for an undecodable image; any model failure gives full frame + "Check corners". **Task 13 (OCR + date suggestion):** `06929cb`. pdfrx is host-testable (probe passed). **Task 14 (processing queue):** `8b6f7d6` + fix `653e19c`. `DocumentRepository.update` serialises edits; HEIC decoded in memory via Android `ImageDecoder` (`dockeeper/heic`).
- **Task 11 (cleanup engine) done:** `d2c990e` + fix `07fc5e9`. John decided (2026-11-22): the global brightness/contrast stretch is capped at 2x and skipped when the page's luminance spread is under 16 (pink pages stay pink). Still one map, identical on R, G, B. Recorded in `docs/spike-results.md` row 15.
- **Task 10 (screen guard) done:** `ba97aa4`. FLAG_SECURE set natively in `onCreate`, re-applied from Dart on start and every resume (`dockeeper/window` channel). Phone check passed: screenshot blocked, recents card blank, a `--dart-define=ALLOW_SCREENSHOTS=true` demo build allows screenshots.
- **Task 9 (fingerprint unlock) done:** `a171f77`, `ea7aba3`, fix round `ae36c9c` (a fingerprint success resets the wrong-password counter; the row shows only with a secure screen lock AND a strong fingerprint, via a native `com.mscskenn.dockeeper/device` check). Phone session passed on 2026-11-21; results are in `docs/spike-results.md` section 2 (`79ff469`).
- **Laptop:** John installed Visual Studio Community 2026 with the C++ workload (2026-11-21). opencv_dart now builds for host `flutter test` (probe passed, first compile about 6.5 min), so opencv code is host-tested; ruling R4 is amended for opencv. pdfrx still needs its own probe at Task 13.
- **Lesson:** `flutter test integration_test/... -d <phone>` overwrites `build/app/outputs/flutter-apk/app-debug.apk` with the test build. Rebuild before installing the app.
- **John decided (2026-11-21):** the app is named **"Siloed"** everywhere: the home-screen name (`android:label`) and every user-facing "Document Keeper", in English and Tagalog. The applicationId stays `com.mscskenn.dockeeper`. A "DEMO" marker shows **only** in the `ALLOW_SCREENSHOTS=true` demo build, never in the main app. Both are carried to Task 21/22 (see the ledger).
- **Task 8 phone check PASSED (2026-11-21)** on John's phone: language switch, edge tap opens the keyboard, setup, recovery-key gate, lock, wrong and right password. Task 3 phone timing is done too (Argon2id 1,095 ms, AES 518 ms).
- **Task 9 rulings** (ledger and `task-9-decisions.md`): turning fingerprint unlock on asks for the master password; the on/off flag lives in plain `prefs.json`; if fingerprints change, it turns itself off and shows a note; the switch sits on the temporary Documents screen until Task 21's Settings screen.
- **Tasks 5 to 8 done (2026-11-21):** domain model + save validation (`7b37ab1`, `d52f023`), library index (`248470c`), auto-lock and throttling (`5cf929c`). Task 8 was split: 8a theme/fonts/shared widgets (`6173f00..93fc1cc`), 8b SessionController + plain `prefs.json` (language, throttle counters only) (`42bbb64..00c20d3`), 8c setup/unlock/recovery screens + routing (`a55b5cd..ad16dcd`).
- **UI design:** `docs/UI-HANDOFF.md` + `docs/design-reference/` (John's files, untracked) decide the look and wording of every screen; behaviour conflicts go to John. John decided on 2026-11-21: password minimum stays 8; the recovery key needs the checkbox AND typing back its last 6 characters; fonts switched to Source Serif 4 / Atkinson Hyperlegible / JetBrains Mono (bundled); no in-app text-size setting (the app follows the phone's).
- **Tasks 2 to 4 done:** warm paper theme + en/tl localization (`a511348`; UI code must use `appLocalizationsDelegates` from `lib/l10n/app_delegates.dart` and `package:material_ui`), crypto core (`6d6ad00`), encrypted chunked blob/record storage (`7af5fb7..87566ae`).
- **Phone steps:** John wants a heads-up before every phone step (phone connected, unlocked, airplane mode on, Wi-Fi off), with numbered steps and a reply template. The phone has the normal debug build of `ba97aa4`. Task 12's device test will need the phone.
- Git: work is on branch `phase1-android` (John chose this; `main` holds only the scaffold commit). Local only, no remote, never push.
- **Task 0 done:** offline release manifest (INTERNET and ACCESS_NETWORK_STATE removed, backup off, `minSdk 24`), `test/release/manifest_test.dart` (tag `release`), `dart_test.yaml` (tags `release`, `device`).
- **Task 1 done:** `docs/spike-results.md` is the binding outcome (chosen packages, versions, measured numbers, and every place a later task differs from the plan text). **Read it before any task from 3 on.** Raw evidence: `spike/results/1A.md`, `1B.md`, `1C.md`. `spike/` is a throwaway test app (`com.mscskenn.dockeeper.spike`), never shipped.
- **How to resume:** use `superpowers:subagent-driven-development`. Its progress ledger is `.superpowers/sdd/2026-11-20-document-keeper-phase1-android/progress.md` (git-ignored). It records every ruling, every decision John made, deferred minor findings, and "CARRY TO TASK n" notes that must go into those tasks' dispatches. Read the ledger first, then continue from its last "RESUME HERE" section.

## Machine and device facts
- Windows 11 laptop, 8 GB RAM. Use the real phone, not an emulator.
- Flutter 3.50.1 stable at `C:\src\flutter`. Android SDK at `C:\Users\Kenn\AppData\Local\Android\Sdk`, SDK platform 36.
- Android Studio may not be installed; the SDK came from the newer Android CLI. `sdkmanager` is deprecated and its NDK install failed, so **NDK r28c (28.2.13676358) was installed by hand** into `...\Android\sdk\ndk\28.2.13676358`. If Gradle asks for another NDK version and cannot install it, do the same: download the matching NDK zip, rename the folder to the full version number, and check that `source.properties` has the matching `Pkg.Revision`.
- `flutter doctor`: Flutter, Android toolchain and Windows version pass. The Chrome and Visual Studio cross marks are expected and fine (this project is Android only).
- Test phone: HONOR X9c (BRP-NX1), Android 16 (API 36), arm64, device ID `AB3S6R5425000511`. Google Play services are present (checked in Task 1). ML Kit uses the model bundled in the APK.
- CMake: the SDK's `cmake/3.22.1` (with Ninja) is used by opencv_dart; `sdkmanager` cannot install packages on this machine ("Failed to connect to remote repository"). JAVA_HOME = `C:\Program Files\Android\Android Studio\jbr`. OpenCV compiles from source (~20 min per build mode, heavy on 8 GB RAM): run one build at a time.
- Windows Developer Mode was requested but not confirmed. If a plugin build fails with a symlink error, turn it on (`start ms-settings:developers`).
- Dad's phone is the same model as the test phone: HONOR X9c (BRP-NX1), Android 16, about 12 GB RAM, arm64 (confirmed by John 2026-11-20), so the app is built for arm64 only. He uses no screen lock (so no fingerprint unlock on his phone). Install on it only for final acceptance.

## Test photos and privacy
- The 21 sample photos are in `private/fixtures/` (f01–f21) and the two National ID screenshots in `private/ids/`. Both folders are git-ignored; the originals are in `C:\Users\Kenn\Pictures\extras`. Their hand-marked corners (coordinates only, approved by John) are committed in `test/fixtures/corners.json`.
- **Never commit the National ID screenshots or any personal documents.** John decided that **all** real photos stay out of git (only coordinates and summary numbers are committed); this overrides the plan's `test/fixtures/` images. Copies of the 21 photos (not the IDs) are inside the spike app's private storage on John's phone (John chose to leave them; uninstall the spike app before handover, Task 22).
- Known hard cases from the samples: busy fabric and wood-floor backgrounds, stacked page edges, upside-down pages that need a rotate button, screenshots that have no background to crop, and phone shadows.

## Working with John
- John is a 4th-year CS student and wants plain, direct explanations. He asked for no mistakes and no guessing.
- Report each finished task in a few lines. At the end, report deviation D1 and any package substitutions from Task 1.
- Backups matter: if the app signing key is lost, the dad's installed app cannot be updated without losing data. Keep the release keystore safe and tell John where it is (Task 22).
