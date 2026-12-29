import { useEffect, useState } from 'react';
import { BrowserRouter, Navigate, Route, Routes, useNavigate, useParams } from 'react-router-dom';
import { LoginView } from '@/features/auth/LoginView';
import { OidcCallbackView } from '@/features/auth/OidcCallbackView';
import { RoomSidebar } from '@/features/rooms/RoomSidebar';
import { TimelineView } from '@/features/timeline/TimelineView';
import { EffectPlayer } from '@/features/effects/EffectPlayer';
import { wireIntensityToPlayer } from '@/features/effects/effectScript';
import { GlobalSearchModal } from '@/features/search/GlobalSearchModal';
import { CardsCollectionModal } from '@/features/cards/CardsCollectionModal';
import { IdentityBanner } from '@/features/identity/IdentityBanner';
import { IdentitySetupDialog } from '@/features/identity/IdentitySetupDialog';
import { VerificationDialog } from '@/features/identity/VerificationDialog';
import { SettingsModal } from '@/features/settings/SettingsModal';
import { haloMatrix } from '@/matrix/client';
import { useVerificationStore } from '@/matrix/verification';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';

function WorkspaceShell() {
  const { roomId } = useParams<{ roomId?: string }>();
  const navigate = useNavigate();
  const { session, preferences, syncState, error } = useAuthStore();
  const { activeRoomId, selectRoom, bindClient, playingEffect, finishEffect } = useMatrixStore();

  const [searchOpen, setSearchOpen] = useState(false);
  const [cardsOpen, setCardsOpen] = useState(false);
  const [settingsOpen, setSettingsOpen] = useState(false);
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
    if (decoded !== activeRoomId) {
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
        setSearchOpen((prev) => !prev);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, []);

  const hasActiveRoom = Boolean(activeRoomId);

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
      <div className="flex flex-1 min-h-0 w-full overflow-hidden">
      <div
        className={`${
          hasActiveRoom ? 'hidden md:flex' : 'flex'
        } h-full w-full md:w-[320px] lg:w-[340px] shrink-0 flex-col`}
      >
        {session && (
          <IdentityBanner
            key={session.userId}
            userId={session.userId}
            checkKey={syncState === 'syncing' && !settingsOpen ? String(identityChanges) : null}
            onOpen={() => setIdentityOpen(true)}
          />
        )}
        <div className="flex-1 min-h-0">
        <RoomSidebar
          onOpenSearch={() => setSearchOpen(true)}
          onOpenCards={() => setCardsOpen(true)}
          onOpenSettings={() => setSettingsOpen(true)}
        />
        </div>
      </div>

      <main className={`${hasActiveRoom ? 'flex' : 'hidden md:flex'} flex-1 h-full min-w-0 flex-col`}>
        <TimelineView
          onBackMobile={() => {
            void selectRoom(null);
            navigate('/', { replace: false });
          }}
        />
      </main>
      </div>

      <GlobalSearchModal open={searchOpen} onOpenChange={setSearchOpen} />
      <CardsCollectionModal open={cardsOpen} onOpenChange={setCardsOpen} />
      <SettingsModal
        open={settingsOpen}
        onOpenChange={setSettingsOpen}
        onSetUpIdentity={() => {
          setSettingsOpen(false);
          setIdentityOpen(true);
        }}
      />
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
            <Route path="/login" element={<LoginView />} />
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
