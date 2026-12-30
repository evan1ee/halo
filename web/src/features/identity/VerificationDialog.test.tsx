import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { useVerificationStore, type VerificationSnapshot } from '@/matrix/verification';
import { VerificationDialog } from './VerificationDialog';

const base: VerificationSnapshot = {
  requestId: 'req-1',
  otherUserId: '@me:example.org',
  otherDeviceId: 'IOS1',
  initiatedByMe: false,
  isSelfVerification: true,
  phase: 'requested',
  canStart: false,
};

beforeEach(() => {
  useVerificationStore.setState({ snapshot: null });
});

describe('VerificationDialog', () => {
  it('renders incoming request with Accept and Decline buttons', async () => {
    const accept = vi.fn().mockResolvedValue(undefined);
    const cancel = vi.fn().mockResolvedValue(undefined);
    useVerificationStore.setState({ snapshot: base, accept, cancel });

    render(<VerificationDialog />);
    expect(screen.getByText(/device IOS1/i)).toBeInTheDocument();

    await userEvent.click(screen.getByRole('button', { name: 'Accept' }));
    expect(accept).toHaveBeenCalledOnce();
    await userEvent.click(screen.getByRole('button', { name: 'Decline' }));
    expect(cancel).toHaveBeenCalledOnce();
  });

  it('renders 7 emojis and 3 decimal numbers with confirm and mismatch actions', async () => {
    const confirmSas = vi.fn().mockResolvedValue(undefined);
    const mismatchSas = vi.fn();
    useVerificationStore.setState({
      snapshot: {
        ...base,
        phase: 'showing_sas',
        emojis: [
          { symbol: '🐶', name: 'Dog' },
          { symbol: '🐱', name: 'Cat' },
          { symbol: '🐭', name: 'Mouse' },
          { symbol: '🐹', name: 'Hamster' },
          { symbol: '🐰', name: 'Rabbit' },
          { symbol: '🦊', name: 'Fox' },
          { symbol: '🐻', name: 'Bear' },
        ],
        decimals: [1234, 5678, 9012],
      },
      confirmSas,
      mismatchSas,
    });

    render(<VerificationDialog />);
    expect(screen.getByLabelText('Verification emojis')).toBeInTheDocument();
    expect(screen.getByText('Fox')).toBeInTheDocument();
    expect(screen.getByLabelText('Verification numbers')).toHaveTextContent('1234');
    expect(screen.getByLabelText('Verification numbers')).toHaveTextContent('9012');

    await userEvent.click(screen.getByRole('button', { name: 'They match' }));
    expect(confirmSas).toHaveBeenCalledOnce();
    await userEvent.click(screen.getByRole('button', { name: "They don't match" }));
    expect(mismatchSas).toHaveBeenCalledOnce();
  });

  it('offers to start the comparison only once this browser may', async () => {
    const startSas = vi.fn().mockResolvedValue(undefined);
    useVerificationStore.setState({ snapshot: { ...base, phase: 'ready' }, startSas });
    const { rerender } = render(<VerificationDialog />);
    expect(screen.getByRole('status')).toHaveTextContent('Waiting for the other device to start');
    expect(screen.queryByRole('button', { name: /Compare/ })).not.toBeInTheDocument();

    useVerificationStore.setState({ snapshot: { ...base, phase: 'ready', canStart: true } });
    rerender(<VerificationDialog />);
    await userEvent.click(screen.getByRole('button', { name: /Compare/ }));
    expect(startSas).toHaveBeenCalledOnce();
  });

  it('renders done and cancelled states honestly', async () => {
    const dismiss = vi.fn();
    useVerificationStore.setState({ snapshot: { ...base, phase: 'done' }, dismiss });
    const { rerender } = render(<VerificationDialog />);
    expect(screen.getByText(/has been verified/i)).toBeInTheDocument();
    await userEvent.click(screen.getByRole('button', { name: 'Done' }));
    expect(dismiss).toHaveBeenCalledOnce();

    useVerificationStore.setState({ snapshot: { ...base, phase: 'cancelled', cancellationCode: 'm.mismatched_sas' }, dismiss });
    rerender(<VerificationDialog />);
    expect(screen.getByText(/m\.mismatched_sas/)).toBeInTheDocument();
  });
});
