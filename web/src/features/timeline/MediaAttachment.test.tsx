import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { MediaSource } from '@/matrix/attachments';
import { haloMatrix } from '@/matrix/client';
import { MediaError } from '@/matrix/mediaCache';
import { MediaAttachment } from './MediaAttachment';

const media: MediaSource = { kind: 'plain', url: 'mxc://example.org/a' };
const opened = (type: string, release = vi.fn()) => ({ url: 'blob:a', type, release });

beforeEach(() => void vi.restoreAllMocks());

describe('MediaAttachment', () => {
  it('shows an image, and releases it when it leaves the screen', async () => {
    const release = vi.fn();
    const open = vi.spyOn(haloMatrix, 'openMedia').mockResolvedValue(opened('image/png', release));
    const { rerender, unmount } = render(<MediaAttachment msgtype="m.image" media={media} body="cat.png" mimetype="image/png" />);
    expect(await screen.findByRole('img', { name: 'cat.png' })).toHaveAttribute('src', 'blob:a');

    rerender(<MediaAttachment msgtype="m.image" media={{ ...media }} body="cat.png" mimetype="image/png" />);
    expect(open).toHaveBeenCalledTimes(1);
    expect(release).not.toHaveBeenCalled();
    unmount();
    expect(release).toHaveBeenCalledOnce();
  });

  it('offers a file with an unsafe type as a download, even in an image message', async () => {
    vi.spyOn(haloMatrix, 'openMedia').mockResolvedValue(opened('application/octet-stream'));
    render(<MediaAttachment msgtype="m.image" media={media} body="logo.svg" mimetype="image/svg+xml" />);
    expect(await screen.findByRole('link')).toHaveAttribute('download', 'logo.svg');
    expect(screen.queryByRole('img')).not.toBeInTheDocument();
  });

  it('has no link before the file is ready', () => {
    vi.spyOn(haloMatrix, 'openMedia').mockReturnValue(new Promise(() => {}));
    render(<MediaAttachment msgtype="m.file" media={media} body="plan.pdf" />);
    expect(screen.getByText(/Loading…/)).toBeInTheDocument();
    expect(screen.queryByRole('link')).not.toBeInTheDocument();
  });

  it('shows nothing of a file that cannot be decrypted', async () => {
    vi.spyOn(haloMatrix, 'openMedia').mockRejectedValue(new MediaError('undecryptable'));
    render(<MediaAttachment msgtype="m.image" media={{ kind: 'invalid' }} body="cat.png" />);
    expect(await screen.findByText("This file couldn't be decrypted.")).toBeInTheDocument();
    expect(screen.queryByRole('img')).not.toBeInTheDocument();
    expect(screen.queryByRole('link')).not.toBeInTheDocument();
    expect(screen.queryByRole('button')).not.toBeInTheDocument();
  });

  it('retries a failed download, and loads a large file only when asked', async () => {
    const open = vi.spyOn(haloMatrix, 'openMedia')
      .mockRejectedValueOnce(new MediaError('unavailable'))
      .mockRejectedValueOnce(new MediaError('needsConfirmation'))
      .mockResolvedValueOnce(opened('application/octet-stream'));
    render(<MediaAttachment msgtype="m.file" media={media} body="film.zip" size={80 * 1024 * 1024} />);
    await userEvent.click(await screen.findByRole('button', { name: 'Retry' }));
    expect(await screen.findByText('Large file · 80.0 MB')).toBeInTheDocument();
    expect(open.mock.calls.map(([request]) => request.allowLarge)).toEqual([false, false]);
    await userEvent.click(screen.getByRole('button', { name: 'Load file' }));
    expect(await screen.findByRole('link')).toBeInTheDocument();
    expect(open).toHaveBeenLastCalledWith(expect.objectContaining({ allowLarge: true }));
  });

  it('renders media caption visibly when filename differs from body and uses filename for downloads', async () => {
    vi.spyOn(haloMatrix, 'openMedia').mockResolvedValue(opened('image/png'));
    const { unmount } = render(
      <MediaAttachment msgtype="m.image" media={media} body="Sunset at the pier" filename="sunset.png" mimetype="image/png" />,
    );
    expect(await screen.findByText('Sunset at the pier')).toBeInTheDocument();
    unmount();

    vi.spyOn(haloMatrix, 'openMedia').mockResolvedValue(opened('application/pdf'));
    render(
      <MediaAttachment msgtype="m.file" media={media} body="Q4 report" filename="q4.pdf" mimetype="application/pdf" />,
    );
    const link = await screen.findByRole('link');
    expect(link).toHaveAttribute('download', 'q4.pdf');
    expect(screen.getByText('Q4 report')).toBeInTheDocument();
  });

  it('omits caption text when filename matches body', async () => {
    vi.spyOn(haloMatrix, 'openMedia').mockResolvedValue(opened('image/png'));
    render(<MediaAttachment msgtype="m.image" media={media} body="same.png" filename="same.png" mimetype="image/png" />);
    expect(await screen.findByRole('img', { name: 'same.png' })).toBeInTheDocument();
    expect(screen.queryByText('same.png')).not.toBeInTheDocument();
  });
});
