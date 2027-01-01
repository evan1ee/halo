import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { HaloStorage } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore, type RoomSummary } from '@/stores/matrixStore';
import { RoomSidebar } from './RoomSidebar';

const ME = '@me:halo.test';
const openMessage = vi.fn();
const selectRoom = vi.fn(async () => {});

function room(name: string, patch: Partial<RoomSummary> = {}): RoomSummary {
  const roomId = `!${name}:halo.test`;
  return {
    roomId,
    name,
    topic: '',
    avatarMxc: null,
    membership: 'joined',
    isEncrypted: true,
    isDirect: false,
    isFavourite: false,
    isLowPriority: false,
    memberCount: 2,
    lastEventTs: 0,
    lastMessagePreview: '',
    lastMessageSender: '',
    readState: { roomID: roomId, attention: false, hasUnread: false, display: { kind: 'none' }, confidence: 'exact', badgeCount: 0, reasons: new Set() },
    typingUsers: [],
    ...patch,
  };
}

function renderSidebar(rooms: RoomSummary[]) {
  useAuthStore.setState({ session: { userId: ME } as never, syncState: 'syncing' });
  useMatrixStore.setState({ rooms, spaces: [], selectedSpaceId: null, roomFilter: 'all', roomQuery: '', activeRoomId: null, openMessage, selectRoom });
  const on = {
    onOpenSearch: vi.fn(),
    onOpenServices: vi.fn(),
    onOpenSettings: vi.fn(),
    onOpenCreateSpace: vi.fn(),
    onOpenSpaceHome: vi.fn(),
    onOpenExplore: vi.fn(),
    onHide: vi.fn(),
  };
  render(<RoomSidebar {...on} />);
  return on;
}

beforeEach(() => {
  vi.restoreAllMocks();
  openMessage.mockReset();
  selectRoom.mockClear();
  // The virtual list draws rows only in a list that has a height.
  vi.spyOn(Element.prototype, 'clientHeight', 'get').mockReturnValue(800);
  vi.spyOn(Element.prototype, 'clientWidth', 'get').mockReturnValue(320);
});

describe('RoomSidebar', () => {
  it('shows a favourite as a face with its unread count, and not again as a row', async () => {
    const unread = { ...room('Alice').readState, attention: true, hasUnread: true, display: { kind: 'count' as const, value: 3 } };
    renderSidebar([room('Alice', { isFavourite: true, readState: unread }), room('Reading club')]);
    const faces = screen.getByRole('group', { name: 'Favourites' });
    expect(within(faces).getByRole('button', { name: 'Alice' })).toBeInTheDocument();
    expect(within(faces).getByRole('img', { name: '3 unread' })).toBeInTheDocument();
    expect(screen.getAllByRole('button', { name: 'Alice' })).toHaveLength(1);
    expect(await screen.findByRole('button', { name: 'Reading club' })).toBeInTheDocument();
  });

  it('shows no lock beside a chat, encrypted or not', async () => {
    renderSidebar([room('Open club', { isEncrypted: false }), room('Reading club')]);
    for (const name of ['Open club', 'Reading club']) {
      const row = (await screen.findByRole('button', { name })).parentElement!;
      expect(row.querySelector('svg')).toBeNull();
    }
  });

  it('searches chats and messages in place of the list, and opens the message that was found', async () => {
    vi.spyOn(HaloStorage, 'searchMessages').mockResolvedValue([
      { key: 'k1', userId: ME, roomId: '!Weekend:halo.test', eventId: '$train', sender: '@bob:halo.test', body: 'The train leaves at ten', bodyLower: '', timestamp: 1 },
      { key: 'k2', userId: ME, roomId: '!left:halo.test', eventId: '$gone', sender: '@bob:halo.test', body: 'train in a chat I left', bodyLower: '', timestamp: 1 },
    ]);
    const user = userEvent.setup();
    renderSidebar([room('Weekend', { isFavourite: true }), room('Model trains')]);
    await user.type(screen.getByRole('searchbox'), 'train');
    expect(screen.queryByRole('group', { name: 'Show' })).not.toBeInTheDocument();
    expect(screen.queryByRole('group', { name: 'Favourites' })).not.toBeInTheDocument();
    expect(within(screen.getByRole('region', { name: 'Chats' })).getByRole('button')).toHaveAccessibleName('Model trains');

    const messages = await screen.findByRole('region', { name: 'Messages' });
    expect(within(messages).getAllByRole('button')).toHaveLength(1);
    await user.click(within(messages).getByRole('button', { name: /train leaves at ten/ }));
    expect(openMessage).toHaveBeenCalledWith('!Weekend:halo.test', '$train');

    await user.click(screen.getByRole('button', { name: 'Clear search' }));
    expect(screen.getByRole('group', { name: 'Favourites' })).toBeInTheDocument();
  });

  it('says nothing was found only once the messages were searched', async () => {
    let finish: (rows: []) => void = () => {};
    vi.spyOn(HaloStorage, 'searchMessages').mockReturnValue(new Promise((resolve) => { finish = resolve; }));
    const user = userEvent.setup();
    renderSidebar([room('Weekend')]);
    await user.type(screen.getByRole('searchbox'), 'zebra');
    expect(screen.getByRole('status')).toHaveTextContent('Searching messages…');
    await waitFor(() => expect(HaloStorage.searchMessages).toHaveBeenCalled());
    finish([]);
    await waitFor(() => expect(screen.getByRole('status')).toHaveTextContent('No chat or message with those words.'));
  });

  it('does not pass a failed search off as an empty one', async () => {
    vi.spyOn(HaloStorage, 'searchMessages').mockRejectedValue(new Error('no database'));
    const user = userEvent.setup();
    renderSidebar([]);
    await user.type(screen.getByRole('searchbox'), 'zebra');
    await waitFor(() => expect(screen.getByRole('status')).toHaveTextContent('Messages couldn’t be searched in this browser.'));
  });

  it('keeps everything the old header had within reach', async () => {
    const user = userEvent.setup();
    const on = renderSidebar([]);
    await user.click(screen.getByRole('button', { name: 'Settings and Security' }));
    await user.click(screen.getByRole('button', { name: 'Hide sidebar' }));
    for (const name of [/Go to a chat/, 'Services', 'Explore public rooms', 'Create Space']) {
      await user.click(screen.getByRole('button', { name: 'More' }));
      await user.click(await screen.findByRole('menuitem', { name }));
    }
    for (const called of [on.onOpenSettings, on.onHide, on.onOpenSearch, on.onOpenServices, on.onOpenExplore, on.onOpenCreateSpace]) {
      expect(called).toHaveBeenCalledOnce();
    }
  });
});
