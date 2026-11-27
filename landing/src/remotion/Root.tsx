import React from 'react';
import { Composition } from 'remotion';
import {
  REEL_DURATION_FRAMES,
  REEL_FPS,
  SiloedReelComposition,
  type SiloedReelProps,
} from './SiloedReelComposition';

export const RemotionRoot: React.FC = () => {
  const defaultProps: SiloedReelProps = { lang: 'en' };
  return (
    <Composition<SiloedReelProps>
      id="SiloedReel"
      component={SiloedReelComposition}
      durationInFrames={REEL_DURATION_FRAMES}
      fps={REEL_FPS}
      width={1280}
      height={720}
      defaultProps={defaultProps}
    />
  );
};
