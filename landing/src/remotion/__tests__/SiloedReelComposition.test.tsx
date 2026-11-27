import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';

vi.mock('remotion', async () => {
  const actual = await vi.importActual<typeof import('remotion')>('remotion');
  return {
    ...actual,
    useCurrentFrame: () => 0,
    useVideoConfig: () => ({
      fps: 60,
      width: 1280,
      height: 720,
      durationInFrames: 1080,
      id: 'SiloedReel',
      defaultProps: { lang: 'en' },
      props: { lang: 'en' },
      defaultCodec: null,
    }),
    Sequence: ({
      from,
      children,
    }: {
      from: number;
      durationInFrames: number;
      children: React.ReactNode;
    }) => (from === 0 ? <>{children}</> : null),
  };
});

import { SiloedReelComposition } from '../SiloedReelComposition';

describe('SiloedReelComposition settled paused/reducedMotion frame', () => {
  it('keeps Act 1 headline copy visible (opacity 1) at frame 0 when reducedMotion is true', () => {
    render(<SiloedReelComposition lang="en" reducedMotion={true} />);

    const badge = screen.getByText(/step 1 · snap & frame/i);
    const copyWrapper = badge.parentElement as HTMLElement;
    expect(copyWrapper.style.opacity).toBe('1');
  });
});
