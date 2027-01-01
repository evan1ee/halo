import { useState } from 'react';
import { fireEvent, render, screen, within } from '@testing-library/react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { BackgroundConfig } from '@/domain/appearance';
import { meshPixels, MESH_PIXELS } from './backdropArt';
import { ChatBackgroundPicker } from './ChatBackgroundPicker';
import { keptSize, prepareBackgroundPhoto } from './photo';

vi.mock('./ChatBackdrop', () => ({ ChatBackdrop: () => null }));
vi.mock('./photo', async (original) => ({ ...(await original<typeof import('./photo')>()), prepareBackgroundPhoto: vi.fn() }));

const changed = vi.fn();
function Picker({ start, inherited }: { start: BackgroundConfig | null; inherited?: BackgroundConfig | null }) {
  const [value, setValue] = useState(start);
  return (
    <ChatBackgroundPicker
      value={value}
      inherited={inherited}
      onChange={(next) => {
        changed(next);
        setValue(next);
      }}
    />
  );
}
const press = (name: string | RegExp) => fireEvent.click(screen.getByRole('button', { name }));

beforeEach(() => vi.clearAllMocks());

describe('ChatBackgroundPicker', () => {
  it('tells a chat’s own plain background from following the default', () => {
    render(<Picker start={null} inherited={{ kind: 'scene', name: 'dawn' }} />);
    expect(screen.getByRole('button', { name: 'Default: Dawn' })).toHaveAttribute('aria-pressed', 'true');
    press('Plain');
    expect(changed).toHaveBeenLastCalledWith({ kind: 'plain' });
    press('Default: Dawn');
    expect(changed).toHaveBeenLastCalledWith(null);
  });

  it('has no default to follow when choosing for every chat', () => {
    render(<Picker start={{ kind: 'scene', name: 'dawn' }} />);
    expect(screen.queryByRole('button', { name: /^Default/ })).toBeNull();
    press('Plain');
    expect(changed).toHaveBeenLastCalledWith(null);
  });

  it('tunes a wallpaper, and carries its strength to the next one but not its palette', () => {
    render(<Picker start={null} />);
    press('Cosmos');
    press('Vivid');
    press('Sakura blush');
    expect(changed).toHaveBeenLastCalledWith(expect.objectContaining({ kind: 'graphic', name: 'cosmos', palette: 'sakura', intensity: 'vivid' }));
    press('Cats & paws');
    const next = changed.mock.lastCall![0] as BackgroundConfig;
    expect(next).toMatchObject({ kind: 'graphic', name: 'pets', intensity: 'vivid' });
    expect(next.palette).toBeUndefined();
  });

  it('offers no palette for a picture with colors of its own', () => {
    render(<Picker start={{ kind: 'graphic', name: 'peaks' }} />);
    expect(screen.getByRole('group', { name: 'Intensity' })).toBeInTheDocument();
    expect(screen.queryByRole('group', { name: 'Palette' })).toBeNull();
  });

  it('keeps the pattern off when moving to another scene', () => {
    render(<Picker start={{ kind: 'scene', name: 'dawn' }} />);
    fireEvent.click(screen.getByRole('switch', { name: 'Show pattern' }));
    press('Lagoon');
    expect(changed).toHaveBeenLastCalledWith({ kind: 'scene', name: 'lagoon', showsPattern: false });
  });

  it('shows one kind at a time', () => {
    render(<Picker start={null} />);
    fireEvent.click(within(screen.getByRole('group', { name: 'Show' })).getByRole('button', { name: 'Textured' }));
    expect(screen.getByRole('button', { name: 'Meadow' })).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Dawn' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'Cosmos' })).toBeNull();
  });

  it('says when a photo can’t be opened, and keeps what was chosen', async () => {
    vi.mocked(prepareBackgroundPhoto).mockRejectedValueOnce(new Error('no'));
    render(<Picker start={{ kind: 'scene', name: 'dawn' }} />);
    fireEvent.change(screen.getByLabelText('Background photo'), { target: { files: [new File(['x'], 'x.heic')] } });
    expect(await screen.findByRole('alert')).toHaveTextContent('couldn’t be opened');
    expect(changed).not.toHaveBeenCalled();
  });

  it('saves the prepared copy of a photo, not the file', async () => {
    vi.mocked(prepareBackgroundPhoto).mockResolvedValueOnce('data:image/jpeg;base64,small');
    render(<Picker start={null} />);
    fireEvent.change(screen.getByLabelText('Background photo'), { target: { files: [new File(['x'], 'x.jpg')] } });
    expect(await screen.findByRole('button', { name: 'Change photo' })).toBeInTheDocument();
    expect(changed).toHaveBeenLastCalledWith({ kind: 'photo', photoDataUrl: 'data:image/jpeg;base64,small', blur: 0, dim: 0.12, autoDimInDarkMode: true });
  });
});

describe('drawing helpers', () => {
  it('shrinks a large photo to fit and never enlarges a small one', () => {
    expect(keptSize(4096, 3072)).toEqual({ width: 2048, height: 1536 });
    expect(keptSize(1000, 4000)).toEqual({ width: 512, height: 2048 });
    expect(keptSize(300, 200)).toEqual({ width: 300, height: 200 });
  });

  it('puts the mesh’s four colors in their corners', () => {
    const pixels = meshPixels({ colors: ['#ff0000', '#00ff00', '#0000ff', '#ffffff'], center: [0.6, 0.3] });
    const at = (x: number, y: number) => [...pixels.slice((y * MESH_PIXELS + x) * 4, (y * MESH_PIXELS + x) * 4 + 3)];
    const last = MESH_PIXELS - 1;
    expect(at(0, 0)).toEqual([255, 0, 0]);
    expect(at(last, 0)).toEqual([255, 255, 255]);
    expect(at(0, last)).toEqual([0, 0, 255]);
    expect(at(last, last)).toEqual([0, 255, 0]);
  });
});
