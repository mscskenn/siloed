import { COPY, type Lang } from '../data/copy';
import { DEV_APK_BREAKDOWN } from '../data/release';

export interface PrivacySectionProps {
  lang: Lang;
}

export function PrivacySection({ lang }: PrivacySectionProps) {
  const t = COPY[lang].privacy;

  return (
    <section
      id="privacy"
      className="band-dark section-pad"
      aria-labelledby="privacy-heading"
    >
      <div className="container">
        <p className="kicker">{t.kicker}</p>
        <h2 id="privacy-heading" className="serif-h2">
          {t.title}
        </h2>
        <p className="lead">{t.lead}</p>

        <div className="privacy-pillars">
          {t.pillars.map((pillar) => (
            <article className="privacy-pillar" key={pillar.title}>
              <h3>{pillar.title}</h3>
              <p>{pillar.body}</p>
            </article>
          ))}
        </div>

        <details
          className="dev-disclosure"
          data-testid="dev-details-disclosure"
        >
          <summary>
            <span>{t.devSummary}</span>
            <span
              style={{
                fontSize: 'var(--text-min)',
                color: 'var(--camera-ink-muted)',
                fontWeight: 400,
              }}
            >
              {t.devExpandHint}
            </span>
          </summary>

          <div className="dev-disclosure-body">
            <div>
              <h3 className="serif-h3" style={{ color: 'var(--camera-ink)' }}>
                {t.devSizeHeading}
              </h3>
              <ul className="dev-list">
                {DEV_APK_BREAKDOWN.map((item) => (
                  <li className="dev-size-row" key={item.label}>
                    <span>{item.label}</span>
                    <strong className="mono" style={{ color: 'var(--camera-accent)' }}>
                      {item.size}
                    </strong>
                    <div className="dev-bar-track" aria-hidden="true">
                      <div
                        className="dev-bar-fill"
                        style={{ width: `${item.pct}%` }}
                      />
                    </div>
                  </li>
                ))}
              </ul>
            </div>

            <div>
              <h3 className="serif-h3" style={{ color: 'var(--camera-ink)' }}>
                {t.devSecurityHeading}
              </h3>
              <ul className="dev-list">
                {t.devSecurityBullets.map((line) => (
                  <li key={line}>• {line}</li>
                ))}
              </ul>
              <pre className="manifest-code">
{`<uses-permission android:name="...INTERNET"
    tools:node="remove" />
<uses-permission android:name="...ACCESS_NETWORK_STATE"
    tools:node="remove" />
android:allowBackup="false"  minSdk="24"`}
              </pre>
            </div>
          </div>
        </details>
      </div>
    </section>
  );
}
