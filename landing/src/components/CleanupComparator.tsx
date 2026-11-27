import { useState } from 'react';
import { COPY, type Lang } from '../data/copy';

export interface CleanupComparatorProps {
  lang: Lang;
}

export function CleanupComparator({ lang }: CleanupComparatorProps) {
  const [splitPct, setSplitPct] = useState(54);
  const t = COPY[lang].cleanup;

  return (
    <section className="band-light section-pad" aria-labelledby="cleanup-heading">
      <div className="container split-grid">
        {/* Left: Interactive Before / After Comparison */}
        <div className="comparator-card">
          <div className="comparator-labels" data-testid="comparator-labels">
            <span className="comparator-pill-left">{t.originalLabel}</span>
            <span className="comparator-pill-right">{t.cleanedLabel}</span>
          </div>
          <div className="comparator-stage">

            {/* Base layer: Original angled photo with warm desk shadow */}
            <div className="comparator-layer" aria-hidden="true">
              <div
                style={{
                  width: '74%',
                  maxWidth: 280,
                  borderRadius: 12,
                  background: 'oklch(93% 0.028 242)',
                  border: '1.5px solid oklch(78% 0.036 242)',
                  padding: '1.15rem',
                  transform: 'rotate(-7deg) scale(0.95)',
                  boxShadow: '0 14px 28px oklch(15% 0.015 64 / 0.5)',
                  position: 'relative',
                  overflow: 'hidden',
                }}
              >
                <div
                  style={{
                    position: 'absolute',
                    inset: 0,
                    background:
                      'linear-gradient(125deg, oklch(20% 0.02 65 / 0.45) 0%, oklch(20% 0.02 65 / 0.14) 55%, transparent 80%)',
                  }}
                />
                <div style={{ position: 'relative' }}>
                  <div
                    style={{
                      fontFamily: 'var(--font-serif)',
                      fontWeight: 600,
                      fontSize: '1.05rem',
                      color: 'oklch(29% 0.03 242)',
                    }}
                  >
                    GCash Receipt
                  </div>
                  <div
                    className="mono"
                    style={{
                      fontSize: '0.82rem',
                      color: 'oklch(42% 0.03 242)',
                      marginTop: '0.5rem',
                      lineHeight: 1.7,
                    }}
                  >
                    <div>DATE: Aug 1, 2025</div>
                    <div>REF : •••• 0042</div>
                    <div style={{ fontWeight: 700, marginTop: '0.4rem' }}>
                      PHP 1,450.00
                    </div>
                  </div>
                </div>
              </div>
            </div>

            {/* Overlay clipped layer: Cleaned flattened copy */}
            <div
              className="comparator-layer comparator-cleaned"
              aria-hidden="true"
              style={{
                clipPath: `inset(0 0 0 ${splitPct}%)`,
              }}
            >
              <div
                style={{
                  width: '76%',
                  maxWidth: 286,
                  borderRadius: 12,
                  background: 'oklch(97.5% 0.015 242)',
                  border: '1.5px solid oklch(82% 0.032 242)',
                  padding: '1.2rem',
                  boxShadow: '0 10px 24px oklch(29.1% 0.029 66.8 / 0.12)',
                }}
              >
                <div
                  style={{
                    fontFamily: 'var(--font-serif)',
                    fontWeight: 600,
                    fontSize: '1.08rem',
                    color: 'oklch(24% 0.035 242)',
                  }}
                >
                  GCash Receipt
                </div>
                <div
                  className="mono"
                  style={{
                    fontSize: '0.84rem',
                    color: 'oklch(34% 0.03 242)',
                    marginTop: '0.5rem',
                    lineHeight: 1.7,
                  }}
                >
                  <div>DATE: Aug 1, 2025</div>
                  <div>REF : •••• 0042</div>
                  <div
                    style={{
                      fontWeight: 700,
                      marginTop: '0.45rem',
                      color: 'var(--green-dark)',
                    }}
                  >
                    PHP 1,450.00
                  </div>
                </div>
              </div>
            </div>

            <div
              className="comparator-divider"
              style={{ left: `${splitPct}%` }}
              aria-hidden="true"
            />
          </div>

          <div className="comparator-slider-row">
            <label htmlFor="cleanup-split-slider" className="sr-only">
              {t.sliderLabel}
            </label>
            <span style={{ fontSize: 'var(--text-min)', color: 'var(--ink-muted)' }}>
              {t.originalLabel}
            </span>
            <input
              id="cleanup-split-slider"
              className="comparator-range"
              type="range"
              min={10}
              max={90}
              value={splitPct}
              aria-label={t.sliderLabel}
              onChange={(e) => setSplitPct(Number(e.target.value))}
            />
            <span style={{ fontSize: 'var(--text-min)', color: 'var(--green-dark)', fontWeight: 700 }}>
              {t.cleanedLabel}
            </span>
          </div>
        </div>

        {/* Right: Plain-Language Promise Ledger */}
        <div>
          <p className="kicker">{t.kicker}</p>
          <h2 id="cleanup-heading" className="serif-h2">
            {t.title}
          </h2>
          <p className="lead">{t.lead}</p>

          <div className="promise-columns">
            <div className="promise-box is-does">
              <h3>{t.doesTitle}</h3>
              <ul className="promise-list">
                {t.doesItems.map((item) => (
                  <li key={item}>{item}</li>
                ))}
              </ul>
            </div>

            <div className="promise-box is-never">
              <h3>{t.neverTitle}</h3>
              <ul className="promise-list">
                {t.neverItems.map((item) => (
                  <li key={item}>{item}</li>
                ))}
              </ul>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
