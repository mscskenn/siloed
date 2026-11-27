import { COPY, type Lang } from '../data/copy';

export interface TopNavProps {
  lang: Lang;
  onLangChange: (lang: Lang) => void;
  motionPaused: boolean;
  onToggleMotion: () => void;
}

export function TopNav({
  lang,
  onLangChange,
  motionPaused,
  onToggleMotion,
}: TopNavProps) {
  const t = COPY[lang].nav;

  return (
    <header className="topnav">
      <div className="container topnav-inner">
        <a href="#top" className="brand-link">
          <img
            src={`${import.meta.env.BASE_URL}brand/siloed-icon.png`}
            alt="Siloed Pangolin and locked document icon"
            className="brand-icon"
            width={38}
            height={38}
          />
          <span className="brand-name">Siloed</span>
        </a>

        <nav className="topnav-links" aria-label="Primary">
          <a href="#reel">{t.howItWorks}</a>
          <a href="#privacy">{t.privacy}</a>
          <a href="#install">{t.install}</a>
        </nav>

        <div className="topnav-actions">
          <div className="segmented" role="group" aria-label="Language">
            <button
              type="button"
              aria-pressed={lang === 'en'}
              onClick={() => onLangChange('en')}
            >
              English
            </button>
            <button
              type="button"
              aria-pressed={lang === 'tl'}
              onClick={() => onLangChange('tl')}
            >
              Tagalog
            </button>
          </div>

          <button
            type="button"
            className="motion-toggle hide-mobile"
            aria-pressed={motionPaused}
            onClick={onToggleMotion}
          >
            {motionPaused ? t.motionPaused : t.motionOn}
          </button>

          <a href="#install" className="btn-primary btn-compact hide-mobile">
            {t.download}
          </a>
        </div>
      </div>
    </header>
  );
}
