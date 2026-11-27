# Siloed Landing Page — DESIGN.md (Impeccable Design System)

## Physical Scene Statement
A warm wooden desk holding everyday paper documents (electric bills, payment receipts, warranties, and IDs), paired with a calm dark viewing table for framing document edges and explaining offline privacy. Tactile, unhurried, and trustworthy.

## Color Strategy (Restrained Archival — OKLCH Only, Zero `#000` / `#fff`)
- **Warm Paper Canvas:** `--paper: oklch(97.6% 0.011 84.5)` (`#FBF7F0`)
- **Archival Cotton Surface:** `--surface: oklch(99.3% 0.005 84.5)` (`#FFFDF9`)
- **Vellum Inset Panel:** `--panel: oklch(94.1% 0.018 79.4)` (`#F2EADD`)
- **Hairline / Strong Borders:** `--border: oklch(89.9% 0.023 78.9)` / `--border-strong: oklch(81.2% 0.032 77.6)`
- **Espresso Ink / Muted Ink:** `--ink: oklch(29.1% 0.029 66.8)` / `--ink-muted: oklch(44.3% 0.028 69.5)`
- **Archival Forest Green Accent (<10% surface):** `--green: oklch(47.4% 0.075 159.4)`, `--green-dark: oklch(36.7% 0.062 159.8)`, `--green-tint: oklch(92.4% 0.021 154.6)`
- **Semantic Warm Amber & Terracotta:** `--warn-bg` / `--warn-ink`, `--danger`
- **Dark Archival Table Bands:** `--camera-bg: oklch(26.1% 0.024 64.5)`, `--camera-surface: oklch(30.6% 0.026 65.1)`, `--camera-ink: oklch(97.6% 0.011 84.5)`, `--camera-accent: oklch(80.6% 0.098 156.2)`

## Typography (100% Locally Bundled — Zero External Font Requests)
- **Display & Headings:** `Source Serif 4` (600), fluid `clamp()` display scale with `-0.02em` tracking.
- **Body & UI Controls:** `Atkinson Hyperlegible` (400 / 700), fixed readable `17px–18px` body text, `14px` absolute minimum.
- **Receipts & Optional Developer Specs:** `JetBrains Mono` (500) with tabular numerals.

## Spatial & Interaction Rules
- 4px / 8px spacing scale; distinct layout topology per section (no repetitive SaaS icon card grids).
- Minimum `48px` tap targets on primary interactive controls; visible text label on every interactive button.
- Zero gradient headlines (`background-clip: text`), zero glassmorphism blur cards.
- Motion budgets: `150ms` micro-interactions, `280ms` state transitions, `500ms` reveals, full `prefers-reduced-motion` + manual Motion pause control.
