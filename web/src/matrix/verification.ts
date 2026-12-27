import { create } from 'zustand';
import type { MatrixClient } from 'matrix-js-sdk';
import {
  CryptoEvent,
  VerificationPhase,
  VerificationRequestEvent,
  VerifierEvent,
  type ShowSasCallbacks,
  type VerificationRequest,
  type Verifier,
} from 'matrix-js-sdk/lib/crypto-api/index.js';

export type VerificationUiPhase =
  | 'requested'
  | 'ready'
  | 'started'
  | 'showing_sas'
  | 'waiting_confirm'
  | 'done'
  | 'cancelled';

export interface VerificationSnapshot {
  requestId: string;
  otherUserId: string;
  otherDeviceId?: string;
  initiatedByMe: boolean;
  isSelfVerification: boolean;
  phase: VerificationUiPhase;
  emojis?: Array<{ symbol: string; name: string }>;
  decimals?: [number, number, number];
  cancellationCode?: string | null;
  error?: string | null;
}

interface VerificationStoreState {
  snapshot: VerificationSnapshot | null;
  bindClient: (client: MatrixClient) => () => void;
  startSelfVerification: (client: MatrixClient) => Promise<void>;
  startDeviceVerification: (client: MatrixClient, userId: string, deviceId: string) => Promise<void>;
  accept: () => Promise<void>;
  startSas: () => Promise<void>;
  confirmSas: () => Promise<void>;
  mismatchSas: () => void;
  cancel: () => Promise<void>;
  dismiss: () => void;
}

let activeRequest: VerificationRequest | null = null;
let activeVerifier: Verifier | null = null;
let activeSas: ShowSasCallbacks | null = null;
let waitingConfirm = false;
let cleanupRequestListeners: (() => void) | null = null;
let cleanupVerifierListeners: (() => void) | null = null;

function mapPhase(phase: VerificationPhase): VerificationUiPhase {
  switch (phase) {
    case VerificationPhase.Ready:
      return 'ready';
    case VerificationPhase.Started:
      return 'started';
    case VerificationPhase.Done:
      return 'done';
    case VerificationPhase.Cancelled:
      return 'cancelled';
    default:
      return 'requested';
  }
}

function buildSnapshot(req: VerificationRequest, error?: string | null): VerificationSnapshot {
  let phase: VerificationUiPhase = mapPhase(req.phase);
  let emojis: Array<{ symbol: string; name: string }> | undefined;
  let decimals: [number, number, number] | undefined;

  if (req.phase === VerificationPhase.Started && activeSas) {
    phase = waitingConfirm ? 'waiting_confirm' : 'showing_sas';
    emojis = activeSas.sas.emoji?.map(([symbol, name]) => ({ symbol, name }));
    decimals = activeSas.sas.decimal;
  }

  return {
    requestId: req.transactionId ?? `${req.otherUserId}:${req.otherDeviceId ?? 'self'}`,
    otherUserId: req.otherUserId,
    otherDeviceId: req.otherDeviceId,
    initiatedByMe: req.initiatedByMe,
    isSelfVerification: req.isSelfVerification,
    phase,
    emojis,
    decimals,
    cancellationCode: req.cancellationCode,
    error: error ?? null,
  };
}

function clearActive() {
  cleanupVerifierListeners?.();
  cleanupVerifierListeners = null;
  cleanupRequestListeners?.();
  cleanupRequestListeners = null;
  activeRequest = null;
  activeVerifier = null;
  activeSas = null;
  waitingConfirm = false;
}

export const useVerificationStore = create<VerificationStoreState>((set, get) => {
  function sync(error?: string | null) {
    if (!activeRequest) return;
    set({ snapshot: buildSnapshot(activeRequest, error) });
  }

  function attachVerifier(verifier: Verifier) {
    if (activeVerifier === verifier) return;
    cleanupVerifierListeners?.();
    activeVerifier = verifier;

    const onShowSas = (sas: ShowSasCallbacks) => {
      activeSas = sas;
      waitingConfirm = false;
      sync();
    };
    const onCancel = () => {
      activeSas = null;
      waitingConfirm = false;
      sync();
    };

    verifier.on(VerifierEvent.ShowSas, onShowSas);
    verifier.on(VerifierEvent.Cancel, onCancel);
    cleanupVerifierListeners = () => {
      verifier.off(VerifierEvent.ShowSas, onShowSas);
      verifier.off(VerifierEvent.Cancel, onCancel);
    };

    const existingSas = verifier.getShowSasCallbacks();
    if (existingSas) {
      onShowSas(existingSas);
    }
  }

  function trackRequest(req: VerificationRequest) {
    clearActive();
    activeRequest = req;

    const onChange = () => {
      if (req.verifier) attachVerifier(req.verifier);
      if (req.phase === VerificationPhase.Done || req.phase === VerificationPhase.Cancelled) {
        activeSas = null;
        waitingConfirm = false;
      }
      sync();
    };

    req.on(VerificationRequestEvent.Change, onChange);
    cleanupRequestListeners = () => {
      req.off(VerificationRequestEvent.Change, onChange);
    };

    if (req.verifier) attachVerifier(req.verifier);
    sync();
  }

  return {
    snapshot: null,

    bindClient(client) {
      const onRequest = (req: VerificationRequest) => {
        trackRequest(req);
      };
      client.on(CryptoEvent.VerificationRequestReceived, onRequest);
      return () => {
        client.off(CryptoEvent.VerificationRequestReceived, onRequest);
        clearActive();
        set({ snapshot: null });
      };
    },

    async startSelfVerification(client) {
      const crypto = client.getCrypto();
      if (!crypto) throw new Error('E2EE crypto is not initialized on this session.');
      const req = await crypto.requestOwnUserVerification();
      trackRequest(req);
    },

    async startDeviceVerification(client, userId, deviceId) {
      const crypto = client.getCrypto();
      if (!crypto) throw new Error('E2EE crypto is not initialized on this session.');
      const req = await crypto.requestDeviceVerification(userId, deviceId);
      trackRequest(req);
    },

    async accept() {
      if (!activeRequest) return;
      try {
        await activeRequest.accept();
        if (activeRequest.verifier) {
          attachVerifier(activeRequest.verifier);
          void activeRequest.verifier.verify().catch(() => sync());
        }
        sync();
      } catch (err) {
        sync(err instanceof Error ? err.message : 'Could not accept verification request.');
      }
    },

    async startSas() {
      if (!activeRequest) return;
      try {
        const verifier = await activeRequest.startVerification('m.sas.v1');
        attachVerifier(verifier);
        sync();
        void verifier.verify().catch((err: unknown) => {
          if (activeRequest?.phase !== VerificationPhase.Cancelled && activeRequest?.phase !== VerificationPhase.Done) {
            sync(err instanceof Error ? err.message : 'Verification failed.');
          }
        });
      } catch (err) {
        sync(err instanceof Error ? err.message : 'Could not start emoji comparison.');
      }
    },

    async confirmSas() {
      if (!activeSas) return;
      waitingConfirm = true;
      sync();
      try {
        await activeSas.confirm();
        sync();
      } catch (err) {
        waitingConfirm = false;
        sync(err instanceof Error ? err.message : 'Could not confirm verification.');
      }
    },

    mismatchSas() {
      if (!activeSas) return;
      activeSas.mismatch();
      activeSas = null;
      waitingConfirm = false;
      sync();
    },

    async cancel() {
      try {
        if (activeVerifier && !activeVerifier.hasBeenCancelled) {
          activeVerifier.cancel(new Error('User cancelled verification.'));
        } else if (activeRequest && activeRequest.pending) {
          await activeRequest.cancel();
        }
      } catch {
        // best-effort cancel
      }
      const prev = get().snapshot;
      clearActive();
      set({
        snapshot: prev ? { ...prev, phase: 'cancelled', cancellationCode: prev.cancellationCode ?? 'm.user' } : null,
      });
    },

    dismiss() {
      clearActive();
      set({ snapshot: null });
    },
  };
});
