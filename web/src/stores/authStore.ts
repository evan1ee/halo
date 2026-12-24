import { create } from 'zustand';
import {
  haloMatrix,
  loginWithPassword,
  type LoginCredentials,
} from '@/matrix/client';
import { forgetIdentityChanges } from '@/matrix/identityChanges';
import { HaloStorage, type StoredSession, type UiPreferences } from '@/storage/haloDb';

export type SyncConnectionState = 'disconnected' | 'connecting' | 'syncing' | 'reconnecting' | 'error';

interface AuthState {
  initialized: boolean;
  session: StoredSession | null;
  sessions: StoredSession[];
  syncState: SyncConnectionState;
  cryptoReady: boolean;
  error: string | null;
  preferences: UiPreferences;

  bootstrap: () => Promise<void>;
  login: (creds: LoginCredentials) => Promise<void>;
  switchAccount: (userId: string) => Promise<void>;
  logout: () => Promise<void>;
  setSyncState: (state: SyncConnectionState, error?: string | null) => void;
  updatePreferences: (patch: Partial<Omit<UiPreferences, 'id'>>) => Promise<void>;
}

function applyThemeToDom(theme: UiPreferences['theme']): void {
  if (typeof document === 'undefined') return;
  const root = document.documentElement;
  const prefersDark =
    typeof window !== 'undefined' &&
    window.matchMedia &&
    window.matchMedia('(prefers-color-scheme: dark)').matches;
  const isDark = theme === 'dark' || (theme === 'system' && prefersDark);
  root.classList.toggle('dark', isDark);
}

let bootstrapping: Promise<void> | null = null;

export const useAuthStore = create<AuthState>((set, get) => ({
  initialized: false,
  session: null,
  sessions: [],
  syncState: 'disconnected',
  cryptoReady: false,
  error: null,
  preferences: {
    id: 'default',
    theme: 'system',
    compactMode: false,
    sendOnEnter: true,
    effectSound: true,
  },

  bootstrap() {
    // One start for all callers: two at once open the same stores, and one of the clients ends up without encryption.
    bootstrapping ??= start().finally(() => {
      bootstrapping = null;
    });
    return bootstrapping;

    async function start(): Promise<void> {
      if (get().initialized) return;
      const prefs = await HaloStorage.getPreferences();
      applyThemeToDom(prefs.theme);

      const sessions = await HaloStorage.listSessions();
      set({ preferences: prefs, sessions });

      if (sessions.length > 0) {
        const latest = [...sessions].sort((a, b) => b.createdAt - a.createdAt)[0]!;
        set({ session: latest, syncState: 'connecting', error: null });
        try {
          await haloMatrix.startSession(latest);
          set({
            cryptoReady: haloMatrix.isCryptoReady(),
            syncState: 'syncing',
            initialized: true,
          });
        } catch (err) {
          set({
            syncState: 'error',
            error: err instanceof Error ? err.message : 'Failed to restore Matrix session',
            initialized: true,
          });
        }
      } else {
        set({ initialized: true });
      }
    }
  },

  async login(creds: LoginCredentials) {
    set({ syncState: 'connecting', error: null });
    try {
      const session = await loginWithPassword(creds);
      await HaloStorage.saveSession(session);
      const sessions = await HaloStorage.listSessions();
      await haloMatrix.startSession(session);
      set({
        session,
        sessions,
        cryptoReady: haloMatrix.isCryptoReady(),
        syncState: 'syncing',
        error: null,
      });
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Sign-in failed';
      set({ syncState: 'error', error: msg });
      throw err;
    }
  },

  async switchAccount(userId: string) {
    const target = get().sessions.find((s) => s.userId === userId);
    if (!target) return;
    set({ syncState: 'connecting', error: null });
    try {
      await haloMatrix.startSession(target);
      set({
        session: target,
        cryptoReady: haloMatrix.isCryptoReady(),
        syncState: 'syncing',
      });
    } catch (err) {
      set({
        syncState: 'error',
        error: err instanceof Error ? err.message : 'Failed to switch account',
      });
    }
  },

  async logout() {
    const current = get().session;
    await haloMatrix.logout();
    if (current) {
      await HaloStorage.deleteSession(current.userId);
      await HaloStorage.clearAccountDerivedData(current.userId);
      forgetIdentityChanges(current.userId);
    }
    const remaining = await HaloStorage.listSessions();
    set({
      session: null,
      sessions: remaining,
      syncState: 'disconnected',
      cryptoReady: false,
      error: null,
    });
  },

  setSyncState(syncState, error = null) {
    set({ syncState, error });
  },

  async updatePreferences(patch) {
    const next: UiPreferences = { ...get().preferences, ...patch, id: 'default' };
    applyThemeToDom(next.theme);
    await HaloStorage.savePreferences(next);
    set({ preferences: next });
  },
}));
