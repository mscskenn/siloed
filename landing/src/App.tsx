import { useMemo, useState } from 'react';
import { type Lang } from './data/copy';
import { resolveApkUrl, resolveInstallPageUrl } from './data/release';
import { TopNav } from './components/TopNav';
import { HeroSection } from './components/HeroSection';
import { ReelSection } from './components/ReelSection';
import { CleanupComparator } from './components/CleanupComparator';
import { PhonePreview } from './components/PhonePreview';
import { PrivacySection } from './components/PrivacySection';
import { InstallHub } from './components/InstallHub';
import { Footer } from './components/Footer';

function getInitialReducedMotion(): boolean {
  if (typeof window === 'undefined' || !window.matchMedia) return false;
  return window.matchMedia('(prefers-reduced-motion: reduce)').matches;
}

export default function App() {
  const [lang, setLang] = useState<Lang>('en');
  const [motionPaused, setMotionPaused] = useState<boolean>(getInitialReducedMotion);
  const [downloadTriggered, setDownloadTriggered] = useState<boolean>(false);

  const apkUrl = useMemo(
    () =>
      resolveApkUrl({
        DEV: import.meta.env.DEV,
        VITE_APK_URL: import.meta.env.VITE_APK_URL,
      }),
    []
  );

  const installPageUrl = useMemo(() => {
    const origin =
      typeof window !== 'undefined' ? window.location.origin : 'https://siloed.app';
    const pathname =
      typeof window !== 'undefined' ? window.location.pathname : '/';
    return resolveInstallPageUrl(origin, pathname, import.meta.env.VITE_SITE_URL);
  }, []);

  const handleToggleMotion = () => setMotionPaused((prev) => !prev);
  const handleDownloadClick = () => setDownloadTriggered(true);

  return (
    <div id="top" data-motion={motionPaused ? 'paused' : 'active'}>
      <TopNav
        lang={lang}
        onLangChange={setLang}
        motionPaused={motionPaused}
        onToggleMotion={handleToggleMotion}
      />

      <main>
        <HeroSection
          lang={lang}
          motionPaused={motionPaused}
          apkUrl={apkUrl}
          onDownloadClick={handleDownloadClick}
        />

        <ReelSection lang={lang} motionPaused={motionPaused} />

        <CleanupComparator lang={lang} />

        <PhonePreview lang={lang} onLangChange={setLang} />

        <PrivacySection lang={lang} />

        <InstallHub
          lang={lang}
          apkUrl={apkUrl}
          installPageUrl={installPageUrl}
          downloadTriggered={downloadTriggered}
          onDownloadClick={handleDownloadClick}
        />
      </main>

      <Footer
        lang={lang}
        motionPaused={motionPaused}
        onToggleMotion={handleToggleMotion}
      />
    </div>
  );
}
