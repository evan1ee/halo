import * as sdk from 'matrix-js-sdk';
import type { MatrixClient, Room } from 'matrix-js-sdk';
import {
  BADGE_EVENT_TYPES,
  BadgeAnchorKey,
  buildBadgeAnchorContent,
  computeBadgeAnchorHash,
} from '@/domain/badge/protocol';
import {
  buildCoinLedgerMarkerContent,
  COIN_EVENT_TYPES,
} from '@/domain/coin/protocol';
import { buildFormattedMessageFields, formatOutgoingMessage } from '@/domain/outgoingRichText';
import { NOT_VERIFIED_TEXT } from '@/domain/origin';
import { HaloStorage, type StoredSession } from '@/storage/haloDb';
import { canChangePassword, changePassword } from './accountPassword';
import { createAttachmentSend, type AttachmentSend } from './attachments';
import { listManagedDevices, renameDevice, signOutDevice, type ManagedDevice } from './devices';
import { createRecoveryKey, identityState, IdentityError, resetIdentity, setUpIdentity, type IdentityAttempt, type IdentityState } from './identity';
import { isThisDeviceVerified } from './identityChanges';
import { stopAllLiveLocationShares } from './liveLocation';
import { MediaCache, type MediaRequest, type OpenMedia } from './mediaCache';
import { recover, RecoveryError, RecoveryKeyHolder, type RecoveryResult } from './recovery';
import { countsAsEncrypted } from './senderOrigin';
import { needsProof } from './timeline';
import { useVerificationStore } from './verification';

/** What this device sent would count for nobody, because it isn't verified. */
export class DeviceNotVerifiedError extends Error {
  constructor() {
    super(NOT_VERIFIED_TEXT);
    this.name = 'DeviceNotVerifiedError';
  }
}

export interface LoginCredentials {
  homeserverUrl: string;
  username: string;
  password: string;
  deviceDisplayName?: string;
}

export interface DiscoveredHomeserver {
  baseUrl: string;
  serverName: string;
}

export interface VerificationEmoji {
  symbol: string;
  name: string;
}

export interface ActiveVerification {
  requestId: string;
  otherUserId: string;
  otherDeviceId?: string;
  phase: 'requested' | 'ready' | 'started' | 'showing_sas' | 'done' | 'cancelled';
  emojis?: VerificationEmoji[];
  confirm: () => Promise<void>;
  cancel: () => Promise<void>;
}

/**
 * Normalizes a homeserver URL or server name and performs `.well-known/matrix/client` discovery.
 */
export async function discoverHomeserver(input: string): Promise<DiscoveredHomeserver> {
  const trimmed = input.trim().replace(/\/+$/, '');
  if (!trimmed) {
    throw new Error('Please enter a Matrix homeserver URL or domain.');
  }
  const hasScheme = /^https?:\/\//i.test(trimmed);
  const candidate = hasScheme ? trimmed : `https://${trimmed}`;

  try {
    const url = new URL(candidate);
    // Try .well-known discovery on standard HTTPS domains (skip for raw localhost/IP)
    const isLocal =
      url.hostname === 'localhost' ||
      url.hostname === '127.0.0.1' ||
      /^\d+\.\d+\.\d+\.\d+$/.test(url.hostname);
    if (!isLocal) {
      const wkResp = await fetch(`${url.origin}/.well-known/matrix/client`, {
        method: 'GET',
        headers: { Accept: 'application/json' },
      }).catch(() => null);
      if (wkResp && wkResp.ok) {
        const json = (await wkResp.json()) as { 'm.homeserver'?: { base_url?: string } };
        const discovered = json?.['m.homeserver']?.base_url?.replace(/\/+$/, '');
        if (discovered) {
          return { baseUrl: discovered, serverName: url.hostname };
        }
      }
    }
    return { baseUrl: candidate, serverName: url.hostname };
  } catch {
    throw new Error(`Invalid homeserver URL: ${input}`);
  }
}

export async function loginWithPassword(creds: LoginCredentials): Promise<StoredSession> {
  const { baseUrl } = await discoverHomeserver(creds.homeserverUrl);
  const tempClient = sdk.createClient({ baseUrl });

  const identifier = creds.username.trim().startsWith('@')
    ? { type: 'm.id.user', user: creds.username.trim() }
    : { type: 'm.id.user', user: creds.username.trim() };

  const resp = await tempClient.login('m.login.password', {
    identifier,
    password: creds.password,
    initial_device_display_name: creds.deviceDisplayName ?? 'Halo Web',
  });

  if (!resp.access_token || !resp.user_id || !resp.device_id) {
    throw new Error('Homeserver did not return a valid Matrix session.');
  }

  return {
    userId: resp.user_id,
    homeserverUrl: baseUrl,
    accessToken: resp.access_token,
    deviceId: resp.device_id,
    createdAt: Date.now(),
  };
}

export class HaloMatrixService {
  private client: MatrixClient | null = null;
  private cryptoReady = false;
  private readonly mediaCache = new MediaCache((mxcUrl, signal) => this.downloadMedia(mxcUrl, signal));
  private session: StoredSession | null = null;
  private recoveryKey = new RecoveryKeyHolder();
  /** The client whose secret storage is in use: recovery and identity setup share one key holder. */
  private recovering: MatrixClient | null = null;

  getClient(): MatrixClient | null {
    return this.client;
  }

  getSession(): StoredSession | null {
    return this.session;
  }

  isCryptoReady(): boolean {
    return this.cryptoReady;
  }

  async startSession(session: StoredSession): Promise<MatrixClient> {
    await this.stop();
    this.session = session;
    // One per session, so an attempt that outlives its session can't touch the next one's key.
    const recoveryKey = new RecoveryKeyHolder();
    this.recoveryKey = recoveryKey;

    const safePrefix = `halo_${session.userId.replace(/[^a-zA-Z0-9]/g, '_')}`;
    const createClient = (store: Parameters<typeof sdk.createClient>[0]['store']) =>
      sdk.createClient({
        baseUrl: session.homeserverUrl,
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        oauthClientId: session.oidc?.clientId,
        onTokenRefresh: session.refreshToken
          ? (tokens) => {
              if (!this.session || this.session.userId !== session.userId) return;
              const updated: StoredSession = {
                ...this.session,
                accessToken: tokens.accessToken,
                refreshToken: tokens.refreshToken ?? this.session.refreshToken,
              };
              this.session = updated;
              void HaloStorage.saveSession(updated);
            }
          : undefined,
        userId: session.userId,
        deviceId: session.deviceId,
        store,
        timelineSupport: true,
        cryptoCallbacks: {
          getSecretStorageKey: recoveryKey.getSecretStorageKey,
          cacheSecretStorageKey: recoveryKey.cacheSecretStorageKey,
        },
      });

    let client: MatrixClient;
    try {
      const store = new sdk.IndexedDBStore({ indexedDB, dbName: `${safePrefix}_sync` });
      client = createClient(store);
      // Only once the client has the store: it can't load saved users before that.
      await store.startup();
    } catch (err) {
      // IndexedDB may be restricted (e.g. private browsing).
      console.warn('[HaloMatrix] Saved sync data is unavailable, starting without it:', err);
      client = createClient(new sdk.MemoryStore());
    }

    // Initialize Rust Crypto WASM (identical audited crypto engine to Halo iOS)
    try {
      await client.initRustCrypto({
        useIndexedDB: typeof indexedDB !== 'undefined',
      });
      this.cryptoReady = true;
    } catch (err) {
      console.warn('[HaloMatrix] Rust crypto init failed, continuing without E2EE:', err);
      this.cryptoReady = false;
    }

    this.client = client;
    await client.startClient({ initialSyncLimit: 30 });
    return client;
  }

  async stop(): Promise<void> {
    await stopAllLiveLocationShares().catch(() => {});
    if (this.client) {
      try {
        this.client.stopClient();
      } catch {
        // ignore stop errors
      }
      this.client = null;
    }
    this.mediaCache.clear();
    this.recoveryKey.clear();
    this.cryptoReady = false;
    this.session = null;
  }

  async logout(): Promise<void> {
    await stopAllLiveLocationShares().catch(() => {});
    if (this.client) {
      try {
        await this.client.logout(true);
      } catch {
        // Session may already be invalidated on server
      }
      try {
        await this.client.clearStores();
      } catch {
        // ignore store cleanup errors
      }
    }
    await this.stop();
  }

  async sendTextMessage(
    roomId: string,
    body: string,
    options?: {
      replyToEventId?: string;
      mentions?: string[];
      threadRootId?: string;
      latestThreadEventId?: string;
      emoticons?: ReadonlyMap<string, string>;
    },
  ): Promise<string> {
    const client = this.requireClient();
    const formatted = formatOutgoingMessage(body, { emoticons: options?.emoticons });
    const content: Record<string, unknown> = buildFormattedMessageFields(formatted);
    if (options?.threadRootId) {
      if (options.replyToEventId) {
        content['m.relates_to'] = {
          rel_type: 'm.thread',
          event_id: options.threadRootId,
          is_falling_back: false,
          'm.in_reply_to': { event_id: options.replyToEventId },
        };
      } else {
        content['m.relates_to'] = {
          rel_type: 'm.thread',
          event_id: options.threadRootId,
          is_falling_back: true,
          'm.in_reply_to': { event_id: options.latestThreadEventId ?? options.threadRootId },
        };
      }
    } else if (options?.replyToEventId) {
      content['m.relates_to'] = {
        'm.in_reply_to': { event_id: options.replyToEventId },
      };
    }
    const mergedMentions = [...new Set([...formatted.mentions, ...(options?.mentions ?? [])])];
    if (mergedMentions.length > 0) {
      content['m.mentions'] = { user_ids: mergedMentions };
    }
    const resp = await client.sendEvent(roomId, 'm.room.message' as never, content as never);
    return resp.event_id;
  }

  async editTextMessage(
    roomId: string,
    targetEventId: string,
    newBody: string,
    options?: { emoticons?: ReadonlyMap<string, string> },
  ): Promise<string> {
    const client = this.requireClient();
    const formatted = formatOutgoingMessage(newBody, { emoticons: options?.emoticons });
    const newContent = buildFormattedMessageFields(formatted);
    const content: Record<string, unknown> = {
      ...newContent,
      body: `* ${formatted.body}`,
      'm.new_content': newContent,
      'm.relates_to': {
        rel_type: 'm.replace',
        event_id: targetEventId,
      },
    };
    if (formatted.formattedBody !== undefined) {
      content.formatted_body = `* ${formatted.formattedBody}`;
    }
    const resp = await client.sendEvent(roomId, 'm.room.message' as never, content as never);
    return resp.event_id;
  }

  async sendLocation(
    roomId: string,
    params: { latitude: number; longitude: number; label?: string },
  ): Promise<string> {
    const { latitude, longitude, label } = params;
    if (!Number.isFinite(latitude) || latitude < -90 || latitude > 90) {
      throw new Error('Latitude must be between -90 and 90.');
    }
    if (!Number.isFinite(longitude) || longitude < -180 || longitude > 180) {
      throw new Error('Longitude must be between -180 and 180.');
    }
    const client = this.requireClient();
    const geoUri = `geo:${latitude},${longitude}`;
    const cleanLabel = label?.trim();
    const content = {
      msgtype: 'm.location',
      body: cleanLabel || geoUri,
      geo_uri: geoUri,
    };
    const resp = await client.sendEvent(roomId, 'm.room.message' as never, content as never);
    return resp.event_id;
  }

  async sendReaction(roomId: string, targetEventId: string, key: string): Promise<string> {
    const client = this.requireClient();
    const content = {
      'm.relates_to': {
        rel_type: 'm.annotation',
        event_id: targetEventId,
        key,
      },
    };
    const resp = await client.sendEvent(roomId, 'm.reaction' as never, content as never);
    return resp.event_id;
  }

  async redactEvent(roomId: string, eventId: string, reason?: string): Promise<void> {
    const client = this.requireClient();
    await client.redactEvent(roomId, eventId, undefined, reason ? { reason } : undefined);
  }

  createAttachmentSend(roomId: string, file: File, caption?: string): AttachmentSend {
    return createAttachmentSend(this.requireClient(), roomId, file, caption);
  }

  async sendCustomEvent(
    roomId: string,
    eventType: string,
    content: Record<string, unknown>,
  ): Promise<string> {
    const client = this.requireClient();
    // Sent from a device nobody can tell is this account's, it would count for no one.
    if (needsProof(eventType, content) && (await countsAsEncrypted(client, roomId)) && !(await isThisDeviceVerified(client))) {
      throw new DeviceNotVerifiedError();
    }
    const resp = await client.sendEvent(roomId, eventType as never, content as never);
    return resp.event_id;
  }

  async sendStateEvent(
    roomId: string,
    eventType: string,
    content: Record<string, unknown>,
    stateKey = '',
  ): Promise<string> {
    const client = this.requireClient();
    const resp = await client.sendStateEvent(roomId, eventType as never, content as never, stateKey);
    return resp.event_id;
  }

  /**
   * Sends a Halo Badge admin event (definition / award / revoke) AND its required
   * cleartext power-level-gated anchor state event (`one.mbm.halo.badge.anchor`).
   */
  async sendAnchoredBadgeEvent(params: {
    roomId: string;
    eventType: string;
    content: Record<string, unknown>;
    anchorStateKey: string;
  }): Promise<string> {
    const client = this.requireClient();
    const sender = client.getUserId();
    if (!sender) throw new Error('Not signed in');

    const eventId = await this.sendCustomEvent(params.roomId, params.eventType, params.content);
    const hash = await computeBadgeAnchorHash({
      roomId: params.roomId,
      sender,
      eventType: params.eventType,
      content: params.content,
    });
    await this.sendStateEvent(
      params.roomId,
      BADGE_EVENT_TYPES.anchor,
      buildBadgeAnchorContent(eventId, hash),
      params.anchorStateKey,
    );
    return eventId;
  }

  /**
   * Creates a Halo Coin genesis event + cleartext discovery marker (`one.mbm.halo.coin.ledger`).
   */
  async createCoinLedger(roomId: string, genesisContent: Record<string, unknown>): Promise<string> {
    const genesisEventId = await this.sendCustomEvent(
      roomId,
      COIN_EVENT_TYPES.config,
      genesisContent,
    );
    await this.sendStateEvent(
      roomId,
      COIN_EVENT_TYPES.ledgerMarker,
      buildCoinLedgerMarkerContent(genesisEventId),
      genesisEventId,
    ).catch(() => {
      // Often not allowed for ordinary members. The ledger exists and works without its marker.
      console.warn('[HaloCoin] The ledger has no discovery marker');
    });
    return genesisEventId;
  }

  async sendTyping(roomId: string, isTyping: boolean, timeoutMs = 15_000): Promise<void> {
    if (!this.client) return;
    await this.client.sendTyping(roomId, isTyping, timeoutMs).catch(() => {});
  }

  async setRoomMarkedUnread(roomId: string, unread: boolean): Promise<void> {
    const client = this.requireClient();
    await client.setRoomAccountData(roomId, 'm.marked_unread' as never, { unread } as never);
  }

  async joinRoom(roomIdOrAlias: string): Promise<string> {
    const client = this.requireClient();
    const room = await client.joinRoom(roomIdOrAlias);
    return room.roomId;
  }

  async leaveRoom(roomId: string): Promise<void> {
    const client = this.requireClient();
    await client.leave(roomId);
  }

  async createRoom(params: {
    name?: string;
    topic?: string;
    invite?: string[];
    isDirect?: boolean;
    encrypted?: boolean;
  }): Promise<string> {
    const client = this.requireClient();
    const initialState: Array<{ type: string; state_key: string; content: Record<string, unknown> }> = [];
    if (params.encrypted !== false) {
      initialState.push({
        type: 'm.room.encryption',
        state_key: '',
        content: { algorithm: 'm.megolm.v1.aes-sha2' },
      });
    }
    const resp = await client.createRoom({
      name: params.name,
      topic: params.topic,
      invite: params.invite,
      is_direct: params.isDirect,
      preset: params.isDirect ? sdk.Preset.TrustedPrivateChat : sdk.Preset.PrivateChat,
      initial_state: initialState,
    });
    return resp.room_id;
  }

  async paginateRoom(room: Room, limit = 30): Promise<boolean> {
    const client = this.requireClient();
    const liveTimeline = room.getLiveTimeline();
    const token = liveTimeline.getPaginationToken(sdk.EventTimeline.BACKWARDS);
    if (!token) return false;
    await client.scrollback(room, limit);
    return true;
  }

  mxcToHttpUrl(mxcUrl: string | null | undefined, width?: number, height?: number): string | null {
    if (!mxcUrl || !this.client || !mxcUrl.startsWith('mxc://')) return null;
    return this.client.mxcUrlToHttp(
      mxcUrl,
      width,
      height,
      width && height ? 'crop' : undefined,
      false,
      true,
      true,
    );
  }

  /** Downloads a file, decrypting it if needed. Throws `MediaError`; call `release` when it is no longer on screen. */
  openMedia(request: MediaRequest): Promise<OpenMedia> {
    return this.mediaCache.open(request);
  }

  /** A file that was opened before and is still in memory. */
  peekMedia(request: MediaRequest): Pick<OpenMedia, 'url' | 'type'> | null {
    return this.mediaCache.peek(request);
  }

  private async downloadMedia(mxcUrl: string, signal: AbortSignal): Promise<Response> {
    const httpUrl = this.mxcToHttpUrl(mxcUrl);
    const token = this.session?.accessToken;
    if (!httpUrl || !token) throw new Error('No session to download media with.');
    return fetch(httpUrl, { headers: { Authorization: `Bearer ${token}` }, signal });
  }

  async getDeviceSecurityInfo(): Promise<{
    deviceId: string;
    userId: string;
    cryptoReady: boolean;
    crossSigningReady: boolean;
    /** Null when the server couldn't be asked. */
    identity: IdentityState | null;
    keyBackupActive: boolean;
    devices: Array<{ deviceId: string; displayName: string; verified: boolean }>;
  }> {
    const client = this.requireClient();
    const userId = client.getUserId() ?? '';
    const deviceId = client.getDeviceId() ?? '';
    const crypto = client.getCrypto();
    let crossSigningReady = false;
    let identity: IdentityState | null = null;
    let keyBackupActive = false;
    const devices: Array<{ deviceId: string; displayName: string; verified: boolean }> = [];

    if (crypto) {
      try {
        identity = await identityState(client);
      } catch (err) {
        console.warn('[HaloMatrix] The account’s identity could not be checked:', err);
      }
      try {
        // After a failed setup the SDK trusts an identity that only this device knows.
        crossSigningReady = identity !== 'none' && (await crypto.isCrossSigningReady());
      } catch {
        crossSigningReady = false;
      }
      try {
        await crypto.checkKeyBackupAndEnable();
        // A backup that exists but isn't trusted is not in use.
        keyBackupActive = (await crypto.getActiveSessionBackupVersion()) !== null;
      } catch {
        keyBackupActive = false;
      }
      try {
        const userDevicesMap = await crypto.getUserDeviceInfo([userId]);
        const myDevices = userDevicesMap.get(userId);
        if (myDevices) {
          for (const [devId, dev] of myDevices) {
            const status = await crypto.getDeviceVerificationStatus(userId, devId).catch(() => null);
            devices.push({
              deviceId: devId,
              displayName: dev.displayName ?? devId,
              verified: Boolean(status?.isVerified()),
            });
          }
        }
      } catch {
        // ignore device enumeration failure
      }
    }

    return {
      deviceId,
      userId,
      cryptoReady: this.cryptoReady,
      crossSigningReady,
      identity,
      keyBackupActive,
      devices,
    };
  }

  async requestSelfVerification(): Promise<void> {
    await useVerificationStore.getState().startSelfVerification(this.requireClient());
  }

  async requestDeviceVerification(userId: string, deviceId: string): Promise<void> {
    await useVerificationStore.getState().startDeviceVerification(this.requireClient(), userId, deviceId);
  }

  async listDevices(): Promise<ManagedDevice[]> {
    return listManagedDevices(this.requireClient());
  }

  async renameDevice(deviceId: string, displayName: string): Promise<void> {
    return renameDevice(this.requireClient(), deviceId, displayName);
  }

  async signOutDevice(deviceId: string, password?: string): Promise<{ needsPassword: boolean }> {
    return signOutDevice(this.requireClient(), deviceId, password);
  }

  /** Verifies this browser and restores older messages with the account's recovery key or passphrase. */
  async recover(input: string, onProgress?: (done: number, total: number) => void): Promise<RecoveryResult> {
    const client = this.requireClient();
    if (this.recovering === client) throw new RecoveryError('busy');
    this.recovering = client;
    try {
      return await recover(client, this.recoveryKey, input, { isActive: () => this.client === client, onProgress });
    } finally {
      if (this.recovering === client) this.recovering = null;
    }
  }

  identityState(): Promise<IdentityState> {
    return identityState(this.requireClient());
  }

  createRecoveryKey(): Promise<string> {
    return createRecoveryKey(this.requireClient());
  }

  /** Creates the account's identity, opened by a key from `createRecoveryKey`, and verifies this browser. */
  async setUpIdentity(recoveryKey: string, requestPassword: IdentityAttempt['requestPassword']): Promise<void> {
    const client = this.requireClient();
    if (this.recovering === client) throw new IdentityError('busy');
    this.recovering = client;
    try {
      await setUpIdentity(client, this.recoveryKey, recoveryKey, { isActive: () => this.client === client, requestPassword });
    } finally {
      if (this.recovering === client) this.recovering = null;
    }
  }

  /** Replaces the account's encryption identity and key backup, opened by a key from `createRecoveryKey`. */
  async resetIdentity(recoveryKey: string, requestPassword: IdentityAttempt['requestPassword']): Promise<void> {
    const client = this.requireClient();
    if (this.recovering === client) throw new IdentityError('busy');
    this.recovering = client;
    try {
      await resetIdentity(client, this.recoveryKey, recoveryKey, { isActive: () => this.client === client, requestPassword });
    } finally {
      if (this.recovering === client) this.recovering = null;
    }
  }

  canChangePassword(): Promise<boolean> {
    return canChangePassword(this.requireClient());
  }

  /** Changes the account's password. Every device, this one included, stays signed in. */
  changePassword(current: string, next: string): Promise<void> {
    return changePassword(this.requireClient(), current, next);
  }

  private requireClient(): MatrixClient {
    if (!this.client) throw new Error('Matrix client is not connected.');
    return this.client;
  }
}

export const haloMatrix = new HaloMatrixService();

export { BadgeAnchorKey };
