import { COPY, type Lang } from '../data/copy';
import { RELEASE_META } from '../data/release';
import { HeroVaultStage } from './HeroVaultStage';

export interface HeroSectionProps {
  lang: Lang;
  motionPaused: boolean;
  apkUrl: string;
  onDownloadClick: () => void;
}

export function HeroSection({
  lang,
  motionPaused,
  apkUrl,
  onDownloadClick,
}: HeroSectionProps) {
  const t = COPY[lang].hero;

  return (
    <section className="band-light section-pad" aria-labelledby="hero-heading">
      <div className="container hero-grid">
        <div>
          <p className="kicker">{t.kicker}</p>
          <h1 id="hero-heading" className="serif-h1">
            {t.title}
          </h1>
          <p className="lead">{t.lead}</p>

          <div className="hero-cta-row">
            <a
              href={apkUrl}
              download={RELEASE_META.filename}
              className="btn-primary"
              onClick={onDownloadClick}
            >
              <svg
                width="20"
                height="20"
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                strokeWidth="2.2"
                strokeLinecap="round"
                strokeLinejoin="round"
                aria-hidden="true"
              >
                <path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4" />
                <polyline points="7 10 12 15 17 10" />
                <line x1="12" y1="15" x2="12" y2="3" />
              </svg>
              <span>{t.primaryCta}</span>
            </a>

            <a href="#install" className="btn-secondary">
              {t.secondaryCta}
            </a>
          </div>

          <p className="hero-meta-note">{t.metaNote}</p>

          <dl className="hero-facts">
            {t.facts.map((fact) => (
              <div className="hero-fact" key={fact.label}>
                <dt>{fact.label}</dt>
                <dd className={fact.accent ? 'is-accent' : undefined}>
                  {fact.value}
                </dd>
              </div>
            ))}
          </dl>
        </div>

        <HeroVaultStage motionPaused={motionPaused} lang={lang} />
      </div>
    </section>
  );
}
