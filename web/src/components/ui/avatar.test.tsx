import { render, screen } from '@testing-library/react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { haloMatrix } from '@/matrix/client';
import { HaloAvatar } from './avatar';

beforeEach(() => {
  vi.restoreAllMocks();
  vi.spyOn(haloMatrix, 'openMedia').mockReturnValue(new Promise(() => {}));
});

describe('HaloAvatar', () => {
  it('shows a picture that was seen before at once, and never one of somebody else', () => {
    vi.spyOn(haloMatrix, 'peekMedia').mockImplementation(({ source }) =>
      source.kind === 'plain' && source.url === 'mxc://halo.test/bob' ? { url: 'blob:bob', type: 'image/png' } : null,
    );
    const { rerender } = render(<HaloAvatar name="Bob" mxcUrl="mxc://halo.test/bob" />);
    expect(screen.getByRole('img', { name: 'Bob' })).toHaveAttribute('src', 'blob:bob');
    rerender(<HaloAvatar name="Carol" mxcUrl="mxc://halo.test/carol" />);
    expect(screen.queryByRole('img')).not.toBeInTheDocument();
  });
});
