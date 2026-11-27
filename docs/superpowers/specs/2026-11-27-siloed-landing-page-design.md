# Siloed Landing Page — Design Document

**Date:** 2026-11-27
**Owner:** John Kenneth Moscosa
**Target directory:** `landing/` (new Vite + React + TypeScript workspace inside `c:\document-keeper-app`)
**Product:** Siloed (`com.mscskenn.dockeeper`, v1.0.0+1, commit `bf60fbb`, signed `arm64-v8a` APK — `150.6 MB` / `157,904,804` bytes)
**Brand Mark:** Official 2-color flat Philippine Pangolin + locked document icon (`docs/brand/siloed-icon-1024.png`, commit `bf60fbb`)

---

## 1. Intent & Why

John is showcasing **Siloed** in his portfolio and wants a landing page that feels polished and distinctive while staying genuinely approachable for everyday Android users downloading the APK.

- **Tone & Copy Philosophy (John's direction):** Keep the visual craft and layout rich, warm, and portfolio-ready, while writing the main page copy in **plain, everyday human language** rather than dense engineering jargon. Keep deeper technical details (manifest firewall, encryption specs, offline model size breakdown, SHA-256 checksum) neatly available via a clean expandable **"For developers / Technical details"** drawer and collapsible checksum panel—never cluttering the main reading flow.
- **Example Document & Privacy Policy (John's direction):** Never include personal/private shop names (such as *Fung's Garment*), private family/device details, or any real or real-looking account, ID, or reference numbers. Use relatable generic examples (**Meralco Bill**, **GCash Receipt**, **Appliance Warranty**) with clearly synthetic/masked placeholders (e.g., `Acct: •••• •••• 0000`, `Ref: SAMPLE-0042`). Never read or pull anything from `private/`.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- **Frictionless APK download & install:** Clear primary download CTA wired to a configurable production release URL (`VITE_APK_URL`, e.g., GitHub Releases) with local Vite middleware serving `build/app/outputs/flutter-apk/app-release.apk` (`157,904,804` B) during development and testing.
- **Human-first guidance + optional verification:** Plain-language 4-step Android install guide, locally generated SVG QR code for desktop-to-phone handoff, friendly note explaining why the download is 150.6 MB (offline scanning & reading tools packed inside), and a clean collapsible **Verify file (SHA-256)** panel with the real hash (`8F98BDB7623CAD166B02815172D23CE8CDE25B784B82D4E63661001D87A95128`) and one-click copy.
- **Cohesive Three.js + Remotion + Impeccable motion craft:**
  - **Three.js** renders one dedicated, tactile 3D archival vault stage in the hero (procedural Meralco & GCash receipt textures, official Pangolin + locked document emblem, warm matte vault slabs — auto-paused off-screen via `IntersectionObserver`).
  - **Real Remotion (`remotion` + `@remotion/player`)** runs an embedded 60 fps, 4-act motion-graphics product reel (`SiloedReelComposition`) showing the everyday flow (Snap & Frame → Clean & Straighten → Read & Confirm → Lock Offline) with interactive chapter buttons, play/pause, and live English/Tagalog sync—plus `Root.tsx` for Remotion Studio / MP4 export.
  - **Impeccable craft** enforces Warm Paper & Dark Archival Inspection OKLCH tokens, Siloed's bundled typography (`Source Serif 4`, `Atkinson Hyperlegible`, `JetBrains Mono`), strict motion speed budgets (`150ms` / `280ms` / `500ms`), `prefers-reduced-motion` + manual Motion toggle, and zero `npx impeccable detect` anti-pattern findings.
- **Full responsiveness & bilingual clarity:** Clean layout at `360 px` mobile, `768 px` tablet, and `1280–1440+ px` desktop. Minimum `48 px` tap targets on primary controls, every interactive button has a visible text label, WCAG AAA-level ink contrast, and a live `English | Tagalog` toggle across the page (never using broken ICU Tagalog plurals).

### Non-Goals
- No backend server, user accounts, analytics, cookies, or third-party font/CDN tracking scripts.
- No committing the 150.6 MB `app-release.apk` binary into Git.
- No modifying the Flutter Android app (`lib/`, `android/`, `pubspec.yaml`, `presentation/`).

### Anti-Goals
- **Overly technical wall-of-text copy** (exposing raw internal file names, commit hashes, library flags, or benchmark tables as the primary story).
- **"AI slop" SaaS aesthetics** (purple/blue gradients, gradient headlines, glassmorphism blur cards, `#000`/`#fff` harsh contrast, generic 3-column icon-in-circle grids, or Inter defaults).
- **Private/personal names** (no *Fung's Garment*, no family device references).
- **Mobile friction** (scroll-hijacking, horizontal overflow at `360 px`, or WebGL errors on devices without GPU acceleration).

---

## 3. Approaches Considered

| Approach | Summary | Trade-offs | Decision |
|---|---|---|---|
| **1. Vite + React + TypeScript + Three.js + Embedded Remotion `<Player>`** | Dedicated `landing/` SPA built to static `dist/` files; Three.js hero stage + live Remotion `<Player>` composition + Impeccable OKLCH tokens + bilingual EN/TL & sideloading UX. | Adds Node/Vite workspace in `landing/` and `npm install` + `npm run build` step. Gives *real* interactive Remotion motion graphics (also exportable to MP4 in Studio), clean React state, and easy portfolio hosting. | **Selected by John** |
| **2. Vanilla HTML/CSS/JS + Three.js + Pre-rendered Remotion MP4s** | Zero-build static page with baked `<video>` loops exported from Remotion. | Lighter runtime bundle, but motion graphics become passive binary videos (no live EN/TL switching, extra video weight), and interactive UI state is brittle in vanilla DOM code. | Rejected |
| **3. Full-Viewport 3D Scrollytelling Canvas** | Fullscreen WebGL chapter scrubber with a floating APK drawer. | High desktop spectacle, but scroll-hijacking hurts mobile 360 px readability and makes downloading/sideloading harder for everyday Android users. | Rejected |

---

## 4. Visual & Design System (Impeccable Craft + Siloed Tokens)

### Physical Scene Statement
A warm wooden desk holding everyday paper documents (electric bills, payment receipts, warranties, and IDs), paired with a calm dark viewing table when framing edges and showcasing privacy. Tactile, unhurried, trustworthy.

### Color Palette (OKLCH with Exact Hex Equivalents from `UI-HANDOFF.md`)
All colors declared in OKLCH in `landing/src/styles/tokens.css` with sRGB fallbacks; pure `#000000` and `#FFFFFF` are strictly banned.

| Role | Token | OKLCH | Hex | Usage |
|---|---|---|---|---|
| Warm Paper bg | `--paper` | `oklch(97.6% 0.011 84.5)` | `#FBF7F0` | Primary light sections |
| Cotton surface | `--surface` | `oklch(99.3% 0.005 84.5)` | `#FFFDF9` | Elevated cards, inputs, download box |
| Vellum panel | `--panel` | `oklch(94.1% 0.018 79.4)` | `#F2EADD` | Subtle inset panels, guide cards |
| Hairline border | `--border` | `oklch(89.9% 0.023 78.9)` | `#E6DCCB` | Card edges, dividers |
| Strong border | `--border-strong` | `oklch(81.2% 0.032 77.6)` | `#CDBFA8` | Secondary buttons, segmented controls |
| Espresso ink | `--ink` | `oklch(29.1% 0.029 66.8)` | `#33281C` | Primary text (>13.5:1 on `--paper`) |
| Muted ink | `--ink-muted` | `oklch(44.3% 0.028 69.5)` | `#5E5141` | Secondary text, captions (>7.3:1) |
| Archival Green | `--green` | `oklch(47.4% 0.075 159.4)` | `#2F6B4F` | Primary CTAs, active tabs (<10% surface) |
| Green Dark | `--green-dark` | `oklch(36.7% 0.062 159.8)` | `#1D4A35` | Hover states, text on `--green-tint` |
| Green Tint | `--green-tint` | `oklch(92.4% 0.021 154.6)` | `#DCEADF` | Soft badges, active chips |
| Amber Warn bg/ink | `--warn-bg` / `--warn-ink` | `oklch(94.6% 0.042 75.2)` / `oklch(45.2% 0.095 57.3)` | `#FBEBD3` / `#7A4510` | Date confirmation, friendly install tips |
| Terracotta Danger | `--danger` | `oklch(47.8% 0.135 28.5)` | `#A33A2A` | "Never does" accents |
| Dark Table bg | `--camera-bg` | `oklch(26.1% 0.024 64.5)` | `#2A2219` | Remotion Reel & Privacy bands |
| Dark Table card | `--camera-surface` | `oklch(30.6% 0.026 65.1)` | `#352B20` | Panels on dark archival bands |
| Dark Table ink | `--camera-ink` | `oklch(97.6% 0.011 84.5)` | `#FBF7F0` | Primary text on dark bands |
| Dark Table muted | `--camera-ink-muted` | `oklch(88.1% 0.026 76.8)` | `#E2D6C3` | Secondary text on dark bands |
| Corner Accent | `--camera-accent` | `oklch(80.6% 0.098 156.2)` | `#7FD1A4` | Corner highlights, active dark accents |

### Typography (Bundled Locally — Zero External Font Requests)
Copy the 4 font files (plus their OFL licenses) from `assets/fonts/` into `landing/public/fonts/`:
- **`Source Serif 4` (600):** Hero H1 `clamp(2.2rem, 4.4vw, 3.85rem)` (`line-height: 1.12`, `letter-spacing: -0.02em`), section H2 `clamp(1.65rem, 2.8vw, 2.45rem)`, card headings `1.2rem`.
- **`Atkinson Hyperlegible` (400, 700):** Body `1.0625rem` (`17px` mobile / `18px` desktop, `line-height: 1.55`), buttons `1.0625rem` bold, captions `0.9375rem` (`15px`). Minimum text size `14px`.
- **`JetBrains Mono` (500):** Used sparingly for receipt numbers, optional SHA-256 hash, and the collapsible developer details drawer.

### Motion Discipline
- Micro-interactions: `150ms cubic-bezier(0.16, 1, 0.3, 1)`
- UI transitions (tabs, toggles, language switch): `280ms cubic-bezier(0.16, 1, 0.3, 1)`
- Section reveals: `500ms`, gentle `12px` rise + opacity, once-only via `IntersectionObserver`.
- Global **Reduced Motion** support: honors `prefers-reduced-motion: reduce` automatically + provides an explicit `Motion on / Motion paused` button.

---

## 5. Page Architecture & Section Blueprint (Human-First Copy)

The page alternates **Warm Paper (Light)** and **Dark Archival Inspection (Dark)** bands, with a distinct layout per section:

### Top Navigation Bar (Sticky, `64px` height, Light Warm Paper)
- **Left:** Official Siloed Philippine Pangolin + locked document icon (`landing/public/brand/siloed-icon.png`) + `Siloed` wordmark (`Source Serif 4`).
- **Center (desktop ≥ 900px):** 3 clean links: `How it works` (`#reel`), `Privacy` (`#privacy`), `Install APK` (`#install`).
- **Right:** `English | Tagalog` toggle, `Motion on/paused` toggle (desktop), and `Download APK` button (`#install`). Mobile (`< 768px`) keeps Wordmark + `EN / TL` + `Download` cleanly on one row with zero overflow.

### Section 1: Hero — Asymmetric Split + Live Three.js Archival Stage (Light)
- **Left Column:**
  - Kicker: `PRIVATE ANDROID DOCUMENT VAULT · 100% OFFLINE`
  - H1: *"Keep important paper private, clear, and offline."* / TL: *"Panatilihing pribado, malinaw, at offline ang mga papeles."*
  - Lead (2 warm, everyday sentences): *"Snap receipts, bills, and IDs with your phone. Siloed straightens each page, reads the text so you can find it in seconds, and locks everything safely on your device—with no cloud, no account, and no internet needed."*
  - CTA bar:
    - **`Download Siloed APK`** (`--green`, `56px` tall, subtitle `v1.0.0 · 150.6 MB · Android 7.0+`)
    - **`How to Install`** (outlined secondary, scrolls to `#install`)
  - Hairline proof strip (4 human-first facts): `100% Offline` · `Locked on Device` · `No Cloud or Accounts` · `English & Tagalog`.
- **Right Column (`HeroVaultStage.tsx` — Three.js WebGL):**
  - Tactile 3D stack of procedural paper documents (**Meralco Bill** & **GCash Receipt** CanvasTextures) floating over warm matte archival vault layers with the subtle green Pangolin lock seal.
  - Gentle continuous float, smooth pointer parallax, and scroll-linked depth; pauses automatically off-screen via `IntersectionObserver`, and falls back cleanly to a crisp static SVG illustration if WebGL is unavailable.

### Section 2: Interactive Motion-Graphics Product Reel (`#reel`) — Embedded Remotion `<Player>` (Dark Archival `#2A2219`)
- **Heading:** *"From camera snap to locked vault — in seconds."*
- **Embedded `<Player>` (`@remotion/player`, `SiloedReelComposition`, 60 fps, 18s / 1080 frames, looping, live `en`/`tl` sync):**
  1. **Act 1 (0–4.5s): Snap & Frame** — Tilted Meralco Bill appears on the dark viewing table; green corner guides snap gently around the edges so nothing gets clipped.
  2. **Act 2 (4.5–9s): Clean & Straighten** — The page flattens neatly and brightens shadows while keeping colored ink and paper tones natural.
  3. **Act 3 (9–13.5s): Read & Confirm** — A soft green scanline reads the bill text and date offline (`Aug 14, 2025`), then slides in a friendly one-tap confirmation card—always asking before saving.
  4. **Act 4 (13.5–18s): Lock Offline** — The document seals cleanly into your private phone vault (hidden from screenshots and your photo gallery) and appears in your searchable Warm Paper library.
- **Interactive chapter strip below player:** 4 plain-language buttons (`1. Snap & Frame`, `2. Clean & Straighten`, `3. Read & Confirm`, `4. Lock Offline`) that seek the Remotion `<Player>` directly, plus an explicit `Play / Pause` control.
- **Studio readiness:** `landing/src/remotion/Root.tsx` + `index.ts` register `SiloedReel` so `npx remotion studio` works out of the box if John wants to render an MP4 for his portfolio.

### Section 3: Clean Copies, Untouched Originals (Light)
- **Heading:** *"Helpful cleanup. Never altered."*
- **Lead:** *"Your original photo is always kept safely untouched. When Siloed makes a cleaner reading copy, it only straightens and gently brightens the page—it never lets AI invent or change a single number."*
- **Left — Interactive Before/After Comparator (`CleanupComparator.tsx`):**
  - Drag slider + keyboard-accessible handle comparing an angled **GCash / Utility Receipt** photo against the straightened, crisp reading copy, with a subtle *"Original saved safely"* badge.
- **Right — Plain-Language Promise Ledger:**
  - **What Siloed does:** Straightens angled pages · Rotates sideways photos · Gently lifts dark shadows while keeping colored paper true · Keeps the untouched original one tap away.
  - **What Siloed never does:** Never uses AI to rewrite or sharpen numbers · Never washes colored receipts into harsh black-and-white · Never uploads files to a server · Never saves a guessed date without asking you first.

### Section 4: Made for Real Hands & Clear Reading (Light, Vellum `--panel` tint)
- **Left — Everyday Usability Story:**
  - Clear, readable type sized for comfortable everyday viewing (with instant Normal and Large text modes).
  - Words on every button—never guessing what a tiny icon means.
  - Switch effortlessly between **English and Tagalog** anytime.
  - Easy printing or sending a copy to a computer whenever you need paper in hand.
- **Right — Interactive Live Phone Preview (`PhonePreview.tsx`):**
  - Visitors can toggle **English / Tagalog**, switch **Normal (1.0×) / Large (1.3×)** text size, and tap filter chips (`All`, `2025`, `Bills`) to filter real-feeling sample cards: **Meralco Bill** (`₱3,820.50`), **GCash Receipt** (`₱1,450.00`), and **Appliance Warranty** (`2 pages`) with live count updates (`3 documents` / `3 dokumento`).

### Section 5: Private by Design — & Optional Developer Details (`#privacy`) (Dark Archival `#2A2219`)
- **Heading:** *"Your papers stay on your phone. Period."*
- **Top — 3 Plain-Language Privacy Pillars (Clean asymmetric editorial rows, not generic icon-box slop):**
  1. **Zero Internet Access** — Siloed does not even ask Android for permission to use the internet. No sign-ups, no cloud sync, no ads, and no silent background uploads.
  2. **Hidden From Gallery & Screenshots** — Photos taken in Siloed never leak into your public Camera Roll, and screens stay protected from screenshots and app-switcher previews.
  3. **Safe One-File Backups** — Back up your whole locked vault into a single `.siloed` file on a USB drive or computer anytime, and restore it cleanly on a new phone with your password or recovery key.
- **Bottom — Collapsible `"Under the hood: Technical details for developers"` Accordion (`<details>` / controlled disclosure, collapsed by default!):**
  - Gives portfolio recruiters & engineers the concrete technical proof without intimidating everyday visitors:
    - **Why the APK is 150.6 MB:** Simple visual breakdown showing the bundled offline scanning model (`83.1 MB`), local runtime (`28.7 MB`), offline text reader (`12.6 MB`), and image cleaner (`9.5 MB`) — everything ships inside the app so it works with Wi-Fi completely off.
    - **Security & Architecture Facts:** AES-256-GCM 1 MiB chunked encryption, Argon2id key derivation, Android `FLAG_SECURE`, release manifest stripping `INTERNET` / `ACCESS_NETWORK_STATE` / `RECORD_AUDIO` with `allowBackup="false"`, and verified offline on real Android hardware.

### Section 6: Download & Install Hub (`#install`) (Light Warm Paper)
- **Heading:** *"Get Siloed for Android."*
- **Left — Download Card:**
  - Official Siloed Pangolin + locked document icon (`siloed-icon.png`) so visitors recognize the exact icon Android shows while installing.
  - Title: `Siloed for Android` · Clean subtitle: `Version 1.0.0 · 150.6 MB · Free & Offline`
  - Primary CTA button (`58px` tall, full-width, `--green`): **`Download Siloed APK (150.6 MB)`** — real `<a href={apkUrl} download="Siloed-v1.0.0-arm64.apk">` with clear download-started confirmation.
  - Friendly note: *"Works on 64-bit Android 7.0+ phones. The file includes offline scanning and text-reading tools so Siloed never needs Wi-Fi after install."*
  - **QR Code Box:** Locally rendered SVG QR code pointing to this page's `#install` section so desktop portfolio visitors can scan with their Android phone to open the install guide and download directly.
  - **Collapsible `"Verify download integrity (SHA-256)"` disclosure** (closed by default): Shows the real SHA-256 (`8F98BDB7623CAD166B02815172D23CE8CDE25B784B82D4E63661001D87A95128`), a one-click **`Copy SHA-256`** button, and PowerShell / terminal verify snippets.
- **Right — Interactive 4-Step Android Install Guide (English & Tagalog, with optional check-off steps):**
  1. **Download the APK** — Tap the green Download button above (Wi-Fi recommended for the 150.6 MB offline package).
  2. **Open the downloaded file** — Tap the download notification or open your phone's **Files → Downloads** folder and tap `Siloed-v1.0.0-arm64.apk`.
  3. **Allow your browser to install** — If Android asks *"Install unknown apps"*, tap **Settings → Allow from this source**, go back, and tap **Install**. *(If Play Protect notes it isn't from the Play Store, tap **Install anyway**.)*
  4. **Set up your vault** — Open Siloed, choose English or Tagalog, create your master password, and save or print your recovery key in a safe place.

### Section 7: What's Next & Footer (Light Warm Paper hairline)
- Simple horizon line: `Android App — Available Now` · `Windows Desktop — Planned` · `Local Wi-Fi Sync — Planned` · `On-Device Auto-Filing — Planned`.
- Footer credit: **Built by John Kenneth Moscosa** · `Siloed` · `Motion on/paused` toggle · `Back to top`.

---

## 6. Technical Architecture & APK Wiring

### Directory Structure (`landing/`)
```
landing/
├── index.html
├── package.json
├── tsconfig.json
├── vite.config.ts               # Dev & preview middleware serves ../build/app/outputs/flutter-apk/app-release.apk
├── DESIGN.md                    # Impeccable design system tokens & craft rules
├── public/
│   ├── brand/
│   │   └── siloed-icon.png      # Copied from ../docs/brand/siloed-icon-1024.png (Pangolin + locked document)
│   └── fonts/                   # Copied from ../assets/fonts/ (SourceSerif4, AtkinsonHyperlegible, JetBrainsMono + licenses)
└── src/
    ├── main.tsx
    ├── App.tsx
    ├── styles/
    │   ├── tokens.css           # OKLCH palette, font-faces, spacing, motion budgets
    │   └── global.css           # Layout, responsive breakpoints, focus & reduced-motion rules
    ├── data/
    │   ├── copy.ts              # Complete EN + TL bilingual strings (plain human tone, zero ICU TL plural bugs)
    │   └── release.ts           # APK version, size, SHA-256, VITE_APK_URL resolution, optional developer specs
    ├── components/
    │   ├── TopNav.tsx
    │   ├── HeroVaultStage.tsx   # Three.js WebGL 3D scene (Meralco + GCash procedural textures) + SVG fallback
    │   ├── ReelSection.tsx      # Remotion <Player> wrapper + interactive 4-act chapter controls
    │   ├── CleanupComparator.tsx # Interactive Before/After Original vs Cleaned slider
    │   ├── PhonePreview.tsx     # Live EN/TL + 1.0×/1.3× interactive Library preview (Meralco, GCash, Warranty)
    │   ├── PrivacySection.tsx   # 3 plain-language privacy pillars + collapsible developer proof drawer
    │   ├── InstallHub.tsx       # APK download card, QR code, collapsible SHA-256, 4-step guide
    │   └── Footer.tsx
    └── remotion/
        ├── index.ts             # registerRoot(RemotionRoot) for Remotion Studio
        ├── Root.tsx             # <Composition id="SiloedReel" ... />
        └── SiloedReelComposition.tsx # 4-act 60fps bilingual motion-graphics composition
```

### APK Download Serving Strategy (Local vs. Deployed)
- **Env config (`src/data/release.ts`):**
  - Reads `import.meta.env.VITE_APK_URL` and optional `import.meta.env.VITE_SITE_URL`.
  - In local dev and `vite preview`, defaults to `/downloads/siloed-v1.0.0-arm64.apk`.
  - Custom Vite middleware in `vite.config.ts` serves `../build/app/outputs/flutter-apk/app-release.apk` (`157,904,804` bytes) with `Content-Type: application/vnd.android.package-archive`, `Content-Disposition: attachment; filename="Siloed-v1.0.0-arm64.apk"`, `Content-Length`, and `HEAD` support for both `vite dev` and `vite preview`.
  - In static production builds (`vite build`), uses `VITE_APK_URL` when set, defaulting to `https://github.com/mscskenn/siloed/releases/latest/download/Siloed-v1.0.0-arm64.apk`.
  - **QR Code URL:** Resolves to `${VITE_SITE_URL}#install` if set, else `${window.location.origin}${window.location.pathname}#install`.

---

## 7. Verification & Testing Plan

1. **Automated Unit & Functionality Tests (`vitest` + Testing Library):** Bilingual EN/TL toggle, Tagalog count formatting, Remotion chapter seeking, Before/After comparator slider, Phone Preview filter chips & 1.3× scale, collapsible Developer Details & SHA-256 drawer, Copy SHA-256 feedback, APK download link, and Motion pause toggle.
2. **Impeccable Craft Audit (`npx impeccable detect` + manual design review):** Zero anti-pattern flags, OKLCH palette compliance, zero `#000`/`#fff`, zero gradient text, local fonts loaded cleanly, and `DESIGN.md` alignment.
3. **Production Build & APK Serving Verification:** `npm run build` passes cleanly with zero TypeScript errors; `HEAD /downloads/siloed-v1.0.0-arm64.apk` returns `200 OK` with `157904804` bytes and `application/vnd.android.package-archive`.
4. **Live Browser Visual, Responsiveness & Functionality Testing:** Inspect screenshots across **Desktop (`1440×900`)**, **Tablet (`768×1024`)**, and **Mobile (`360×800`)**, verifying zero horizontal overflow, zero console errors, Three.js WebGL stage rendering, Remotion `<Player>` playback & chapter seeking, EN→TL live switch, and APK download + SHA-256 copy functionality.
