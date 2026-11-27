<p align="center">
  <img src="docs/brand/siloed-icon-1024.png" alt="Siloed icon — Philippine Pangolin guarding a locked document" width="120" />
</p>

<h1 align="center">Siloed</h1>

<p align="center">
  <strong>Keep important paper private, clear, and offline.</strong><br />
  An encrypted, zero-network Android document vault built with Flutter, on-device computer vision, and a warm-paper interface — accompanied by an interactive Three.js &amp; Remotion landing page.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.50+-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Android-7.0%2B%20(arm64)-2F6B4F?style=flat-square&logo=android&logoColor=white" alt="Android 7.0+ arm64" />
  <img src="https://img.shields.io/badge/Network-100%25%20Offline-1D4A35?style=flat-square" alt="100% Offline" />
  <img src="https://img.shields.io/badge/Encryption-AES--256--GCM-33281C?style=flat-square" alt="AES-256-GCM" />
  <img src="https://img.shields.io/badge/Languages-English%20%7C%20Tagalog-7A4510?style=flat-square" alt="English and Tagalog" />
  <img src="https://img.shields.io/badge/Landing-Three.js%20%2B%20Remotion-2F6B4F?style=flat-square" alt="Three.js and Remotion" />
</p>

---

## Table of Contents

- [About Siloed](#about-siloed)
- [Key Features](#key-features)
- [Security & Engineering Decisions](#security--engineering-decisions)
- [Interactive Landing Page](#interactive-landing-page)
- [Project Structure](#project-structure)
- [Getting Started](#getting-started)
- [Roadmap](#roadmap)
- [Third-Party Components & Fonts](#third-party-components--fonts)
- [Author](#author)

---

## About Siloed

**Siloed** (`com.mscskenn.dockeeper`) is a private Android document keeper built for everyday paper documents — utility bills, payment receipts, warranties, medical records, and IDs. Instead of uploading personal paperwork to cloud storage or cluttering a public photo gallery, Siloed captures, straightens, indexes, and encrypts every page locally on the device.

Every AI model, OCR engine, and font ships bundled inside the installer so the app works completely offline from the first launch.

---

## Key Features

- **100% Offline by Manifest:** No accounts, no cloud sync, no analytics, and no telemetry. The Android release manifest explicitly strips `INTERNET`, `ACCESS_NETWORK_STATE`, and `RECORD_AUDIO` permissions pulled in by transitive plugins, enforced by automated release tests.
- **Untouched Originals & Deterministic Cleanup:** Originals are stored byte-for-byte intact. Cleaned reading copies use only deterministic 4-corner perspective straightening, lossless 90° rotation, and a single uniform color-preserving contrast stretch — never generative AI pixel rewriting or harsh black-and-white binarization.
- **Bundled On-Device Vision & OCR:** Uses an Apache-2.0 DocAligner ONNX corner detector, OpenCV homography warping, in-memory ML Kit Latin text recognition, and PDFium text extraction (`pdfrx`) to make documents searchable offline. Suggested dates (English and Tagalog months) always require explicit user confirmation before saving.
- **Strong At-Rest Encryption & Screen Protection:** Every blob, thumbnail, and metadata record is encrypted with AES-256-GCM (1 MiB AAD-bound chunks) under a random 256-bit data key wrapped with Argon2id (master password) and HKDF-SHA256 (printable 26-character recovery key), plus optional Android Keystore biometric unlock and native `FLAG_SECURE` screenshot/recents blocking.
- **Designed for Comfortable Reading:** Built around a high-contrast Warm Paper palette with locally bundled `Source Serif 4`, `Atkinson Hyperlegible`, and `JetBrains Mono` typography, minimum `48 dp` tap targets, visible text labels on every button, live **English / Tagalog** switching, and **Normal (1.0×) / Large (1.3×)** text sizing.
- **Single-File Encrypted Backups:** Streams the entire vault into a portable `.siloed` ciphertext archive with an authenticated SHA-256 manifest, verified in an isolated staging directory before restoring over an existing vault.
- **Zero Gallery Leaks:** In-app CameraX capture writes zero photos to Android's MediaStore gallery; short-lived private cache files required by platform plugins are purged in `try/finally` blocks and swept on every unlock.

---

## Security & Engineering Decisions

| Layer | Implementation |
|---|---|
| **At-rest encryption** | AES-256-GCM over 1 MiB chunks with per-chunk nonces & AAD (`blobId + index + isLast`) |
| **Key derivation & recovery** | Argon2id (64 MiB) for master password; HKDF-SHA256 for 26-char recovery key; optional Android Keystore `BIOMETRIC_STRONG` |
| **Network firewall** | `tools:node="remove"` strips `INTERNET` & `ACCESS_NETWORK_STATE`; `allowBackup="false"`; verified by `test/release/manifest_test.dart` |
| **Screen guard** | Native `FLAG_SECURE` applied on `MainActivity.onCreate` and every resume (blanks Android Recents & blocks screenshots) |
| **Backup format** | Streamed 64 KiB chunked `.siloed` container (`SILOEDBK v1`) with AEAD-sealed SHA-256 manifest & atomic staged restore |

### Notable Technical Trade-offs
- **1 MiB chunked AES-256-GCM:** Splitting large multi-page blobs into 1 MiB authenticated chunks delivered a **15.8× speedup** over whole-buffer encryption on arm64 hardware while keeping memory usage bounded during backup/restore.
- **Zero-clipping edge detection gate:** Candidate models were benchmarked across real receipt and ID edge cases; DocAligner (`fastvit_sa24` ONNX) was chosen for achieving zero destructive paper crops, falling back cleanly to the full frame with manual corner adjustment whenever confidence is low.
- **Tagalog plural safety:** Because ICU/CLDR Tagalog plural rules map multiple numbers (`2, 3, 5, 11, 12…`) into the `one` category, Siloed avoids ICU `plural` blocks in `app_tl.arb` and enforces parity automatically via `test/l10n/arb_parity_test.dart`.

---

## Interactive Landing Page

The `landing/` workspace contains the standalone web landing page for downloading the signed Android APK and previewing Siloed's workflow:

- **Stack:** Vite, React, TypeScript, **Three.js** (interactive 3D archival document stage with automatic off-screen pausing and static SVG fallback), and **Remotion + `@remotion/player`** (embedded 60 fps 4-act bilingual motion-graphics walkthrough, also registered for Remotion Studio / MP4 export).
- **Design Craft:** Follows Impeccable design principles using OKLCH Warm Paper & Dark Archival Inspection tokens, bundled local fonts (zero external font requests), full `prefers-reduced-motion` support, responsive layouts tested down to `360 px`, and plain-language bilingual English/Tagalog copy.
- **APK Install Hub:** Direct download wired to local release middleware in development and `VITE_APK_URL` in production, paired with a locally generated SVG QR code, a 4-step Android install checklist, and a collapsible SHA-256 file integrity verifier.

---

## Project Structure

```text
.
├── android/               # Native Android config, FLAG_SECURE, Keystore biometrics, launcher icons
├── assets/
│   ├── fonts/             # Bundled Source Serif 4, Atkinson Hyperlegible, JetBrains Mono + OFL licenses
│   └── models/            # DocAligner ONNX model setup notes (binary is git-ignored)
├── docs/
│   ├── brand/             # Official Siloed Pangolin + locked document icon (1024px)
│   └── superpowers/       # Design specs and implementation plans
├── integration_test/      # On-device Android benchmarks & plugin verification tests
├── landing/               # Standalone Vite + React + Three.js + Remotion landing page
│   ├── public/            # Local fonts and brand icon
│   ├── server/            # Local Vite middleware for serving the signed release APK
│   └── src/               # Components, Remotion composition/Root, OKLCH tokens, Vitest tests
├── lib/
│   ├── ai/                # DocAligner ONNX edge detector, OpenCV cleanup, ML Kit OCR, date suggester
│   ├── core/              # Crypto, chunked vault storage, backup streaming, auto-lock, window guard
│   ├── domain/            # Document models, validation, library index
│   ├── features/          # Onboarding, unlock, capture, import, library, document view, export, settings
│   ├── l10n/              # English & Tagalog ARB localization files
│   └── theme/             # Warm Paper & Dark Archival design tokens
└── test/                  # Unit, widget, golden, l10n parity, and release manifest tests
```

---

## Getting Started

### Prerequisites
- **Flutter App:** Flutter `3.50+` (Dart `3.14+`), Android SDK (API 36, NDK `28.2.13676358`, CMake `3.22.1`), JDK 17/25, and C++ build tools for host OpenCV/PDFium tests.
- **Landing Page:** Node.js `20+` and npm.

### 1. Flutter Android App

```bash
# Install Dart/Flutter dependencies
flutter pub get

# Generate English & Tagalog localizations
flutter gen-l10n

# Run static analysis
flutter analyze lib test integration_test

# Run host unit, widget, and golden test suite
flutter test --exclude-tags release,device
```

> **Note on the edge-detection model:** The 83 MB DocAligner `.onnx` weights file is git-ignored. See [`assets/models/README.md`](assets/models/README.md) for the exact release version and SHA-256 hash required before building an APK.
>
> Release builds (`flutter build apk --release --target-platform android-arm64`) require a local `android/key.properties` signing configuration (git-ignored) and can be audited with:
> ```bash
> flutter test --tags release test/release/manifest_test.dart
> ```

### 2. Landing Page (`landing/`)

```bash
# Install dependencies
npm --prefix landing install

# Start local dev server (streams build/app/outputs/flutter-apk/app-release.apk locally)
npm --prefix landing run dev

# Run landing page test suite (Vitest + Testing Library)
npm --prefix landing test

# Open Remotion Studio to inspect or export the 4-act product reel as MP4
npm --prefix landing run studio

# Build static production bundle into landing/dist/
VITE_APK_URL="https://github.com/mscskenn/siloed/releases/latest/download/Siloed-v1.0.0-arm64.apk" \
VITE_SITE_URL="https://your-portfolio-domain.example" \
npm --prefix landing run build
```

---

## Roadmap

- [x] **Phase 1 — Android Offline Vault:** Encrypted chunked vault, DocAligner edge detection, deterministic OpenCV cleanup, offline ML Kit OCR, bilingual EN/TL Warm Paper UI, Print/Share, streamed `.siloed` backups, and interactive landing page.
- [ ] **Phase 2 — Windows Desktop App:** Shared Flutter codebase on Windows 10/11 with webcam capture, Windows Hello key protection, and desktop sidebar layout.
- [ ] **Phase 3 — Local Wi-Fi P2P Sync:** QR-paired LAN synchronization between phone and PC with zero relay servers (Phase 1 records already carry UUIDv4 IDs, `deviceId`, and 90-day tombstones).
- [ ] **Phase 4 — On-Device Auto-Filing:** Optional local language model for offline document field suggestions (always user-confirmed).

---

## Third-Party Components & Fonts

| Component | Purpose | License |
|---|---|---|
| DocAligner (`fastvit_sa24`) | On-device document corner detection | Apache-2.0 |
| ONNX Runtime (`flutter_onnxruntime`) | Local neural inference runtime | MIT |
| OpenCV (`opencv_dart`) | Perspective warp & linear luminance stretch | Apache-2.0 |
| PDFium (`pdfrx`) | In-memory PDF rendering & text extraction | MIT / BSD-3 / Apache-2.0 |
| ML Kit Text Recognition | Bundled offline Latin OCR | MIT wrapper / Google ML Kit Terms |
| Source Serif 4, Atkinson Hyperlegible, JetBrains Mono | Bundled offline typography | SIL OFL 1.1 |
| Three.js & Remotion | Landing page 3D motion graphics & product reel | MIT / Remotion License |

---

## Author

Built by **John Kenneth Moscosa** — [`mscskenn/siloed`](https://github.com/mscskenn/siloed)
