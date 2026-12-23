import { act, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { AttachmentError, MAX_ATTACHMENT_BYTES } from '@/matrix/attachments';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import { useOutgoingAttachments } from '@/stores/outgoingAttachments';
import { OutgoingAttachments } from './OutgoingAttachments';

const ROOM = '!room:example.org';
const file = (name = 'plan.pdf') => new File(['x'], name);

function stubSends(...sends: Array<() => Promise<void>>) {
  const discard = vi.fn();
  const create = vi.spyOn(haloMatrix, 'createAttachmentSend');
  for (const send of sends) create.mockImplementationOnce(() => ({ send, discard }));
  return { create, discard };
}

beforeEach(() => {
  vi.restoreAllMocks();
  useOutgoingAttachments.getState().clear();
});

describe('OutgoingAttachments', () => {
  it('shows a file as sending until the server has it', async () => {
    let finish = () => {};
    stubSends(() => new Promise<void>((resolve) => { finish = resolve; }));
    render(<OutgoingAttachments roomId={ROOM} />);
    act(() => useOutgoingAttachments.getState().add(ROOM, file()));

    expect(screen.getByText('plan.pdf')).toBeInTheDocument();
    expect(screen.getByRole('status')).toHaveTextContent('Sending…');
    await act(async () => { await Promise.resolve(); finish(); });
    await waitFor(() => expect(screen.queryByText('plan.pdf')).not.toBeInTheDocument());
  });

  it('says why a file was not sent, and Retry sends the same one', async () => {
    const send = vi.fn<() => Promise<void>>().mockRejectedValueOnce(new AttachmentError('cryptoNotReady')).mockResolvedValueOnce();
    const { create } = stubSends(send);
    render(<OutgoingAttachments roomId={ROOM} />);
    act(() => useOutgoingAttachments.getState().add(ROOM, file()));

    expect(await screen.findByRole('alert')).toHaveTextContent("Encryption isn't ready, so this file wasn't sent.");
    await userEvent.click(screen.getByRole('button', { name: 'Retry' }));
    await waitFor(() => expect(screen.queryByText('plan.pdf')).not.toBeInTheDocument());
    expect(send).toHaveBeenCalledTimes(2);
    expect(create).toHaveBeenCalledTimes(1);
  });

  it('refuses a file over the limit at once and offers no Retry', () => {
    const { create } = stubSends();
    const large = file();
    Object.defineProperty(large, 'size', { value: MAX_ATTACHMENT_BYTES + 1 });
    render(<OutgoingAttachments roomId={ROOM} />);
    act(() => useOutgoingAttachments.getState().add(ROOM, large));

    expect(screen.getByRole('alert')).toHaveTextContent('larger than the limit of 50 MB');
    expect(screen.queryByRole('button', { name: 'Retry' })).not.toBeInTheDocument();
    expect(create).not.toHaveBeenCalled();
  });

  it('dismisses a failed file with its unsent message', async () => {
    const { discard } = stubSends(() => Promise.reject(new Error('offline')));
    render(<OutgoingAttachments roomId={ROOM} />);
    act(() => useOutgoingAttachments.getState().add(ROOM, file()));
    await userEvent.click(await screen.findByRole('button', { name: 'Dismiss' }));
    expect(discard).toHaveBeenCalledOnce();
    expect(screen.queryByText('plan.pdf')).not.toBeInTheDocument();
  });

  it('forgets waiting files when the account changes', async () => {
    stubSends(() => Promise.reject(new Error('offline')));
    render(<OutgoingAttachments roomId={ROOM} />);
    act(() => useOutgoingAttachments.getState().add(ROOM, file()));
    await screen.findByRole('alert');
    act(() => useAuthStore.setState({
      session: { userId: '@other:example.org', homeserverUrl: '', accessToken: '', deviceId: '', createdAt: 0 },
    }));
    expect(screen.queryByText('plan.pdf')).not.toBeInTheDocument();
  });

  it('shows only the files of its room', () => {
    stubSends(() => new Promise(() => {}));
    render(<OutgoingAttachments roomId="!other:example.org" />);
    act(() => useOutgoingAttachments.getState().add(ROOM, file()));
    expect(screen.queryByText('plan.pdf')).not.toBeInTheDocument();
  });
});
