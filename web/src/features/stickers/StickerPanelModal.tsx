import { useMemo, useRef, useState } from 'react';
import { Pencil, Plus, Star, Trash2, X } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { stickerRefEquals, type ImagePackEntry, type StickerRef } from '@/domain/stickers/imagePack';
import { haloMatrix } from '@/matrix/client';
import {
  addImageToStickerPack,
  createStickerPackRoom,
  deleteStickerPackRoom,
  getPersonalStickerRoomIds,
  loadImagePacks,
  loadStickerPrefs,
  removeImageFromStickerPack,
  renameStickerPack,
  sendSticker,
  toggleFavouriteSticker,
} from '@/matrix/stickers';
import { useMedia } from '@/features/timeline/useMedia';

interface StickerPanelModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  roomId: string;
}

export function StickerPanelModal({ open, onOpenChange, roomId }: StickerPanelModalProps) {
  const [query, setQuery] = useState('');
  const [newPackName, setNewPackName] = useState('');
  const [renamingKey, setRenamingKey] = useState<string | null>(null);
  const [renameDraft, setRenameDraft] = useState('');
  const [version, setVersion] = useState(0);
  const [error, setError] = useState<string | null>(null);
  const fileRef = useRef<HTMLInputElement>(null);
  const [targetPack, setTargetPack] = useState<{ roomId: string; stateKey: string } | null>(null);

  const client = haloMatrix.getClient();
  const packs = useMemo(() => {
    void version;
    return open && client ? loadImagePacks(client, roomId) : [];
  }, [open, client, roomId, version]);
  const personalIds = useMemo(() => {
    void version;
    return open && client ? new Set(getPersonalStickerRoomIds(client)) : new Set<string>();
  }, [open, client, version]);
  const prefs = useMemo(() => {
    void version;
    return open && client ? loadStickerPrefs(client) : { version: 1 as const, favourites: [], recents: [] };
  }, [open, client, version]);

  const needle = query.trim().toLowerCase();

  async function handleSend(entry: ImagePackEntry, ref: StickerRef) {
    if (!client) return;
    await sendSticker(client, roomId, entry, ref);
    onOpenChange(false);
  }

  async function handleCreatePack() {
    if (!client || !newPackName.trim()) return;
    setError(null);
    try {
      await createStickerPackRoom(client, newPackName.trim());
      setNewPackName('');
      setVersion((v) => v + 1);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not create sticker pack.');
    }
  }

  async function handleRename(packRoomId: string, stateKey: string) {
    if (!client || !renameDraft.trim()) return;
    setError(null);
    try {
      await renameStickerPack(client, packRoomId, stateKey, renameDraft);
      setRenamingKey(null);
      setRenameDraft('');
      setVersion((v) => v + 1);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not rename pack.');
    }
  }

  async function handleDeletePack(packRoomId: string, name: string) {
    if (!client || !window.confirm(`Delete personal sticker pack "${name}"?`)) return;
    setError(null);
    try {
      await deleteStickerPackRoom(client, packRoomId);
      setVersion((v) => v + 1);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not delete pack.');
    }
  }

  async function handleRemoveSticker(packRoomId: string, stateKey: string, shortcode: string) {
    if (!client) return;
    setError(null);
    try {
      await removeImageFromStickerPack(client, packRoomId, stateKey, shortcode);
      setVersion((v) => v + 1);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not remove sticker.');
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,540px)] max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle>Stickers (MSC2545)</DialogTitle>
          <DialogDescription>Send stickers from room packs or manage your personal packs.</DialogDescription>
        </DialogHeader>

        <div className="space-y-3 text-xs">
          <Input value={query} onChange={(e) => setQuery(e.target.value)} placeholder="Search stickers…" className="h-8 text-xs" />
          <div className="flex gap-2">
            <Input
              value={newPackName}
              onChange={(e) => setNewPackName(e.target.value)}
              placeholder="New personal pack name…"
              className="h-8 text-xs flex-1"
            />
            <Button size="small" variant="secondary" disabled={!newPackName.trim()} onClick={() => void handleCreatePack()}>
              <Plus className="h-3.5 w-3.5" /> Create Pack
            </Button>
          </div>
          {error && <p role="alert" className="text-[var(--halo-danger)]">{error}</p>}

          <input
            ref={fileRef}
            type="file"
            accept="image/png,image/webp,image/gif,image/jpeg"
            className="hidden"
            onChange={(e) => {
              const file = e.target.files?.[0];
              e.target.value = '';
              if (!file || !client || !targetPack) return;
              const code = file.name.replace(/\.[^.]+$/, '') || 'sticker';
              void addImageToStickerPack(client, targetPack.roomId, targetPack.stateKey, code, file)
                .then(() => setVersion((v) => v + 1))
                .catch((err) => setError(err instanceof Error ? err.message : 'Upload failed.'));
            }}
          />

          {packs.length === 0 ? (
            <p className="py-8 text-center text-[var(--halo-text-secondary)]">
              No MSC2545 sticker packs found yet. Create a personal pack above!
            </p>
          ) : (
            <div className="space-y-4">
              {packs.map((pack) => {
                const packKey = `${pack.roomId}:${pack.stateKey}`;
                const isPersonal = personalIds.has(pack.roomId);
                const entries = pack.entries.filter(
                  (e) =>
                    e.usage.includes('sticker') &&
                    (!needle || e.shortcode.toLowerCase().includes(needle) || (e.body ?? '').toLowerCase().includes(needle)),
                );
                return (
                  <section key={packKey} className="space-y-1.5">
                    <div className="flex items-center justify-between gap-2">
                      {renamingKey === packKey ? (
                        <div className="flex items-center gap-1.5 flex-1">
                          <Input
                            value={renameDraft}
                            onChange={(e) => setRenameDraft(e.target.value)}
                            placeholder="Pack name"
                            className="h-7 text-xs flex-1"
                          />
                          <Button size="small" variant="accent" onClick={() => void handleRename(pack.roomId, pack.stateKey)}>
                            Save
                          </Button>
                          <Button size="small" variant="ghost" onClick={() => setRenamingKey(null)}>
                            Cancel
                          </Button>
                        </div>
                      ) : (
                        <>
                          <h4 className="font-semibold truncate">{pack.displayName}</h4>
                          <div className="flex items-center gap-1 shrink-0">
                            <Button
                              size="small"
                              variant="ghost"
                              className="h-6 px-2 text-[10px]"
                              onClick={() => {
                                setTargetPack({ roomId: pack.roomId, stateKey: pack.stateKey });
                                fileRef.current?.click();
                              }}
                            >
                              + Add image
                            </Button>
                            {isPersonal && (
                              <>
                                <Button
                                  size="iconSm"
                                  variant="ghost"
                                  title="Rename pack"
                                  onClick={() => {
                                    setRenamingKey(packKey);
                                    setRenameDraft(pack.displayName);
                                  }}
                                >
                                  <Pencil className="h-3 w-3" />
                                </Button>
                                <Button
                                  size="iconSm"
                                  variant="ghost"
                                  title="Delete pack"
                                  onClick={() => void handleDeletePack(pack.roomId, pack.displayName)}
                                >
                                  <Trash2 className="h-3 w-3 text-[var(--halo-danger)]" />
                                </Button>
                              </>
                            )}
                          </div>
                        </>
                      )}
                    </div>
                    <div className="grid grid-cols-4 sm:grid-cols-5 gap-2">
                      {entries.map((entry) => {
                        const ref: StickerRef = { room: pack.roomId, pack: pack.stateKey, shortcode: entry.shortcode };
                        const fav = prefs.favourites.some((f) => stickerRefEquals(f, ref));
                        return (
                          <div key={entry.shortcode} className="group relative rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-1.5">
                            <button
                              type="button"
                              onClick={() => void handleSend(entry, ref)}
                              title={entry.body || entry.shortcode}
                              className="w-full aspect-square flex items-center justify-center cursor-pointer"
                            >
                              <StickerThumb mxcUrl={entry.url} alt={entry.shortcode} />
                            </button>
                            <button
                              type="button"
                              title={fav ? 'Remove favourite' : 'Favourite'}
                              onClick={() => {
                                if (!client) return;
                                void toggleFavouriteSticker(client, ref).then(() => setVersion((v) => v + 1));
                              }}
                              className={`absolute top-1 right-1 p-0.5 rounded bg-black/40 cursor-pointer ${fav ? 'text-yellow-400' : 'text-white/70 opacity-0 group-hover:opacity-100'}`}
                            >
                              <Star className="h-3 w-3" fill={fav ? 'currentColor' : 'none'} />
                            </button>
                            {isPersonal && (
                              <button
                                type="button"
                                title="Remove sticker"
                                onClick={() => void handleRemoveSticker(pack.roomId, pack.stateKey, entry.shortcode)}
                                className="absolute top-1 left-1 p-0.5 rounded bg-black/50 text-white opacity-0 group-hover:opacity-100 cursor-pointer"
                              >
                                <X className="h-3 w-3" />
                              </button>
                            )}
                          </div>
                        );
                      })}
                    </div>
                  </section>
                );
              })}
            </div>
          )}
        </div>
      </DialogContent>
    </Dialog>
  );
}

function StickerThumb({ mxcUrl, alt }: { mxcUrl: string; alt: string }) {
  const { state } = useMedia({ source: { kind: 'plain', url: mxcUrl } });
  const url = state && 'opened' in state ? state.opened.url : null;
  if (!url) return <span className="text-[10px] text-[var(--halo-text-secondary)] truncate">{alt}</span>;
  return <img src={url} alt={alt} className="h-full w-full object-contain" loading="lazy" />;
}
