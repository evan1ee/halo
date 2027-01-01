import { useCallback, useEffect, useRef, useState, type ComponentType } from 'react';
import * as DialogPrimitive from '@radix-ui/react-dialog';
import {
  Bell,
  ChevronLeft,
  ChevronRight,
  HardDrive,
  Hand,
  Info,
  LogOut,
  MessagesSquare,
  MonitorSmartphone,
  Palette,
  ShieldAlert,
  ShieldCheck,
  Users,
  X,
} from 'lucide-react';
import { HaloAvatar } from '@/components/ui/avatar';
import { Button } from '@/components/ui/button';
import { Dialog } from '@/components/ui/dialog';
import { cn } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';
import type { ManagedDevice } from '@/matrix/devices';
import { useAuthStore } from '@/stores/authStore';
import { AboutPage } from './AboutPage';
import { AppearancePage } from './AppearancePage';
import { ChatsPage } from './ChatsPage';
import { DevicesPage } from './DevicesPage';
import { NotificationsPage } from './NotificationsPage';
import { PrivacyPage } from './PrivacyPage';
import { SecurityPage } from './SecurityPage';
import { StoragePage } from './StoragePage';

export type SecurityInfo = Awaited<ReturnType<typeof haloMatrix.getDeviceSecurityInfo>>;

type PageId = 'appearance' | 'chats' | 'notifications' | 'privacy' | 'security' | 'devices' | 'storage' | 'about';

const PAGE_GROUPS: ReadonlyArray<ReadonlyArray<{ id: PageId; label: string; icon: ComponentType<{ className?: string }> }>> = [
  [
    { id: 'appearance', label: 'Appearance', icon: Palette },
    { id: 'chats', label: 'Chats', icon: MessagesSquare },
    { id: 'notifications', label: 'Notifications', icon: Bell },
  ],
  [
    { id: 'privacy', label: 'Privacy', icon: Hand },
    { id: 'security', label: 'Security', icon: ShieldCheck },
    { id: 'devices', label: 'Devices', icon: MonitorSmartphone },
  ],
  [
    { id: 'storage', label: 'Storage & Search', icon: HardDrive },
    { id: 'about', label: 'About', icon: Info },
  ],
];
const PAGES = PAGE_GROUPS.flat();

interface SettingsModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onSetUpIdentity: () => void;
  onOpenProfile?: () => void;
  onOpenAccounts?: () => void;
}

export function SettingsModal({ open, onOpenChange, ...rest }: SettingsModalProps) {
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogPrimitive.Portal>
        <DialogPrimitive.Overlay className="fixed inset-0 z-50 bg-black/35" />
        <DialogPrimitive.Content
          aria-describedby={undefined}
          className="fixed inset-0 z-50 flex overflow-hidden bg-[var(--halo-panel-bg)] text-[var(--halo-text-primary)] focus:outline-none md:inset-auto md:top-1/2 md:left-1/2 md:h-[min(88vh,720px)] md:w-[min(94vw,940px)] md:-translate-x-1/2 md:-translate-y-1/2 md:rounded-[var(--halo-radius-panel)] md:border md:border-[var(--halo-panel-border)] md:shadow-[var(--halo-panel-shadow)]"
        >
          <SettingsContent onClose={() => onOpenChange(false)} {...rest} />
        </DialogPrimitive.Content>
      </DialogPrimitive.Portal>
    </Dialog>
  );
}

function SettingsContent({ onClose, onSetUpIdentity, onOpenProfile, onOpenAccounts }: Omit<SettingsModalProps, 'open' | 'onOpenChange'> & { onClose: () => void }) {
  const { session, logout } = useAuthStore();
  const userId = session?.userId ?? '';
  // Null is the list itself on a phone. A wide window has room for both, and shows the first page beside it.
  const [page, setPage] = useState<PageId | null>(null);
  const shownPage = page ?? 'appearance';
  // A page stays once opened: leaving it must not lose a new recovery key that nobody has written down yet.
  const [opened, setOpened] = useState<ReadonlySet<PageId>>(new Set<PageId>(['appearance']));
  const [info, setInfo] = useState<SecurityInfo | null>(null);
  const [checked, setChecked] = useState(false);
  const [devices, setDevices] = useState<ManagedDevice[] | null | undefined>(undefined);
  const [changes, setChanges] = useState(0);
  const [profile, setProfile] = useState<{ name?: string; avatarMxc?: string } | null>(null);
  const listRef = useRef<HTMLElement>(null);
  const backRef = useRef<HTMLButtonElement>(null);
  const lastPageRef = useRef<PageId | null>(null);

  const loadDevices = useCallback(
    () =>
      haloMatrix.listDevices().then(
        (list) => setDevices(list),
        () => setDevices(null),
      ),
    [],
  );

  useEffect(() => {
    let active = true;
    haloMatrix
      .getDeviceSecurityInfo()
      .then(
        (next) => active && setInfo(next),
        () => active && setInfo(null),
      )
      .finally(() => active && setChecked(true));
    void loadDevices();
    return () => {
      active = false;
    };
  }, [changes, loadDevices]);

  useEffect(() => {
    let active = true;
    haloMatrix
      .getClient()
      ?.getProfileInfo(userId)
      .then(
        (found) => active && setProfile({ name: found.displayname, avatarMxc: found.avatar_url }),
        () => {},
      );
    return () => {
      active = false;
    };
  }, [userId]);

  // On a phone the pressed button goes away with its screen, and the focus with it.
  useEffect(() => {
    const previous = lastPageRef.current;
    lastPageRef.current = page;
    if (page !== null && backRef.current?.getClientRects().length) backRef.current.focus();
    if (page === null && previous !== null) listRef.current?.querySelector<HTMLElement>(`[data-page="${previous}"]`)?.focus();
  }, [page]);

  function openPage(id: PageId) {
    setOpened((prev) => new Set(prev).add(id));
    setPage(id);
  }

  // The SDK always trusts the device it runs on, so that one's own answer would call an unverified browser verified.
  const knownDevices = devices?.map((d): ManagedDevice =>
    d.isCurrent ? { ...d, trust: info === null ? 'unknown' : info.crossSigningReady ? 'verified' : 'unverified' } : d,
  );
  const needsVerification = checked && info !== null && info.cryptoReady && !info.crossSigningReady;
  const name = profile?.name || userId;

  return (
    <>
      <nav
        ref={listRef}
        aria-label="Settings"
        className={cn(
          'w-full shrink-0 flex-col overflow-y-auto border-[var(--halo-border)] px-4 pt-[max(0.75rem,env(safe-area-inset-top))] pb-[max(1rem,env(safe-area-inset-bottom))] md:flex md:w-[290px] md:border-r md:px-3',
          page === null ? 'flex' : 'hidden',
        )}
      >
        <div className="flex min-h-11 items-center justify-between pl-2">
          <DialogPrimitive.Title asChild>
            <h1 className="text-xl font-bold">Settings</h1>
          </DialogPrimitive.Title>
          <Button variant="ghost" size="iconLg" aria-label="Close" onClick={onClose} className="md:hidden">
            <X className="h-5 w-5" />
          </Button>
        </div>

        <button
          type="button"
          onClick={onOpenProfile}
          className="mt-2 flex w-full cursor-pointer items-center gap-3 rounded-[20px] bg-[var(--halo-paper-card)] p-3 text-left hover:bg-[var(--halo-paper-own-card)]"
        >
          <HaloAvatar name={name} seed={userId} mxcUrl={profile?.avatarMxc} size="lg" />
          <span className="min-w-0 flex-1">
            <span className="sr-only">Edit profile: </span>
            <span className="block truncate text-[15px] font-semibold">{name}</span>
            <span className="block truncate text-[13px] text-[var(--halo-text-secondary)]">{userId}</span>
          </span>
          <ChevronRight className="h-4 w-4 shrink-0 text-[var(--halo-text-secondary)]" />
        </button>

        {needsVerification && (
          <button
            type="button"
            onClick={() => openPage('security')}
            className="mt-2 flex w-full cursor-pointer items-center gap-3 rounded-[20px] bg-[var(--halo-paper-own-card)] px-4 py-3 text-left hover:brightness-97"
          >
            <ShieldAlert className="h-5 w-5 shrink-0 text-[var(--halo-paper-ink)]" />
            <span className="min-w-0 flex-1">
              <span className="block text-sm font-semibold">Verify this browser</span>
              <span className="block text-[13px] leading-[18px] text-[var(--halo-text-secondary)]">{info.identity === 'none' || info.identity === 'unfinished' ? 'Set up a recovery key to keep your messages readable' : 'To read your older encrypted messages'}</span>
            </span>
          </button>
        )}

        {PAGE_GROUPS.map((group) => (
          <div key={group[0]!.id} className="mt-4 overflow-hidden rounded-[20px] bg-[var(--halo-paper-card)] md:mt-3 md:bg-transparent">
            {group.map(({ id, label, icon: Icon }) => (
              <button
                key={id}
                type="button"
                data-page={id}
                aria-current={page === id ? 'page' : undefined}
                onClick={() => openPage(id)}
                className={cn(
                  'flex min-h-12 w-full cursor-pointer items-center gap-3 border-b border-[var(--halo-border)] px-4 text-left text-[15px] last:border-b-0 hover:bg-[var(--halo-paper-own-card)] md:min-h-10 md:rounded-[14px] md:border-b-0 md:px-3',
                  shownPage === id && 'md:bg-[var(--halo-paper-own-card)] md:font-semibold',
                )}
              >
                <Icon className="h-5 w-5 shrink-0 text-[var(--halo-paper-ink)]" />
                <span className="flex-1">{label}</span>
                {id === 'devices' && devices && <span className="text-sm font-normal text-[var(--halo-text-secondary)]">{devices.length}</span>}
                <ChevronRight className="h-4 w-4 text-[var(--halo-text-secondary)] md:hidden" />
              </button>
            ))}
          </div>
        ))}

        <div className="mt-4 overflow-hidden rounded-[20px] bg-[var(--halo-paper-card)] md:mt-auto md:bg-transparent md:pt-3">
          <button
            type="button"
            onClick={onOpenAccounts}
            className="flex min-h-12 w-full cursor-pointer items-center gap-3 border-b border-[var(--halo-border)] px-4 text-left text-[15px] hover:bg-[var(--halo-paper-own-card)] md:min-h-10 md:rounded-[14px] md:border-b-0 md:px-3"
          >
            <Users className="h-5 w-5 shrink-0 text-[var(--halo-paper-ink)]" /> Switch accounts
          </button>
          <button
            type="button"
            onClick={() => {
              if (!window.confirm('Sign out of Halo Web? Make sure your recovery key is saved.')) return;
              onClose();
              void logout();
            }}
            className="flex min-h-12 w-full cursor-pointer items-center gap-3 px-4 text-left text-[15px] text-[var(--halo-danger)] hover:bg-[var(--halo-paper-own-card)] md:min-h-10 md:rounded-[14px] md:px-3"
          >
            <LogOut className="h-5 w-5 shrink-0" /> Sign out
          </button>
        </div>
      </nav>

      <div className={cn('min-w-0 flex-1 flex-col md:flex', page === null ? 'hidden' : 'flex')}>
        <header className="flex shrink-0 items-center gap-1 px-2 pt-[max(0.75rem,env(safe-area-inset-top))] pb-2 md:pr-3 md:pl-9">
          <Button ref={backRef} variant="ghost" size="iconLg" aria-label="Back to Settings" onClick={() => setPage(null)} className="md:hidden">
            <ChevronLeft className="h-6 w-6" />
          </Button>
          <h2 className="flex-1 text-xl font-bold">{PAGES.find((p) => p.id === shownPage)!.label}</h2>
          <Button variant="ghost" size="iconLg" aria-label="Close" onClick={onClose}>
            <X className="h-5 w-5" />
          </Button>
        </header>
        {PAGES.filter((p) => opened.has(p.id)).map(({ id }) => (
          <div
            key={id}
            hidden={id !== shownPage}
            className="min-h-0 flex-1 space-y-5 overflow-y-auto px-4 pt-1 pb-[max(1.5rem,env(safe-area-inset-bottom))] md:px-5"
          >
            {id === 'appearance' && <AppearancePage />}
            {id === 'chats' && <ChatsPage />}
            {id === 'notifications' && <NotificationsPage />}
            {id === 'privacy' && <PrivacyPage />}
            {id === 'security' && (
              <SecurityPage info={info} checked={checked} onSetUpIdentity={onSetUpIdentity} onChanged={() => setChanges((count) => count + 1)} />
            )}
            {id === 'devices' && <DevicesPage devices={devices === undefined ? undefined : (knownDevices ?? null)} userId={userId} onChanged={loadDevices} />}
            {id === 'storage' && <StoragePage />}
            {id === 'about' && <AboutPage />}
          </div>
        ))}
      </div>
    </>
  );
}
