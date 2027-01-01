import { act, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { haloMatrix } from '@/matrix/client';
import type { TimelineItem } from '@/matrix/timeline';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore, type RoomSummary } from '@/stores/matrixStore';
import { TimelineView } from './TimelineView';

const ROOM = '!r:halo.test';

function item(eventId: string, patch: Partial<TimelineItem> = {}): TimelineItem {
  return {
    eventId,
    rowKey: eventId,
    sender: '@bob:halo.test',
    senderName: 'Bob',
    senderAvatarMxc: null,
    timestamp: 1_000,
    type: 'm.room.message',
    msgtype: 'm.text',
    body: `message ${eventId}`,
    isOwn: false,
    isRedacted: false,
    isEdited: false,
    isEncrypted: true,
    isDecryptionFailure: false,
    isSticker: false,
    threadReplies: 0,
    reactions: [],
    sendStatus: 'confirmed',
    isUnproven: false,
    ...patch,
  };
}

const room = {
  roomId: ROOM,
  name: 'Weekend plans',
  topic: '',
  avatarMxc: null,
  membership: 'joined',
  isEncrypted: true,
  isDirect: false,
  isFavourite: false,
  isLowPriority: false,
  memberCount: 3,
  lastEventTs: 0,
  lastMessagePreview: '',
  lastMessageSender: '',
  readState: { roomID: ROOM, attention: false, hasUnread: false, display: { kind: 'none' }, confidence: 'exact', badgeCount: 0, reasons: new Set() },
  typingUsers: [],
} satisfies RoomSummary;

function open(timeline: TimelineItem[], props: Partial<Parameters<typeof TimelineView>[0]> = {}) {
  useMatrixStore.setState({ rooms: [room], activeRoomId: ROOM, timeline, jumpTarget: null });
  const on = { onShowSidebar: vi.fn(), onBackMobile: vi.fn() };
  render(<TimelineView backdrop="plain" sidebarHidden={false} {...on} {...props} />);
  return on;
}

let contentHeight = 0;
beforeEach(() => {
  vi.restoreAllMocks();
  Element.prototype.scrollIntoView = vi.fn();
  Element.prototype.scrollTo = vi.fn() as never;
  useAuthStore.setState({ session: { userId: '@me:halo.test' } as never });
  contentHeight = 5_000;
  vi.spyOn(HTMLElement.prototype, 'offsetHeight', 'get').mockReturnValue(600);
  vi.spyOn(HTMLElement.prototype, 'offsetWidth', 'get').mockReturnValue(800);
  vi.spyOn(Element.prototype, 'clientHeight', 'get').mockReturnValue(600);
  vi.spyOn(Element.prototype, 'scrollHeight', 'get').mockImplementation(() => contentHeight);
});

describe('TimelineView', () => {
  it('opens at the newest message, and stays where the person scrolled to', () => {
    open([item('$1')]);
    const messages = screen.getByTestId('messages');
    expect(messages.scrollTop).toBe(5_000);

    messages.scrollTop = 1_000;
    act(() => void messages.dispatchEvent(new Event('scroll', { bubbles: true })));
    contentHeight = 6_000;
    act(() => useMatrixStore.setState({ timeline: [item('$1'), item('$2')] }));
    expect(messages.scrollTop).toBe(1_000);
  });

  it('calls a chat empty only once it has been read', () => {
    useMatrixStore.setState({ isTimelineRead: false });
    open([]);
    expect(screen.getByText('Opening chat…')).toBeInTheDocument();
    act(() => useMatrixStore.setState({ isTimelineRead: true }));
    expect(screen.getByText(/No messages in this timeline yet/)).toBeInTheDocument();
  });

  it('shows the info card and a thread in the same place, one at a time', async () => {
    const user = userEvent.setup();
    open([item('$1', { threadReplies: 1 }), item('$2', { threadRoot: '$1' })]);
    const avatar = screen.getByRole('button', { name: 'Chat info' });
    await user.click(avatar);
    expect(avatar).toHaveAttribute('aria-expanded', 'true');
    expect(screen.getByRole('complementary', { name: 'Chat info' })).toHaveTextContent('Encrypted, 3 members');

    await user.click(screen.getByRole('button', { name: '1 reply in thread' }));
    expect(screen.getByRole('complementary', { name: 'Thread' })).toBeInTheDocument();
    expect(screen.queryByRole('complementary', { name: 'Chat info' })).not.toBeInTheDocument();

    await user.click(avatar);
    expect(screen.getByRole('complementary', { name: 'Chat info' })).toBeInTheDocument();
    expect(screen.queryByRole('complementary', { name: 'Thread' })).not.toBeInTheDocument();
    await user.click(avatar);
    expect(screen.queryByRole('complementary')).not.toBeInTheDocument();
  });

  it('loads earlier messages until it reaches the one that was searched for', async () => {
    let page = 0;
    const loadOlderMessages = vi.fn(async () => {
      page += 1;
      useMatrixStore.setState({ isLoadingOlder: true });
      await Promise.resolve();
      const older = page === 2 ? [item('$old')] : [item(`$page${page}`)];
      useMatrixStore.setState((s) => ({ timeline: [...older, ...s.timeline], isLoadingOlder: false }));
    });
    useMatrixStore.setState({ canPaginateOlder: true, loadOlderMessages });
    open([item('$1')]);
    act(() => useMatrixStore.setState({ jumpTarget: { roomId: ROOM, eventId: '$old' } }));
    await waitFor(() => expect(useMatrixStore.getState().jumpTarget).toBeNull());
    expect(loadOlderMessages).toHaveBeenCalledTimes(2);
    expect(screen.queryByText('Finding that message…')).not.toBeInTheDocument();
  });

  it('says so when a searched message cannot be reached', async () => {
    useMatrixStore.setState({ canPaginateOlder: false });
    open([item('$1')]);
    const jump = { roomId: ROOM, eventId: '$old' };
    act(() => useMatrixStore.setState({ jumpTarget: jump }));
    expect(await screen.findByText(/couldn’t be found in this chat/)).toBeInTheDocument();
    expect(useMatrixStore.getState().jumpTarget).toBeNull();

    useMatrixStore.setState({ canPaginateOlder: true, loadOlderMessages: vi.fn().mockRejectedValue(new Error('offline')) });
    act(() => useMatrixStore.setState({ jumpTarget: { ...jump } }));
    expect(await screen.findByText('Earlier messages couldn’t be loaded.')).toBeInTheDocument();
  });

  it('reacts from the pill, and keeps an unsent message apart from a sent one', async () => {
    const user = userEvent.setup();
    const react = vi.spyOn(haloMatrix, 'sendReaction').mockResolvedValue('$reaction' as never);
    open([item('$1'), item('~pending', { isOwn: true, sendStatus: 'sending' })]);
    const [received, pending] = screen.getAllByRole('group', { name: 'Message actions' });
    await user.click(within(received!).getByRole('button', { name: 'React with 👍' }));
    await waitFor(() => expect(react).toHaveBeenCalledWith(ROOM, '$1', '👍'));
    expect(screen.getByText('Sending…')).toBeInTheDocument();
    await user.click(within(pending!).getByRole('button', { name: 'More actions' }));
    expect(await screen.findByRole('menuitem', { name: 'Edit' })).toHaveAttribute('aria-disabled', 'true');
  });

  it('keeps a message’s menu open when its send finishes, now with what a sent message can do', async () => {
    const user = userEvent.setup();
    const mine = { rowKey: 'txn1', isOwn: true, body: 'on my way' };
    open([item('~pending', { ...mine, sendStatus: 'sending' })]);
    await user.click(screen.getByRole('button', { name: 'More actions' }));
    const edit = await screen.findByRole('menuitem', { name: 'Edit' });
    expect(edit).toHaveAttribute('aria-disabled', 'true');

    act(() => useMatrixStore.setState({ timeline: [item('$sent', mine)] }));
    expect(screen.getByRole('menuitem', { name: 'Edit' })).toBe(edit);
    expect(edit).not.toHaveAttribute('aria-disabled');
  });

  it('can bring back a hidden sidebar, also with no chat open', async () => {
    const on = open([], { sidebarHidden: true });
    await userEvent.click(screen.getByRole('button', { name: 'Show sidebar' }));
    act(() => useMatrixStore.setState({ activeRoomId: null }));
    await userEvent.click(screen.getByRole('button', { name: 'Show sidebar' }));
    expect(on.onShowSidebar).toHaveBeenCalledTimes(2);
  });
});
