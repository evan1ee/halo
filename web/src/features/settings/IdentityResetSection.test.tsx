import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { haloMatrix } from '@/matrix/client';
import { IdentityError, type IdentityErrorCode } from '@/matrix/identity';
import { useAuthStore } from '@/stores/authStore';
import { IdentityResetSection } from './IdentityResetSection';

const KEY = 'EsT4 key';
const createKey = vi.spyOn(haloMatrix, 'createRecoveryKey');
const reset = vi.spyOn(haloMatrix, 'resetIdentity');
const onChanged = vi.fn();
const shownKey = () => screen.queryByLabelText('New recovery key');

async function resetWith(password: string) {
  render(<IdentityResetSection onChanged={onChanged} />);
  await userEvent.click(screen.getByRole('button', { name: 'Reset Encryption Identity' }));
  await userEvent.type(screen.getByLabelText('Type RESET to confirm'), 'RESET');
  await userEvent.type(screen.getByLabelText('Current password'), password);
  await userEvent.click(screen.getByRole('button', { name: 'Reset Identity & Generate Key' }));
}

beforeEach(() => {
  onChanged.mockReset();
  createKey.mockReset().mockResolvedValue(KEY);
  reset.mockReset().mockResolvedValue();
  useAuthStore.setState({
    session: { userId: '@me:example.org', homeserverUrl: 'https://example.org', accessToken: 'tok', deviceId: 'WEB', createdAt: 0 },
  });
});

describe('IdentityResetSection', () => {
  it('says before the reset that the backup and the old recovery key are gone for good', async () => {
    render(<IdentityResetSection onChanged={onChanged} />);
    await userEvent.click(screen.getByRole('button', { name: 'Reset Encryption Identity' }));
    expect(screen.getByText(/backup is deleted for good, and your old recovery key stops working/)).toBeInTheDocument();
    expect(screen.queryByText(/without your old recovery key/)).not.toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Reset Identity & Generate Key' })).toBeDisabled();
  });

  it('shows the new key after a reset', async () => {
    await resetWith('secret');
    expect(await screen.findByLabelText('New recovery key')).toHaveTextContent(KEY);
    expect(screen.queryByRole('alert')).not.toBeInTheDocument();
    expect(onChanged).toHaveBeenCalledOnce();
  });

  it('shows the new key too when the identity was replaced but a later step failed', async () => {
    reset.mockRejectedValue(new IdentityError('incomplete'));
    await resetWith('secret');
    expect(await screen.findByRole('alert')).toHaveTextContent('Your identity was replaced');
    expect(shownKey()).toHaveTextContent(KEY);
    expect(onChanged).toHaveBeenCalledOnce();
  });

  it('gives the password once, and says when it was wrong', async () => {
    const given: Array<string | null> = [];
    reset.mockImplementation(async (_, requestPassword) => {
      given.push(await requestPassword(false), await requestPassword(true));
      throw new IdentityError('cancelled');
    });
    await resetWith('wrong');
    expect(await screen.findByRole('alert')).toHaveTextContent('That password isn’t right. Nothing was changed.');
    expect(given).toEqual(['wrong', null]);
    expect(shownKey()).not.toBeInTheDocument();
  });

  it.each<[IdentityErrorCode, string]>([
    ['offline', 'Couldn’t reach the server. Try again.'],
    ['unsupportedAuth', 'Reset your encryption keys in Halo on iPhone.'],
    ['failed', 'The reset couldn’t be finished. Try again.'],
  ])('shows no key that was never used after %s', async (code, text) => {
    reset.mockRejectedValue(new IdentityError(code));
    await resetWith('secret');
    expect(await screen.findByRole('alert')).toHaveTextContent(text);
    expect(shownKey()).not.toBeInTheDocument();
  });
});
