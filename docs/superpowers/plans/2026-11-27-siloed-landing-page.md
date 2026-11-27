# Siloed Landing Page Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build and thoroughly test the portfolio-grade, human-first landing page for Siloed in `landing/` using Vite, React, TypeScript, Three.js, embedded Remotion `<Player>`, and Impeccable OKLCH design craft, enabling visitors to inspect Siloed and download/install the signed Android APK.

**Architecture:** A standalone static-deployable Vite + React + TypeScript app in `landing/` that bundles Siloed's local fonts (`assets/fonts/`) and official Philippine Pangolin + locked document icon (`docs/brand/siloed-icon-1024.png`), pairs one scroll/visibility-aware Three.js hero vault stage with a real 60 fps bilingual Remotion `<Player>` composition (also registered for Remotion Studio), and serves `../build/app/outputs/flutter-apk/app-release.apk` locally via Vite middleware while supporting `VITE_APK_URL` for production releases.

**Tech Stack:** Vite 6, React 18/19, TypeScript, Three.js, Remotion + `@remotion/player`, `qrcode`, Vitest + Testing Library + jsdom, Impeccable CLI (`npx impeccable detect`).

**Spec:** [docs/superpowers/specs/2026-11-27-siloed-landing-page-design.md](file:///c:/document-keeper-app/docs/superpowers/specs/2026-11-27-siloed-landing-page-design.md)

## Global Constraints

- **Location & isolation:** All landing page code lives in `landing/`. Never modify Flutter app files (`lib/`, `android/`, `pubspec.yaml`, `presentation/`) and never commit `app-release.apk` (`157,904,804` bytes) into Git.
- **No sensitive/personal data:** Never read `private/`. Never include *Fung's Garment*, family/personal device names (`HONOR`, `E410`), or unmasked real-looking account/ID numbers anywhere in code, copy, or 3D/Remotion textures. Use only generic examples (**Meralco Bill**, **GCash Receipt**, **Appliance Warranty**) with clearly synthetic/masked placeholders (`ACCT: •••• •••• 0000`, `Ref: SAMPLE-0042`).
- **Impeccable craft floor:** All colors declared in OKLCH in `tokens.css` (with hex fallbacks); zero pure `#000000` or `#FFFFFF`; zero `background-clip: text` gradient headlines; zero glassmorphism blur cards; zero generic 3-column icon-in-circle SaaS grids; zero external font CDN calls.
- **Siloed accessibility & typography:** Local `Source Serif 4`, `Atkinson Hyperlegible`, and `JetBrains Mono` only; minimum `14px` text size; minimum `48px` tap targets on primary interactive controls; every interactive button has a visible text label; full `English | Tagalog` toggle with zero broken ICU Tagalog plurals.
- **Authoritative APK release metadata (commit `bf60fbb`):** Version `1.0.0`, size `150.6 MB` (`157,904,804` bytes), SHA-256 `8F98BDB7623CAD166B02815172D23CE8CDE25B784B82D4E63661001D87A95128`, official icon `docs/brand/siloed-icon-1024.png`.

## Review Focus

1. **WebGL unavailable or throws on context creation:** `HeroVaultStage` catches failure cleanly and renders a crisp static SVG fallback without crashing React. (Tested in Task 2.)
2. **Clipboard API missing or rejected (non-HTTPS mobile WebView):** Clicking `Copy SHA-256` catches rejection gracefully and shows an accessible manual-copy prompt without throwing. (Tested in Task 5.)
3. **Sensitive or private string leakage:** Automated audit across `copy.ts` and `release.ts` fails if forbidden names (`Fung's`, `HONOR`, `E410`, `dad`) or unmasked 10+ digit numbers appear. (Tested in Task 1.)
4. **Missing local APK binary during dev/preview:** Vite APK middleware checks file existence before streaming and returns `404` cleanly instead of an unhandled `ENOENT` crash. (Tested in Task 1.)
5. **`prefers-reduced-motion: reduce` enabled by OS:** App boots with `motionPaused = true`, preventing Remotion autoPlay and Three.js continuous animation until toggled on. (Tested in Tasks 3 & 5.)

---

### Task 1: Workspace Scaffold, Impeccable Tokens, Brand Assets & APK Middleware

**Files:**
- Create: `landing/package.json`
- Create: `landing/tsconfig.json`
- Create: `landing/vite.config.ts`
- Create: `landing/vitest.config.ts`
- Create: `landing/index.html`
- Create: `landing/DESIGN.md`
- Create: `landing/public/brand/siloed-icon.png` (copied from `docs/brand/siloed-icon-1024.png`)
- Create: `landing/public/fonts/*` (copied from `assets/fonts/`)
- Create: `landing/src/styles/tokens.css`
- Create: `landing/src/styles/global.css`
- Create: `landing/src/data/release.ts`
- Create: `landing/src/data/copy.ts`
- Create: `landing/src/test/setup.ts`
- Test: `landing/src/data/__tests__/release-and-copy.test.ts`

**Interfaces:**
- Produces in `src/data/release.ts`:
  - `export const RELEASE_META: { version: string; filename: string; sizeLabel: string; exactBytes: number; sha256: string; minAndroid: string; abi: string; defaultProdApkUrl: string; localApkRoute: string }`
  - `export function resolveApkUrl(env?: { DEV?: boolean; VITE_APK_URL?: string }): string`
  - `export function resolveInstallPageUrl(origin: string, pathname: string, siteUrl?: string): string`
  - `export function isLocalPreviewUrl(url: string): boolean`
- Produces in `src/data/copy.ts`:
  - `export type Lang = 'en' | 'tl'`
  - `export const COPY: Record<Lang, LandingCopy>`
  - `export function formatDocCount(lang: Lang, count: number): string` (returns `"1 document"` / `"{n} documents"` for `en`, and always `"{n} dokumento"` for `tl`)
- Produces in `vite.config.ts`:
  - `export function createApkMiddleware(apkPath: string): Connect.NextHandleFunction`

- [ ] **Step 1: Scaffold `landing/` config files, copy fonts & official Pangolin icon, and install dependencies**
  Create `landing/package.json` (with `react`, `react-dom`, `three`, `remotion`, `@remotion/player`, `qrcode`, and devDeps `vite`, `@vitejs/plugin-react`, `typescript`, `@types/react`, `@types/react-dom`, `@types/three`, `@types/qrcode`, `vitest`, `@testing-library/react`, `@testing-library/jest-dom`, `@testing-library/user-event`, `jsdom`), `tsconfig.json`, `vitest.config.ts`, `src/test/setup.ts`, `index.html` (referencing `/brand/siloed-icon.png` as favicon), and `DESIGN.md`. Copy `assets/fonts/*` to `landing/public/fonts/` and `docs/brand/siloed-icon-1024.png` to `landing/public/brand/siloed-icon.png`. Run `npm install` inside `landing/`.

- [ ] **Step 2: Write the failing tests for release config, bilingual copy privacy, and APK middleware**
  In `landing/src/data/__tests__/release-and-copy.test.ts`:
  ```ts
  import { describe, expect, it } from 'vitest';
  import { RELEASE_META, resolveApkUrl, resolveInstallPageUrl } from '../release';
  import { COPY, formatDocCount } from '../copy';
  import { createApkMiddleware } from '../../../vite.config';
  ```
  Assert:
  1. `RELEASE_META.exactBytes === 157904804` and `RELEASE_META.sha256 === '8F98BDB7623CAD166B02815172D23CE8CDE25B784B82D4E63661001D87A95128'`.
  2. `resolveApkUrl({ DEV: true }) === '/downloads/siloed-v1.0.0-arm64.apk'`, `resolveApkUrl({ DEV: false, VITE_APK_URL: 'https://example.com/siloed.apk' }) === 'https://example.com/siloed.apk'`, and `resolveApkUrl({ DEV: false })` returns `RELEASE_META.defaultProdApkUrl`.
  3. `resolveInstallPageUrl('https://john.dev', '/siloed/', undefined) === 'https://john.dev/siloed/#install'` and prefers `VITE_SITE_URL` when passed.
  4. `formatDocCount('en', 1) === '1 document'`, `formatDocCount('en', 3) === '3 documents'`, `formatDocCount('tl', 1) === '1 dokumento'`, `formatDocCount('tl', 2) === '2 dokumento'`, `formatDocCount('tl', 12) === '12 dokumento'`.
  5. Privacy audit: serialized `JSON.stringify(COPY)` contains zero matches for `/fung'?s|honor\s*x9c|e410|\bdad\b|\bfather\b|\b\d{4}-\d{4}-\d{2}\b/i`.
  6. `createApkMiddleware('/nonexistent/file.apk')` responds with `statusCode = 404` on `/downloads/siloed-v1.0.0-arm64.apk` without throwing, and sets `Content-Type: application/vnd.android.package-archive` + `Content-Length` on `HEAD` for an existing temp file.

- [ ] **Step 3: Run test to verify it fails**
  Run: `npm --prefix landing test -- src/data/__tests__/release-and-copy.test.ts`
  Expected: FAIL (modules not yet created).

- [ ] **Step 4: Implement `tokens.css`, `global.css`, `release.ts`, `copy.ts`, and `vite.config.ts`**
  - `src/styles/tokens.css`: Bundled `@font-face` rules for `Source Serif 4`, `Atkinson Hyperlegible` (400/700), and `JetBrains Mono` (500), plus full OKLCH palette (zero `#000`/`#fff`), fluid typography tokens, spacing scale, and `150ms` / `280ms` / `500ms` motion tokens.
  - `src/styles/global.css`: Responsive layout primitives, container rhythm, `:focus-visible`, `::selection`, `prefers-reduced-motion` overrides, and minimum `48px` tap targets on primary controls.
  - `src/data/release.ts`, `src/data/copy.ts` (warm human-first EN + TL copy with Meralco Bill, GCash Receipt, Appliance Warranty examples), and `vite.config.ts` exporting `createApkMiddleware`.

- [ ] **Step 5: Run tests to verify they pass**
  Run: `npm --prefix landing test -- src/data/__tests__/release-and-copy.test.ts`
  Expected: PASS (all assertions green).

- [ ] **Step 6: Commit**
  Stage `landing/` (excluding `node_modules/` via `landing/.gitignore`) and commit `feat(landing): scaffold Vite app, Impeccable tokens, bilingual copy, and APK middleware`.

---

### Task 2: Top Navigation, Hero Section & Three.js Archival Vault Stage

**Files:**
- Create: `landing/src/components/TopNav.tsx`
- Create: `landing/src/components/HeroVaultStage.tsx`
- Create: `landing/src/components/HeroSection.tsx`
- Test: `landing/src/components/__tests__/HeroSection.test.tsx`

**Interfaces:**
- Consumes: `Lang`, `COPY` from `../data/copy`, `RELEASE_META`, `resolveApkUrl` from `../data/release`
- Produces:
  - `export function TopNav(props: { lang: Lang; onLangChange: (lang: Lang) => void; motionPaused: boolean; onToggleMotion: () => void }): JSX.Element`
  - `export function HeroVaultStage(props: { motionPaused: boolean; lang: Lang }): JSX.Element`
  - `export function HeroSection(props: { lang: Lang; motionPaused: boolean; apkUrl: string; onDownloadClick: () => void }): JSX.Element`

- [ ] **Step 1: Write the failing test**
  In `landing/src/components/__tests__/HeroSection.test.tsx`, test:
  1. `TopNav` renders the official `/brand/siloed-icon.png` image, wordmark `Siloed`, language switcher buttons (`English` / `Tagalog`), Motion toggle button, and `Download APK` link; clicking `Tagalog` invokes `onLangChange('tl')`.
  2. `HeroSection` renders the English headline, switches to Tagalog headline when `lang="tl"`, wires the primary Download link `href` to `apkUrl` with `download="Siloed-v1.0.0-arm64.apk"`, and calls `onDownloadClick`.
  3. `HeroVaultStage` catches WebGL context unavailability (default in jsdom) cleanly without throwing and renders the accessible static SVG fallback (`data-testid="hero-stage-fallback"`) displaying the synthetic `Meralco Bill` (`•••• •••• 0000`) & `GCash Receipt` sample stack.
  4. Zero unlabeled icon-only buttons exist inside `TopNav` + `HeroSection`.

- [ ] **Step 2: Run test to verify it fails**
  Run: `npm --prefix landing test -- src/components/__tests__/HeroSection.test.tsx`
  Expected: FAIL (components not found).

- [ ] **Step 3: Implement `TopNav.tsx`, `HeroVaultStage.tsx`, and `HeroSection.tsx`**
  - `HeroVaultStage.tsx`: Builds a Three.js `Scene` with warm directional/ambient lighting, procedural `CanvasTexture` Meralco Bill (`ACCT: •••• •••• 0000`) & GCash Receipt (`Ref: SAMPLE-0042`) floating paper slabs over matte archival vault layers and a subtle archival-green lock ring. Pauses its `requestAnimationFrame` loop whenever `motionPaused` is true OR `IntersectionObserver` reports off-screen; disposes geometries/materials/renderer cleanly on unmount; renders static SVG fallback on WebGL failure.
  - `HeroSection.tsx`: Asymmetric 2-column desktop / single-column mobile hero with human-first copy, primary Download CTA, secondary `How to Install` anchor, and 4-item hairline proof strip.

- [ ] **Step 4: Run test to verify it passes**
  Run: `npm --prefix landing test -- src/components/__tests__/HeroSection.test.tsx`
  Expected: PASS.

- [ ] **Step 5: Commit**
  Commit `feat(landing): add TopNav, HeroSection, and Three.js archival vault stage`.

---

### Task 3: Remotion 4-Act Motion-Graphics Reel & Embedded `<Player>` Section

**Files:**
- Create: `landing/src/remotion/SiloedReelComposition.tsx`
- Create: `landing/src/remotion/Root.tsx`
- Create: `landing/src/remotion/index.ts`
- Create: `landing/src/components/ReelSection.tsx`
- Test: `landing/src/components/__tests__/ReelSection.test.tsx`

**Interfaces:**
- Consumes: `Lang`, `COPY` from `../data/copy`
- Produces:
  - `export const REEL_FPS = 60`, `export const REEL_DURATION_FRAMES = 1080`, `export const REEL_ACTS: ReadonlyArray<{ id: number; startFrame: number; labelEn: string; labelTl: string }>`
  - `export function SiloedReelComposition(props: { lang: Lang }): JSX.Element`
  - `export function ReelSection(props: { lang: Lang; motionPaused: boolean }): JSX.Element`

- [ ] **Step 1: Write the failing test**
  In `landing/src/components/__tests__/ReelSection.test.tsx` (mocking `@remotion/player` with a ref-exposing test double that records `seekTo`, `play`, `pause`, and forwards `inputProps`):
  1. Renders section heading and all 4 plain-language chapter buttons (`1. Snap & Frame`, `2. Clean & Straighten`, `3. Read & Confirm`, `4. Lock Offline`).
  2. Clicking chapter buttons 1–4 calls `seekTo` with `0`, `270`, `540`, `810` and updates `aria-current="step"`.
  3. Switching `lang="tl"` updates the chapter labels and passes `inputProps={{ lang: 'tl' }}` to `<Player>`.
  4. When `motionPaused={true}`, `<Player>` receives `autoPlay={false}`.
  5. Clicking the `Play / Pause` toggle flips `aria-pressed` and calls `play()` / `pause()`.

- [ ] **Step 2: Run test to verify it fails**
  Run: `npm --prefix landing test -- src/components/__tests__/ReelSection.test.tsx`
  Expected: FAIL.

- [ ] **Step 3: Implement `SiloedReelComposition.tsx`, `Root.tsx`, `index.ts`, and `ReelSection.tsx`**
  - `SiloedReelComposition.tsx`: Pure Remotion composition (`useCurrentFrame`, `useVideoConfig`, `spring`, `interpolate`, `<AbsoluteFill>`, `<Sequence>`) animating the 4 acts on the dark archival `#2A2219` viewing table using synthetic Meralco Bill (`ACCT: •••• •••• 0000`) & Warm Paper Library visuals, with every headline/badge driven by `lang`.
  - `Root.tsx` & `index.ts`: Register `<Composition id="SiloedReel" component={SiloedReelComposition} durationInFrames={1080} fps={60} width={1280} height={720} defaultProps={{ lang: 'en' }} />` for Remotion Studio.
  - `ReelSection.tsx`: Dark archival band embedding `<Player>` with responsive `16/9` container, live active-act tracking via `frameupdate` event listener, 4 chapter seek buttons, and explicit Play/Pause control.

- [ ] **Step 4: Run test to verify it passes**
  Run: `npm --prefix landing test -- src/components/__tests__/ReelSection.test.tsx`
  Expected: PASS.

- [ ] **Step 5: Commit**
  Commit `feat(landing): add Remotion 4-act bilingual product reel and Player section`.

---

### Task 4: Cleanup Comparator & Live Bilingual 1.3× Phone Preview

**Files:**
- Create: `landing/src/components/CleanupComparator.tsx`
- Create: `landing/src/components/PhonePreview.tsx`
- Test: `landing/src/components/__tests__/CleanupAndPhone.test.tsx`

**Interfaces:**
- Consumes: `Lang`, `COPY`, `formatDocCount` from `../data/copy`
- Produces:
  - `export function CleanupComparator(props: { lang: Lang }): JSX.Element`
  - `export function PhonePreview(props: { lang: Lang; onLangChange: (lang: Lang) => void }): JSX.Element`

- [ ] **Step 1: Write the failing test**
  In `landing/src/components/__tests__/CleanupAndPhone.test.tsx`:
  1. `CleanupComparator` renders an accessible range slider (`role="slider"`), updates the split percentage when changed, displays both "What Siloed does" and "What Siloed never does" columns, and uses synthetic GCash/Meralco example labels.
  2. `PhonePreview` displays 3 sample cards by default (`Meralco Bill`, `GCash Receipt`, `Appliance Warranty`) with `"3 documents"` (`"3 dokumento"` in Tagalog).
  3. Clicking the `Bills` filter chip narrows the visible cards to `Meralco Bill` and updates the count to `"1 document"` (EN) / `"1 dokumento"` (TL).
  4. Clicking `Large (1.3×)` toggles `data-text-scale="large"` on the preview viewport without hiding any action labels.

- [ ] **Step 2: Run test to verify it fails**
  Run: `npm --prefix landing test -- src/components/__tests__/CleanupAndPhone.test.tsx`
  Expected: FAIL.

- [ ] **Step 3: Implement `CleanupComparator.tsx` and `PhonePreview.tsx`**
  - `CleanupComparator.tsx`: Interactive before/after slider comparing an angled shadowed GCash/Meralco paper slip against its flattened, color-true reading copy (pure crisp SVG/HTML layers so it scales cleanly at any viewport), paired with the two-column plain-language Promise Ledger.
  - `PhonePreview.tsx`: Warm Paper Vellum band pairing the everyday readability story with a realistic Siloed Library frame featuring live `English | Tagalog`, `Normal | Large (1.3×)`, and interactive filter chips (`All`, `2025`, `Bills`).

- [ ] **Step 4: Run test to verify it passes**
  Run: `npm --prefix landing test -- src/components/__tests__/CleanupAndPhone.test.tsx`
  Expected: PASS.

- [ ] **Step 5: Commit**
  Commit `feat(landing): add CleanupComparator and interactive bilingual PhonePreview`.

---

### Task 5: Privacy Section, APK Install Hub (QR + SHA-256 + 4-Step Guide), Footer & Full `App.tsx`

**Files:**
- Create: `landing/src/components/PrivacySection.tsx`
- Create: `landing/src/components/InstallHub.tsx`
- Create: `landing/src/components/Footer.tsx`
- Create: `landing/src/App.tsx`
- Create: `landing/src/main.tsx`
- Test: `landing/src/components/__tests__/InstallAndApp.test.tsx`

**Interfaces:**
- Consumes: All components from Tasks 2–4, `COPY`, `Lang`, `RELEASE_META`, `resolveApkUrl`, `resolveInstallPageUrl`, `isLocalPreviewUrl`
- Produces:
  - `export function PrivacySection(props: { lang: Lang }): JSX.Element`
  - `export function InstallHub(props: { lang: Lang; apkUrl: string; installPageUrl: string; downloadTriggered: boolean; onDownloadClick: () => void }): JSX.Element`
  - `export function Footer(props: { lang: Lang; motionPaused: boolean; onToggleMotion: () => void }): JSX.Element`
  - `export default function App(): JSX.Element`

- [ ] **Step 1: Write the failing test**
  In `landing/src/components/__tests__/InstallAndApp.test.tsx`:
  1. `PrivacySection` renders the 3 plain-language privacy pillars and keeps the `"Under the hood: Technical details"` disclosure collapsed by default; clicking its summary reveals the 150.6 MB offline model breakdown and manifest security details.
  2. `InstallHub` renders `/brand/siloed-icon.png`, the primary Download APK link, a locally rendered QR `<svg>`, the 4 interactive sideloading steps (clicking a step toggles completion), and keeps `"Verify file integrity (SHA-256)"` collapsed by default.
  3. Opening the SHA-256 disclosure and clicking `Copy SHA-256` writes `RELEASE_META.sha256` to `navigator.clipboard.writeText` and announces `"Copied"`; when `clipboard.writeText` rejects, it shows a graceful fallback message without throwing.
  4. Full `App` respects `window.matchMedia('(prefers-reduced-motion: reduce)').matches === true` by initializing `motionPaused` to true, and toggling `Tagalog` updates text across the Hero, Reel, Privacy, and Install sections together.

- [ ] **Step 2: Run test to verify it fails**
  Run: `npm --prefix landing test -- src/components/__tests__/InstallAndApp.test.tsx`
  Expected: FAIL.

- [ ] **Step 3: Implement `PrivacySection.tsx`, `InstallHub.tsx`, `Footer.tsx`, `App.tsx`, and `main.tsx`**
  - `InstallHub.tsx`: Uses `qrcode` (`QRCode.toString(installPageUrl, { type: 'svg', margin: 1, color: { dark: '#33281c', light: '#fffdf9' } })`) offline in React state/effect to render a crisp local SVG QR code (shows subtle localhost note when `isLocalPreviewUrl(installPageUrl)` is true).
  - `App.tsx`: Manages `lang`, `motionPaused` (initialized from `matchMedia`), and `downloadTriggered`, wiring all 7 sections cleanly with smooth anchor targets (`#reel`, `#privacy`, `#install`).

- [ ] **Step 4: Run full Vitest suite**
  Run: `npm --prefix landing test`
  Expected: All test files PASS (0 failed).

- [ ] **Step 5: Commit**
  Commit `feat(landing): add PrivacySection, InstallHub with QR and SHA-256, Footer, and App assembly`.

---

### Task 6: Impeccable Craft Audit, Production Build, APK Middleware Check & Live Browser Visual / Responsiveness / Functionality Testing

**Files:**
- Modify: any files in `landing/src/` if visual, responsiveness, or Impeccable audit checks reveal issues.

- [ ] **Step 1: Verify TypeScript typecheck & production build**
  Run: `npm --prefix landing run build`
  Expected: `tsc` and `vite build` exit `0` with static output in `landing/dist/`.

- [ ] **Step 2: Verify live APK serving headers (`200 OK`, exact `157904804` bytes)**
  Start `vite preview` and probe `HEAD http://localhost:4173/downloads/siloed-v1.0.0-arm64.apk` in the same command, confirming `HTTP 200`, `Content-Type: application/vnd.android.package-archive`, `Content-Disposition` filename `Siloed-v1.0.0-arm64.apk`, and `Content-Length: 157904804`.

- [ ] **Step 3: Run Impeccable anti-pattern detection & craft verification**
  Run `npx impeccable detect` against `landing/src` / live preview (if network/npx permits; otherwise verify all Impeccable rules programmatically via grep/AST check for `#000`, `#fff`, `background-clip: text`, `backdrop-filter`, missing `prefers-reduced-motion`, and font-face loading). Fix any findings until 0 remain.

- [ ] **Step 4: Run live browser visual, responsiveness, and functionality testing**
  Start `vite preview` (outside sandbox so the browser can inspect it if John also wants to open it) and run comprehensive browser verification across:
  - **Desktop (`1440×900`):** Visual inspection of Hero + Three.js WebGL canvas, Remotion `<Player>` dark band, Cleanup Comparator, Phone Preview, Privacy pillars + expandable dev drawer, and Install Hub + QR SVG. Verify zero console errors.
  - **Tablet (`768×1024`) & Mobile (`360×800`):** Verify `document.documentElement.scrollWidth <= window.innerWidth` (zero horizontal overflow), readable `14px+` text, clean CTA stacking, and intact tap targets.
  - **Live Functionality:** Toggle `English → Tagalog`, click Remotion chapter buttons (`1..4`), drag/update Cleanup Comparator slider, click Phone Preview `Bills` filter & `Large (1.3×)` text toggle, expand `"Under the hood"` & `"Verify file integrity (SHA-256)"`, click `Copy SHA-256`, and verify APK download link target.

- [ ] **Step 5: Re-run tests & build after any polish fixes, then commit**
  Run: `npm --prefix landing test && npm --prefix landing run build`
  Expected: All unit/functionality tests PASS and production build exits `0`. Commit any polish fixes.
