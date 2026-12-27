import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { PasswordError } from '@/matrix/accountPassword';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import { ChangePasswordSection } from './ChangePasswordSection';

const canChange = vi.spyOn(haloMatrix, 'canChangePassword');
const doChange = vi.spyOn(haloMatrix, 'changePassword');

const baseSession = {
  userId: '@alice:example.org',
  homeserverUrl: 'https://example.org',
  accessToken: 'tok',
  deviceId: 'WEB',
  createdAt: 0,
};

beforeEach(() => {
  canChange.mockReset();
  doChange.mockReset();
  useAuthStore.setState({ session: baseSession });
});

describe('ChangePasswordSection', () => {
  it('stays hidden when the server does not allow password changes', async () => {
    canChange.mockResolvedValue(false);
    const { container } = render(<ChangePasswordSection />);
    await waitFor(() => expect(canChange).toHaveBeenCalledOnce());
    expect(container).toBeEmptyDOMElement();
  });

  it('stays hidden and does not query capabilities for OIDC sessions', () => {
    useAuthStore.setState({
      session: {
        ...baseSession,
        oidc: {
          clientId: 'halo-web',
          issuer: 'https://auth.example.org',
          tokenEndpoint: 'https://auth.example.org/token',
          revocationEndpoint: 'https://auth.example.org/revoke',
        },
      },
    });
    const { container } = render(<ChangePasswordSection />);
    expect(canChange).not.toHaveBeenCalled();
    expect(container).toBeEmptyDOMElement();
  });

  it('validates password length, difference from current, confirmation, and current password', async () => {
    canChange.mockResolvedValue(true);
    const user = userEvent.setup();
    render(<ChangePasswordSection />);

    await user.click(await screen.findByRole('button', { name: 'Change password' }));
    const submit = screen.getByRole('button', { name: 'Change password' });
    expect(submit).toBeDisabled();

    const currentInput = screen.getByLabelText('Current password');
    const newInput = screen.getByLabelText('New password');
    const confirmInput = screen.getByLabelText('New password again');

    await user.type(newInput, 'short');
    expect(screen.getByText('Use at least 8 characters.')).toBeInTheDocument();
    expect(submit).toBeDisabled();

    await user.type(currentInput, 'samepassword');
    await user.clear(newInput);
    await user.type(newInput, 'samepassword');
    expect(screen.getByText('The new password must differ from the current one.')).toBeInTheDocument();
    expect(submit).toBeDisabled();

    await user.clear(newInput);
    await user.type(newInput, 'newpassword123');
    await user.type(confirmInput, 'different123');
    expect(screen.getByText('The two new passwords don’t match.')).toBeInTheDocument();
    expect(submit).toBeDisabled();

    await user.clear(currentInput);
    await user.clear(confirmInput);
    await user.type(confirmInput, 'newpassword123');
    expect(screen.getByText('Enter your current password to continue.')).toBeInTheDocument();
    expect(submit).toBeDisabled();

    await user.type(currentInput, 'oldpassword123');
    expect(submit).toBeEnabled();
  });

  it('submits, closes the form, and shows success status', async () => {
    canChange.mockResolvedValue(true);
    doChange.mockResolvedValue(undefined);
    const user = userEvent.setup();
    render(<ChangePasswordSection />);

    await user.click(await screen.findByRole('button', { name: 'Change password' }));
    await user.type(screen.getByLabelText('Current password'), 'oldpassword123');
    await user.type(screen.getByLabelText('New password'), 'newpassword123');
    await user.type(screen.getByLabelText('New password again'), 'newpassword123');
    await user.click(screen.getByRole('button', { name: 'Change password' }));

    await waitFor(() => expect(doChange).toHaveBeenCalledWith('oldpassword123', 'newpassword123'));
    expect(await screen.findByRole('status')).toHaveTextContent('Password changed. Your other devices stay signed in.');
    expect(screen.queryByLabelText('Current password')).not.toBeInTheDocument();
  });

  it('shows an error alert when changePassword fails', async () => {
    canChange.mockResolvedValue(true);
    doChange.mockRejectedValue(new PasswordError('wrongCurrent'));
    const user = userEvent.setup();
    render(<ChangePasswordSection />);

    await user.click(await screen.findByRole('button', { name: 'Change password' }));
    await user.type(screen.getByLabelText('Current password'), 'wrongpass123');
    await user.type(screen.getByLabelText('New password'), 'newpassword123');
    await user.type(screen.getByLabelText('New password again'), 'newpassword123');
    await user.click(screen.getByRole('button', { name: 'Change password' }));

    expect(await screen.findByRole('alert')).toHaveTextContent('The current password is wrong.');
    expect(screen.getByLabelText('Current password')).toBeInTheDocument();
  });
});
