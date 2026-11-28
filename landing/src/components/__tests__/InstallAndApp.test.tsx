import { forwardRef, useImperativeHandle } from 'react';
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import { RELEASE_META } from '../../data/release';

vi.mock('@remotion/player', () => ({
  Player: forwardRef(function MockPlayer(
    props: Record<string, unknown>,
    ref: React.Ref<unknown>
  ) {
    useImperativeHandle(ref, () => ({
      seekTo: vi.fn(),
      play: vi.fn(),
      pause: vi.fn(),
      addEventListener: vi.fn(),
      removeEventListener: vi.fn(),
      getCurrentFrame: () => 0,
    }));
    return (
      <div
        data-testid="mock-remotion-player"
        data-autoplay={String(props.autoPlay)}
      />
    );
  }),
}));

import { PrivacySection } from '../PrivacySection';
import { InstallHub } from '../InstallHub';
import App from '../../App';

describe('PrivacySection', () => {
  it('shows 3 plain-language privacy pillars and keeps developer details collapsed by default', async () => {
    const user = userEvent.setup();
    render(<PrivacySection lang="en" />);

    expect(screen.getByText(/zero internet access/i)).toBeInTheDocument();
    expect(screen.getByText(/clean photo gallery/i)).toBeInTheDocument();
    expect(screen.getByText(/simple one-file backups/i)).toBeInTheDocument();

    const details = screen.getByTestId('dev-details-disclosure') as HTMLDetailsElement;
    expect(details.open).toBe(false);

    await user.click(screen.getByText(/under the hood: technical details/i));
    expect(details.open).toBe(true);
    expect(screen.getByText(/83\.1 MB/i)).toBeInTheDocument();
  });
});

describe('InstallHub', () => {
  it('renders QR SVG, 4 interactive steps, and handles SHA-256 copy + clipboard fallback', async () => {
    const user = userEvent.setup();
    const writeText = vi.fn().mockResolvedValue(undefined);
    Object.defineProperty(navigator, 'clipboard', {
      configurable: true,
      value: { writeText },
    });

    const onDownloadClick = vi.fn();
    render(
      <InstallHub
        lang="en"
        apkUrl="/downloads/siloed-v1.1.0-arm64.apk"
        installPageUrl="http://localhost:4173/#install"
        downloadTriggered={false}
        onDownloadClick={onDownloadClick}
      />
    );

    const appIcon = screen.getByRole('img', { name: /siloed/i });
    expect(appIcon).toHaveAttribute('src', '/brand/siloed-icon.png');

    await waitFor(() => {
      const qr = screen.getByTestId('install-qr-box');
      expect(qr.querySelector('svg')).not.toBeNull();
    });

    expect(screen.getByText(/local preview qr/i)).toBeInTheDocument();

    const step1 = screen.getByRole('button', { name: /download the apk/i });
    expect(step1).toHaveAttribute('aria-pressed', 'false');
    await user.click(step1);
    expect(step1).toHaveAttribute('aria-pressed', 'true');

    const shaDisclosure = screen.getByTestId('sha-disclosure') as HTMLDetailsElement;
    expect(shaDisclosure.open).toBe(false);
    await user.click(screen.getByText(/verify file integrity \(sha-256\)/i));
    expect(shaDisclosure.open).toBe(true);

    await user.click(screen.getByRole('button', { name: /copy sha-256/i }));
    expect(writeText).toHaveBeenCalledWith(RELEASE_META.sha256);
    expect(await screen.findByText(/copied to clipboard/i)).toBeInTheDocument();

    // Verify graceful clipboard rejection fallback
    writeText.mockRejectedValueOnce(new Error('denied'));
    await user.click(screen.getByRole('button', { name: /copy sha-256|copied/i }));
    expect(
      await screen.findByText(/clipboard unavailable/i)
    ).toBeInTheDocument();
  });
});

describe('Full App assembly', () => {
  it('respects prefers-reduced-motion on load and switches language across all sections', async () => {
    const user = userEvent.setup();
    const originalMatchMedia = window.matchMedia;
    Object.defineProperty(window, 'matchMedia', {
      writable: true,
      value: vi.fn().mockImplementation((query: string) => ({
        matches: query.includes('prefers-reduced-motion'),
        media: query,
        onchange: null,
        addListener: vi.fn(),
        removeListener: vi.fn(),
        addEventListener: vi.fn(),
        removeEventListener: vi.fn(),
        dispatchEvent: vi.fn(),
      })),
    });

    try {
      render(<App />);

      // #top must live on the non-sticky root wrapper, never on the sticky <header>
      expect(document.querySelector('header#top')).toBeNull();
      expect(document.querySelector('div#top')).not.toBeNull();

      expect(screen.getByTestId('mock-remotion-player')).toHaveAttribute(
        'data-autoplay',
        'false'
      );

      const tagalogBtns = screen.getAllByRole('button', { name: 'Tagalog' });
      await user.click(tagalogBtns[0]);

      expect(
        screen.getByRole('heading', {
          name: /panatilihing pribado, malinaw, at offline ang mga papeles/i,
        })
      ).toBeInTheDocument();
      expect(
        screen.getByRole('heading', {
          name: /kunin ang siloed sa android phone mo/i,
        })
      ).toBeInTheDocument();
    } finally {
      Object.defineProperty(window, 'matchMedia', {
        writable: true,
        value: originalMatchMedia,
      });
    }
  });
});
