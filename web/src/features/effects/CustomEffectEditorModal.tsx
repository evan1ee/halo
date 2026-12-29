import { useState } from 'react';
import { Sparkles, Trash2 } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import {
  CUSTOM_EFFECT_STARTER_RECIPE,
  normalizeCustomEffectRecipe,
  randomCreatorId,
  randomHex32,
} from '@/domain/interactive/customEffect';
import { EffectPlayer } from './EffectPlayer';
import { HaloStorage, type CustomEffectRecord } from '@/storage/haloDb';

interface CustomEffectEditorModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  userId: string;
  initial?: CustomEffectRecord | null;
  onSaved: (record: CustomEffectRecord) => void;
  onDeleted?: (id: string) => void;
}

export function CustomEffectEditorModal({
  open,
  onOpenChange,
  userId,
  initial,
  onSaved,
  onDeleted,
}: CustomEffectEditorModalProps) {
  const [json, setJson] = useState(() => initial?.recipe ?? CUSTOM_EFFECT_STARTER_RECIPE);
  const [error, setError] = useState<string | null>(null);
  const [previewRecipe, setPreviewRecipe] = useState<string | null>(null);
  const [previewRun, setPreviewRun] = useState(0);
  const [busy, setBusy] = useState(false);

  function handlePreview() {
    setError(null);
    const id = initial?.id ?? `custom.${randomHex32()}`;
    const creatorId = initial?.creatorId ?? randomCreatorId();
    const res = normalizeCustomEffectRecipe({
      json,
      id,
      revision: (initial?.revision ?? 0) + 1,
      creatorId,
    });
    if (!res.ok) {
      setError(res.error);
      setPreviewRecipe(null);
      return;
    }
    setPreviewRecipe(res.value.recipe);
    setPreviewRun((r) => r + 1);
  }

  async function handleSave() {
    setError(null);
    const id = initial?.id ?? `custom.${randomHex32()}`;
    const creatorId = initial?.creatorId ?? randomCreatorId();
    const revision = (initial?.revision ?? 0) + 1;
    const res = normalizeCustomEffectRecipe({ json, id, revision, creatorId });
    if (!res.ok) {
      setError(res.error);
      return;
    }
    setBusy(true);
    try {
      const record: Omit<CustomEffectRecord, 'key'> = {
        userId,
        id,
        name: res.value.name,
        emoji: res.value.emoji,
        recipe: res.value.recipe,
        revision,
        creatorId,
        updatedAt: Date.now(),
      };
      await HaloStorage.saveCustomEffect(record);
      onSaved({ ...record, key: `${userId}::${id}` });
      onOpenChange(false);
    } finally {
      setBusy(false);
    }
  }

  async function handleDelete() {
    if (!initial || !window.confirm(`Delete "${initial.name}"?`)) return;
    setBusy(true);
    try {
      await HaloStorage.deleteCustomEffect(userId, initial.id);
      onDeleted?.(initial.id);
      onOpenChange(false);
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,640px)] max-h-[90vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Sparkles className="h-5 w-5 text-[var(--halo-accent)]" />
            {initial ? `Edit ${initial.emoji} ${initial.name}` : 'Create Custom Halo Emoji'}
          </DialogTitle>
          <DialogDescription>
            Author a Schema 5 recipe (up to 32 KB). Validated fail-closed against Web capabilities before saving.
          </DialogDescription>
        </DialogHeader>

        <div className="space-y-3">
          {previewRecipe && (
            <div
              className="relative h-40 w-full overflow-hidden rounded-[var(--halo-radius-medium)]"
              style={{ background: 'linear-gradient(180deg, rgb(13,15,41) 0%, rgb(31,26,61) 100%)' }}
            >
              <EffectPlayer
                key={previewRun}
                effect={initial?.id ?? 'custom.preview'}
                seed={BigInt(previewRun + 1)}
                recipe={previewRecipe}
                sound={false}
                onFinished={() => setPreviewRecipe(null)}
                className="pointer-events-none absolute inset-0 overflow-hidden"
              />
            </div>
          )}

          <textarea
            value={json}
            onChange={(e) => setJson(e.target.value)}
            rows={14}
            spellCheck={false}
            aria-label="Custom effect recipe JSON"
            className="w-full rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3 font-mono text-xs leading-relaxed focus:outline-none focus:border-[var(--halo-accent)]"
          />

          {error && (
            <p role="alert" className="rounded-lg border border-[var(--halo-danger)]/35 bg-[var(--halo-danger)]/10 px-3 py-2 text-xs text-[var(--halo-danger)]">
              {error}
            </p>
          )}

          <div className="flex items-center justify-between gap-2 pt-1">
            <div>
              {initial && (
                <Button variant="danger" size="compact" disabled={busy} onClick={() => void handleDelete()}>
                  <Trash2 className="h-3.5 w-3.5" /> Delete
                </Button>
              )}
            </div>
            <div className="flex gap-2">
              <Button variant="secondary" size="compact" disabled={busy} onClick={handlePreview}>
                Preview
              </Button>
              <Button variant="accent" size="compact" disabled={busy} onClick={() => void handleSave()}>
                Save
              </Button>
            </div>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
