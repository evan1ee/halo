import { fireEvent, render, screen } from '@testing-library/react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { CoinLedgerState, CoinLedgerStatus } from '@/domain/coin/reducer';
import type { CoinRoomView } from '@/matrix/coinHistory';
import type { IdentityChanges } from '@/matrix/identityChanges';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';
import { CoinDrawer } from '../CoinDrawer';

const ALICE = '@alice:halo.test';
const BOB = '@bob:halo.test';
const trusted = { changedIdentities: [], needsVerification: false };

function view(status: CoinLedgerStatus, read: CoinRoomView['read'] = 'done'): CoinRoomView {
  const ledger: CoinLedgerState = {
    roomId: '!room:halo.test',
    genesisEventId: '$genesis',
    issuer: ALICE,
    currency: { code: 'STAR', name: 'Stars', decimals: 0 },
    coordinator: { user: ALICE, device: 'PHONE' },
    epoch: 0,
    head: { seq: 1, hash: 'a'.repeat(64), eventId: '$m1' },
    supply: 777,
    balances: new Map([['@bob:halo.test', 777]]),
    entries: [],
    pendingIntents: [
      { eventId: '$i', sender: '@bob:halo.test', timestamp: 1, opId: 'op', action: 'transfer', to: ALICE, amount: 5 },
    ],
    status,
    issues: [],
    isHeldByUnprovenOnly: false,
  };
  return { ledger, unreadable: null, read, ...trusted };
}

function show(coin: CoinRoomView | null) {
  return render(
    <CoinDrawer
      open
      onOpenChange={() => {}}
      roomId="!room:halo.test"
      isEncrypted
      coin={coin}
      roomMembers={[ALICE, '@bob:halo.test']}
      onUpdated={async () => {}}
    />,
  );
}

const actions = ['Request Transfer', 'Mint to User', 'Settle'];

describe('CoinDrawer', () => {
  beforeEach(() => {
    useAuthStore.setState({
      session: { userId: ALICE, deviceId: 'PHONE', homeserverUrl: 'https://halo.test', accessToken: 'test', createdAt: 1 },
    });
  });

  it('shows verified balances and every action on a complete ledger', () => {
    show(view('complete'));
    expect(screen.getByText('Up to date')).toBeInTheDocument();
    expect(screen.getByText('Verified Balances')).toBeInTheDocument();
    for (const name of actions) expect(screen.getByRole('button', { name })).toBeEnabled();
  });

  it.each(['rebuilding', 'incomplete', 'degraded', 'frozen'] as const)('allows no action on a ledger that is %s', (status) => {
    show(view(status));
    for (const name of actions) expect(screen.getByRole('button', { name })).toBeDisabled();
    expect(screen.queryByText('Verified Balances')).not.toBeInTheDocument();
  });

  it.each(['rebuilding', 'incomplete'] as const)('shows no balance or supply while a ledger is %s', (status) => {
    show(view(status));
    expect(screen.queryByText(/777/)).not.toBeInTheDocument();
  });

  it('offers a new ledger only when the room is known to have none', () => {
    const create = { name: /Initialize/ };
    const { unmount } = show(null);
    expect(screen.queryByRole('button', create)).not.toBeInTheDocument();
    unmount();
    const failed = show({ ledger: null, unreadable: null, read: 'failed', ...trusted });
    expect(screen.queryByRole('button', create)).not.toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Retry' })).toBeInTheDocument();
    failed.unmount();
    const hidden = show({ ledger: null, unreadable: { ledgerId: '$genesis', issuer: ALICE }, read: 'done', ...trusted });
    expect(screen.queryByRole('button', create)).not.toBeInTheDocument();
    expect(screen.getByRole('status')).toHaveTextContent(/can't read how it started/);
    hidden.unmount();
    show({ ledger: null, unreadable: null, read: 'done', ...trusted });
    expect(screen.getByRole('button', create)).toBeInTheDocument();
  });

  it('lets only the coordinator go on past entries that are merely unproven, and says why nothing else works', () => {
    const held = view('incomplete');
    held.ledger!.isHeldByUnprovenOnly = true;
    show(held);
    expect(screen.getByRole('button', { name: 'Mint to User' })).toBeEnabled();
    expect(screen.getByRole('button', { name: 'Request Transfer' })).toBeDisabled();
    expect(screen.getByRole('status')).toHaveTextContent(/can't be trusted yet/);
  });

  it('asks about a changed identity and accepts it only on a click', () => {
    const accept = vi.fn(async () => {});
    useMatrixStore.setState({ identities: { accept } as unknown as IdentityChanges });
    show({ ...view('complete'), changedIdentities: [BOB], needsVerification: true });
    expect(screen.getByRole('alert')).toHaveTextContent(BOB);
    expect(screen.getByRole('note')).toHaveTextContent(/Verify this device/);
    expect(accept).not.toHaveBeenCalled();
    fireEvent.click(screen.getByRole('button', { name: 'Accept' }));
    expect(accept).toHaveBeenCalledWith(BOB);
    useMatrixStore.setState({ identities: null });
  });
});
