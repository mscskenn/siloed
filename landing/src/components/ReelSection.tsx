import { useEffect, useRef, useState } from 'react';
import { Player, type PlayerRef } from '@remotion/player';
import { COPY, type Lang } from '../data/copy';
import {
  REEL_ACTS,
  REEL_ACT_FRAMES,
  REEL_DURATION_FRAMES,
  REEL_FPS,
  SiloedReelComposition,
} from '../remotion/SiloedReelComposition';

export interface ReelSectionProps {
  lang: Lang;
  motionPaused: boolean;
}

export function ReelSection({ lang, motionPaused }: ReelSectionProps) {
  const playerRef = useRef<PlayerRef>(null);
  const prevMotionPaused = useRef(motionPaused);
  const [activeAct, setActiveAct] = useState(0);
  const [isPlaying, setIsPlaying] = useState(!motionPaused);
  const t = COPY[lang].reel;

  useEffect(() => {
    if (prevMotionPaused.current === motionPaused) return;
    prevMotionPaused.current = motionPaused;
    setIsPlaying(!motionPaused);
    if (motionPaused) {
      playerRef.current?.pause();
    } else {
      playerRef.current?.play();
    }
  }, [motionPaused]);

  useEffect(() => {
    const player = playerRef.current;
    if (!player) return;

    const onFrameUpdate = (ev: { detail: { frame: number } }) => {
      const idx = Math.min(3, Math.floor(ev.detail.frame / REEL_ACT_FRAMES));
      setActiveAct(idx);
    };

    player.addEventListener('frameupdate', onFrameUpdate);
    return () => {
      player.removeEventListener('frameupdate', onFrameUpdate);
    };
  }, []);

  const handleSelectAct = (actIndex: number) => {
    const target = REEL_ACTS[actIndex]?.startFrame ?? 0;
    setActiveAct(actIndex);
    playerRef.current?.seekTo(target);
  };

  const handleTogglePlay = () => {
    if (isPlaying) {
      playerRef.current?.pause();
      setIsPlaying(false);
    } else {
      playerRef.current?.play();
      setIsPlaying(true);
    }
  };

  return (
    <section
      id="reel"
      className="band-dark section-pad"
      aria-labelledby="reel-heading"
    >
      <div className="container">
        <div className="reel-header">
          <div>
            <p className="kicker">{t.kicker}</p>
            <h2 id="reel-heading" className="serif-h2">
              {t.title}
            </h2>
            <p className="lead">{t.lead}</p>
          </div>
          <span
            className="mono"
            style={{
              padding: '0.4rem 0.85rem',
              borderRadius: '10px',
              background: 'var(--camera-surface)',
              border: '1px solid var(--camera-border)',
              color: 'var(--camera-ink-muted)',
              fontSize: 'var(--text-min)',
            }}
          >
            {t.badge}
          </span>
        </div>

        <div className="reel-frame">
          <div className="reel-player-wrap">
            <Player
              ref={playerRef}
              component={SiloedReelComposition}
              inputProps={{ lang, reducedMotion: motionPaused || !isPlaying }}
              durationInFrames={REEL_DURATION_FRAMES}
              compositionWidth={1280}
              compositionHeight={720}
              fps={REEL_FPS}
              loop
              autoPlay={!motionPaused}
              controls={false}
              style={{ width: '100%', height: '100%' }}
            />
          </div>

          <div className="reel-controls">
            <div className="reel-acts" role="group" aria-label="Walkthrough steps">
              {t.acts.map((act, idx) => (
                <button
                  key={act.stepBadge}
                  type="button"
                  className="reel-act-btn"
                  aria-current={activeAct === idx ? 'step' : undefined}
                  onClick={() => handleSelectAct(idx)}
                >
                  {act.buttonLabel}
                </button>
              ))}
            </div>

            <button
              type="button"
              className="reel-play-btn"
              aria-pressed={isPlaying}
              onClick={handleTogglePlay}
            >
              {isPlaying ? t.pause : t.play}
            </button>
          </div>
        </div>
      </div>
    </section>
  );
}
