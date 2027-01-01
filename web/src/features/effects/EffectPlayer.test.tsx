import { act, render, screen } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { EffectPlayer } from './EffectPlayer';
import type { HaloEmojiStage } from './haloEmojiStage';

const host = vi.hoisted(() => ({ takeStage: vi.fn(), returnStage: vi.fn() }));
vi.mock('./haloEmojiStage', () => ({ ...host, prefersReducedMotion: () => false, recipeAsset: vi.fn() }));

function fakeStage() {
  const player = {
    stop: vi.fn(), play: vi.fn(), setStage: vi.fn(), setLightMode: vi.fn(), setSoundEnabled: vi.fn(),
    loadCatalogue: vi.fn(), loadRecipe: vi.fn(),
  };
  return { stage: { canvas: document.createElement('canvas'), player, onState: null, onLost: null } as unknown as HaloEmojiStage, player };
}
type State = Parameters<NonNullable<HaloEmojiStage['onState']>>[0];
const state = (time: number, playing: boolean) => ({ time, duration: 2, playing }) as State;

beforeEach(() => {
  vi.stubGlobal('ResizeObserver', class { observe() {} disconnect() {} });
  document.documentElement.classList.remove('dark');
});
afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
  vi.clearAllMocks();
});

describe('EffectPlayer', () => {
  it("plays the message's own take of the show over the current theme, and ends once", async () => {
    const { stage, player } = fakeStage();
    host.takeStage.mockResolvedValue(stage);
    const onFinished = vi.fn();
    const seed = 0xf37b_b03b_d207_b27cn;
    const view = render(<EffectPlayer effect="heart_explosion" seed={seed} variation={1} intensity="epic" message="Hi" onFinished={onFinished} />);
    await act(async () => {});
    expect(player.loadCatalogue).toHaveBeenCalledWith('heart_explosion', { seed, variation: 1, intensity: 'epic', message: 'Hi' });
    expect(player.setLightMode).toHaveBeenLastCalledWith(true);
    expect(player.play).toHaveBeenCalledOnce();
    expect(view.container.querySelector('canvas')).toBe(stage.canvas);

    document.documentElement.classList.add('dark');
    stage.onState!(state(1, true));
    expect(player.setLightMode).toHaveBeenLastCalledWith(false);
    expect(onFinished).not.toHaveBeenCalled();
    stage.onState!(state(2, false));
    stage.onState!(state(2, false));
    expect(onFinished).toHaveBeenCalledOnce();
    view.unmount();
    expect(host.returnStage).toHaveBeenCalledExactlyOnceWith(stage, 1500);
  });

  it('plays a custom recipe whole, and lets go of the stage at once when stopped early', async () => {
    const { stage, player } = fakeStage();
    host.takeStage.mockResolvedValue(stage);
    const onFinished = vi.fn();
    const view = render(<EffectPlayer effect="custom.spark" seed={1n} recipe="{}" sound={false} onFinished={onFinished} />);
    await act(async () => {});
    expect(player.loadRecipe).toHaveBeenCalledWith('{}', { seed: 1n, variation: 2, intensity: 'normal', message: undefined });
    expect(player.setSoundEnabled).toHaveBeenCalledWith(false);
    view.unmount();
    expect(host.returnStage).toHaveBeenCalledExactlyOnceWith(stage, 0);
    expect(onFinished).not.toHaveBeenCalled();
  });

  it('gives back a stage that arrives after the show was dismissed', async () => {
    const { stage, player } = fakeStage();
    host.takeStage.mockResolvedValue(stage);
    render(<EffectPlayer effect="warm_hug" seed={1n} onFinished={vi.fn()} />).unmount();
    await act(async () => {});
    expect(player.play).not.toHaveBeenCalled();
    expect(host.returnStage).toHaveBeenCalledExactlyOnceWith(stage);
  });

  it('shows the message plainly for a moment when the engine cannot run', async () => {
    vi.useFakeTimers();
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    host.takeStage.mockRejectedValue(new Error('no GPU'));
    const onFinished = vi.fn();
    render(<EffectPlayer effect="warm_hug" seed={1n} message="Hang in there" onFinished={onFinished} />);
    await act(async () => {});
    expect(screen.getByText('Hang in there')).toBeInTheDocument();
    expect(onFinished).not.toHaveBeenCalled();
    act(() => void vi.advanceTimersByTime(2400));
    expect(onFinished).toHaveBeenCalledOnce();
  });
});
