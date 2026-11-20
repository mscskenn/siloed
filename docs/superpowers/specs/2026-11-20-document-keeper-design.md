# Document Keeper — Design

Date: 2026-11-20
Owner: John Kenneth Moscosa
Status: draft for John's approval. Updated 2026-11-20 with the reviewer answers (background sync, multi-page documents, deadline, main user, language, visual style).

## 0. Who and when (changes the build order in section 14)

- **Main user: John's dad, on his Android phone [decided].** John is the owner and maintainer. Users are aged 30–60, so screens must be plain and easy to read (section 6).
- **Hard deadline: the working app must be ready before November 30, 2026 [decided]**, because John's Claude subscription ends then and Claude will not be available to finish or fix anything afterwards. A smaller finished app is preferred over a larger unfinished one **[my call]**.
- **Therefore the Android app is built first and must be complete on its own [my call, John confirmed the phone must work by the 30th]**. The Windows app, sync, and AI auto-filing come after the 30th, and this document describes them fully so John or another developer can continue.
- **Language: English and Tagalog, with a switch in settings [decided].** See section 6.

Each item below is marked **[decided]** (John chose it) or **[my call]** (Claude proposed it and John did not object, or it is a builder-level default). Anything marked [my call] can be overturned.

---

## 1. Intent and why

A personal, offline-only app for keeping important documents (receipts, bills, IDs, warranties, PDFs) on John's own devices. Nothing is ever uploaded to the cloud or the internet. The app has to be properly secure because the documents are sensitive.

It is for John's personal use **[decided]**, and it will also be a **portfolio project [decided]**, which is why it includes on-device AI features.

The original idea also had a password vault. That part has been **dropped [decided]**. Claude advised that a home-made password vault carries real risk compared with a mature, audited tool (for example KeePassXC), and John chose to build only the document keeper.

## 2. Devices and platforms

| Device | OS | RAM | Role |
|---|---|---|---|
| PC | Windows | 16 GB | Full keeper; main development machine |
| Laptop | Windows | 8 GB | Full keeper |
| Android phone | Android | 8 GB | Full keeper, plus the main camera for new documents |
| iPhone 11 | iOS | — | **Not supported [my call]**: iPhone apps can only be built on a Mac, and with a free Apple account a self-installed app expires after 7 days. John has no Mac. |

- **Every device holds all documents [decided]**, kept in sync (section 8).
- **Stack: Flutter (Dart), one codebase for Windows and Android [decided]** (see section 13 for the alternatives).
- Windows version: assumed to be Windows 10 (2004 or later) or Windows 11 **[my call]**. This is needed for screen-capture blocking (section 9).

## 3. Goals

1. Import existing documents: photos (JPG, PNG, HEIC) and PDFs **[decided]**. Other files (Word, Excel and so on) are stored and synced as-is, with no cleanup and no text reading **[my call]**.
2. Capture new documents with a camera: the webcam on Windows and the phone camera inside the Android app **[decided]**. Phone captures go straight into the app's encrypted storage and **never** into the phone gallery **[decided]**, so a Google Photos backup can't pick them up.
3. For each photo, produce a **cleaned copy**: the background cut away and the text made easier to read, while **always keeping the untouched original [decided]**. See section 4 for the strict no-alteration rule.
4. On-device AI features **[decided]**:
   - **AI 1 — Document edge detection:** finds the paper's edges so the background can be cropped away.
   - **AI 2 — Text reading (OCR):** reads the text on every photo and PDF, in **English and Filipino [my call]**, and makes it searchable.
   - **AI 3 — Auto-filing:** suggests a category, source (store or issuer), date on document, and total amount. These are suggestions only: John confirms or edits each one, and nothing is saved automatically **[my call]**.
5. Browse by **where a document came from (source) and when (date) [decided]**, plus text search.
6. Sync all documents across all paired devices over the same local network, with no internet involved **[decided]**.
7. Strong security: encrypted at rest and in transit, master password, biometric unlock, and offline recovery (section 9).
8. Export a document on demand (section 10) **[decided]**.

## 4. The no-alteration rule (most important constraint)

John's words: the content and appearance of a document must **never be altered in any way**.

- The **original is stored byte-for-byte as imported or captured** and is never modified **[decided]**.
- The cleaned copy may only use **deterministic, whole-image operations [my call]**:
  - cropping to the detected document edges (this is the "background removal")
  - perspective correction (making a photo taken at an angle look flat) and rotation
  - **global** brightness, contrast and white-balance adjustment, applied evenly to the whole image
- **Forbidden in the cleaned copy [my call, follows from the rule]:**
  - any generative or AI image model touching pixels: AI upscaling, AI denoising, AI "enhance", inpainting, or text re-rendering
  - local or regional retouching (touching up parts of the image)
  - turning the image into pure black-and-white (binarization), which destroys colour logos, stamps and signatures, so the appearance changes
  - lossy compression schemes that can swap characters, such as JBIG2 "pattern matching". This is how some Xerox copiers in 2013 silently changed digits in scans.
  - storing the cleaned copy in a lossy format at a quality that visibly degrades text. Storage format is left to the builder within this rule.
- AI is allowed to **read and suggest** (where the edges are, what the text says, what the labels should be). It is **never allowed to write pixels [my call, approved in conversation]**.
- Edge detection can be wrong, so John can **adjust the four corners by hand** before the cleaned copy is saved, and can redo the cleanup later from the original **[my call]**.
- **PDFs get no image cleanup** (they are already digital), only text reading and auto-filing **[my call]**.

## 5. AI details

- These are **real trained models**, not hand-written rules, because this is an AI portfolio piece **[my call, stated in conversation]**: a trained document-segmentation model for AI 1, an ML OCR model for AI 2, and a **small language model (roughly 1 GB)** for AI 3. Rules and fuzzy matching may be used *alongside* the model (for example to check that a total looks like an amount), but not instead of it. Accepted cost: an installer of roughly 1–2 GB.
- All AI runs **fully on the device, offline**. Models ship inside the installer, and nothing is downloaded at runtime **[my call]**.
- The **same models run on every device [my call]**, so a receipt is read the same way on the phone and on the PC.
- AI work runs **one document at a time in the background [my call]** so the 8 GB laptop stays responsive during a big import.
- OCR text is stored (encrypted) alongside the document, never burned into the image.
- Auto-filing suggestions appear for confirmation. Similar source names (for example "MERCURY DRUG CORP." and "Mercury Drug Lucena") are suggested as one source, and John confirms the merge **[my call]**.
- Initial category list: Receipt, Bill, ID, Warranty, School, Other. John can edit the list **[my call]**.
- **Deferred: AI 4, asking questions about documents** (for example "How much did I spend on medicine in October?"). Decide after trying AI 1–3 **[decided]**. Note: on the 8 GB laptop this may need a smaller model or be limited to the PC.

## 6. Organization and screens

### Main screen — layout C [decided]
- Top bar: lock button, search box ("Search words on any document"), Add button (import or capture).
- Left sidebar with two sections that **work together [decided]**:
  - **Dates:** year, expandable to months, each with a count.
  - **Sources:** each source with a count.
  - Selecting both narrows to the overlap (for example Mercury Drug + 2026).
- Right side: a grid of document thumbnails showing source, date and total.
- On the phone, the sidebar collapses into a filter button above the list **[my call]**.

### Which date is used [decided]
- **Default: the date printed on the document** (read by AI 2/3, confirmed by John).
- A **setting** switches sorting and display to **date added**.
- A document with no readable date falls back to its date added.
- Both dates are always stored, so switching the setting is instant.

### Document view [my call]
- Shows the **cleaned copy by default**, with a one-tap switch to the **original**.
- Editable labels: source, date on document, date added (read-only), category, total.
- The **text the AI read** can be viewed and copied (useful for reference numbers).
- Delete (goes to trash, section 8) and Export (section 10).

### Search
- Searches the OCR text and the labels **[decided via AI 2]**.

### Visual style
- **"Warm paper" style [decided]:** cream background (#FBF7F0), deep green (#2F6B4F) for the main button, dark brown text (#33281C), serif headings (Georgia-style) over sans-serif body text, white document cards with thin warm borders. This was John's pick from three mockups; he wrote "b", which I read as the second option, and he did not object when I confirmed it.
- **Readability rules for ages 30–60 [decided: users are 30–60]:** body text at least 16 px with a setting to make all text larger; every button has a written label, never an icon alone; strong text/background contrast; large tap targets (at least 48 px); no small grey text for anything important; document colours (pink and yellow receipts) must stand out against the neutral background.

### Language [decided]
- **Every screen, message and warning is available in English and Tagalog, switchable in settings.** Default language: follows the phone's language if it is Tagalog or English, otherwise English **[my call]**.
- The Tagalog wording is written by Claude and **must be reviewed by John or his dad** before release, since a native speaker's judgment beats mine on tone and natural phrasing **[my call]**.
- Security warnings (recovery key, hint, export) must be clear in both languages, since misunderstanding them has real consequences **[my call]**.
- Language of the document text that is read by OCR is separate: English and Filipino **[decided earlier]**.

## 7. Import and capture flow [my call]

1. John imports files (single or bulk) or captures with the camera.
2. The original is encrypted and saved immediately.
3. For photos, edge detection proposes corners and John can adjust them. The cleaned copy is created under the section 4 rules.
4. OCR and auto-filing run in the background, and suggestions wait for John's confirmation. The document is usable and visible straight away, even before he confirms.
5. Bulk import of existing documents must handle many files without freezing the app, processing them one by one in the background.

### Multi-page documents [decided: yes]
- One document can have **several pages** (a 3-page bill, a long receipt photographed in two shots). Each page keeps its **own untouched original and its own cleaned copy**, and corner adjustment is per page. The labels (source, date, category, total) and the searchable text apply to the whole document.
- Pages can be added, reordered and removed within a document.
- **Export** gives either separate page files, or one PDF that holds the page images **unchanged and unresampled** (no re-processing, no recompression beyond what the container requires). John answered "yes" to this PDF approach being acceptable under the never-alter rule **[my reading of his "yes"; please confirm]**.
- Typical existing documents are photos of handwritten, carbon-copy style service receipts (for example Fung's Garment slips in pink and yellow, with a printed receipt number, a handwritten date and handwritten item lines). OCR will read the printed parts reliably (business name, receipt number) and handwriting only unreliably, so search by receipt number works well and search by handwritten words is hit-and-miss. Every auto-read value is a suggestion the user can correct.

## 8. Sync [decided unless marked]

- **Every device holds all documents** and syncs whenever two paired devices are on the **same network [decided]**. Internet is never used; there are no relay servers.
- **Pairing [my call]:** a one-time QR code scan between devices. Only paired devices can sync. A stranger's device on the same Wi-Fi (school, café) cannot connect or see anything.
- Data is **encrypted in transit**, and devices authenticate each other **[my call]**.
- Sync is **automatic** when paired devices see each other **[my call]**.
- **Background sync [decided]:** sync continues while the app is locked or closed. Records are therefore encrypted individually, with only the minimum needed to merge and expire (IDs and timestamps) left readable, so a locked device can store and merge data it cannot read. Android shows a small ongoing notification; Windows keeps a tray icon. The cost is slightly more phone battery use.
- Because this decision shapes storage, **Phase 1 must already use per-record encryption and an ID/timestamp scheme designed for later sync**, even though sync itself ships after November 30 **[my call, to avoid reworking storage]**.
- **Conflicts [my call]:** documents are never edited (originals are immutable, and cleaned copies are only regenerated from the original), so the only possible clash is labels edited on two devices before they sync. The **most recent edit wins**.
- **Deletion [my call]:** a deleted document goes to a **trash bin on every device for 30 days**, then is permanently removed everywhere.
- **Lost device [my call]:** from any other device John can **remove the lost device**, after which it receives nothing new. There is **no remote wipe** (impossible without the internet). What is already on the lost device stays encrypted.
- Note: some networks (often school or public Wi-Fi) block devices from talking to each other, so sync may not work there. Home Wi-Fi, or the laptop joining the phone's hotspot, works with no internet needed.
- Bonus: copies on several devices mean a single dead device does not lose the collection. This is **not a backup** against deletions, because deletions sync after the 30-day trash.

## 8a. Backup [decided: included in the first version; design approved by John on 2026-11-20]

Until sync ships, the dad's phone is the **only copy** of every document. If it is lost, broken or reset, everything is gone, and the recovery key cannot help because the data itself is gone. Proposal **[my call, not yet approved]**: an **encrypted backup file** the app can create on demand, containing everything, readable only with the master password or the recovery key. It can be saved to a USB drive or the PC, and because it is encrypted it is also safe to keep anywhere John chooses. Restore from the file on a new phone. Open questions for John: whether to include this in Phase 1 (recommended), and how often to remind the dad to make one (proposal: a monthly reminder).

## 9. Security

- **Master password** to open the app. It is the same on all devices **[my call]**.
- **Everything encrypted at rest [my call]:** originals, cleaned copies, thumbnails, OCR text, labels and the database. Someone who copies the app's folder can read nothing.
- The key comes from the master password via a modern, memory-hard key derivation function **[my call]**. Exact algorithm and parameters are left to the builder, using current best practice.
- **Never write decrypted files to disk** (temporary files included), except an explicit export **[my call]**.
- **Biometric unlock [decided via recovery choice]:** fingerprint on Android and Windows Hello on the PC and laptop (PIN, fingerprint or face, depending on hardware).
  - **Critical [my call]:** biometrics must **cryptographically protect the key** (Android Keystore; Windows Hello key credentials). A simple "yes/no it's you" prompt guarding a key stored elsewhere is **not acceptable**. Flutter's standard plugin on Windows only gives a yes/no answer, so custom Windows code is needed here.
- **Auto-lock [my call]:** the phone locks after about 1–2 minutes unused; the desktop locks after a builder-chosen idle time, also changeable in settings.
- **Screenshots and screen recording blocked [my call, John did not object]:** Android screens appear black in screenshots; on Windows the app window is hidden from capture tools. Reason: Android screenshots land in the gallery and can be uploaded by Google Photos.
  - Portfolio note **[my call]:** a **developer/demo build** may allow screenshots so John can make portfolio images and videos, using **sample documents only**. His real build always blocks them.
- **No network access** except local sync between paired devices. No telemetry, crash reporting, analytics or update checks **[my call, follows from offline-only]**.
- Copied OCR text: clipboard handling is left to the builder (for example, clear it after a short time).

### Recovery if the master password is forgotten [decided: options 2, 1 and 5]
1. **Trusted device:** on any device John can unlock with fingerprint or Windows Hello, he can set a new master password, which then syncs to his other devices.
2. **Printed recovery key:** shown **once** at first setup, for John to write down or print and keep somewhere safe. It can unlock the keeper and set a new password. Anyone who finds it can get in.
3. **Password hint:** optional, shown on the lock screen. **Anyone who opens the app can read it**, so the screen where it's written warns that it must make sense only to John.

Not offered: security questions (answers are guessable from social media).

## 10. Export [decided: option 2, export on demand]

- John chooses a document, picks **original or cleaned**, and confirms.
- **Windows:** save a normal copy to a chosen folder, or print.
- **Android:** save to Files, or open Android's share menu (Messenger, email and so on) **[my call]**.
- Every export warns that the exported copy is **unprotected**, and that anything sent through other apps leaves the device.

## 11. Non-goals

- Password vault (dropped).
- iPhone app.
- Cloud backup, cloud sync, or any internet feature.
- Multiple users or shared vaults.
- Remote wipe.
- Cleanup or OCR for Word/Excel/other files.
- AI 4, question answering (deferred, not cancelled).

## 12. Anti-goals (failure even if everything else works)

- Any change to the content or appearance of a document beyond section 4's allowed operations.
- Any data leaving the devices except through an explicit export or local sync between paired devices.
- Any document, thumbnail, text or label readable without unlocking.
- AI saving labels without John's confirmation.
- Decrypted copies left behind on disk or in the phone gallery.
- A stranger on the same network being able to pair or read anything.

## 13. Approaches considered

| Approach | Trade-offs | Outcome |
|---|---|---|
| **A. Flutter (Dart), one codebase for Windows + Android** | John already builds Byahero in Flutter. One codebase for all three devices. Mature Android and Windows support. Official biometric plugin covers Android and Windows (but Windows is yes/no only, so custom code is needed for key protection). Dart is less of a web showcase. Image/AI work goes through native libraries. | **Chosen** |
| B. Tauri (Rust core + React/TypeScript UI) | Web skills, strong Rust core for crypto and sync, small installers. But: learning Rust on a security-critical project, younger Android support, official biometric plugin is Android/iOS only, and Rust builds are slow on the 8 GB laptop. | Not chosen |
| Two native apps (C#/.NET + Kotlin) | Everything built twice; two sync implementations must match exactly. | Dropped |
| Electron | Heavy installers; the bundled web engine gives attackers more to target in an app holding sensitive files. | Dropped |

The 8 GB laptop does not favour either A or B for running the app, since AI models dominate memory and are the same in both. It leans slightly to A because Rust compiles are heavy. Development is done mostly on the 16 GB PC, with a **real Android phone over USB instead of an emulator [my call]**.

## 14. Build order [my call, driven by the November 30 deadline and John's confirmation that the phone must work first]

**Phase 1 — Android app, complete on its own. Must be finished and tested on a real phone before November 30:**
- Security: master password, encryption of everything, fingerprint unlock that protects the key (Android Keystore), recovery by trusted device (fingerprint then set a new password) and by printed recovery key, password hint, auto-lock, screenshot blocking.
- Adding documents: in-app camera, importing existing photos and PDFs, **multiple pages per document** (see section 7).
- Cleanup: edge detection (AI 1) with manual corner adjustment, under the section 4 rules.
- Finding documents: text reading (AI 2) for search in English and Filipino, layout C with the phone's filter button, the date setting, document view, trash, export/share.
- English and Tagalog, warm paper style, readability rules.
- A **handover guide** so John can build, install, update and maintain the app himself without Claude.
- **Backup:** see section 8a. Required before release, because with only one device there is no second copy.

**Phase 2 — after November 30:** Windows app (laptop webcam capture, Windows Hello key protection, same screens).
**Phase 3 — after November 30:** background sync across devices (section 8).
**Phase 4 — after November 30:** AI 3 auto-filing, then AI 4 if John wants it.

Because AI 3 is deferred, in Phase 1 the source, date on document, category and total are **typed by the user**, with the date field pre-filled from the OCR text when a date pattern is found, only as a suggestion to confirm **[my call]**.

## 15. Left to the builder

- Exact Flutter packages, native libraries and AI models (must be offline, bundled, and meet section 4).
- Key derivation algorithm and parameters; encryption scheme; how the master password, recovery key and biometric keys wrap the data key.
- Database and storage layout.
- Sync protocol, device discovery, and transport.
- Storage format of the cleaned copy (within section 4).
- Desktop auto-lock default and clipboard handling.
- Thumbnail generation.
- Testing approach, including test fixtures that prove the original is unchanged byte-for-byte and the cleaned copy uses only allowed operations.

## 16. Execution method [decided, 2026-11-20]

The plan is carried out with **subagent-driven development**: a fresh subagent implements each task and a fresh reviewer checks it before the next task starts, followed by a whole-branch review at the end. Chosen because the encryption, key-protection and original-preserved tasks are depended on by almost everything after them, and a late bug would leave no time to fix before the November 30 deadline.

## 17. AI models [decided, 2026-11-20]

Free, pretrained, permissively licensed models are used (chosen in Task 1 of the plan). **Training a model from scratch is out of scope before November 30** (no labeled data and no GPU). Fine-tuning on John's own photos is a possible later improvement.
