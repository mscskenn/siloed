import { forwardRef, useImperativeHandle } from 'react';
import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';

const mockSeekTo = vi.fn();
const mockPlay = vi.fn();
const mockPause = vi.fn();
const mockAddEventListener = vi.fn();
const mockRemoveEventListener = vi.fn();
let lastPlayerProps: Record<string, unknown> = {};

vi.mock('@remotion/player', () => ({
  Player: forwardRef(function MockPlayer(
    props: Record<string, unknown>,
    ref: React.Ref<unknown>
  ) {
    lastPlayerProps = props;
    useImperativeHandle(ref, () => ({
      seekTo: mockSeekTo,
      play: mockPlay,
      pause: mockPause,
      addEventListener: mockAddEventListener,
      removeEventListener: mockRemoveEventListener,
      getCurrentFrame: () => 0,
    }));
    return (
      <div
        data-testid="mock-remotion-player"
        data-autoplay={String(props.autoPlay)}
        data-lang={String((props.inputProps as { lang?: string })?.lang ?? '')}
        data-reduced-motion={String(
          (props.inputProps as { reducedMotion?: boolean })?.reducedMotion ?? ''
        )}
      />
    );
  }),
}));

import { ReelSection } from '../ReelSection';

describe('ReelSection (Remotion Player)', () => {
  it('renders 4 chapter buttons and seeks the Remotion player to each act start frame', async () => {
    const user = userEvent.setup();
    mockSeekTo.mockClear();

    render(<ReelSection lang="en" motionPaused={false} />);

    const btn1 = screen.getByRole('button', { name: /1\. snap & frame/i });
    const btn2 = screen.getByRole('button', { name: /2\. clean & straighten/i });
    const btn3 = screen.getByRole('button', { name: /3\. read & confirm/i });
    const btn4 = screen.getByRole('button', { name: /4\. lock offline/i });

    await user.click(btn2);
    expect(mockSeekTo).toHaveBeenCalledWith(270);
    expect(btn2).toHaveAttribute('aria-current', 'step');

    await user.click(btn3);
    expect(mockSeekTo).toHaveBeenCalledWith(540);
    expect(btn3).toHaveAttribute('aria-current', 'step');

    await user.click(btn4);
    expect(mockSeekTo).toHaveBeenCalledWith(810);
    expect(btn4).toHaveAttribute('aria-current', 'step');

    await user.click(btn1);
    expect(mockSeekTo).toHaveBeenCalledWith(0);
    expect(btn1).toHaveAttribute('aria-current', 'step');
  });

  it('syncs language to Remotion inputProps, respects motionPaused, and toggles Play/Pause', async () => {
    const user = userEvent.setup();
    mockPlay.mockClear();
    mockPause.mockClear();

    const { rerender } = render(<ReelSection lang="en" motionPaused={true} />);
    const player = screen.getByTestId('mock-remotion-player');
    expect(player).toHaveAttribute('data-autoplay', 'false');
    expect(player).toHaveAttribute('data-lang', 'en');
    expect(player).toHaveAttribute('data-reduced-motion', 'true');
    expect(lastPlayerProps.durationInFrames).toBe(1080);
    expect(lastPlayerProps.fps).toBe(60);

    const playBtn = screen.getByRole('button', { name: /play reel/i });
    await user.click(playBtn);
    expect(mockPlay).toHaveBeenCalledTimes(1);

    const pauseBtn = screen.getByRole('button', { name: /pause reel/i });
    await user.click(pauseBtn);
    expect(mockPause).toHaveBeenCalledTimes(1);

    rerender(<ReelSection lang="tl" motionPaused={false} />);
    expect(screen.getByTestId('mock-remotion-player')).toHaveAttribute('data-lang', 'tl');
    expect(
      screen.getByRole('button', { name: /1\. kunan at i-frame/i })
    ).toBeInTheDocument();
  });
});
