import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { MediaSource } from '@/matrix/attachments';
import { haloMatrix } from '@/matrix/client';
import { MediaError } from '@/matrix/mediaCache';
import { FormattedText } from './FormattedText';
import { LocationCard } from './LocationCard';
import { StickerMessage } from './StickerMessage';
import { InThread, ThreadReplies } from './ThreadMarkers';

beforeEach(() => void vi.restoreAllMocks());

describe('FormattedText', () => {
  it('shows the formatting, or the plain text when there is none to show', () => {
    const { container, rerender } = render(<FormattedText html="<p>Hi <strong>you</strong></p><ul><li>one</li></ul>" body="plain" />);
    expect(screen.getByText('you').tagName).toBe('STRONG');
    expect(screen.getByRole('listitem')).toHaveTextContent('one');
    rerender(<FormattedText html="<script>x</script>" body="plain" />);
    expect(container).toHaveTextContent(/^plain$/);
    rerender(<FormattedText body={'<b>not</b>\nHTML'} />);
    expect(container.querySelector('b')).toBeNull();
    expect(container).toHaveTextContent('<b>not</b>');
  });

  it('puts nothing of hostile HTML on the page', () => {
    const { container } = render(
      <FormattedText
        body="plain"
        html={`<img src="https://evil.example/t.png" onerror="alert(1)" alt="&lt;img src=x&gt;"><a href="javascript:alert(1)" onclick="alert(1)">bad</a>
          <a href="https://ok.example/" style="position:fixed" id="root" class="evil">good</a><iframe srcdoc="x"></iframe><svg onload="alert(1)"></svg><form action="https://evil.example"><input name="password"><button>Go</button></form>`}
      />,
    );
    expect(container.querySelector('img, iframe, svg, script, form, input, button, [onclick], [onerror], [style], [id], .evil')).toBeNull();
    expect(container.innerHTML).not.toContain('evil.example');
    const [link, ...others] = screen.getAllByRole('link');
    expect(others).toEqual([]);
    expect(link).toHaveAttribute('href', 'https://ok.example/');
    expect(link).toHaveAttribute('rel', 'noopener noreferrer');
    expect(container).toHaveTextContent('<img src=x>');
  });

  it('keeps a spoiler off the page until asked, even in a link', async () => {
    const { container } = render(<FormattedText html={'<a href="https://ok.example"><span data-mx-spoiler="ending">butler</span></a>'} body="" />);
    expect(container.innerHTML).not.toContain('butler');
    const opened = vi.fn((event: Event) => event.defaultPrevented);
    container.addEventListener('click', opened);
    await userEvent.click(screen.getByRole('button', { name: 'Spoiler: ending' }));
    expect(container).toHaveTextContent('butler');
    expect(opened).toHaveReturnedWith(true);
    await userEvent.click(screen.getByRole('button', { name: 'Spoiler: ending' }));
    expect(container.innerHTML).not.toContain('butler');
  });
});

describe('StickerMessage', () => {
  const media: MediaSource = { kind: 'plain', url: 'mxc://halo.test/cat' };
  const opened = (type: string) => ({ url: 'blob:cat', type, release: vi.fn() });

  it('shows the picture with its name', async () => {
    const open = vi.spyOn(haloMatrix, 'openMedia').mockResolvedValue(opened('image/webp'));
    render(<StickerMessage media={media} body="Happy cat.webp" mimetype="image/webp" size={9} />);
    expect(await screen.findByRole('img', { name: 'Sticker: Happy cat' })).toHaveAttribute('src', 'blob:cat');
    expect(open).toHaveBeenCalledWith({ source: media, mimetype: 'image/webp', size: 9, allowLarge: false });
  });

  it('shows no picture of another type, or without an address', async () => {
    vi.spyOn(haloMatrix, 'openMedia').mockResolvedValue(opened('application/octet-stream'));
    const { rerender } = render(<StickerMessage media={media} body="x" mimetype="image/svg+xml" />);
    expect(await screen.findByText("This sticker can't be shown.")).toBeInTheDocument();
    rerender(<StickerMessage body="x" />);
    expect(screen.getByText("This sticker can't be shown.")).toBeInTheDocument();
    expect(screen.queryByRole('img')).not.toBeInTheDocument();
  });

  it('says when it cannot be decrypted, and retries a failed download', async () => {
    vi.spyOn(haloMatrix, 'openMedia')
      .mockRejectedValueOnce(new MediaError('undecryptable'))
      .mockRejectedValueOnce(new MediaError('unavailable'))
      .mockResolvedValueOnce(opened('image/png'));
    const { rerender } = render(<StickerMessage media={{ kind: 'invalid' }} body="" />);
    expect(await screen.findByText("This sticker couldn't be decrypted.")).toBeInTheDocument();
    expect(screen.queryByRole('button')).not.toBeInTheDocument();
    rerender(<StickerMessage media={media} body="" />);
    await userEvent.click(await screen.findByRole('button', { name: 'Retry' }));
    expect(await screen.findByRole('img', { name: 'Sticker' })).toBeInTheDocument();
  });
});

describe('LocationCard', () => {
  it('is a link to a map, and loads nothing itself', () => {
    const { container } = render(<LocationCard location={{ latitude: 48.137154, longitude: 11.576124, title: 'Munich' }} sendStatus="confirmed" />);
    const link = screen.getByRole('link', { name: /Munich/ });
    expect(link).toHaveAttribute('href', 'https://www.openstreetmap.org/?mlat=48.137154&mlon=11.576124#map=15/48.137154/11.576124');
    expect(link).toHaveAttribute('rel', 'noopener noreferrer');
    expect(container).toHaveTextContent('48.1372° N, 11.5761° E');
    expect(container.querySelector('img, iframe, script, link')).toBeNull();
  });
});

it('thread markers say how many replies there are', () => {
  const { container, rerender } = render(<ThreadReplies count={1} />);
  expect(container).toHaveTextContent('1 reply in thread');
  rerender(<ThreadReplies count={3} />);
  expect(container).toHaveTextContent('3 replies in thread');
  rerender(<InThread />);
  expect(container).toHaveTextContent('In thread');
});
