import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { haloMatrix } from '@/matrix/client';
import { IdentityError } from '@/matrix/identity';
import { forgetDismissedBanner } from './dismissedBanner';
import { IdentityBanner } from './IdentityBanner';

const ME = '@me:example.org';
const state = vi.spyOn(haloMatrix, 'identityState');
const onOpen = vi.fn();
const banner = (checkKey: string | null = '0', userId = ME) => <IdentityBanner userId={userId} checkKey={checkKey} onOpen={onOpen} />;
const settled = () => waitFor(() => expect(state.mock.settledResults.at(-1)?.type).not.toBe('incomplete'));

beforeEach(() => {
  window.localStorage.clear();
  state.mockReset().mockResolvedValue('none');
  onOpen.mockReset();
});

describe('IdentityBanner', () => {
  it('offers setup, and goes once the account is set up', async () => {
    const { rerender } = render(banner());
    await userEvent.click(await screen.findByRole('button', { name: 'Set up a recovery key and verify this browser' }));
    expect(onOpen).toHaveBeenCalledOnce();
    state.mockResolvedValue('set');
    rerender(banner('1'));
    await waitFor(() => expect(screen.queryByRole('button')).not.toBeInTheDocument());
  });

  it.each([
    ['an account that is set up', () => state.mockResolvedValue('set')],
    ['an account that couldn’t be checked', () => state.mockRejectedValue(new IdentityError('offline'))],
  ])('says nothing for %s', async (_, arrange) => {
    arrange();
    render(banner());
    await settled();
    expect(screen.queryByRole('button')).not.toBeInTheDocument();
  });

  it('waits until the session is syncing', () => {
    render(banner(null));
    expect(state).not.toHaveBeenCalled();
  });

  it('stays closed for that account and state only', async () => {
    const first = render(banner());
    await userEvent.click(await screen.findByRole('button', { name: 'Dismiss' }));
    expect(screen.queryByRole('button')).not.toBeInTheDocument();
    first.unmount();

    const second = render(banner());
    await settled();
    expect(screen.queryByRole('button')).not.toBeInTheDocument();
    second.unmount();

    render(banner('0', '@other:example.org')).unmount();
    state.mockResolvedValue('unfinished');
    const third = render(banner());
    expect(await screen.findByRole('button', { name: 'Finish setting up your recovery key' })).toBeInTheDocument();
    third.unmount();

    state.mockResolvedValue('none');
    forgetDismissedBanner(ME);
    render(banner());
    expect(await screen.findByRole('button', { name: /Set up a recovery key/ })).toBeInTheDocument();
  });
});
