import { fireEvent, render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import { CleanupComparator } from '../CleanupComparator';
import { PhonePreview } from '../PhonePreview';

describe('CleanupComparator', () => {
  it('updates the split slider and shows plain-language does/never promises', () => {
    render(<CleanupComparator lang="en" />);

    expect(
      screen.getByRole('heading', { name: /helpful cleanup\. never altered\./i })
    ).toBeInTheDocument();

    const slider = screen.getByRole('slider', {
      name: /compare original photo and cleaned copy/i,
    }) as HTMLInputElement;
    expect(slider.value).toBe('54');

    fireEvent.change(slider, { target: { value: '80' } });
    expect(slider.value).toBe('80');

    expect(screen.getByText(/what siloed does/i)).toBeInTheDocument();
    expect(screen.getByText(/what siloed never does/i)).toBeInTheDocument();
    expect(screen.getByText(/never invents or sharpens numbers/i)).toBeInTheDocument();
    expect(screen.getByTestId('comparator-labels')).toBeInTheDocument();
  });
});

describe('PhonePreview', () => {
  it('filters sample documents, updates EN/TL counts, and switches to 1.3x text scale', async () => {
    const user = userEvent.setup();
    const onLangChange = vi.fn();

    const { rerender } = render(
      <PhonePreview lang="en" onLangChange={onLangChange} />
    );

    expect(screen.getByText('Meralco Bill')).toBeInTheDocument();
    expect(screen.getByText('GCash Receipt')).toBeInTheDocument();
    expect(screen.getByText('Appliance Warranty')).toBeInTheDocument();
    expect(screen.getByText(/3 documents/i)).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: 'Bills' }));
    expect(screen.getByText('Meralco Bill')).toBeInTheDocument();
    expect(screen.queryByText('GCash Receipt')).not.toBeInTheDocument();
    expect(screen.getByText(/1 document ·/i)).toBeInTheDocument();

    const viewport = screen.getByTestId('phone-preview-viewport');
    expect(viewport).toHaveAttribute('data-text-scale', 'normal');
    await user.click(screen.getByRole('button', { name: /large \(1\.3×\)/i }));
    expect(viewport).toHaveAttribute('data-text-scale', 'large');

    rerender(<PhonePreview lang="tl" onLangChange={onLangChange} />);
    await user.click(screen.getByRole('button', { name: 'Lahat' }));
    expect(screen.getByText(/3 dokumento/i)).toBeInTheDocument();
  });
});
