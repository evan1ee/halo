import { useEffect, useState } from 'react';
import { BrowserRouter, Navigate, Route, Routes, useNavigate, useParams } from 'react-router-dom';
import { LoginView } from '@/features/auth/LoginView';
import { RoomSidebar } from '@/features/rooms/RoomSidebar';
import { TimelineView } from '@/features/timeline/TimelineView';
import { EffectPlayer } from '@/features/effects/EffectPlayer';
import { wireIntensityToPlayer } from '@/features/effects/effectScript';
import { GlobalSearchModal } from '@/features/search/GlobalSearchModal';
import { CardsCollectionModal } from '@/features/cards/CardsCollectionModal';
import { SettingsModal } from '@/features/settings/SettingsModal';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';

function WorkspaceShell() {
  const { roomId } = useParams<{ roomId?: string }>();
  const navigate = useNavigate();
  const { session, preferences } = useAuthStore();
  const { activeRoomId, selectRoom, bindClient, playingEffect, finishEffect } = useMatrixStore();

  const [searchOpen, setSearchOpen] = useState(false);
  const [cardsOpen, setCardsOpen] = useState(false);
  const [settingsOpen, setSettingsOpen] = useState(false);

  // Bind live Matrix client events
  useEffect(() => {
    const client = haloMatrix.getClient();
    if (!client || !session) return;
    return bindClient(client);
  }, [session, bindClient]);

  // Sync URL param -> active room
  useEffect(() => {
    const decoded = roomId ? decodeURIComponent(roomId) : null;
    if (decoded && decoded !== activeRoomId) {
      void selectRoom(decoded);
    }
  }, [roomId, activeRoomId, selectRoom]);

  // Sync active room -> URL
  useEffect(() => {
    if (activeRoomId) {
      const target = `/room/${encodeURIComponent(activeRoomId)}`;
      if (window.location.pathname !== target) {
        navigate(target, { replace: false });
      }
    }
  }, [activeRoomId, navigate]);

  // Global keyboard shortcut: Cmd/Ctrl + K for Search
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
    <div className="flex h-full w-full overflow-hidden bg-[var(--halo-bg-primary)]">
      {/* Sidebar: full width on mobile when no room selected, fixed 320px on md+ */}
      <div
        className={`${
          hasActiveRoom ? 'hidden md:flex' : 'flex'
        } h-full w-full md:w-[320px] lg:w-[340px] shrink-0`}
      >
        <RoomSidebar
          onOpenSearch={() => setSearchOpen(true)}
          onOpenCards={() => setCardsOpen(true)}
          onOpenSettings={() => setSettingsOpen(true)}
        />
      </div>

      {/* Main Timeline Pane */}
      <main className={`${hasActiveRoom ? 'flex' : 'hidden md:flex'} flex-1 h-full min-w-0 flex-col`}>
        <TimelineView
          onBackMobile={() => {
            void selectRoom(null);
            navigate('/', { replace: false });
          }}
        />
      </main>

      {/* Modals & Effects */}
      <GlobalSearchModal open={searchOpen} onOpenChange={setSearchOpen} />
      <CardsCollectionModal open={cardsOpen} onOpenChange={setCardsOpen} />
      <SettingsModal open={settingsOpen} onOpenChange={setSettingsOpen} />
      {playingEffect && (
        <EffectPlayer
          key={playingEffect.eventId}
          effect={playingEffect.effect.id}
          seed={playingEffect.seed}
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
            <Route path="*" element={<Navigate to="/login" replace />} />
          </>
        ) : (
          <>
            <Route path="/" element={<WorkspaceShell />} />
            <Route path="/room/:roomId" element={<WorkspaceShell />} />
            <Route path="*" element={<Navigate to="/" replace />} />
          </>
        )}
      </Routes>
    </BrowserRouter>
  );
}
export default App;
