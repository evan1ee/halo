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
  /** Whether this browser may start the comparison now, see `START_GRACE_MS`. */
  canStart: boolean;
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

/**
 * How long a browser that accepted a request leaves the start of the comparison to the device that asked. Halo iOS starts as soon
 * as it is accepted, and two starts that cross can leave it on a comparison that was replaced, which never finishes. Some clients
 * wait for the other side instead, so the person can start it here after that.
 */
export const START_GRACE_MS = 10_000;

let activeRequest: VerificationRequest | null = null;
let activeVerifier: Verifier | null = null;
let activeSas: ShowSasCallbacks | null = null;
let waitingConfirm = false;
let starting = false;
let graceOver = false;
let graceTimer: ReturnType<typeof setTimeout> | null = null;
/** Verifiers whose `verify()` was called: a second call could send the accept twice. */
const running = new WeakSet<Verifier>();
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
    canStart: phase === 'ready' && (req.initiatedByMe || graceOver),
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
  starting = false;
  graceOver = false;
  if (graceTimer) clearTimeout(graceTimer);
  graceTimer = null;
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
    run(verifier);
  }

  /**
   * Whichever side started, the SDK exchanges keys only once `verify()` is called: it accepts a comparison the other device
   * started, and only waits for one started here. It approves nothing; that takes `confirmSas()`.
   */
  function run(verifier: Verifier) {
    if (running.has(verifier)) return;
    running.add(verifier);
    verifier.verify().catch((err: unknown) => {
      if (activeVerifier !== verifier || !activeRequest) return;
      const ended = activeRequest.phase === VerificationPhase.Cancelled || activeRequest.phase === VerificationPhase.Done;
      sync(ended ? null : err instanceof Error ? err.message : 'Verification failed.');
    });
  }

  function startGrace(req: VerificationRequest) {
    if (req.initiatedByMe || graceTimer || req.phase !== VerificationPhase.Ready) return;
    graceTimer = setTimeout(() => {
      graceOver = true;
      sync();
    }, START_GRACE_MS);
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
      startGrace(req);
      sync();
    };

    req.on(VerificationRequestEvent.Change, onChange);
    cleanupRequestListeners = () => {
      req.off(VerificationRequestEvent.Change, onChange);
    };

    if (req.verifier) attachVerifier(req.verifier);
    startGrace(req);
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
      const req = activeRequest;
      if (!req) return;
      try {
        // The SDK reports the change when this is done, and a comparison the other device has started by then.
        await req.accept();
      } catch (err) {
        if (activeRequest === req) sync(err instanceof Error ? err.message : 'Could not accept verification request.');
      }
    },

    async startSas() {
      const req = activeRequest;
      // The other device may have started since the button was drawn: a second start would cross with it.
      if (!req || starting || req.verifier) return;
      starting = true;
      try {
        const verifier = await req.startVerification('m.sas.v1');
        if (activeRequest !== req) return;
        attachVerifier(verifier);
        sync();
      } catch (err) {
        if (activeRequest === req) sync(err instanceof Error ? err.message : 'Could not start emoji comparison.');
      } finally {
        if (activeRequest === req) starting = false;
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
