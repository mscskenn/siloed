export type Lang = 'en' | 'tl';

export interface GuideStepCopy {
  title: string;
  body: string;
}

export interface PrivacyPillarCopy {
  title: string;
  body: string;
}

export interface ReelActCopy {
  stepBadge: string;
  buttonLabel: string;
  title: string;
  body: string;
}

export interface LandingCopy {
  nav: {
    howItWorks: string;
    privacy: string;
    install: string;
    download: string;
    motionOn: string;
    motionPaused: string;
  };
  hero: {
    kicker: string;
    title: string;
    lead: string;
    primaryCta: string;
    secondaryCta: string;
    metaNote: string;
    facts: Array<{ label: string; value: string; accent?: boolean }>;
    stageLabel: string;
    stagePill: string;
    stageCaption: string;
    stagePrev: string;
    stageNext: string;
    stageControlsLabel: string;
    stageDocSelectLabel: string;
    stageDocs: [
      { id: string; shortLabel: string; fullTitle: string; subtitle: string },
      { id: string; shortLabel: string; fullTitle: string; subtitle: string },
      { id: string; shortLabel: string; fullTitle: string; subtitle: string },
    ];
  };
  reel: {
    kicker: string;
    title: string;
    lead: string;
    badge: string;
    play: string;
    pause: string;
    acts: [ReelActCopy, ReelActCopy, ReelActCopy, ReelActCopy];
  };
  cleanup: {
    kicker: string;
    title: string;
    lead: string;
    originalLabel: string;
    cleanedLabel: string;
    sliderLabel: string;
    doesTitle: string;
    doesItems: string[];
    neverTitle: string;
    neverItems: string[];
  };
  usability: {
    kicker: string;
    title: string;
    lead: string;
    points: Array<{ title: string; body: string }>;
    textNormal: string;
    textLarge: string;
    phoneTitle: string;
    phoneLock: string;
    filterAll: string;
    filter2025: string;
    filterBills: string;
    sortSuffix: string;
  };
  privacy: {
    kicker: string;
    title: string;
    lead: string;
    pillars: [PrivacyPillarCopy, PrivacyPillarCopy, PrivacyPillarCopy];
    devSummary: string;
    devExpandHint: string;
    devSizeHeading: string;
    devSecurityHeading: string;
    devSecurityBullets: string[];
  };
  install: {
    kicker: string;
    title: string;
    lead: string;
    cardTitle: string;
    cardSubtitle: string;
    compatPill: string;
    downloadBtn: string;
    downloadStarted: string;
    offlineNote: string;
    qrTitle: string;
    qrBody: string;
    qrLocalHint: string;
    shaSummary: string;
    copySha: string;
    copiedSha: string;
    copyFallback: string;
    verifyHint: string;
    guideTitle: string;
    guideSubtitle: string;
    steps: [GuideStepCopy, GuideStepCopy, GuideStepCopy, GuideStepCopy];
  };
  footer: {
    roadmap: Array<{ label: string; status: string; live?: boolean }>;
    credit: string;
    backToTop: string;
  };
}

export function formatDocCount(lang: Lang, count: number): string {
  if (lang === 'tl') {
    return `${count} dokumento`;
  }
  return count === 1 ? '1 document' : `${count} documents`;
}

export const COPY: Record<Lang, LandingCopy> = {
  en: {
    nav: {
      howItWorks: 'How it works',
      privacy: 'Privacy',
      install: 'Install APK',
      download: 'Download APK',
      motionOn: 'Motion: On',
      motionPaused: 'Motion: Paused',
    },
    hero: {
      kicker: 'Private Android Document Vault · 100% Offline',
      title: 'Keep important paper private, clear, and offline.',
      lead: 'Snap receipts, bills, and IDs with your phone. Siloed straightens each page, reads the text so you can find it in seconds, and locks everything safely on your device — with no cloud, no account, and no internet needed.',
      primaryCta: 'Download Siloed v1.1.0 APK (150.7 MB)',
      secondaryCta: 'How to Install',
      metaNote: 'Free & signed for Android 7.0+ (64-bit) · Works with Wi-Fi off after install',
      facts: [
        { label: 'Connection', value: '100% Offline', accent: true },
        { label: 'Privacy', value: 'No Cloud or Accounts' },
        { label: 'Works On', value: 'Android 7.0+' },
        { label: 'Languages', value: 'English & Tagalog' },
      ],
      stageLabel: 'Interactive 3D Document Stack',
      stagePill: 'Locked Offline',
      stageCaption:
        'Click a peeking paper, drag sideways, or use the buttons to flip through the stack. Sample documents use masked placeholder numbers only.',
      stagePrev: 'Prev',
      stageNext: 'Next',
      stageControlsLabel: 'Document stack page controls',
      stageDocSelectLabel: 'Choose a document in the stack',
      stageDocs: [
        {
          id: 'meralco',
          shortLabel: 'Meralco Bill',
          fullTitle: 'Meralco Bill',
          subtitle: 'Electric Bill · Aug 2025',
        },
        {
          id: 'gcash',
          shortLabel: 'GCash Receipt',
          fullTitle: 'GCash Receipt',
          subtitle: 'Payment · Sample-0042',
        },
        {
          id: 'warranty',
          shortLabel: 'Warranty',
          fullTitle: 'Appliance Warranty',
          subtitle: 'Warranty · 24 Months',
        },
      ],
    },
    reel: {
      kicker: 'How Siloed Works · Live Motion Walkthrough',
      title: 'From camera snap to locked vault — in seconds.',
      lead: 'Watch how an everyday bill or payment receipt goes from your table into a private, searchable vault without ever touching the internet.',
      badge: '60 fps Motion Reel',
      play: 'Play reel',
      pause: 'Pause reel',
      acts: [
        {
          stepBadge: 'STEP 1 · SNAP & FRAME',
          buttonLabel: '1. Snap & Frame',
          title: 'Finds paper edges automatically — nothing gets cut off.',
          body: 'Point your camera at a Meralco bill or GCash receipt on any table. Siloed spots the corners offline, and you can adjust them anytime.',
        },
        {
          stepBadge: 'STEP 2 · CLEAN & STRAIGHTEN',
          buttonLabel: '2. Clean & Straighten',
          title: 'Flattens angled pages while keeping colors true.',
          body: 'Crooked shots straighten neatly and shadows soften gently, while your original photo stays saved byte-for-byte untouched.',
        },
        {
          stepBadge: 'STEP 3 · READ & CONFIRM',
          buttonLabel: '3. Read & Confirm',
          title: 'Reads dates and words offline — always asks before saving.',
          body: 'Search any document later by typing a word or total. When Siloed spots a date on the page, it asks for one tap to confirm.',
        },
        {
          stepBadge: 'STEP 4 · LOCK OFFLINE',
          buttonLabel: '4. Lock Offline',
          title: 'Sealed inside your phone vault, away from your gallery.',
          body: 'Protected by your master password, hidden from screenshots, and ready whenever you need to print or share a clean copy.',
        },
      ],
    },
    cleanup: {
      kicker: 'Original Always Safe',
      title: 'Helpful cleanup. Never altered.',
      lead: 'Your original photo is always kept safely untouched. When Siloed makes a cleaner reading copy, it only straightens and gently brightens the page — it never lets AI rewrite or distort a single number.',
      originalLabel: 'Original Photo',
      cleanedLabel: 'Cleaned Copy',
      sliderLabel: 'Compare original photo and cleaned copy',
      doesTitle: 'What Siloed does',
      doesItems: [
        'Straightens crooked pages neatly',
        'Rotates sideways or upside-down shots',
        'Gently brightens dark shadows while keeping colored ink natural',
        'Keeps your untouched original one tap away',
      ],
      neverTitle: 'What Siloed never does',
      neverItems: [
        'Never invents or sharpens numbers with generative AI',
        'Never washes colored receipts into harsh black-and-white',
        'Never uploads your documents to any server',
        'Never saves a guessed date without asking you first',
      ],
    },
    usability: {
      kicker: 'Try The Interface',
      title: 'Made for real hands and comfortable reading.',
      lead: 'No cramped icons or confusing menus. Every button has clear words, comfortable spacing, and instant support for larger text and Tagalog.',
      points: [
        {
          title: 'Words on every button',
          body: 'Large, clearly labeled buttons so you never have to guess what a tiny icon does.',
        },
        {
          title: 'Instant Normal & Large text',
          body: 'Switch to larger text anytime without breaking the layout or cutting off labels.',
        },
        {
          title: 'Easy Print & Send-to-PC copies',
          body: 'Print straight from your phone or share a clean PDF copy to a computer with a clear reminder that exported copies leave the lock.',
        },
      ],
      textNormal: 'Normal',
      textLarge: 'Large (1.3×)',
      phoneTitle: 'Documents',
      phoneLock: 'Lock',
      filterAll: 'All',
      filter2025: '2025',
      filterBills: 'Bills',
      sortSuffix: 'by date on document',
    },
    privacy: {
      kicker: 'Private By Design',
      title: 'Your papers stay on your phone. Period.',
      lead: 'Siloed is built so you do not have to take privacy on faith — the app works completely offline from the moment you open it.',
      pillars: [
        {
          title: 'Zero Internet Access',
          body: 'Siloed does not even ask Android for permission to go online. No sign-ups, no cloud sync, no ads, and no background tracking.',
        },
        {
          title: 'Clean Photo Gallery',
          body: 'Photos captured in Siloed stay locked inside Siloed — never mixed into your public Camera Roll, and hidden from screenshots and app-switcher previews.',
        },
        {
          title: 'Simple One-File Backups',
          body: 'Save your entire locked vault as one portable .siloed file onto a USB drive or computer anytime, and restore it cleanly on a new phone.',
        },
      ],
      devSummary: 'Under the hood: Technical details & why the APK is 150.7 MB (for developers)',
      devExpandHint: 'Click to expand',
      devSizeHeading: 'Why 150.7 MB? Every offline tool ships inside the APK',
      devSecurityHeading: 'Verified security architecture',
      devSecurityBullets: [
        'AES-256-GCM authenticated encryption at rest (1 MiB chunks) with Argon2id key derivation',
        'Android release manifest explicitly strips INTERNET, ACCESS_NETWORK_STATE, and RECORD_AUDIO',
        'Android FLAG_SECURE screen guard and allowBackup="false" enforced by automated release tests',
        'Streamed .siloed encrypted backup archive with SHA-256 integrity manifest',
      ],
    },
    install: {
      kicker: 'Direct Android Download',
      title: 'Get Siloed on your Android phone.',
      lead: 'Download the signed installer directly below and follow the four quick steps to set up your offline vault.',
      cardTitle: 'Siloed for Android',
      cardSubtitle: 'Version 1.1.0 · 150.7 MB · Free & Offline',
      compatPill: 'Android 7.0+',
      downloadBtn: 'Download Siloed v1.1.0 APK (150.7 MB)',
      downloadStarted: 'Download started — open Siloed-v1.1.0-arm64.apk once finished to install.',
      offlineNote:
        'Works on 64-bit Android 7.0+ phones. The download includes offline scanning and text-reading tools so Siloed never needs Wi-Fi after install.',
      qrTitle: 'Viewing on a computer?',
      qrBody: 'Scan this code with your Android camera to open this download section right on your phone.',
      qrLocalHint: 'Local preview QR — set VITE_SITE_URL when deploying publicly.',
      shaSummary: 'Verify file integrity (SHA-256)',
      copySha: 'Copy SHA-256',
      copiedSha: 'Copied to clipboard',
      copyFallback: 'Clipboard unavailable — select and copy the hash above manually.',
      verifyHint: 'Compare with Get-FileHash (Windows) or sha256sum (macOS/Linux).',
      guideTitle: '4 simple steps to install',
      guideSubtitle: 'Tap each step as you go to keep track.',
      steps: [
        {
          title: 'Download the APK',
          body: 'Tap the green Download button (Wi-Fi recommended for the 150.7 MB offline package).',
        },
        {
          title: 'Open the downloaded file',
          body: 'Tap the browser notification or open Files → Downloads and select Siloed-v1.1.0-arm64.apk.',
        },
        {
          title: 'Allow installs from your browser',
          body: 'If Android asks about unknown apps, tap Settings → Allow from this source, go back, and tap Install. (If Play Protect asks, choose Install anyway.)',
        },
        {
          title: 'Create your master password',
          body: 'Open Siloed, pick English or Tagalog, set your master password, and keep your printed or written recovery key safely at home.',
        },
      ],
    },
    footer: {
      roadmap: [
        { label: 'Android App', status: 'Available Now', live: true },
        { label: 'Windows Desktop', status: 'Planned' },
        { label: 'Local Wi-Fi Sync', status: 'Planned' },
        { label: 'On-Device Auto-Filing', status: 'Planned' },
      ],
      credit: 'Built by John Kenneth Moscosa · Siloed',
      backToTop: 'Back to top',
    },
  },
  tl: {
    nav: {
      howItWorks: 'Paano gumagana',
      privacy: 'Pribasiya',
      install: 'I-install',
      download: 'I-download',
      motionOn: 'Galaw: Bukas',
      motionPaused: 'Galaw: Naka-pause',
    },
    hero: {
      kicker: 'Pribadong Android Document Vault · 100% Offline',
      title: 'Panatilihing pribado, malinaw, at offline ang mga papeles.',
      lead: 'Kunan ng litrato ang mga resibo, bill, at ID gamit ang telepono. Itinutuwid ng Siloed ang bawat pahina, binabasa ang nakasulat para madaling mahanap, at nila-lock nang ligtas sa telepono mo — walang cloud, walang account, at walang internet.',
      primaryCta: 'I-download ang Siloed v1.1.0 APK (150.7 MB)',
      secondaryCta: 'Paano I-install',
      metaNote: 'Libre para sa Android 7.0+ (64-bit) · Gumagana kahit walang Wi-Fi',
      facts: [
        { label: 'Koneksyon', value: '100% Offline', accent: true },
        { label: 'Pribasiya', value: 'Walang Cloud o Account' },
        { label: 'Gagana Sa', value: 'Android 7.0+' },
        { label: 'Wika', value: 'English at Tagalog' },
      ],
      stageLabel: 'Interactive 3D Document Stack',
      stagePill: 'Naka-lock Offline',
      stageCaption:
        'Pindutin ang nakasilip na papel, i-drag pakaliwa o pakanan, o gamitin ang mga pindutan para magpalit ng pahina. Mga sample na dokumento lamang ito.',
      stagePrev: 'Nakaraan',
      stageNext: 'Susunod',
      stageControlsLabel: 'Mga pindutan ng pahina sa stack',
      stageDocSelectLabel: 'Pumili ng dokumento sa stack',
      stageDocs: [
        {
          id: 'meralco',
          shortLabel: 'Meralco Bill',
          fullTitle: 'Meralco Bill',
          subtitle: 'Bill sa Kuryente · Ago 2025',
        },
        {
          id: 'gcash',
          shortLabel: 'GCash Receipt',
          fullTitle: 'GCash Receipt',
          subtitle: 'Bayad · Sample-0042',
        },
        {
          id: 'warranty',
          shortLabel: 'Garantiya',
          fullTitle: 'Appliance Warranty',
          subtitle: 'Garantiya · 24 Buwan',
        },
      ],
    },
    reel: {
      kicker: 'Paano Gumagana · Live Motion Walkthrough',
      title: 'Mula pagkuha ng litrato hanggang naka-lock na vault — sa ilang segundo.',
      lead: 'Panoorin kung paano nagiging malinaw, nahahanap, at naka-lock ang karaniwang bill o resibo nang hindi gumagamit ng internet.',
      badge: '60 fps Motion Reel',
      play: 'I-play ang reel',
      pause: 'I-pause ang reel',
      acts: [
        {
          stepBadge: 'HAKBANG 1 · KUNAN AT I-FRAME',
          buttonLabel: '1. Kunan at I-frame',
          title: 'Kusang nakikita ang gilid ng papel — walang napuputol.',
          body: 'Itutok lang ang camera sa Meralco bill o GCash receipt. Offline na nakikita ng Siloed ang apat na sulok at puwede mo itong ayusin anumang oras.',
        },
        {
          stepBadge: 'HAKBANG 2 · LINISIN AT ITUWID',
          buttonLabel: '2. Linisin at Ituwid',
          title: 'Pinapatag ang tabinging litrato habang natural ang kulay.',
          body: 'Natutuwid ang anggulo at bahagyang lumilinaw ang anino habang nananatiling ligtas at walang galaw ang orihinal mong litrato.',
        },
        {
          stepBadge: 'HAKBANG 3 · BASAHIN AT KUMPIRMAHIN',
          buttonLabel: '3. Basahin at Kumpirmahin',
          title: 'Binabasa ang petsa at salita offline — nagtatanong muna bago i-save.',
          body: 'Madaling hanapin ang kahit anong resibo sa pamamagitan ng pag-type ng salita o halaga. Isang pindot lang para kumpirmahin ang petsa.',
        },
        {
          stepBadge: 'HAKBANG 4 · I-LOCK OFFLINE',
          buttonLabel: '4. I-lock Offline',
          title: 'Ligtas sa pribadong vault ng telepono, hiwalay sa gallery.',
          body: 'Protektado ng master password mo, tago sa screenshot, at handang i-print o ibahagi anumang oras na kailangan mo ng kopya.',
        },
      ],
    },
    cleanup: {
      kicker: 'Laging Ligtas ang Orihinal',
      title: 'Malinaw na kopya. Walang binabago.',
      lead: 'Nananatiling buo at walang galaw ang orihinal mong litrato. Kapag gumagawa ng mas malinaw na kopya ang Siloed, itinutuwid at pinapaliwanag lang nito ang pahina — hindi kailanman nagbabago ng numero ang AI.',
      originalLabel: 'Orihinal na Litrato',
      cleanedLabel: 'Nilinis na Kopya',
      sliderLabel: 'Ihambing ang orihinal na litrato at nilinis na kopya',
      doesTitle: 'Ang ginagawa ng Siloed',
      doesItems: [
        'Itinutuwid nang maayos ang tabinging pahina',
        'Iniiikot ang nakatagilid o baligtad na litrato',
        'Bahagyang pinapaliwanag ang anino habang buo ang kulay ng tinta',
        'Laging nakatago ang orihinal na litrato isang pindot lang ang layo',
      ],
      neverTitle: 'Hindi kailanman gagawin ng Siloed',
      neverItems: [
        'Hindi nag-iimbento o nagbabago ng numero gamit ang AI',
        'Hindi ginagawang purong black-and-white ang may kulay na resibo',
        'Hindi nag-a-upload ng mga dokumento sa kahit anong server',
        'Hindi nagse-save ng hulang petsa nang hindi ka tinatanong',
      ],
    },
    usability: {
      kicker: 'Subukan ang Interface',
      title: 'Ginawa para sa madaling pindutin at malinaw na pagbabasa.',
      lead: 'Walang masikip na icon o nakakalitong menu. May malinaw na salita ang bawat pindutan, maayos ang espasyo, at madaling palakihin ang letra o lumipat sa Tagalog.',
      points: [
        {
          title: 'May salita ang bawat pindutan',
          body: 'Malalaki at malinaw na label para hindi mo na kailangang hulaan ang ibig sabihin ng maliliit na icon.',
        },
        {
          title: 'Normal at Malaking letra agad',
          body: 'Puwedeng palakihin ang teksto anumang oras nang hindi nasisira o napuputol ang screen.',
        },
        {
          title: 'Madaling mag-print o magpadala sa computer',
          body: 'Diretsong mag-print o magpadala ng malinaw na PDF sa computer, na may paalalang walang lock ang ibinahaging kopya.',
        },
      ],
      textNormal: 'Normal',
      textLarge: 'Malaki (1.3×)',
      phoneTitle: 'Mga Dokumento',
      phoneLock: 'I-lock',
      filterAll: 'Lahat',
      filter2025: '2025',
      filterBills: 'Mga Bill',
      sortSuffix: 'ayon sa petsa sa dokumento',
    },
    privacy: {
      kicker: 'Pribado Mula Simula',
      title: 'Nananatili sa telepono mo ang mga papeles. Tapos.',
      lead: 'Dinisenyo ang Siloed para gumana nang lubos na offline mula sa unang pagbukas.',
      pillars: [
        {
          title: 'Walang Internet Access',
          body: 'Hindi man lang humihingi ng pahintulot ang Siloed sa Android para kumonekta sa internet. Walang sign-up, walang cloud sync, walang ads.',
        },
        {
          title: 'Malinis ang Photo Gallery',
          body: 'Hindi napupunta sa public gallery ang mga litratong kinunan sa Siloed, at protektado ang screen laban sa screenshot at app switcher.',
        },
        {
          title: 'Simpleng Isang-File na Backup',
          body: 'I-save ang buong naka-lock mong vault bilang isang .siloed file sa USB drive o computer anumang oras, at ibalik nang maayos sa bagong telepono.',
        },
      ],
      devSummary: 'Para sa mga developer: Teknikal na detalye at bakit 150.7 MB ang APK',
      devExpandHint: 'Pindutin para buksan',
      devSizeHeading: 'Bakit 150.7 MB? Nasa loob ng APK ang lahat ng offline tools',
      devSecurityHeading: 'Naberipikang arkitektura ng seguridad',
      devSecurityBullets: [
        'AES-256-GCM encryption sa bawat file (1 MiB chunks) at Argon2id key derivation',
        'Tinanggal sa Android release manifest ang INTERNET, ACCESS_NETWORK_STATE, at RECORD_AUDIO',
        'Pinapairal ang Android FLAG_SECURE at allowBackup="false" sa bawat release test',
        'Streamed na .siloed encrypted backup na may SHA-256 integrity manifest',
      ],
    },
    install: {
      kicker: 'Direktang Android Download',
      title: 'Kunin ang Siloed sa Android phone mo.',
      lead: 'I-download ang opisyal na installer sa ibaba at sundan ang apat na simpleng hakbang.',
      cardTitle: 'Siloed para sa Android',
      cardSubtitle: 'Bersyon 1.1.0 · 150.7 MB · Libre at Offline',
      compatPill: 'Android 7.0+',
      downloadBtn: 'I-download ang Siloed v1.1.0 APK (150.7 MB)',
      downloadStarted: 'Nagsimula na ang download — buksan ang Siloed-v1.1.0-arm64.apk pagkatapos para i-install.',
      offlineNote:
        'Gumagana sa 64-bit Android 7.0+ na telepono. Kasama na sa installer ang offline scanning at text reader kaya hindi na kailangan ng Wi-Fi pagkatapos i-install.',
      qrTitle: 'Nasa computer ka ngayon?',
      qrBody: 'I-scan ang code na ito gamit ang camera ng Android phone mo para diretsong buksan ang download page sa telepono.',
      qrLocalHint: 'Local preview QR — itakda ang VITE_SITE_URL kapag naka-deploy na.',
      shaSummary: 'Suriin ang integridad ng file (SHA-256)',
      copySha: 'Kopyahin ang SHA-256',
      copiedSha: 'Nakopya na',
      copyFallback: 'Hindi ma-access ang clipboard — piliin at kopyahin nang mano-mano ang hash sa itaas.',
      verifyHint: 'Ihambing gamit ang Get-FileHash (Windows) o sha256sum (macOS/Linux).',
      guideTitle: '4 simpleng hakbang sa pag-install',
      guideSubtitle: 'Pindutin ang bawat hakbang kapag tapos na.',
      steps: [
        {
          title: 'I-download ang APK',
          body: 'Pindutin ang berdeng Download button (inirerekomenda ang Wi-Fi para sa 150.7 MB na offline installer).',
        },
        {
          title: 'Buksan ang na-download na file',
          body: 'Pindutin ang notification ng browser o buksan ang Files → Downloads at piliin ang Siloed-v1.1.0-arm64.apk.',
        },
        {
          title: 'Payagan ang browser na mag-install',
          body: 'Kung magtanong ang Android tungkol sa unknown apps, pindutin ang Settings → Allow from this source, bumalik, at pindutin ang Install.',
        },
        {
          title: 'Gumawa ng master password',
          body: 'Buksan ang Siloed, pumili ng English o Tagalog, magtakda ng master password, at itago nang ligtas sa bahay ang recovery key mo.',
        },
      ],
    },
    footer: {
      roadmap: [
        { label: 'Android App', status: 'Available Na', live: true },
        { label: 'Windows Desktop', status: 'Plano' },
        { label: 'Local Wi-Fi Sync', status: 'Plano' },
        { label: 'On-Device Auto-Filing', status: 'Plano' },
      ],
      credit: 'Ginawa ni John Kenneth Moscosa · Siloed',
      backToTop: 'Bumalik sa itaas',
    },
  },
};
