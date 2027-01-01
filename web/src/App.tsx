import { useEffect, useState } from 'react';
import { BrowserRouter, Navigate, Route, Routes, useNavigate, useParams } from 'react-router-dom';
import { LoginView } from '@/features/auth/LoginView';
import { OidcCallbackView } from '@/features/auth/OidcCallbackView';
import { RegisterView } from '@/features/auth/RegisterView';
import { AccountSwitcherModal } from '@/features/profile/AccountSwitcherModal';
import { ProfileModal } from '@/features/profile/ProfileModal';
import { RoomSidebar } from '@/features/rooms/RoomSidebar';
import { TimelineView } from '@/features/timeline/TimelineView';
import { EffectPlayer } from '@/features/effects/EffectPlayer';
import { wireIntensityToPlayer } from '@/features/effects/effectScript';
import { GlobalSearchModal } from '@/features/search/GlobalSearchModal';
import { QuickSwitcherModal } from '@/features/search/QuickSwitcherModal';
import { CardsCollectionModal } from '@/features/cards/CardsCollectionModal';
import { GlobalMediaGalleryModal } from '@/features/media/GlobalMediaGalleryModal';
import { ListsCollectionModal } from '@/features/lists/ListsCollectionModal';
import { BadgeCollectionModal } from '@/features/badges/BadgeCollectionModal';
import { CoinWalletModal } from '@/features/coin/CoinWalletModal';
import { ChatBackdrop } from '@/features/appearance/ChatBackdrop';
import { useRoomBackground } from '@/features/appearance/useRoomBackground';
import { ServicesModal } from '@/features/services/ServicesModal';
import { TodayModal } from '@/features/today/TodayModal';
import { ExplorePublicRoomsModal } from '@/features/rooms/ExplorePublicRoomsModal';
import { CreateSpaceModal } from '@/features/spaces/CreateSpaceModal';
import { SpaceHomeModal } from '@/features/spaces/SpaceHomeModal';
import { IdentityBanner } from '@/features/identity/IdentityBanner';
import { IdentitySetupDialog } from '@/features/identity/IdentitySetupDialog';
import { VerificationDialog } from '@/features/identity/VerificationDialog';
import { SettingsModal } from '@/features/settings/SettingsModal';
import { resolveBackgroundStyle } from '@/domain/appearance';
import { cn } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';
import { useVerificationStore } from '@/matrix/verification';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';

function WorkspaceShell() {
  const { roomId } = useParams<{ roomId?: string }>();
  const navigate = useNavigate();
  const { session, preferences, resolvedTheme, syncState, error } = useAuthStore();
  const { activeRoomId, selectRoom, bindClient, playingEffect, finishEffect } = useMatrixStore();

  const [sidebarHidden, setSidebarHidden] = useState(false);
  const [searchOpen, setSearchOpen] = useState(false);
  const [quickSwitcherOpen, setQuickSwitcherOpen] = useState(false);
  const [servicesOpen, setServicesOpen] = useState(false);
  const [todayOpen, setTodayOpen] = useState(false);
  const [cardsOpen, setCardsOpen] = useState(false);
  const [listsOpen, setListsOpen] = useState(false);
  const [mediaGalleryOpen, setMediaGalleryOpen] = useState(false);
  const [badgesCollectionOpen, setBadgesCollectionOpen] = useState(false);
  const [coinWalletOpen, setCoinWalletOpen] = useState(false);
  const [exploreOpen, setExploreOpen] = useState(false);
  const [createSpaceOpen, setCreateSpaceOpen] = useState(false);
  const [spaceHomeId, setSpaceHomeId] = useState<string | null>(null);
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [profileOpen, setProfileOpen] = useState(false);
  const [accountsOpen, setAccountsOpen] = useState(false);
  const [identityOpen, setIdentityOpen] = useState(false);
  const [identityChanges, setIdentityChanges] = useState(0);

  useEffect(() => {
    const client = haloMatrix.getClient();
    if (!client || !session) return;
    const unbindRooms = bindClient(client);
    const unbindVerification = useVerificationStore.getState().bindClient(client);
    return () => {
      unbindVerification();
      unbindRooms();
    };
  }, [session, bindClient]);

  useEffect(() => {
    const decoded = roomId ? decodeURIComponent(roomId) : null;
    const { openingRoomId } = useMatrixStore.getState();
    if (decoded !== (openingRoomId ?? activeRoomId)) {
      void selectRoom(decoded);
    }
  }, [roomId]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    const target = activeRoomId ? `/room/${encodeURIComponent(activeRoomId)}` : '/';
    if (window.location.pathname !== target) {
      navigate(target, { replace: false });
    }
  }, [activeRoomId, navigate]);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        setQuickSwitcherOpen((prev) => !prev);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, []);

  const hasActiveRoom = Boolean(activeRoomId);
  const backdrop = resolveBackgroundStyle(useRoomBackground(session?.userId, activeRoomId), resolvedTheme === 'dark');
  const overPicture = backdrop.kind !== 'plain';

  return (
    <div className="flex flex-col h-dvh w-full overflow-hidden bg-[var(--halo-bg-primary)]">
      {(syncState === 'reconnecting' || syncState === 'error') && (
        <div
          role="status"
          className="flex items-center justify-between gap-3 border-b border-[var(--halo-border)] bg-[var(--halo-warning)]/15 px-4 py-1.5 text-xs font-medium text-[var(--halo-warning)] shrink-0"
        >
          <span>
            {syncState === 'reconnecting'
              ? 'Reconnecting to homeserver…'
              : (error || 'Sync connection interrupted.')}
          </span>
        </div>
      )}
      {/* The chat fills the window and the sidebar floats over it, so a chat's picture runs behind both. On a phone they take turns. */}
      <div data-over-picture={overPicture} className="relative min-h-0 w-full flex-1 overflow-hidden">
        <ChatBackdrop spec={backdrop} />
        <div
          className={cn(
            'halo-panel absolute inset-2.5 z-30 flex-col overflow-hidden rounded-[var(--halo-radius-panel)] md:right-auto md:w-80',
            hasActiveRoom ? 'hidden' : 'flex',
            sidebarHidden ? 'md:hidden' : 'md:flex',
          )}
        >
          {session && (
            <IdentityBanner
              key={session.userId}
              userId={session.userId}
              checkKey={syncState === 'syncing' && !settingsOpen ? String(identityChanges) : null}
              onOpen={() => setIdentityOpen(true)}
            />
          )}
          <div className="min-h-0 flex-1">
            <RoomSidebar
              onOpenSearch={() => setQuickSwitcherOpen(true)}
              onOpenServices={() => setServicesOpen(true)}
              onOpenSettings={() => setSettingsOpen(true)}
              onOpenCreateSpace={() => setCreateSpaceOpen(true)}
              onOpenSpaceHome={(id) => setSpaceHomeId(id)}
              onOpenExplore={() => setExploreOpen(true)}
              onHide={() => setSidebarHidden(true)}
            />
          </div>
        </div>

        <main className={cn('relative h-full', !hasActiveRoom && 'hidden md:block', !sidebarHidden && 'md:pl-[330px]')}>
          <TimelineView
            backdrop={backdrop.kind}
            sidebarHidden={sidebarHidden}
            onShowSidebar={() => setSidebarHidden(false)}
            onBackMobile={() => {
              void selectRoom(null);
              navigate('/', { replace: false });
            }}
          />
        </main>
      </div>

      <QuickSwitcherModal
        open={quickSwitcherOpen}
        onOpenChange={setQuickSwitcherOpen}
        onOpenSearch={() => setSearchOpen(true)}
        onOpenServices={() => setServicesOpen(true)}
        onOpenSettings={() => setSettingsOpen(true)}
      />
      <ServicesModal
        open={servicesOpen}
        onOpenChange={setServicesOpen}
        onOpenToday={() => setTodayOpen(true)}
        onOpenCards={() => setCardsOpen(true)}
        onOpenLists={() => setListsOpen(true)}
        onOpenMedia={() => setMediaGalleryOpen(true)}
        onOpenCoinWallet={() => setCoinWalletOpen(true)}
        onOpenBadges={() => setBadgesCollectionOpen(true)}
        onOpenExplore={() => setExploreOpen(true)}
      />
      <TodayModal open={todayOpen} onOpenChange={setTodayOpen} />
      <GlobalSearchModal open={searchOpen} onOpenChange={setSearchOpen} />
      <CardsCollectionModal open={cardsOpen} onOpenChange={setCardsOpen} />
      <ListsCollectionModal open={listsOpen} onOpenChange={setListsOpen} />
      <GlobalMediaGalleryModal open={mediaGalleryOpen} onOpenChange={setMediaGalleryOpen} />
      <BadgeCollectionModal open={badgesCollectionOpen} onOpenChange={setBadgesCollectionOpen} />
      <CoinWalletModal open={coinWalletOpen} onOpenChange={setCoinWalletOpen} />
      <ExplorePublicRoomsModal open={exploreOpen} onOpenChange={setExploreOpen} />
      <CreateSpaceModal open={createSpaceOpen} onOpenChange={setCreateSpaceOpen} />
      {spaceHomeId && (
        <SpaceHomeModal
          open
          onOpenChange={(open) => !open && setSpaceHomeId(null)}
          spaceId={spaceHomeId}
        />
      )}
      <SettingsModal
        open={settingsOpen}
        onOpenChange={setSettingsOpen}
        onSetUpIdentity={() => {
          setSettingsOpen(false);
          setIdentityOpen(true);
        }}
        onOpenProfile={() => {
          setSettingsOpen(false);
          setProfileOpen(true);
        }}
        onOpenAccounts={() => {
          setSettingsOpen(false);
          setAccountsOpen(true);
        }}
      />
      <ProfileModal open={profileOpen} onOpenChange={setProfileOpen} />
      <AccountSwitcherModal open={accountsOpen} onOpenChange={setAccountsOpen} />
      <IdentitySetupDialog
        open={identityOpen}
        onOpenChange={setIdentityOpen}
        onChanged={() => setIdentityChanges((count) => count + 1)}
      />
      <VerificationDialog />
      {playingEffect && (
        <EffectPlayer
          key={playingEffect.eventId}
          effect={playingEffect.effect.id}
          seed={playingEffect.seed}
          variation={playingEffect.variation}
          recipe={playingEffect.recipe}
          intensity={wireIntensityToPlayer(playingEffect.intensity)}
          message={playingEffect.text}
          sound={preferences.effectSound}
          onFinished={() => finishEffect(playingEffect)}
        />
      )}
    </div>
  );
}

function LoginRoute() {
  const navigate = useNavigate();
  return <LoginView onRegister={() => navigate('/register')} />;
}

function RegisterRoute() {
  const navigate = useNavigate();
  return <RegisterView onBackToLogin={() => navigate('/login')} />;
}

export function App() {
  const { initialized, session, bootstrap } = useAuthStore();

  useEffect(() => {
    void bootstrap();
  }, [bootstrap]);

  if (!initialized) {
    return (
      <div className="flex h-full items-center justify-center bg-[var(--halo-bg-primary)] text-sm text-[var(--halo-text-secondary)]">
        Starting Halo…
      </div>
    );
  }

  return (
    <BrowserRouter>
      <Routes>
        {!session ? (
          <>
            <Route path="/login" element={<LoginRoute />} />
            <Route path="/register" element={<RegisterRoute />} />
            <Route path="/auth/callback" element={<OidcCallbackView />} />
            <Route path="*" element={<Navigate to="/login" replace />} />
          </>
        ) : (
          <>
            <Route path="/" element={<WorkspaceShell />} />
            <Route path="/room/:roomId" element={<WorkspaceShell />} />
            <Route path="/auth/callback" element={<OidcCallbackView />} />
            <Route path="*" element={<Navigate to="/" replace />} />
          </>
        )}
      </Routes>
    </BrowserRouter>
  );
}
export default App;
