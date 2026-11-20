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
7. Tagalog strings are drafts. John reviews them before release.

## Current state (2026-11-20, about 15:00)
- Project created with `flutter create --org com.mscskenn --project-name dockeeper --platforms android .` in this folder (Task 0, Step 2 partly done).
- The default Flutter demo app builds and runs on John's phone (`flutter run -d AB3S6R5425000511`).
- **Still to do from Task 0:** `git init` and first commit, the manifest test, offline manifest edits (remove INTERNET and ACCESS_NETWORK_STATE with `tools:node="remove"`, `allowBackup="false"`, data extraction rules, `minSdk 24`), release build check. `android/app/build.gradle.kts` currently has `minSdk = flutter.minSdkVersion`, which must become `24`.
- Docs (spec and plan) are already copied into `docs/superpowers/`.

## Machine and device facts
- Windows 11 laptop, 8 GB RAM. Use the real phone, not an emulator.
- Flutter 3.50.1 stable at `C:\src\flutter`. Android SDK at `C:\Users\Kenn\AppData\Local\Android\Sdk`, SDK platform 36.
- Android Studio may not be installed; the SDK came from the newer Android CLI. `sdkmanager` is deprecated and its NDK install failed, so **NDK r28c (28.2.13676358) was installed by hand** into `...\Android\sdk\ndk\28.2.13676358`. If Gradle asks for another NDK version and cannot install it, do the same: download the matching NDK zip, rename the folder to the full version number, and check that `source.properties` has the matching `Pkg.Revision`.
- `flutter doctor`: Flutter, Android toolchain and Windows version pass. The Chrome and Visual Studio cross marks are expected and fine (this project is Android only).
- Test phone: BRP NX1, Android 16 (API 36), arm64, device ID `AB3S6R5425000511`. Its system logs show Huawei/Honor-style tags (`Hw...`), so it may not have Google Play services. Check that ML Kit bundled OCR and the Keystore biometric work without them (Task 1).
- Windows Developer Mode was requested but not confirmed. If a plugin build fails with a symlink error, turn it on (`start ms-settings:developers`).
- Dad's phone is the same model as the test phone: HONOR X9c (BRP-NX1), Android 16, about 12 GB RAM, arm64 (confirmed by John 2026-11-20), so the app is built for arm64 only. He uses no screen lock (so no fingerprint unlock on his phone). Install on it only for final acceptance.

## Test photos and privacy
- John has about 14 extra sample photos (electric bills, thesis pages, two National ID screenshots) plus 3 Fung's Garment receipts. They are on his computer, not in this repo yet. Ask John for the folder.
- **Never commit the National ID screenshots or any personal documents.** Keep the repo private and keep real ID images out of git (put them in a git-ignored folder). The plan allows `test/fixtures/` for other samples, but only if the repo stays private.
- Known hard cases from the samples: busy fabric and wood-floor backgrounds, stacked page edges, upside-down pages that need a rotate button, screenshots that have no background to crop, and phone shadows.

## Working with John
- John is a 4th-year CS student and wants plain, direct explanations. He asked for no mistakes and no guessing.
- Report each finished task in a few lines. At the end, report deviation D1 and any package substitutions from Task 1.
- Backups matter: if the app signing key is lost, the dad's installed app cannot be updated without losing data. Keep the release keystore safe and tell John where it is (Task 22).
