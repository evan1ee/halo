import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { ScheduledEventSummary } from '@/domain/scheduledSend';
import * as api from '@/matrix/scheduledSend';
import { ScheduledSendModal } from './ScheduledSendModal';

vi.mock('@/matrix/client', () => ({ haloMatrix: { getClient: () => ({}) } }));
vi.mock('@/matrix/scheduledSend');

const sendAtMs = 1_798_703_837_589;
const waiting = (overrides: Partial<ScheduledEventSummary> = {}): ScheduledEventSummary => ({
  delayId: 'd1',
  roomId: '!r:h',
  sendAtMs,
  body: null,
  eventType: 'm.room.encrypted',
  ...overrides,
});

const open = () =>
  render(<ScheduledSendModal open onOpenChange={() => {}} roomId="!r:h" draft="" onScheduled={() => {}} />);

describe('ScheduledSendModal', () => {
  beforeEach(() => {
    vi.resetAllMocks();
    vi.mocked(api.fetchDelayedEventCapabilities).mockResolvedValue({ enabled: true, maxDelayMs: 86_400_000 });
  });

  it("shows this room's encrypted message with its send time", async () => {
    vi.mocked(api.listScheduledEvents).mockResolvedValue([waiting(), waiting({ delayId: 'd2', roomId: '!other:h' })]);
    open();
    expect(await screen.findByText('Waiting (1)')).toBeInTheDocument();
    expect(screen.getByText('Encrypted message')).toBeInTheDocument();
    expect(screen.getByText(new Date(sendAtMs).toLocaleString())).toBeInTheDocument();
  });

  it.each([['Cancel', 'cancel'], ['Send now', 'send']] as const)('%s removes the row', async (title, action) => {
    vi.mocked(api.listScheduledEvents).mockResolvedValue([waiting()]);
    vi.mocked(api.updateDelayedEvent).mockResolvedValue();
    open();
    fireEvent.click(await screen.findByTitle(title));
    await waitFor(() => expect(screen.queryByText('Waiting (1)')).not.toBeInTheDocument());
    expect(api.updateDelayedEvent).toHaveBeenCalledWith(expect.anything(), 'd1', action);
  });

  it('says so when cancelling failed, and keeps the row while the server still has it', async () => {
    vi.mocked(api.listScheduledEvents).mockResolvedValue([waiting()]);
    vi.mocked(api.updateDelayedEvent).mockRejectedValue(new Error('Could not cancel scheduled message (500).'));
    open();
    fireEvent.click(await screen.findByTitle('Cancel'));
    expect(await screen.findByRole('alert')).toHaveTextContent('Could not cancel');
    expect(screen.getByText('Waiting (1)')).toBeInTheDocument();
  });

  it('says so when the list cannot be loaded', async () => {
    vi.mocked(api.listScheduledEvents).mockRejectedValue(new Error('Could not load scheduled messages (500).'));
    open();
    expect(await screen.findByRole('alert')).toHaveTextContent('Could not load scheduled messages');
  });
});
