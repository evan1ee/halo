import { useEffect, useState } from 'react';
import { Award } from 'lucide-react';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { HaloPill } from '@/components/ui/badge';
import { BADGE_EVENT_TYPES, isBadgeTimelineEventType } from '@/domain/badge/protocol';
import { reduceRoomBadges, type BadgeGrant, type RawBadgeEvent } from '@/domain/badge/reducer';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';
import { ParametricMedalSvg } from './BadgesDrawer';

interface CollectedGrant extends BadgeGrant {
  roomId: string;
  roomName: string;
}

interface BadgeCollectionModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}

export function BadgeCollectionModal({ open, onOpenChange }: BadgeCollectionModalProps) {
  const myUserId = useAuthStore((s) => s.session?.userId ?? '');
  const { selectRoom } = useMatrixStore();
  const [grants, setGrants] = useState<CollectedGrant[]>([]);
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    if (!open) return;
    const client = haloMatrix.getClient();
    if (!client) return;
    let active = true;
    const load = async () => {
      setLoading(true);
      try {
        const collected: CollectedGrant[] = [];
        for (const room of client.getRooms()) {
          if (room.getMyMembership() !== 'join') continue;
          const anchorSdkEvents = room.currentState.getStateEvents(BADGE_EVENT_TYPES.anchor);
          if (anchorSdkEvents.length === 0) continue;
          const anchors: RawBadgeEvent[] = anchorSdkEvents.map((ev) => ({
            eventId: ev.getId() ?? '',
            roomId: room.roomId,
            type: ev.getType(),
            stateKey: ev.getStateKey(),
            sender: ev.getSender() ?? '',
            originServerTs: ev.getTs() || 0,
            content: ev.getContent(),
          }));
          const timelineEvents: RawBadgeEvent[] = room
            .getLiveTimeline()
            .getEvents()
            .filter((ev) => isBadgeTimelineEventType(ev.getType()))
            .map((ev) => ({
              eventId: ev.getId() ?? '',
              roomId: room.roomId,
              type: ev.getType(),
              sender: ev.getSender() ?? '',
              originServerTs: ev.getTs() || 0,
              content: ev.getContent(),
              isRedacted: ev.isRedacted(),
              isUndecryptable: ev.isDecryptionFailure(),
              origin: 'proven',
            }));
          const state = await reduceRoomBadges(room.roomId, anchors, timelineEvents);
          for (const g of state.grants) {
            if (g.recipient === myUserId && (g.status === 'pending' || g.status === 'accepted')) {
              collected.push({ ...g, roomId: room.roomId, roomName: room.name || room.roomId });
            }
          }
        }
        collected.sort((a, b) => {
          if (a.status !== b.status) return a.status === 'pending' ? -1 : 1;
          return b.issuedAt - a.issuedAt;
        });
        if (active) setGrants(collected);
      } finally {
        if (active) setLoading(false);
      }
    };
    void load();
    return () => {
      active = false;
    };
  }, [open, myUserId]);

  const pending = grants.filter((g) => g.status === 'pending');
  const accepted = grants.filter((g) => g.status === 'accepted');

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,580px)] max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Award className="h-5 w-5 text-[var(--halo-accent)]" /> My Halo Badges
          </DialogTitle>
          <DialogDescription>
            Honors pending your response and badges collected across all your chats.
          </DialogDescription>
        </DialogHeader>

        {loading ? (
          <p className="py-8 text-center text-xs text-[var(--halo-text-secondary)]">Checking room anchors…</p>
        ) : grants.length === 0 ? (
          <p className="py-8 text-center text-xs text-[var(--halo-text-secondary)]">
            No honors awarded to you yet across loaded chats.
          </p>
        ) : (
          <div className="space-y-4">
            {pending.length > 0 && (
              <section className="space-y-2">
                <h4 className="text-xs font-semibold uppercase tracking-wider text-[var(--halo-warning)]">
                  Pending ({pending.length})
                </h4>
                <div className="space-y-1.5">
                  {pending.map((g) => (
                    <button
                      key={`${g.roomId}:${g.awardEventId}`}
                      type="button"
                      onClick={() => {
                        void selectRoom(g.roomId);
                        onOpenChange(false);
                      }}
                      className="w-full flex items-center gap-3 rounded-[var(--halo-radius-medium)] border border-[var(--halo-warning)]/40 bg-[var(--halo-warning)]/5 p-3 text-left cursor-pointer hover:border-[var(--halo-accent)]"
                    >
                      <ParametricMedalSvg
                        shape={g.definition.artwork.shape}
                        material={g.definition.artwork.material}
                        symbol={g.definition.artwork.symbol}
                        label={g.definition.name}
                      />
                      <div className="min-w-0 flex-1">
                        <div className="font-semibold text-sm truncate">{g.definition.name}</div>
                        <div className="text-xs text-[var(--halo-text-secondary)] truncate">{g.roomName}</div>
                      </div>
                      <HaloPill tone="warning">Pending</HaloPill>
                    </button>
                  ))}
                </div>
              </section>
            )}

            {accepted.length > 0 && (
              <section className="space-y-2">
                <h4 className="text-xs font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
                  Collected ({accepted.length})
                </h4>
                <div className="grid grid-cols-2 sm:grid-cols-3 gap-2">
                  {accepted.map((g) => (
                    <button
                      key={`${g.roomId}:${g.awardEventId}`}
                      type="button"
                      onClick={() => {
                        void selectRoom(g.roomId);
                        onOpenChange(false);
                      }}
                      className="flex flex-col items-center gap-1.5 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3 text-center cursor-pointer hover:border-[var(--halo-accent)]"
                    >
                      <ParametricMedalSvg
                        shape={g.definition.artwork.shape}
                        material={g.definition.artwork.material}
                        symbol={g.definition.artwork.symbol}
                        label={g.definition.name}
                        size={52}
                      />
                      <div className="text-xs font-semibold truncate w-full">{g.definition.name}</div>
                      <div className="text-[10px] text-[var(--halo-text-secondary)] truncate w-full">{g.roomName}</div>
                    </button>
                  ))}
                </div>
              </section>
            )}
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
