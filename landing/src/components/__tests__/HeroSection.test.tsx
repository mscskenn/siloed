import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import { TopNav } from '../TopNav';
import { HeroSection } from '../HeroSection';
import {
  HeroVaultStage,
  STACK_SLOTS,
  computeCardTransitionPose,
  computeStackSlot,
  shouldAnimateStage,
} from '../HeroVaultStage';

describe('TopNav', () => {
  it('renders the official Pangolin icon, wordmark, language toggle, and motion control', async () => {
    const user = userEvent.setup();
    const onLangChange = vi.fn();
    const onToggleMotion = vi.fn();

    render(
      <TopNav
        lang="en"
        onLangChange={onLangChange}
        motionPaused={false}
        onToggleMotion={onToggleMotion}
      />
    );

    const icon = screen.getByRole('img', { name: /siloed/i });
    expect(icon).toHaveAttribute('src', '/brand/siloed-icon.png');
    expect(screen.getByText('Siloed')).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: 'Tagalog' }));
    expect(onLangChange).toHaveBeenCalledWith('tl');

    await user.click(screen.getByRole('button', { name: /motion: on/i }));
    expect(onToggleMotion).toHaveBeenCalledTimes(1);

    // Every button must have a visible text label (Siloed Hard Rule #1)
    const buttons = screen.getAllByRole('button');
    for (const btn of buttons) {
      expect(btn.textContent?.trim().length).toBeGreaterThan(0);
    }
  });
});

describe('HeroSection & HeroVaultStage', () => {
  it('renders bilingual hero copy and wires the primary APK download link', async () => {
    const user = userEvent.setup();
    const onDownloadClick = vi.fn();

    const { rerender } = render(
      <HeroSection
        lang="en"
        motionPaused={false}
        apkUrl="/downloads/siloed-v1.1.0-arm64.apk"
        onDownloadClick={onDownloadClick}
      />
    );

    expect(
      screen.getByRole('heading', {
        name: /keep important paper private, clear, and offline/i,
      })
    ).toBeInTheDocument();

    const downloadLink = screen.getByRole('link', { name: /download siloed v1\.1\.0 apk/i });
    expect(downloadLink).toHaveAttribute('href', '/downloads/siloed-v1.1.0-arm64.apk');
    expect(downloadLink).toHaveAttribute('download', 'Siloed-v1.1.0-arm64.apk');

    await user.click(downloadLink);
    expect(onDownloadClick).toHaveBeenCalledTimes(1);

    rerender(
      <HeroSection
        lang="tl"
        motionPaused={false}
        apkUrl="/downloads/siloed-v1.1.0-arm64.apk"
        onDownloadClick={onDownloadClick}
      />
    );
    expect(
      screen.getByRole('heading', {
        name: /panatilihing pribado, malinaw, at offline ang mga papeles/i,
      })
    ).toBeInTheDocument();
  });

  it('falls back gracefully to an interactive fanned vault stack when WebGL is unavailable', async () => {
    const user = userEvent.setup();
    render(<HeroVaultStage motionPaused={false} lang="en" />);
    const fallback = screen.getByTestId('hero-stage-fallback');
    expect(fallback).toBeInTheDocument();
    expect(fallback).toHaveTextContent(/Meralco Bill/i);
    expect(fallback).toHaveTextContent(/•••• •••• 0000/);
    expect(fallback).toHaveTextContent(/GCash Receipt/i);
    expect(fallback).toHaveTextContent(/Appliance Warranty/i);

    const status = screen.getByTestId('stage-active-status');
    expect(status).toHaveTextContent('1 / 3');
    expect(status).toHaveTextContent('Meralco Bill');

    // Next button cycles 1 -> 2 -> 3 -> 1
    await user.click(screen.getByRole('button', { name: /next/i }));
    expect(status).toHaveTextContent('2 / 3');
    expect(status).toHaveTextContent('GCash Receipt');
    expect(fallback).toHaveAttribute('data-active-index', '1');

    await user.click(screen.getByRole('button', { name: /next/i }));
    expect(status).toHaveTextContent('3 / 3');
    expect(status).toHaveTextContent('Appliance Warranty');

    // Prev button goes 3 -> 2
    await user.click(screen.getByRole('button', { name: /prev/i }));
    expect(status).toHaveTextContent('2 / 3');
    expect(status).toHaveTextContent('GCash Receipt');

    // Direct tab selection jumps to Meralco Bill
    await user.click(screen.getByRole('button', { name: /^meralco bill$/i }));
    expect(status).toHaveTextContent('1 / 3');
    expect(status).toHaveTextContent('Meralco Bill');

    // Keyboard navigation on the stage viewport
    const region = screen.getByRole('region', { name: /interactive 3d document stack/i });
    region.focus();
    await user.keyboard('{ArrowRight}');
    expect(status).toHaveTextContent('2 / 3');
    await user.keyboard('{ArrowLeft}');
    expect(status).toHaveTextContent('1 / 3');

    // Clicking a peeking card underneath brings it to the front
    const warrantyCard = screen.getByRole('button', { name: /03 · warranty/i });
    await user.click(warrantyCard);
    expect(status).toHaveTextContent('3 / 3');
    expect(status).toHaveTextContent('Appliance Warranty');
  });

  it('computes collision-free 3D card transition arcs across all stack slots', () => {
    expect(computeStackSlot(0, 0)).toBe(0);
    expect(computeStackSlot(1, 0)).toBe(1);
    expect(computeStackSlot(2, 0)).toBe(2);
    expect(computeStackSlot(0, 1)).toBe(2);

    // Endpoints match exact target slots
    const startPose = computeCardTransitionPose(0, 2, 0, 1);
    const endPose = computeCardTransitionPose(0, 2, 1, 1);
    expect(startPose.x).toBeCloseTo(STACK_SLOTS[0].x, 4);
    expect(endPose.x).toBeCloseTo(STACK_SLOTS[2].x, 4);

    // Mid-transition (p=0.5) on Next: outgoing front card swings left and maintains strict z separation
    const outgoingMid = computeCardTransitionPose(0, 2, 0.5, 1);
    const incomingMid = computeCardTransitionPose(1, 0, 0.5, 1);
    const backMid = computeCardTransitionPose(2, 1, 0.5, 1);
    expect(outgoingMid.x).toBeLessThan(STACK_SLOTS[0].x - 0.5);
    expect(Math.abs(outgoingMid.z - incomingMid.z)).toBeGreaterThan(0.25);
    expect(Math.abs(outgoingMid.z - backMid.z)).toBeGreaterThan(0.25);
  });

  it('only runs the Three.js animation loop when visible AND motion is not paused', () => {
    expect(shouldAnimateStage(true, false)).toBe(true);
    expect(shouldAnimateStage(false, false)).toBe(false);
    expect(shouldAnimateStage(true, true)).toBe(false);
    expect(shouldAnimateStage(false, true)).toBe(false);
  });
});
