import { COPY, type Lang } from '../data/copy';

export interface FooterProps {
  lang: Lang;
  motionPaused: boolean;
  onToggleMotion: () => void;
}

export function Footer({ lang, motionPaused, onToggleMotion }: FooterProps) {
  const t = COPY[lang].footer;
  const nav = COPY[lang].nav;

  return (
    <footer className="site-footer">
      <div className="container">
        <div className="roadmap-row" aria-label="Project roadmap">
          {t.roadmap.map((item) => (
            <span
              key={item.label}
              className={`roadmap-item ${item.live ? 'is-live' : ''}`}
            >
              <strong>{item.label}</strong> — {item.status}
            </span>
          ))}
        </div>

        <div className="footer-bottom">
          <span>{t.credit}</span>

          <div className="footer-actions">
            <button
              type="button"
              className="motion-toggle"
              aria-pressed={motionPaused}
              onClick={onToggleMotion}
            >
              {motionPaused ? nav.motionPaused : nav.motionOn}
            </button>
            <a href="#top" className="btn-secondary btn-compact">
              {t.backToTop}
            </a>
          </div>
        </div>
      </div>
    </footer>
  );
}
