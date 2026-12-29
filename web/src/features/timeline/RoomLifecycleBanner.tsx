import { Button } from '@/components/ui/button';
import { haloMatrix } from '@/matrix/client';
import { useMatrixStore } from '@/stores/matrixStore';

interface RoomLifecycleBannerProps {
  roomId: string;
}

export function RoomLifecycleBanner({ roomId }: RoomLifecycleBannerProps) {
  const { refreshRooms, selectRoom } = useMatrixStore();
  const client = haloMatrix.getClient();
  const room = client?.getRoom(roomId);
  if (!room || !client) return null;

  const membership = room.getMyMembership();
  const tombstone = room.currentState.getStateEvents('m.room.tombstone', '');
  const replacementRoomId =
    typeof tombstone?.getContent()?.replacement_room === 'string'
      ? tombstone.getContent().replacement_room
      : null;
  const tombstoneBody =
    typeof tombstone?.getContent()?.body === 'string'
      ? tombstone.getContent().body
      : 'This room has been upgraded.';

  if (replacementRoomId) {
    return (
      <div className="border-t border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-4 py-3 flex flex-wrap items-center justify-between gap-2 text-xs">
        <span>{tombstoneBody}</span>
        <div className="flex gap-2">
          <Button
            size="small"
            variant="accent"
            onClick={() => {
              void haloMatrix.joinRoom(replacementRoomId).then(async (id) => {
                await refreshRooms();
                await selectRoom(id);
              });
            }}
          >
            Go to new chat
          </Button>
          <Button
            size="small"
            variant="secondary"
            onClick={() => {
              void haloMatrix.leaveRoom(roomId).then(async () => {
                await refreshRooms();
                await selectRoom(null);
              });
            }}
          >
            Leave old chat
          </Button>
        </div>
      </div>
    );
  }

  if (membership === 'knock') {
    return (
      <div className="border-t border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-4 py-3 flex items-center justify-between gap-2 text-xs">
        <span>Join request sent. Waiting for an admin to approve.</span>
        <Button
          size="small"
          variant="secondary"
          onClick={() => {
            void haloMatrix.leaveRoom(roomId).then(async () => {
              await refreshRooms();
              await selectRoom(null);
            });
          }}
        >
          Cancel request
        </Button>
      </div>
    );
  }

  if (membership === 'leave' || membership === 'ban') {
    return (
      <div className="border-t border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-4 py-3 flex items-center justify-between gap-2 text-xs">
        <span>{membership === 'ban' ? 'You were banned from this room.' : 'You left this room.'}</span>
        <Button
          size="small"
          variant="danger"
          onClick={() => {
            void client.forget(roomId).then(async () => {
              await refreshRooms();
              await selectRoom(null);
            });
          }}
        >
          Remove chat
        </Button>
      </div>
    );
  }

  return null;
}
