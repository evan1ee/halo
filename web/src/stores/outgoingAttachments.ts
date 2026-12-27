import { create } from 'zustand';
import { AttachmentError, MAX_ATTACHMENT_BYTES, type AttachmentSend } from '@/matrix/attachments';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from './authStore';

export interface OutgoingAttachment {
  id: number;
  roomId: string;
  name: string;
  /** Why it wasn't sent; null while it is on its way. */
  error: string | null;
  /** False when another attempt can't succeed (the file is too large). */
  canRetry: boolean;
}

interface OutgoingAttachmentsState {
  items: OutgoingAttachment[];
  add: (roomId: string, file: File, caption?: string) => void;
  retry: (id: number) => void;
  dismiss: (id: number) => void;
  clear: () => void;
}

export function attachmentErrorMessage(err: unknown): string {
  if (!(err instanceof AttachmentError)) return "This file couldn't be sent.";
  switch (err.code) {
    case 'tooLarge': {
      const megabytes = Math.floor((err.limitBytes ?? 0) / (1024 * 1024));
      return megabytes > 0 ? `This file is larger than the limit of ${megabytes} MB.` : 'This file is too large for the server.';
    }
    case 'cryptoNotReady':
      return "Encryption isn't ready, so this file wasn't sent.";
    case 'encryptionChanged':
      return "This room's encryption changed, so this file wasn't sent.";
    case 'roomUnknown':
      return "This room isn't available, so this file wasn't sent.";
  }
}

const sends = new Map<number, AttachmentSend>();
let nextId = 1;
/** Files go one at a time: each is held in memory several times over while it is encrypted. */
let queue: Promise<void> = Promise.resolve();

export const useOutgoingAttachments = create<OutgoingAttachmentsState>((set, get) => {
  const update = (id: number, change: Pick<OutgoingAttachment, 'error' | 'canRetry'>) =>
    set({ items: get().items.map((item) => (item.id === id ? { ...item, ...change } : item)) });
  const failure = (err: unknown) => ({
    error: attachmentErrorMessage(err),
    canRetry: !(err instanceof AttachmentError && err.code === 'tooLarge'),
  });

  const enqueue = (id: number) => {
    queue = queue.then(async () => {
      const send = sends.get(id);
      if (!send) return; // dismissed, or the account changed while it waited
      try {
        await send.send();
        sends.delete(id);
        set({ items: get().items.filter((item) => item.id !== id) });
      } catch (err) {
        update(id, failure(err));
      }
    });
  };

  return {
    items: [],
    add(roomId, file, caption) {
      const id = nextId++;
      const item: OutgoingAttachment = { id, roomId, name: file.name, error: null, canRetry: true };
      if (file.size > MAX_ATTACHMENT_BYTES) {
        set({ items: [...get().items, { ...item, ...failure(new AttachmentError('tooLarge', MAX_ATTACHMENT_BYTES)) }] });
        return;
      }
      sends.set(id, haloMatrix.createAttachmentSend(roomId, file, caption));
      set({ items: [...get().items, item] });
      enqueue(id);
    },
    retry(id) {
      const item = get().items.find((candidate) => candidate.id === id);
      if (!item?.error || !item.canRetry) return;
      update(id, { error: null, canRetry: true });
      enqueue(id);
    },
    dismiss(id) {
      sends.get(id)?.discard();
      sends.delete(id);
      set({ items: get().items.filter((item) => item.id !== id) });
    },
    clear() {
      sends.clear();
      set({ items: [] });
    },
  };
});

// A file picked under one account never waits into another account's session.
useAuthStore.subscribe((state, previous) => {
  if (state.session?.userId !== previous.session?.userId) useOutgoingAttachments.getState().clear();
});
