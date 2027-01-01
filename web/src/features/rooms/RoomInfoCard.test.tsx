import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { haloMatrix } from '@/matrix/client';
import * as notifications from '@/matrix/notifications';
import { useMatrixStore } from '@/stores/matrixStore';
import { useAuthStore } from '@/stores/authStore';
import { RoomInfoCard } from './RoomInfoCard';

const ROOM = '!r:halo.test';

function renderCard() {
  useAuthStore.setState({ session: { userId: '@me:halo.test' } as never });
  useMatrixStore.setState({
    rooms: [{ roomId: ROOM, name: 'Weekend', topic: '', avatarMxc: null, isEncrypted: false, memberCount: 1, isFavourite: false } as never],
  });
  const on = {
    onClose: vi.fn(),
    onSearch: vi.fn(),
    onOpenThread: vi.fn(),
    onOpenPins: vi.fn(),
    onOpenDashboard: vi.fn(),
    onOpenCoin: vi.fn(),
    onOpenBadges: vi.fn(),
  };
  render(<RoomInfoCard roomId={ROOM} pinnedCount={0} hasDashboard={false} needsMe={false} {...on} />);
  return on;
}

beforeEach(() => {
  vi.restoreAllMocks();
  vi.spyOn(haloMatrix, 'getClient').mockReturnValue({ getRoom: () => null, isRoomEncrypted: () => false, getDomain: () => 'halo.test', getHomeserverUrl: () => 'http://halo.test', getAccessToken: () => null } as never);
});

describe('RoomInfoCard', () => {
  it('shows a chat as muted only once the server has agreed', async () => {
    vi.spyOn(notifications, 'fetchPushRules').mockResolvedValue({} as never);
    const save = vi.spyOn(notifications, 'setRoomNotificationMode').mockRejectedValueOnce(new Error('offline')).mockResolvedValue(undefined as never);
    const user = userEvent.setup();
    renderCard();
    expect(screen.getByText(/Not encrypted, 1/)).toBeInTheDocument();
    await waitFor(() => expect(screen.getByRole('button', { name: 'Mute' })).toBeEnabled());

    await user.click(screen.getByRole('button', { name: 'Mute' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('offline');
    expect(screen.getByRole('button', { name: 'Mute' })).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: 'Mute' }));
    expect(await screen.findByRole('button', { name: 'Unmute' })).toBeInTheDocument();
    expect(save).toHaveBeenLastCalledWith(expect.anything(), ROOM, 'mute');
  });

  it('does not claim a notification setting it could not read', async () => {
    vi.spyOn(notifications, 'fetchPushRules').mockRejectedValue(new Error('offline'));
    renderCard();
    expect(await screen.findByRole('combobox', { name: 'Room notification mode' })).toHaveDisplayValue('Unknown');
    expect(screen.getByRole('button', { name: 'Mute' })).toBeDisabled();
  });

  it('closes on Escape, but not on the Escape of a dialog opened from it', async () => {
    vi.spyOn(notifications, 'fetchPushRules').mockResolvedValue({} as never);
    const user = userEvent.setup();
    const { onClose } = renderCard();
    await user.click(screen.getByRole('button', { name: 'Threads' }));
    await screen.findByRole('dialog');
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByRole('dialog')).not.toBeInTheDocument());
    expect(onClose).not.toHaveBeenCalled();

    screen.getByRole('button', { name: 'Threads' }).focus();
    await user.keyboard('{Escape}');
    expect(onClose).toHaveBeenCalledOnce();
  });
});
