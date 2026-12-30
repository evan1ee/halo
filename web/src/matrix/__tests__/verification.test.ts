import { EventEmitter } from 'node:events';
import type { MatrixClient } from 'matrix-js-sdk';
import {
  CryptoEvent,
  VerificationPhase,
  VerificationRequestEvent,
  VerifierEvent,
  type ShowSasCallbacks,
} from 'matrix-js-sdk/lib/crypto-api/index.js';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { START_GRACE_MS, useVerificationStore } from '../verification';

/** Like the SDK's: keys are exchanged only after `verify()`, and it settles when the verification ends. */
class FakeVerifier extends EventEmitter {
  hasBeenCancelled = false;
  sas: ShowSasCallbacks | null = null;
  fail!: (error: Error) => void;
  private readonly ended = new Promise<void>((_resolve, reject) => { this.fail = reject; });
  verify = vi.fn(() => this.ended);
  cancel = vi.fn();
  getShowSasCallbacks = () => this.sas;

  showSas() {
    this.sas = { sas: { decimal: [1, 2, 3] }, confirm: vi.fn().mockResolvedValue(undefined), mismatch: vi.fn(), cancel: vi.fn() };
    this.emit(VerifierEvent.ShowSas, this.sas);
    return this.sas;
  }
}

class FakeRequest extends EventEmitter {
  transactionId = 'txn';
  otherUserId = '@me:example.org';
  otherDeviceId = 'IOS1';
  isSelfVerification = true;
  cancellationCode = null;
  pending = true;
  phase = VerificationPhase.Requested;
  verifier: FakeVerifier | undefined;

  constructor(readonly initiatedByMe: boolean) { super(); }

  accept = vi.fn(async () => { this.become(VerificationPhase.Ready); });
  cancel = vi.fn().mockResolvedValue(undefined);
  startVerification = vi.fn(async () => this.start());

  /** A comparison starts, here or on the other device: the SDK reports both the same way. */
  start(verifier = new FakeVerifier()) {
    this.verifier = verifier;
    this.become(VerificationPhase.Started);
    return verifier;
  }

  become(phase: VerificationPhase) {
    this.phase = phase;
    this.emit(VerificationRequestEvent.Change);
  }
}

const store = () => useVerificationStore.getState();
const settle = () => vi.advanceTimersByTimeAsync(0);
let unbind: () => void;
let client: EventEmitter;

function receive(initiatedByMe: boolean) {
  const request = new FakeRequest(initiatedByMe);
  client.emit(CryptoEvent.VerificationRequestReceived, request);
  return request;
}

beforeEach(() => {
  vi.useFakeTimers();
  client = new EventEmitter();
  unbind = store().bindClient(client as unknown as MatrixClient);
});

afterEach(() => {
  unbind();
  vi.useRealTimers();
});

describe('emoji verification', () => {
  it('takes part in a comparison the other device starts after this browser accepted', async () => {
    const request = receive(false);
    await store().accept();
    const verifier = request.start();
    expect(verifier.verify).toHaveBeenCalledOnce();

    const sas = verifier.showSas();
    expect(store().snapshot?.phase).toBe('showing_sas');
    expect(sas.confirm).not.toHaveBeenCalled(); // only the person approves

    await store().confirmSas();
    expect(sas.confirm).toHaveBeenCalledOnce();
    request.become(VerificationPhase.Done);
    expect(store().snapshot?.phase).toBe('done');
    expect(verifier.verify).toHaveBeenCalledOnce();
  });

  it('takes part in a comparison the other device starts after this browser asked', () => {
    const request = receive(true);
    request.become(VerificationPhase.Ready);
    const verifier = request.start();
    expect(verifier.verify).toHaveBeenCalledOnce();
    expect(request.startVerification).not.toHaveBeenCalled();
  });

  it('takes part once in a comparison that starts while the accept is still being sent', async () => {
    const request = receive(false);
    const verifier = new FakeVerifier();
    request.accept.mockImplementation(async () => {
      request.start(verifier);
      await Promise.resolve();
      request.emit(VerificationRequestEvent.Change);
    });
    await store().accept();
    expect(verifier.verify).toHaveBeenCalledOnce();
  });

  it('starts once, however often it is asked to, and runs that comparison once', async () => {
    const request = receive(true);
    request.become(VerificationPhase.Ready);
    await Promise.all([store().startSas(), store().startSas()]);
    await store().startSas();
    expect(request.startVerification).toHaveBeenCalledOnce();
    expect(request.verifier?.verify).toHaveBeenCalledOnce();
  });

  it('does not start when the other device already has', async () => {
    const request = receive(true);
    request.become(VerificationPhase.Ready);
    request.start();
    await store().startSas();
    expect(request.startVerification).not.toHaveBeenCalled();
  });

  it('can start again after a start that failed', async () => {
    const request = receive(true);
    request.become(VerificationPhase.Ready);
    request.startVerification.mockRejectedValueOnce(new Error('offline'));
    await store().startSas();
    expect(store().snapshot).toMatchObject({ phase: 'ready', error: 'offline', canStart: true });
    await store().startSas();
    expect(request.verifier?.verify).toHaveBeenCalledOnce();
  });

  it('leaves the start to the device that asked for a while', async () => {
    const request = receive(false);
    await store().accept();
    expect(store().snapshot).toMatchObject({ phase: 'ready', canStart: false });
    await vi.advanceTimersByTimeAsync(START_GRACE_MS - 1);
    expect(store().snapshot?.canStart).toBe(false);
    await vi.advanceTimersByTimeAsync(1);
    expect(store().snapshot?.canStart).toBe(true);
    expect(request.startVerification).not.toHaveBeenCalled();
  });

  it('can start at once when this browser asked', () => {
    receive(true).become(VerificationPhase.Ready);
    expect(store().snapshot).toMatchObject({ phase: 'ready', canStart: true });
  });

  it('says so when the comparison fails, but not when it was cancelled', async () => {
    const failing = receive(true).start();
    failing.fail(new Error('offline'));
    await settle();
    expect(store().snapshot?.error).toBe('offline');

    const request = receive(true);
    const cancelled = request.start();
    request.become(VerificationPhase.Cancelled);
    cancelled.fail(new Error('Verification cancelled by them'));
    await settle();
    expect(store().snapshot).toMatchObject({ phase: 'cancelled', error: null });
  });

  it('keeps the end of an old comparison out of a newer request', async () => {
    const old = receive(true).start();
    receive(false);
    old.fail(new Error('old'));
    await settle();
    expect(store().snapshot).toMatchObject({ phase: 'requested', error: null });
  });
});
