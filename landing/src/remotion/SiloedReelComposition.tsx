import React from 'react';
import {
  AbsoluteFill,
  Easing,
  Sequence,
  interpolate,
  spring,
  useCurrentFrame,
  useVideoConfig,
} from 'remotion';
import { COPY, type Lang } from '../data/copy';

export const REEL_FPS = 60;
export const REEL_ACT_FRAMES = 270; // 4.5s per act
export const REEL_DURATION_FRAMES = REEL_ACT_FRAMES * 4; // 1080 frames = 18s

export const REEL_ACTS = [
  { id: 0, startFrame: 0 },
  { id: 1, startFrame: 270 },
  { id: 2, startFrame: 540 },
  { id: 3, startFrame: 810 },
] as const;

export interface SiloedReelProps {
  lang: Lang;
  reducedMotion?: boolean;
}

const FONT_SERIF = '"Source Serif 4", Georgia, serif';
const FONT_SANS = '"Atkinson Hyperlegible", -apple-system, sans-serif';
const FONT_MONO = '"JetBrains Mono", monospace';

function ActCopyBlock({
  stepBadge,
  title,
  body,
  reducedMotion = false,
}: {
  stepBadge: string;
  title: string;
  body: string;
  reducedMotion?: boolean;
}) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  const enter = reducedMotion
    ? 1
    : spring({
        frame,
        fps,
        config: { damping: 18, stiffness: 120 },
      });

  const fadeOut = reducedMotion
    ? 1
    : interpolate(frame, [REEL_ACT_FRAMES - 22, REEL_ACT_FRAMES], [1, 0], {
        extrapolateLeft: 'clamp',
        extrapolateRight: 'clamp',
      });

  return (
    <div
      style={{
        display: 'flex',
        flexDirection: 'column',
        justifyContent: 'center',
        maxWidth: 530,
        opacity: enter * fadeOut,
        translate: `0px ${interpolate(enter, [0, 1], [24, 0])}px`,
      }}
    >
      <div
        style={{
          alignSelf: 'flex-start',
          padding: '8px 16px',
          borderRadius: 10,
          backgroundColor: 'rgba(127, 209, 164, 0.16)',
          border: '1px solid rgba(127, 209, 164, 0.35)',
          color: '#7fd1a4',
          fontFamily: FONT_MONO,
          fontSize: 16,
          fontWeight: 600,
          letterSpacing: '0.06em',
          marginBottom: 22,
        }}
      >
        {stepBadge}
      </div>
      <div
        style={{
          fontFamily: FONT_SERIF,
          fontSize: 44,
          fontWeight: 600,
          lineHeight: 1.15,
          letterSpacing: '-0.02em',
          color: '#fbf7f0',
          marginBottom: 18,
        }}
      >
        {title}
      </div>
      <div
        style={{
          fontFamily: FONT_SANS,
          fontSize: 22,
          lineHeight: 1.5,
          color: '#e2d6c3',
        }}
      >
        {body}
      </div>
    </div>
  );
}

function SampleMeralcoPaper({
  width = 350,
  height = 450,
  shadowOpacity = 0,
  highlightDate = false,
}: {
  width?: number;
  height?: number;
  shadowOpacity?: number;
  highlightDate?: boolean;
}) {
  return (
    <div
      style={{
        width,
        height,
        borderRadius: 18,
        backgroundColor: '#fff9ee',
        border: '2px solid #d9c5a2',
        padding: 28,
        position: 'relative',
        overflow: 'hidden',
        boxShadow: '0 24px 50px rgba(10, 7, 4, 0.45)',
        display: 'flex',
        flexDirection: 'column',
        justifyContent: 'space-between',
      }}
    >
      {shadowOpacity > 0 && (
        <div
          style={{
            position: 'absolute',
            inset: 0,
            background:
              'linear-gradient(125deg, rgba(42,34,25,0.42) 0%, rgba(42,34,25,0.12) 48%, rgba(42,34,25,0) 75%)',
            opacity: shadowOpacity,
            pointerEvents: 'none',
          }}
        />
      )}

      <div>
        <div
          style={{
            backgroundColor: '#fbebd3',
            borderRadius: 10,
            padding: '14px 16px',
            marginBottom: 18,
          }}
        >
          <div
            style={{
              fontFamily: FONT_SERIF,
              fontSize: 26,
              fontWeight: 600,
              color: '#33281c',
            }}
          >
            Meralco Bill
          </div>
          <div
            style={{
              fontFamily: FONT_MONO,
              fontSize: 13,
              color: '#7a4510',
              marginTop: 4,
            }}
          >
            ELECTRIC STATEMENT · SAMPLE
          </div>
        </div>

        <div
          style={{
            fontFamily: FONT_MONO,
            fontSize: 16,
            color: '#4b3e30',
            display: 'flex',
            flexDirection: 'column',
            gap: 12,
          }}
        >
          <div>ACCT: •••• •••• 0000</div>
          <div
            style={{
              padding: highlightDate ? '6px 10px' : '0px',
              marginLeft: highlightDate ? -10 : 0,
              borderRadius: 8,
              backgroundColor: highlightDate ? '#fbebd3' : 'transparent',
              color: highlightDate ? '#7a4510' : '#4b3e30',
              fontWeight: highlightDate ? 700 : 500,
            }}
          >
            DATE: Aug 14, 2025
          </div>
          <div>USAGE: 318 kWh</div>
        </div>
      </div>

      <div
        style={{
          backgroundColor: '#dceadf',
          borderRadius: 10,
          padding: '14px 16px',
          fontFamily: FONT_MONO,
          fontSize: 22,
          fontWeight: 700,
          color: '#1d4a35',
        }}
      >
        TOTAL PHP 3,820.50
      </div>
    </div>
  );
}

function Act1SnapAndFrame({ lang, reducedMotion = false }: { lang: Lang; reducedMotion?: boolean }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const act = COPY[lang].reel.acts[0];

  const lockProgress = reducedMotion
    ? 1
    : spring({
        frame: Math.max(0, frame - 26),
        fps,
        config: { damping: 16, stiffness: 110 },
      });

  const pad = interpolate(lockProgress, [0, 1], [34, 8]);

  return (
    <AbsoluteFill
      style={{
        flexDirection: 'row',
        alignItems: 'center',
        justifyContent: 'space-between',
        padding: '0 84px',
      }}
    >
      <ActCopyBlock
        stepBadge={act.stepBadge}
        title={act.title}
        body={act.body}
        reducedMotion={reducedMotion}
      />

      <div
        style={{
          position: 'relative',
          width: 440,
          height: 520,
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
        }}
      >
        <div style={{ rotate: '-7deg' }}>
          <SampleMeralcoPaper shadowOpacity={0.65} />
          {/* 4 animated corner handles locking onto edges */}
          <svg
            viewBox="0 0 380 480"
            style={{
              position: 'absolute',
              inset: -15,
              width: 380,
              height: 480,
              overflow: 'visible',
            }}
          >
            <rect
              x={15 - pad}
              y={15 - pad}
              width={350 + pad * 2}
              height={450 + pad * 2}
              rx="18"
              fill="none"
              stroke="#7fd1a4"
              strokeWidth="4"
              strokeDasharray={lockProgress > 0.85 ? 'none' : '12 8'}
            />
            {[
              [15 - pad, 15 - pad],
              [365 + pad, 15 - pad],
              [365 + pad, 465 + pad],
              [15 - pad, 465 + pad],
            ].map(([cx, cy], idx) => (
              <g key={idx}>
                <circle cx={cx} cy={cy} r="13" fill="#fbf7f0" stroke="#2f6b4f" strokeWidth="5" />
              </g>
            ))}
          </svg>
        </div>
      </div>
    </AbsoluteFill>
  );
}

function Act2CleanAndStraighten({ lang, reducedMotion = false }: { lang: Lang; reducedMotion?: boolean }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const act = COPY[lang].reel.acts[1];

  const warp = reducedMotion
    ? 1
    : spring({
        frame: Math.max(0, frame - 18),
        fps,
        config: { damping: 18, stiffness: 95 },
      });

  const angle = interpolate(warp, [0, 1], [-8, 0]);
  const shadow = interpolate(warp, [0, 1], [0.7, 0]);

  return (
    <AbsoluteFill
      style={{
        flexDirection: 'row',
        alignItems: 'center',
        justifyContent: 'space-between',
        padding: '0 84px',
      }}
    >
      <ActCopyBlock
        stepBadge={act.stepBadge}
        title={act.title}
        body={act.body}
        reducedMotion={reducedMotion}
      />

      <div
        style={{
          position: 'relative',
          width: 440,
          height: 520,
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
        }}
      >
        <div style={{ rotate: `${angle}deg` }}>
          <SampleMeralcoPaper shadowOpacity={shadow} />
        </div>
        <div
          style={{
            position: 'absolute',
            bottom: 14,
            padding: '10px 18px',
            borderRadius: 999,
            backgroundColor: '#2f6b4f',
            color: '#fbf7f0',
            fontFamily: FONT_SANS,
            fontSize: 17,
            fontWeight: 700,
            opacity: interpolate(warp, [0.45, 1], [0, 1], {
              extrapolateLeft: 'clamp',
              extrapolateRight: 'clamp',
            }),
          }}
        >
          {lang === 'tl' ? 'Naitago nang buo ang orihinal' : 'Original kept safely untouched'}
        </div>
      </div>
    </AbsoluteFill>
  );
}

function Act3ReadAndConfirm({ lang, reducedMotion = false }: { lang: Lang; reducedMotion?: boolean }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const act = COPY[lang].reel.acts[2];

  const scanY = interpolate(frame, [10, 125], [20, 420], {
    extrapolateLeft: 'clamp',
    extrapolateRight: 'clamp',
    easing: Easing.inOut(Easing.cubic),
  });

  const scanOpacity = reducedMotion
    ? 0
    : interpolate(frame, [10, 22, 115, 130], [0, 1, 1, 0], {
        extrapolateLeft: 'clamp',
        extrapolateRight: 'clamp',
      });

  const confirmPop = reducedMotion
    ? 1
    : spring({
        frame: Math.max(0, frame - 95),
        fps,
        config: { damping: 16, stiffness: 120 },
      });

  return (
    <AbsoluteFill
      style={{
        flexDirection: 'row',
        alignItems: 'center',
        justifyContent: 'space-between',
        padding: '0 84px',
      }}
    >
      <ActCopyBlock
        stepBadge={act.stepBadge}
        title={act.title}
        body={act.body}
        reducedMotion={reducedMotion}
      />

      <div
        style={{
          position: 'relative',
          width: 440,
          height: 520,
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
        }}
      >
        <div style={{ position: 'relative' }}>
          <SampleMeralcoPaper highlightDate={reducedMotion || frame > 72} />
          <div
            style={{
              position: 'absolute',
              left: 0,
              right: 0,
              top: scanY,
              height: 4,
              backgroundColor: '#7fd1a4',
              boxShadow: '0 0 18px #7fd1a4',
              opacity: scanOpacity,
            }}
          />
        </div>

        {/* One-tap amber confirmation card */}
        <div
          style={{
            position: 'absolute',
            bottom: 8,
            left: 16,
            right: 16,
            borderRadius: 16,
            backgroundColor: '#fbebd3',
            border: '2px solid #d9b683',
            padding: '18px 20px',
            boxShadow: '0 18px 40px rgba(0, 0, 0, 0.35)',
            opacity: confirmPop,
            translate: `0px ${interpolate(confirmPop, [0, 1], [30, 0])}px`,
          }}
        >
          <div
            style={{
              fontFamily: FONT_SANS,
              fontSize: 17,
              fontWeight: 700,
              color: '#7a4510',
              marginBottom: 10,
            }}
          >
            {lang === 'tl'
              ? 'Nakasulat sa papel: Aug 14, 2025. Ito ba ang petsa?'
              : 'The paper says Aug 14, 2025. Is this the date?'}
          </div>
          <div style={{ display: 'flex', gap: 10 }}>
            <div
              style={{
                padding: '8px 16px',
                borderRadius: 10,
                backgroundColor: '#2f6b4f',
                color: '#fbf7f0',
                fontFamily: FONT_SANS,
                fontSize: 15,
                fontWeight: 700,
              }}
            >
              {lang === 'tl' ? 'Gamitin ang Aug 14, 2025' : 'Use Aug 14, 2025'}
            </div>
          </div>
        </div>
      </div>
    </AbsoluteFill>
  );
}

function Act4LockOffline({ lang, reducedMotion = false }: { lang: Lang; reducedMotion?: boolean }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const act = COPY[lang].reel.acts[3];

  const seal = reducedMotion
    ? 1
    : spring({
        frame: Math.max(0, frame - 20),
        fps,
        config: { damping: 16, stiffness: 110 },
      });

  return (
    <AbsoluteFill
      style={{
        flexDirection: 'row',
        alignItems: 'center',
        justifyContent: 'space-between',
        padding: '0 84px',
      }}
    >
      <ActCopyBlock
        stepBadge={act.stepBadge}
        title={act.title}
        body={act.body}
        reducedMotion={reducedMotion}
      />

      <div
        style={{
          width: 440,
          height: 500,
          borderRadius: 24,
          backgroundColor: '#fbf7f0',
          border: '2px solid #cdbfa8',
          padding: 28,
          display: 'flex',
          flexDirection: 'column',
          justifyContent: 'space-between',
          boxShadow: '0 24px 60px rgba(0,0,0,0.45)',
          scale: `${interpolate(seal, [0, 1], [0.92, 1])}`,
          opacity: seal,
        }}
      >
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'space-between',
          }}
        >
          <div
            style={{
              fontFamily: FONT_SERIF,
              fontSize: 30,
              fontWeight: 600,
              color: '#33281c',
            }}
          >
            {lang === 'tl' ? 'Mga Dokumento' : 'Documents'}
          </div>
          <div
            style={{
              padding: '6px 14px',
              borderRadius: 10,
              border: '2px solid #2f6b4f',
              color: '#2f6b4f',
              fontFamily: FONT_SANS,
              fontWeight: 700,
              fontSize: 16,
            }}
          >
            {lang === 'tl' ? 'Naka-lock' : 'Locked'}
          </div>
        </div>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
          {[
            { name: 'Meralco Bill', meta: 'Aug 14, 2025 · ₱3,820.50', tint: '#fff4dd' },
            { name: 'GCash Receipt', meta: 'Aug 1, 2025 · ₱1,450.00', tint: '#e8f1fb' },
          ].map((item) => (
            <div
              key={item.name}
              style={{
                borderRadius: 14,
                border: '1.5px solid #e6dccb',
                backgroundColor: '#fffdf9',
                padding: 16,
                display: 'flex',
                alignItems: 'center',
                gap: 14,
              }}
            >
              <div
                style={{
                  width: 54,
                  height: 64,
                  borderRadius: 8,
                  backgroundColor: item.tint,
                  border: '1px solid #e6dccb',
                }}
              />
              <div>
                <div
                  style={{
                    fontFamily: FONT_SERIF,
                    fontSize: 21,
                    fontWeight: 600,
                    color: '#33281c',
                  }}
                >
                  {item.name}
                </div>
                <div
                  style={{
                    fontFamily: FONT_SANS,
                    fontSize: 16,
                    color: '#5e5141',
                    marginTop: 4,
                  }}
                >
                  {item.meta}
                </div>
              </div>
            </div>
          ))}
        </div>

        <div
          style={{
            borderRadius: 14,
            backgroundColor: '#2f6b4f',
            color: '#fbf7f0',
            padding: '15px 18px',
            textAlign: 'center',
            fontFamily: FONT_SANS,
            fontSize: 18,
            fontWeight: 700,
          }}
        >
          {lang === 'tl'
            ? '100% Offline · Ligtas sa Telepono Mo'
            : '100% Offline · Safe on Your Phone'}
        </div>
      </div>
    </AbsoluteFill>
  );
}

function ProgressTimelineBar() {
  const frame = useCurrentFrame();
  const pct = (frame / REEL_DURATION_FRAMES) * 100;
  return (
    <div
      style={{
        position: 'absolute',
        left: 0,
        right: 0,
        bottom: 0,
        height: 6,
        backgroundColor: '#352b20',
      }}
    >
      <div
        style={{
          width: `${pct}%`,
          height: '100%',
          backgroundColor: '#7fd1a4',
        }}
      />
    </div>
  );
}

export const SiloedReelComposition: React.FC<SiloedReelProps> = ({
  lang,
  reducedMotion = false,
}) => {
  return (
    <AbsoluteFill
      style={{
        backgroundColor: '#2a2219',
        color: '#fbf7f0',
      }}
    >
      <Sequence from={0} durationInFrames={REEL_ACT_FRAMES}>
        <Act1SnapAndFrame lang={lang} reducedMotion={reducedMotion} />
      </Sequence>
      <Sequence from={REEL_ACT_FRAMES} durationInFrames={REEL_ACT_FRAMES}>
        <Act2CleanAndStraighten lang={lang} reducedMotion={reducedMotion} />
      </Sequence>
      <Sequence from={REEL_ACT_FRAMES * 2} durationInFrames={REEL_ACT_FRAMES}>
        <Act3ReadAndConfirm lang={lang} reducedMotion={reducedMotion} />
      </Sequence>
      <Sequence from={REEL_ACT_FRAMES * 3} durationInFrames={REEL_ACT_FRAMES}>
        <Act4LockOffline lang={lang} reducedMotion={reducedMotion} />
      </Sequence>
      <ProgressTimelineBar />
    </AbsoluteFill>
  );
};
