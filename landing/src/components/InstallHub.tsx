import { useEffect, useState } from 'react';
import QRCode from 'qrcode';
import { COPY, type Lang } from '../data/copy';
import { RELEASE_META, isLocalPreviewUrl } from '../data/release';

export interface InstallHubProps {
  lang: Lang;
  apkUrl: string;
  installPageUrl: string;
  downloadTriggered: boolean;
  onDownloadClick: () => void;
}

export function InstallHub({
  lang,
  apkUrl,
  installPageUrl,
  downloadTriggered,
  onDownloadClick,
}: InstallHubProps) {
  const [qrSvg, setQrSvg] = useState<string>('');
  const [copyStatus, setCopyStatus] = useState<'idle' | 'copied' | 'fallback'>(
    'idle'
  );
  const [completedSteps, setCompletedSteps] = useState<Record<number, boolean>>(
    {}
  );

  const t = COPY[lang].install;
  const isLocal = isLocalPreviewUrl(installPageUrl);

  useEffect(() => {
    let active = true;
    QRCode.toString(installPageUrl, {
      type: 'svg',
      margin: 1,
      width: 120,
      color: {
        dark: '#33281c',
        light: '#fffdf9',
      },
    })
      .then((svg) => {
        if (active) setQrSvg(svg);
      })
      .catch(() => {
        if (active) setQrSvg('');
      });

    return () => {
      active = false;
    };
  }, [installPageUrl]);

  const handleCopySha = async () => {
    try {
      if (!navigator.clipboard?.writeText) {
        setCopyStatus('fallback');
        return;
      }
      await navigator.clipboard.writeText(RELEASE_META.sha256);
      setCopyStatus('copied');
    } catch {
      setCopyStatus('fallback');
    }
  };

  const toggleStep = (index: number) => {
    setCompletedSteps((prev) => ({
      ...prev,
      [index]: !prev[index],
    }));
  };

  return (
    <section
      id="install"
      className="band-light section-pad"
      aria-labelledby="install-heading"
    >
      <div className="container">
        <p className="kicker">{t.kicker}</p>
        <h2 id="install-heading" className="serif-h2">
          {t.title}
        </h2>
        <p className="lead">{t.lead}</p>

        <div className="install-grid">
          {/* Left: Direct APK Download Card */}
          <div className="download-card">
            <div className="download-card-head">
              <div className="download-app-id">
                <img
                  src={`${import.meta.env.BASE_URL}brand/siloed-icon.png`}
                  alt="Siloed Android app icon"
                  className="download-app-icon"
                  width={56}
                  height={56}
                />
                <div>
                  <h3 className="serif-h3" style={{ marginBottom: '0.15rem' }}>
                    {t.cardTitle}
                  </h3>
                  <div
                    style={{
                      fontSize: 'var(--text-min)',
                      color: 'var(--ink-muted)',
                    }}
                  >
                    {t.cardSubtitle}
                  </div>
                </div>
              </div>
              <span className="stage-pill">{t.compatPill}</span>
            </div>

            <a
              href={apkUrl}
              download={RELEASE_META.filename}
              className="btn-primary download-cta-full"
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
              <span>{t.downloadBtn}</span>
            </a>

            {downloadTriggered && (
              <div className="download-status" role="status" aria-live="polite">
                {t.downloadStarted}
              </div>
            )}

            <p className="download-note">{t.offlineNote}</p>

            {/* Desktop-to-Phone Local SVG QR Code */}
            <div className="qr-panel">
              <div
                className="qr-box"
                data-testid="install-qr-box"
                aria-label="QR code to open the Siloed install page on your phone"
                dangerouslySetInnerHTML={{ __html: qrSvg }}
              />
              <div>
                <strong style={{ display: 'block', marginBottom: '0.2rem' }}>
                  {t.qrTitle}
                </strong>
                <p
                  style={{
                    margin: 0,
                    fontSize: 'var(--text-min)',
                    color: 'var(--ink-muted)',
                  }}
                >
                  {t.qrBody}
                </p>
                {isLocal && (
                  <p
                    style={{
                      margin: '0.35rem 0 0',
                      fontSize: 'var(--text-min)',
                      color: 'var(--warn-ink)',
                    }}
                  >
                    {t.qrLocalHint}
                  </p>
                )}
              </div>
            </div>

            {/* Collapsible SHA-256 File Integrity Disclosure */}
            <details className="sha-disclosure" data-testid="sha-disclosure">
              <summary>
                <span>{t.shaSummary}</span>
                <span style={{ color: 'var(--green-dark)' }}>SHA-256</span>
              </summary>
              <div className="sha-body">
                <p className="sha-hash mono">{RELEASE_META.sha256}</p>
                <div className="sha-actions">
                  <button
                    type="button"
                    className="btn-secondary btn-compact"
                    onClick={handleCopySha}
                  >
                    {t.copySha}
                  </button>
                  <span
                    role="status"
                    aria-live="polite"
                    style={{
                      fontSize: 'var(--text-min)',
                      color:
                        copyStatus === 'fallback'
                          ? 'var(--warn-ink)'
                          : copyStatus === 'copied'
                            ? 'var(--green-dark)'
                            : 'var(--ink-muted)',
                      fontWeight: copyStatus === 'copied' ? 700 : 400,
                    }}
                  >
                    {copyStatus === 'fallback'
                      ? t.copyFallback
                      : copyStatus === 'copied'
                        ? t.copiedSha
                        : t.verifyHint}
                  </span>
                </div>
              </div>
            </details>
          </div>

          {/* Right: Friendly 4-Step Android Install Guide */}
          <div className="guide-card">
            <h3 className="serif-h3" style={{ fontSize: '1.45rem' }}>
              {t.guideTitle}
            </h3>
            <p
              style={{
                margin: 0,
                fontSize: 'var(--text-caption)',
                color: 'var(--ink-muted)',
              }}
            >
              {t.guideSubtitle}
            </p>

            <ol className="guide-steps">
              {t.steps.map((step, idx) => {
                const done = Boolean(completedSteps[idx]);
                return (
                  <li key={step.title}>
                    <button
                      type="button"
                      className="guide-step-btn"
                      aria-pressed={done}
                      onClick={() => toggleStep(idx)}
                    >
                      <span className="step-num" aria-hidden="true">
                        {done ? '✓' : idx + 1}
                      </span>
                      <span>
                        <span className="step-title">{step.title}</span>
                        <span className="step-desc">{step.body}</span>
                      </span>
                    </button>
                  </li>
                );
              })}
            </ol>
          </div>
        </div>
      </div>
    </section>
  );
}
