import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import { TopNav } from '../TopNav';
import { HeroSection } from '../HeroSection';
import { HeroVaultStage, shouldAnimateStage } from '../HeroVaultStage';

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

  it('falls back gracefully to a static SVG vault illustration when WebGL is unavailable', () => {
    render(<HeroVaultStage motionPaused={false} lang="en" />);
    const fallback = screen.getByTestId('hero-stage-fallback');
    expect(fallback).toBeInTheDocument();
    expect(fallback).toHaveTextContent(/Meralco Bill/i);
    expect(fallback).toHaveTextContent(/•••• •••• 0000/);
    expect(fallback).toHaveTextContent(/GCash Receipt/i);
  });

  it('only runs the Three.js animation loop when visible AND motion is not paused', () => {
    expect(shouldAnimateStage(true, false)).toBe(true);
    expect(shouldAnimateStage(false, false)).toBe(false);
    expect(shouldAnimateStage(true, true)).toBe(false);
    expect(shouldAnimateStage(false, true)).toBe(false);
  });
});
