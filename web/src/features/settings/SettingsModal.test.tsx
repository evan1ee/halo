import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { haloMatrix } from '@/matrix/client';
import type { IdentityState } from '@/matrix/identity';
import { HaloStorage } from '@/storage/haloDb';
import { SettingsModal } from './SettingsModal';

// jsdom has no canvas to draw it on.
vi.mock('@/features/appearance/ChatBackdrop', () => ({ ChatBackdrop: () => null }));

const info = vi.spyOn(haloMatrix, 'getDeviceSecurityInfo');
const onSetUpIdentity = vi.fn();
const field = () => screen.queryByLabelText('Recovery key');

async function openSecurity() {
  render(<SettingsModal open onOpenChange={() => {}} onSetUpIdentity={onSetUpIdentity} />);
  await userEvent.click(screen.getByRole('button', { name: 'Security' }));
}

async function show(identity: IdentityState | null) {
  info.mockResolvedValue({
    deviceId: 'WEB', userId: '@me:example.org', cryptoReady: true, crossSigningReady: false, identity, keyBackupActive: false, devices: [],
  });
  await openSecurity();
}

beforeEach(() => {
  info.mockReset();
  onSetUpIdentity.mockReset();
});

describe('SettingsModal, recovery key', () => {
  it.each<[IdentityState, string]>([['none', 'Set up recovery key'], ['unfinished', 'Finish setup']])(
    'offers setup instead of the field while the identity is %s', async (identity, name) => {
      await show(identity);
      await userEvent.click(await screen.findByRole('button', { name }));
      expect(onSetUpIdentity).toHaveBeenCalledOnce();
      expect(field()).not.toBeInTheDocument();
    });

  it('offers the field, never setup, for an account that is set up', async () => {
    await show('set');
    expect(await screen.findByLabelText('Recovery key')).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: /set ?up/i })).not.toBeInTheDocument();
  });

  it('says so and offers no setup when the account couldn’t be checked', async () => {
    await show(null);
    expect(await screen.findByRole('alert')).toHaveTextContent('Couldn’t check whether this account has a recovery key.');
    expect(screen.queryByRole('button', { name: /set ?up/i })).not.toBeInTheDocument();
    expect(field()).toBeInTheDocument();
  });

  it('still offers the field when the session can’t be read at all', async () => {
    info.mockRejectedValue(new Error('Matrix client is not connected.'));
    await openSecurity();
    expect(await screen.findByLabelText('Recovery key')).toBeInTheDocument();
  });
});

describe('SettingsModal, pages', () => {
  const currentPage = () => screen.getByRole('heading', { level: 2 }).textContent;

  it('opens on the list with the first page beside it, and comes back to the list', async () => {
    await show('set');
    expect(currentPage()).toBe('Security');
    expect(screen.getByRole('button', { name: 'Security' })).toHaveAttribute('aria-current', 'page');
    await userEvent.click(screen.getByRole('button', { name: 'Back to Settings' }));
    expect(currentPage()).toBe('Appearance');
    expect(screen.getByRole('button', { name: 'Security' })).toHaveFocus();
  });

  it('keeps what was typed on a page while another one is open', async () => {
    await show('set');
    await userEvent.type(await screen.findByLabelText('Recovery key'), 'EsT1');
    await userEvent.click(screen.getByRole('button', { name: 'Chats' }));
    expect(field()).not.toBeVisible();
    await userEvent.click(screen.getByRole('button', { name: 'Security' }));
    expect(field()).toHaveValue('EsT1');
  });

  it('never calls this browser verified because the SDK trusts its own device', async () => {
    const devices = vi.spyOn(haloMatrix, 'listDevices').mockResolvedValue([
      { deviceId: 'WEB', displayName: 'Halo Web', isCurrent: true, trust: 'verified' },
      { deviceId: 'PHONE', displayName: 'Halo (iPhone)', isCurrent: false, trust: 'verified' },
    ]);
    await show('set');
    await userEvent.click(screen.getByRole('button', { name: /^Devices/ }));
    expect(await screen.findByText('Halo Web')).toBeInTheDocument();
    expect(screen.getAllByText('Unverified')).toHaveLength(1);
    expect(screen.getAllByText('Verified')).toHaveLength(1);
    expect(screen.getByRole('button', { name: /^Verify this browser/ })).toBeInTheDocument();
    devices.mockRestore();
  });

  it('says so when the devices or the notification settings could not be loaded', async () => {
    const devices = vi.spyOn(haloMatrix, 'listDevices').mockRejectedValue(new Error('offline'));
    await show('set');
    await userEvent.click(screen.getByRole('button', { name: 'Devices' }));
    expect(await screen.findByText(/Your devices couldn’t be loaded/)).toBeVisible();
    await userEvent.click(screen.getByRole('button', { name: 'Notifications' }));
    expect(await screen.findByText(/Your notification settings couldn’t be loaded/)).toBeVisible();
    expect(screen.queryByRole('combobox')).not.toBeInTheDocument();
    devices.mockRestore();
  });

  it('names what is lost before it clears saved data', async () => {
    const clear = vi.spyOn(HaloStorage, 'clearAccountDerivedData').mockResolvedValue();
    const ask = vi.spyOn(window, 'confirm').mockReturnValue(false);
    await show('set');
    await userEvent.click(screen.getByRole('button', { name: 'Storage & Search' }));
    await userEvent.click(screen.getByRole('button', { name: 'Clear saved data' }));
    expect(ask).toHaveBeenCalledWith(expect.stringMatching(/drafts, reminders, custom effects and chat backgrounds/));
    expect(clear).not.toHaveBeenCalled();
    ask.mockRestore();
    clear.mockRestore();
  });
});
