import { act, render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { haloMatrix } from '@/matrix/client';
import { RecoveryError, type RecoveryErrorCode, type RecoveryResult } from '@/matrix/recovery';
import { RecoveryKeySection } from './RecoveryKeySection';

const onRecovered = vi.fn();
const field = () => screen.getByLabelText('Recovery key');

async function submit() {
  render(<RecoveryKeySection onRecovered={onRecovered} />);
  await userEvent.type(field(), 'EsT key');
  await userEvent.click(screen.getByRole('button', { name: 'Restore' }));
}

beforeEach(() => {
  vi.restoreAllMocks();
  onRecovered.mockReset();
});

describe('RecoveryKeySection', () => {
  it('says before use that it verifies the browser, and is not offered to password managers', () => {
    render(<RecoveryKeySection onRecovered={onRecovered} />);
    expect(field()).toHaveAccessibleDescription('Verifies this browser and restores your older encrypted messages.');
    expect(field()).toHaveAttribute('autocomplete', 'off');
  });

  it('shows progress while it works', async () => {
    let report: (done: number, total: number) => void = () => {};
    let finish: (result: RecoveryResult) => void = () => {};
    vi.spyOn(haloMatrix, 'recover').mockImplementation((_, onProgress) => {
      report = onProgress!;
      return new Promise((resolve) => { finish = resolve; });
    });
    await submit();
    expect(screen.getByRole('status')).toHaveTextContent('Restoring…');
    act(() => report(40, 120));
    expect(screen.getByRole('status')).toHaveTextContent('Restoring… 40 of 120 message keys');
    expect(screen.getByRole('button', { name: 'Restore' })).toBeDisabled();
    await act(async () => finish({ verified: true, history: { state: 'restored', imported: 120, total: 120 } }));
    expect(screen.getByRole('status')).toHaveTextContent('This browser is verified. Restored 120 message keys.');
    expect(field()).toHaveValue('');
    expect(onRecovered).toHaveBeenCalledOnce();
  });

  it.each<[RecoveryResult, string]>([
    [{ verified: true, history: { state: 'restored', imported: 118, total: 120 } }, 'This browser is verified. Restored 118 of 120 message keys. Some older messages may stay unreadable.'],
    [{ verified: true, history: { state: 'restored', imported: 0, total: 0 } }, 'This browser is verified. The message backup is empty.'],
    [{ verified: true, history: { state: 'noBackup' } }, 'This browser is verified. There’s no message backup on this account.'],
  ])('reports success: %j', async (result, text) => {
    vi.spyOn(haloMatrix, 'recover').mockResolvedValue(result);
    await submit();
    expect(await screen.findByRole('status')).toHaveTextContent(text);
  });

  it.each<[RecoveryResult, string]>([
    [{ verified: true, history: { state: 'failed', offline: false } }, 'This browser is verified, but your older messages couldn’t be restored. Try again.'],
    [{ verified: true, history: { state: 'failed', offline: true } }, 'This browser is verified, but your older messages couldn’t be restored because the server couldn’t be reached. Try again.'],
    [{ verified: false, history: { state: 'restored', imported: 1, total: 1 } }, 'Restored 1 message key. This browser couldn’t be verified.'],
    [{ verified: false, history: { state: 'noBackup' } }, 'This browser couldn’t be verified, and there’s no message backup on this account.'],
  ])('reports a partial result as a problem and keeps the key: %j', async (result, text) => {
    vi.spyOn(haloMatrix, 'recover').mockResolvedValue(result);
    await submit();
    expect(await screen.findByRole('alert')).toHaveTextContent(text);
    expect(field()).toHaveValue('EsT key');
    expect(onRecovered).toHaveBeenCalledOnce();
  });

  it.each<[RecoveryErrorCode, string]>([
    ['wrongKey', 'That recovery key doesn’t match. Check it and try again.'],
    ['noRecoveryKey', 'This account has no recovery key. Set one up in Halo on iPhone, or verify with another device.'],
    ['cryptoNotReady', 'Encryption isn’t ready. Reload Halo and try again.'],
    ['offline', 'Couldn’t reach the server. Try again.'],
    ['failed', 'Your messages couldn’t be restored. Try again.'],
  ])('explains %s and keeps the key', async (code, text) => {
    vi.spyOn(haloMatrix, 'recover').mockRejectedValue(new RecoveryError(code));
    await submit();
    expect(await screen.findByRole('alert')).toHaveTextContent(text);
    expect(field()).toHaveValue('EsT key');
    expect(onRecovered).not.toHaveBeenCalled();
  });
});
