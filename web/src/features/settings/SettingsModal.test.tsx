import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { haloMatrix } from '@/matrix/client';
import type { IdentityState } from '@/matrix/identity';
import { SettingsModal } from './SettingsModal';

const info = vi.spyOn(haloMatrix, 'getDeviceSecurityInfo');
const onSetUpIdentity = vi.fn();
const field = () => screen.queryByLabelText('Recovery key');

function show(identity: IdentityState | null) {
  info.mockResolvedValue({
    deviceId: 'WEB', userId: '@me:example.org', cryptoReady: true, crossSigningReady: false, identity, keyBackupActive: false, devices: [],
  });
  render(<SettingsModal open onOpenChange={() => {}} onSetUpIdentity={onSetUpIdentity} />);
}

beforeEach(() => {
  info.mockReset();
  onSetUpIdentity.mockReset();
});

describe('SettingsModal, recovery key', () => {
  it.each<[IdentityState, string]>([['none', 'Set up recovery key'], ['unfinished', 'Finish setup']])(
    'offers setup instead of the field while the identity is %s', async (identity, name) => {
      show(identity);
      expect(field()).not.toBeInTheDocument();
      await userEvent.click(await screen.findByRole('button', { name }));
      expect(onSetUpIdentity).toHaveBeenCalledOnce();
      expect(field()).not.toBeInTheDocument();
    });

  it('offers the field, never setup, for an account that is set up', async () => {
    show('set');
    expect(await screen.findByLabelText('Recovery key')).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: /set ?up/i })).not.toBeInTheDocument();
  });

  it('says so and offers no setup when the account couldn’t be checked', async () => {
    show(null);
    expect(await screen.findByRole('alert')).toHaveTextContent('Couldn’t check whether this account has a recovery key.');
    expect(screen.queryByRole('button', { name: /set ?up/i })).not.toBeInTheDocument();
    expect(field()).toBeInTheDocument();
  });

  it('still offers the field when the session can’t be read at all', async () => {
    info.mockRejectedValue(new Error('Matrix client is not connected.'));
    render(<SettingsModal open onOpenChange={() => {}} onSetUpIdentity={onSetUpIdentity} />);
    expect(await screen.findByLabelText('Recovery key')).toBeInTheDocument();
  });
});
