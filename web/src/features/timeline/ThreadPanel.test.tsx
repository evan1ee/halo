import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { haloMatrix } from '@/matrix/client';
import type { TimelineItem } from '@/matrix/timeline';
import { ThreadPanel } from './ThreadPanel';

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

describe('ThreadPanel', () => {
  const sendSpy = vi.spyOn(haloMatrix, 'sendTextMessage');

  beforeEach(() => {
    sendSpy.mockReset();
    sendSpy.mockResolvedValue('$sent');
    Element.prototype.scrollIntoView = vi.fn();
  });

  it('renders root and replies and sends a fallback thread reply', async () => {
    const user = userEvent.setup();
    const timeline = [
      item('$root', { body: 'Thread starter' }),
      item('$r1', { body: 'First reply', threadRoot: '$root', timestamp: 2_000 }),
      item('$pending', { body: 'Pending reply', threadRoot: '$root', sendStatus: 'sending', timestamp: 3_000 }),
      item('$other', { body: 'Unrelated message' }),
    ];

    render(
      <ThreadPanel
        roomId="!r:halo.test"
        rootEventId="$root"
        timeline={timeline}
        sendOnEnter
        onClose={vi.fn()}
      />,
    );

    expect(screen.getByText('Thread starter')).toBeInTheDocument();
    expect(screen.getByText('First reply')).toBeInTheDocument();
    expect(screen.getByText('Pending reply')).toBeInTheDocument();
    expect(screen.queryByText('Unrelated message')).not.toBeInTheDocument();

    const composer = screen.getByLabelText('Reply in thread');
    await user.type(composer, 'My reply{Enter}');

    await waitFor(() => {
      expect(sendSpy).toHaveBeenCalledWith('!r:halo.test', 'My reply', {
        threadRootId: '$root',
        latestThreadEventId: '$r1',
        replyToEventId: undefined,
      });
    });
  });

  it('sends an explicit reply to a specific message inside the thread', async () => {
    const user = userEvent.setup();
    const timeline = [
      item('$root', { body: 'Root' }),
      item('$r1', { body: 'Target reply', threadRoot: '$root', senderName: 'Carol' }),
    ];

    render(
      <ThreadPanel
        roomId="!r:halo.test"
        rootEventId="$root"
        timeline={timeline}
        sendOnEnter
        onClose={vi.fn()}
      />,
    );

    await user.click(screen.getByLabelText('Reply to Carol in thread'));
    expect(screen.getByText(/Replying to Carol/)).toBeInTheDocument();

    await user.type(screen.getByLabelText('Reply in thread'), 'Specific answer{Enter}');

    await waitFor(() => {
      expect(sendSpy).toHaveBeenCalledWith('!r:halo.test', 'Specific answer', {
        threadRootId: '$root',
        latestThreadEventId: '$r1',
        replyToEventId: '$r1',
      });
    });
  });

  it('shows honest notice when the root event is not loaded', () => {
    render(
      <ThreadPanel
        roomId="!r:halo.test"
        rootEventId="$missing"
        timeline={[item('$r1', { threadRoot: '$missing', body: 'Loaded reply' })]}
        sendOnEnter
        onClose={vi.fn()}
      />,
    );

    expect(screen.getByText('Original message is not loaded in this view yet.')).toBeInTheDocument();
    expect(screen.getByText('Loaded reply')).toBeInTheDocument();
  });
});
