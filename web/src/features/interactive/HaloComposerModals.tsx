import { useEffect, useState } from 'react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { buildDiceRootContent, rollDice } from '@/domain/interactive/dice';
import {
  buildEffectRootContent,
  EFFECT_BY_ID,
  EFFECT_CATALOG,
  EFFECT_CATEGORY_LABELS,
  EFFECT_CATEGORY_ORDER,
  EFFECT_PICKER_MAX_MESSAGE_LENGTH,
  searchEffects,
  type EffectCategory,
} from '@/domain/interactive/effect';
import { EffectPlayer } from '@/features/effects/EffectPlayer';
import { wireIntensityToPlayer } from '@/features/effects/effectScript';
import { buildListRootContent, type ListMode } from '@/domain/interactive/list';
import { buildLedgerRootContent } from '@/domain/interactive/ledger';
import { buildCoinFlipRootContent, buildWheelRootContent } from '@/domain/interactive/wheel';
import { buildCardRootContent, CARD_CATEGORIES, type CardCategory } from '@/domain/interactive/card';
import { CARD_ARTWORKS, CARD_TEMPLATES, resolveCardArtwork, type CardArtworkId } from '@/domain/interactive/cardCatalog';
import { buildPollStartContent } from '@/domain/interactive/poll';
import { CustomEffectEditorModal } from '@/features/effects/CustomEffectEditorModal';
import { HaloStorage, type CustomEffectRecord } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';
import { generateRandomId, generateUuid } from '@/lib/utils';
import { IdentityNotices } from '@/features/identity/IdentityNotices';
import { LIVE_LOCATION_DURATIONS_MS } from '@/domain/liveLocation';
import { LocationPinPicker } from './LocationPinPicker';
import { startLiveLocationShare } from '@/matrix/liveLocation';
import { haloMatrix } from '@/matrix/client';
import { useMatrixStore } from '@/stores/matrixStore';

export type ComposerModalKind =
  | null
  | 'poll'
  | 'list'
  | 'ledger'
  | 'wheel'
  | 'dice'
  | 'effect'
  | 'card'
  | 'location';

interface HaloComposerModalsProps {
  roomId: string;
  myUserId: string;
  roomMembers: string[];
  activeModal: ComposerModalKind;
  onClose: () => void;
}

export function HaloComposerModals({
  roomId,
  myUserId,
  roomMembers,
  activeModal,
  onClose,
}: HaloComposerModalsProps) {
  const { session, preferences, updatePreferences } = useAuthStore();
  const [busy, setBusy] = useState(false);

  const [pollQ, setPollQ] = useState('');
  const [pollOpts, setPollOpts] = useState(['', '']);
  const [pollSecret, setPollSecret] = useState(false);
  const [pollMaxSel, setPollMaxSel] = useState(1);

  const [listTitle, setListTitle] = useState('');
  const [listMode, setListMode] = useState<ListMode>('todo');
  const [listItemsText, setListItemsText] = useState('');

  const [ledgerTitle, setLedgerTitle] = useState('');
  const [ledgerCurrency, setLedgerCurrency] = useState('USD');

  const [wheelTitle, setWheelTitle] = useState('');
  const [wheelDesc, setWheelDesc] = useState('');
  const [wheelItems, setWheelItems] = useState<Array<{ label: string; weight: number; lose: boolean }>>([
    { label: 'Ramen', weight: 1, lose: false },
    { label: 'Sushi', weight: 1, lose: false },
    { label: 'Tacos', weight: 1, lose: false },
    { label: 'Pizza', weight: 1, lose: false },
  ]);
  const [wheelUnlimited, setWheelUnlimited] = useState(false);
  const [wheelMaxPlays, setWheelMaxPlays] = useState('1');

  const [diceCount, setDiceCount] = useState(2);
  const [diceSides, setDiceSides] = useState(6);

  const [effectSearch, setEffectSearch] = useState('');
  const [effectCategory, setEffectCategory] = useState<EffectCategory | 'all' | 'favorites' | 'mine'>('all');
  const [selectedEffect, setSelectedEffect] = useState('firework_burst');
  const [customEffects, setCustomEffects] = useState<CustomEffectRecord[]>([]);
  const [selectedCustomRecipe, setSelectedCustomRecipe] = useState<CustomEffectRecord | null>(null);
  const [customEditorOpen, setCustomEditorOpen] = useState(false);
  const [editingCustom, setEditingCustom] = useState<CustomEffectRecord | null>(null);
  const [effectIntensity, setEffectIntensity] = useState<1 | 2 | 3>(2);
  const [effectText, setEffectText] = useState('');
  const [previewRun, setPreviewRun] = useState(0);
  const [previewMessage, setPreviewMessage] = useState<string | undefined>(undefined);

  useEffect(() => {
    if (activeModal !== 'effect' || !session?.userId) return;
    let active = true;
    void HaloStorage.listCustomEffects(session.userId).then((rows) => {
      if (active) setCustomEffects(rows);
    });
    return () => {
      active = false;
    };
  }, [activeModal, session?.userId]);

  useEffect(() => {
    const trimmed = effectText.trim();
    const timer = window.setTimeout(
      () => {
        setPreviewMessage(
          trimmed
            ? Array.from(trimmed).slice(0, EFFECT_PICKER_MAX_MESSAGE_LENGTH).join('')
            : undefined,
        );
      },
      trimmed ? 250 : 0,
    );
    return () => window.clearTimeout(timer);
  }, [effectText]);

  const [cardTemplateId, setCardTemplateId] = useState('custom');
  const [cardArtTemplate, setCardArtTemplate] = useState<CardArtworkId>('rose');
  const [cardTitle, setCardTitle] = useState('');
  const [cardDesc, setCardDesc] = useState('');
  const [cardCategory, setCardCategory] = useState<CardCategory>('gift');
  const [cardEmoji, setCardEmoji] = useState('🎁');
  const [cardExpiryPreset, setCardExpiryPreset] = useState<'none' | '1w' | '1m' | '3m' | 'custom'>('none');
  const [cardExpiryDate, setCardExpiryDate] = useState('');
  const [cardRecipientDraft, setCardRecipientDraft] = useState<{ roomId: string; value: string } | null>(null);
  const isRoomEncrypted = useMatrixStore(
    (s) => s.rooms.find((r) => r.roomId === roomId)?.isEncrypted ?? true,
  );

  const [locationLat, setLocationLat] = useState('');
  const [locationLon, setLocationLon] = useState('');
  const [locationLabel, setLocationLabel] = useState('');
  const [locationError, setLocationError] = useState<string | null>(null);
  const [locating, setLocating] = useState(false);
  const cardRecipient =
    cardRecipientDraft?.roomId === roomId
      ? cardRecipientDraft.value
      : (roomMembers.find((m) => m !== myUserId) ?? '');
  const setCardRecipient = (value: string) => setCardRecipientDraft({ roomId, value });

  // Polls, dice and effects show no more than a message does, so they may be sent.
  const needsVerification = useMatrixStore((state) => state.activeTrust.needsVerification);
  const isHeldBack = needsVerification && (activeModal === 'list' || activeModal === 'ledger' || activeModal === 'wheel' || activeModal === 'card');

  async function submitPoll() {
    const cleanOpts = pollOpts.map((o) => o.trim()).filter(Boolean);
    if (!pollQ.trim() || cleanOpts.length < 2) return;
    setBusy(true);
    try {
      const { eventType, content } = buildPollStartContent({
        question: pollQ.trim(),
        answers: cleanOpts.map((text) => ({ id: generateRandomId(6), text })),
        kind: pollSecret ? 'undisclosed' : 'disclosed',
        maxSelections: Math.max(1, Math.min(cleanOpts.length, pollMaxSel)),
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
      setPollQ('');
      setPollOpts(['', '']);
      setPollMaxSel(1);
      onClose();
    } finally {
      setBusy(false);
    }
  }

  async function submitList() {
    if (!listTitle.trim()) return;
    const lines = listItemsText
      .split('\n')
      .map((l) => l.trim())
      .filter(Boolean)
      .slice(0, 100);
    setBusy(true);
    try {
      const content = buildListRootContent({
        title: listTitle.trim(),
        mode: listMode,
        items: lines.map((text) => ({ id: generateRandomId(6), text })),
      });
      await haloMatrix.sendCustomEvent(roomId, 'm.room.message', content);
      setListTitle('');
      setListItemsText('');
      onClose();
    } finally {
      setBusy(false);
    }
  }

  async function submitLedger() {
    if (!ledgerTitle.trim() || !/^[A-Z]{3}$/i.test(ledgerCurrency.trim())) return;
    setBusy(true);
    try {
      const content = buildLedgerRootContent(ledgerTitle.trim(), ledgerCurrency.trim().toUpperCase());
      await haloMatrix.sendCustomEvent(roomId, 'm.room.message', content);
      setLedgerTitle('');
      onClose();
    } finally {
      setBusy(false);
    }
  }

  async function submitWheel(coinFlipPreset = false) {
    setBusy(true);
    try {
      const cleanItems = wheelItems
        .map((i) => ({ ...i, label: i.label.trim() }))
        .filter((i) => i.label.length > 0)
        .slice(0, 50);
      if (!coinFlipPreset && cleanItems.length < 2) return;
      const content = coinFlipPreset
        ? buildCoinFlipRootContent()
        : buildWheelRootContent({
            title: wheelTitle.trim() || 'Lucky Wheel',
            description: wheelDesc.trim() || undefined,
            items: cleanItems.map((i) => ({
              id: generateRandomId(6),
              label: i.label,
              weight: Math.max(1, Math.min(10_000, Math.floor(i.weight || 1))),
              lose: i.lose,
            })),
            maxPlays: wheelUnlimited ? undefined : Math.max(1, Math.min(100, Number(wheelMaxPlays) || 1)),
          });
      await haloMatrix.sendCustomEvent(roomId, 'm.room.message', content);
      onClose();
    } finally {
      setBusy(false);
    }
  }

  async function submitDice() {
    setBusy(true);
    try {
      const values = rollDice(diceCount, diceSides);
      const content = buildDiceRootContent(diceSides, values);
      await haloMatrix.sendCustomEvent(roomId, 'm.room.message', content);
      onClose();
    } finally {
      setBusy(false);
    }
  }

  async function submitEffect() {
    const trimmed = effectText.trim();
    if (Array.from(trimmed).length > EFFECT_PICKER_MAX_MESSAGE_LENGTH) return;
    setBusy(true);
    try {
      const content = buildEffectRootContent({
        effectId: selectedCustomRecipe?.id ?? selectedEffect,
        text: trimmed || undefined,
        intensity: effectIntensity,
      });
      if (selectedCustomRecipe) {
        const inner = content['one.mbm.halo.interactive'] as Record<string, unknown>;
        const data = inner.data as Record<string, unknown>;
        data.recipe = selectedCustomRecipe.recipe;
        content.body = `${selectedCustomRecipe.emoji} ${trimmed || `sent ${selectedCustomRecipe.name}`}`;
      }
      await haloMatrix.sendCustomEvent(roomId, 'm.room.message', content);
      setEffectText('');
      setPreviewMessage(undefined);
      onClose();
    } finally {
      setBusy(false);
    }
  }

  async function submitCard() {
    const rec = cardRecipient.trim() || roomMembers.find((m) => m !== myUserId) || '';
    if (!cardTitle.trim() || !rec.startsWith('@') || rec === myUserId) return;
    setBusy(true);
    try {
      let expiresAt: number | undefined;
      const now = Date.now();
      if (cardExpiryPreset === '1w') expiresAt = now + 7 * 86_400_000;
      else if (cardExpiryPreset === '1m') expiresAt = now + 30 * 86_400_000;
      else if (cardExpiryPreset === '3m') expiresAt = now + 90 * 86_400_000;
      else if (cardExpiryPreset === 'custom' && cardExpiryDate) {
        const parsed = Date.parse(`${cardExpiryDate}T23:59:59Z`);
        if (Number.isFinite(parsed) && parsed > now) expiresAt = parsed;
      }
      const content = buildCardRootContent({
        cardId: generateUuid(),
        template: cardTemplateId,
        category: cardCategory,
        title: cardTitle.trim(),
        description: cardDesc.trim() || undefined,
        artTemplate: cardArtTemplate,
        emoji: cardEmoji.trim() || '🎁',
        recipient: rec,
        expiresAt,
      });
      await haloMatrix.sendCustomEvent(roomId, 'm.room.message', content);
      setCardTitle('');
      setCardDesc('');
      onClose();
    } finally {
      setBusy(false);
    }
  }

  const favoriteSet = new Set(preferences.favoriteEffects);
  const filteredEffects = searchEffects(effectSearch).filter((e) => {
    if (effectCategory === 'all') return true;
    if (effectCategory === 'favorites') return favoriteSet.has(e.id);
    if (effectCategory === 'mine') return false;
    return e.category === effectCategory;
  });
  const selectedEffectEntry = EFFECT_BY_ID.get(selectedEffect);
  const cardArt = resolveCardArtwork(cardArtTemplate, cardCategory);
  const effectTextLen = Array.from(effectText.trim()).length;
  const effectTextValid = effectTextLen <= EFFECT_PICKER_MAX_MESSAGE_LENGTH;
  const previewSeed = (BigInt(previewRun) * 0x9e37_79b9n + 1n) & 0xffff_ffff_ffff_ffffn;
  const previewKey = `${selectedEffect}-${effectIntensity}-${previewMessage ?? ''}-${previewRun}`;

  return (
    <Dialog open={activeModal !== null} onOpenChange={(open) => !open && onClose()}>
      <DialogContent>
        {isHeldBack && <IdentityNotices needsVerification changed={[]} />}
        {activeModal === 'poll' && (
          <>
            <DialogHeader>
              <DialogTitle>Create Poll</DialogTitle>
              <DialogDescription>Standard Matrix MSC3381 poll compatible with Halo iOS &amp; Element.</DialogDescription>
            </DialogHeader>
            <div className="space-y-3">
              <Input value={pollQ} onChange={(e) => setPollQ(e.target.value)} placeholder="Ask a question…" />
              {pollOpts.map((opt, idx) => (
                <Input
                  key={idx}
                  value={opt}
                  onChange={(e) => {
                    const next = [...pollOpts];
                    next[idx] = e.target.value;
                    setPollOpts(next);
                  }}
                  placeholder={`Option ${idx + 1}`}
                />
              ))}
              {pollOpts.length < 20 && (
                <Button size="small" variant="secondary" onClick={() => setPollOpts([...pollOpts, ''])}>
                  + Add option ({pollOpts.length}/20)
                </Button>
              )}
              <div className="flex items-center justify-between gap-2 text-xs">
                <label className="text-[var(--halo-text-secondary)]">Max selections per voter</label>
                <Input
                  type="number"
                  min={1}
                  max={Math.max(1, pollOpts.length)}
                  value={pollMaxSel}
                  onChange={(e) => setPollMaxSel(Math.max(1, Math.min(pollOpts.length, Number(e.target.value) || 1)))}
                  className="h-8 w-20 text-xs"
                />
              </div>
              <label className="flex items-center gap-2 text-xs cursor-pointer">
                <input
                  type="checkbox"
                  checked={pollSecret}
                  onChange={(e) => setPollSecret(e.target.checked)}
                />
                Undisclosed (hide results until poll ends)
              </label>
              <div className="flex justify-end gap-2 pt-2">
                <Button variant="secondary" size="compact" onClick={onClose}>Cancel</Button>
                <Button variant="accent" size="compact" disabled={busy} onClick={() => void submitPoll()}>
                  Send Poll
                </Button>
              </div>
            </div>
          </>
        )}

        {activeModal === 'list' && (
          <>
            <DialogHeader>
              <DialogTitle>Shared Todo / Checklist</DialogTitle>
              <DialogDescription>Real-time collaborative list for everyone in the chat.</DialogDescription>
            </DialogHeader>
            <div className="space-y-3">
              <div className="flex gap-2">
                <Button size="small" variant={listMode === 'todo' ? 'accent' : 'secondary'} onClick={() => setListMode('todo')}>
                  Todo
                </Button>
                <Button size="small" variant={listMode === 'checklist' ? 'accent' : 'secondary'} onClick={() => setListMode('checklist')}>
                  Checklist
                </Button>
              </div>
              <Input value={listTitle} onChange={(e) => setListTitle(e.target.value)} placeholder="List title…" />
              <textarea
                value={listItemsText}
                onChange={(e) => setListItemsText(e.target.value)}
                rows={4}
                placeholder="Initial items (one per line)…"
                className="w-full rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3 text-sm focus:outline-none focus:border-[var(--halo-accent)]"
              />
              <div className="flex justify-end gap-2">
                <Button variant="secondary" size="compact" onClick={onClose}>Cancel</Button>
                <Button variant="accent" size="compact" disabled={busy || isHeldBack} onClick={() => void submitList()}>
                  Create List
                </Button>
              </div>
            </div>
          </>
        )}

        {activeModal === 'ledger' && (
          <>
            <DialogHeader>
              <DialogTitle>Shared Expense Ledger</DialogTitle>
              <DialogDescription>Track group expenses and auto-compute minimal settle-up transfers.</DialogDescription>
            </DialogHeader>
            <div className="space-y-3">
              <Input value={ledgerTitle} onChange={(e) => setLedgerTitle(e.target.value)} placeholder="Ledger name (e.g. Tokyo Trip)" />
              <Input
                value={ledgerCurrency}
                onChange={(e) => setLedgerCurrency(e.target.value.toUpperCase().slice(0, 3))}
                placeholder="Currency (ISO-4217 e.g. USD, EUR, JPY)"
              />
              <div className="flex justify-end gap-2">
                <Button variant="secondary" size="compact" onClick={onClose}>Cancel</Button>
                <Button variant="accent" size="compact" disabled={busy || isHeldBack} onClick={() => void submitLedger()}>
                  Create Ledger
                </Button>
              </div>
            </div>
          </>
        )}

        {activeModal === 'wheel' && (
          <>
            <DialogHeader>
              <DialogTitle>Lucky Wheel &amp; Coin Flip</DialogTitle>
              <DialogDescription>Provably fair draw compatible with Halo iOS.</DialogDescription>
            </DialogHeader>
            <div className="space-y-3">
              <Button variant="secondary" size="compact" className="w-full" disabled={busy || isHeldBack} onClick={() => void submitWheel(true)}>
                🪙 Quick Send: 50/50 Coin Flip (Heads / Tails)
              </Button>
              <div className="text-center text-[11px] text-[var(--halo-text-secondary)]">or build a custom wheel</div>
              <Input value={wheelTitle} onChange={(e) => setWheelTitle(e.target.value)} placeholder="Wheel title (e.g. Lunch Roulette)" />
              <Input value={wheelDesc} onChange={(e) => setWheelDesc(e.target.value)} placeholder="Optional description…" />
              <div className="space-y-1.5 max-h-40 overflow-y-auto pr-1">
                {wheelItems.map((slice, idx) => (
                  <div key={idx} className="flex items-center gap-1.5 text-xs">
                    <Input
                      value={slice.label}
                      onChange={(e) => setWheelItems((prev) => prev.map((it, i) => (i === idx ? { ...it, label: e.target.value } : it)))}
                      placeholder={`Slice ${idx + 1}`}
                      className="h-8 flex-1 text-xs"
                    />
                    <Input
                      type="number"
                      min={1}
                      max={10000}
                      value={slice.weight}
                      onChange={(e) => setWheelItems((prev) => prev.map((it, i) => (i === idx ? { ...it, weight: Math.max(1, Number(e.target.value) || 1) } : it)))}
                      title="Weight"
                      aria-label={`Slice ${idx + 1} weight`}
                      className="h-8 w-16 text-xs"
                    />
                    <label className="inline-flex items-center gap-1 text-[10px] text-[var(--halo-text-secondary)] whitespace-nowrap cursor-pointer">
                      <input
                        type="checkbox"
                        checked={slice.lose}
                        onChange={(e) => setWheelItems((prev) => prev.map((it, i) => (i === idx ? { ...it, lose: e.target.checked } : it)))}
                      />
                      Miss
                    </label>
                    {wheelItems.length > 2 && (
                      <Button size="small" variant="ghost" onClick={() => setWheelItems((prev) => prev.filter((_, i) => i !== idx))} className="h-7 px-1.5">
                        ×
                      </Button>
                    )}
                  </div>
                ))}
              </div>
              {wheelItems.length < 50 && (
                <Button size="small" variant="secondary" onClick={() => setWheelItems((prev) => [...prev, { label: '', weight: 1, lose: false }])}>
                  + Add slice
                </Button>
              )}
              <div className="flex items-center gap-3 text-xs">
                <label className="inline-flex items-center gap-1.5 cursor-pointer">
                  <input type="checkbox" checked={wheelUnlimited} onChange={(e) => setWheelUnlimited(e.target.checked)} />
                  Unlimited spins
                </label>
                {!wheelUnlimited && (
                  <Input
                    type="number"
                    min={1}
                    max={100}
                    value={wheelMaxPlays}
                    onChange={(e) => setWheelMaxPlays(e.target.value)}
                    placeholder="Max spins/person"
                    className="h-8 w-28 text-xs"
                  />
                )}
              </div>
              <div className="flex justify-end gap-2">
                <Button variant="secondary" size="compact" onClick={onClose}>Cancel</Button>
                <Button variant="accent" size="compact" disabled={busy || isHeldBack} onClick={() => void submitWheel(false)}>
                  Send Wheel
                </Button>
              </div>
            </div>
          </>
        )}

        {activeModal === 'dice' && (
          <>
            <DialogHeader>
              <DialogTitle>Roll Dice</DialogTitle>
              <DialogDescription>Roll 1–5 dice with 4–100 sides.</DialogDescription>
            </DialogHeader>
            <div className="space-y-3">
              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1">
                  <label className="text-xs text-[var(--halo-text-secondary)]">Number of Dice (1–5)</label>
                  <Input
                    type="number"
                    min={1}
                    max={5}
                    value={diceCount}
                    onChange={(e) => setDiceCount(Number(e.target.value))}
                  />
                </div>
                <div className="space-y-1">
                  <label className="text-xs text-[var(--halo-text-secondary)]">Sides (4–100)</label>
                  <Input
                    type="number"
                    min={4}
                    max={100}
                    value={diceSides}
                    onChange={(e) => setDiceSides(Number(e.target.value))}
                  />
                </div>
              </div>
              <div className="flex justify-end gap-2">
                <Button variant="secondary" size="compact" onClick={onClose}>Cancel</Button>
                <Button variant="accent" size="compact" disabled={busy} onClick={() => void submitDice()}>
                  Roll!
                </Button>
              </div>
            </div>
          </>
        )}

        {activeModal === 'effect' && (
          <>
            <DialogHeader>
              <DialogTitle>
                {selectedEffectEntry
                  ? `${selectedEffectEntry.emoji} ${selectedEffectEntry.label}`
                  : 'Express Effect'}
              </DialogTitle>
              <DialogDescription>
                {selectedEffectEntry?.summary ?? `Send one of ${EFFECT_CATALOG.length} Halo Express effects.`}
              </DialogDescription>
            </DialogHeader>
            <div className="space-y-3">
              {/* Live looping silent preview on night sky (matches iOS EffectPicker) */}
              <div
                className="relative h-44 w-full overflow-hidden rounded-[var(--halo-radius-bubble)]"
                style={{
                  background: 'linear-gradient(180deg, rgb(13,15,41) 0%, rgb(31,26,61) 100%)',
                }}
                data-testid="effect-preview"
              >
                <EffectPlayer
                  key={previewKey}
                  effect={selectedCustomRecipe?.id ?? selectedEffect}
                  seed={previewSeed}
                  recipe={selectedCustomRecipe?.recipe}
                  intensity={wireIntensityToPlayer(effectIntensity)}
                  message={previewMessage}
                  sound={false}
                  onFinished={() => setPreviewRun((r) => r + 1)}
                  className="pointer-events-none absolute inset-0 overflow-hidden"
                />
                <div className="pointer-events-none absolute inset-x-3 bottom-2 flex items-center justify-between text-xs font-semibold text-white/95 drop-shadow">
                  <span>
                    {selectedCustomRecipe
                      ? `${selectedCustomRecipe.emoji} ${selectedCustomRecipe.name}`
                      : `${selectedEffectEntry?.emoji} ${selectedEffectEntry?.label}`}
                  </span>
                </div>
              </div>

              <div className="grid grid-cols-3 gap-1 rounded-[var(--halo-radius-medium)] bg-[var(--halo-bg-secondary)] p-1">
                {([
                  [1, 'Subtle'],
                  [2, 'Normal'],
                  [3, 'Epic'],
                ] as const).map(([level, label]) => (
                  <button
                    key={level}
                    type="button"
                    onClick={() => {
                      setEffectIntensity(level);
                      setPreviewRun(0);
                    }}
                    className={`rounded-md py-1 text-xs font-medium transition cursor-pointer ${
                      effectIntensity === level
                        ? 'bg-[var(--halo-bg-elevated)] text-[var(--halo-text-primary)] shadow-sm'
                        : 'text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)]'
                    }`}
                  >
                    {label}
                  </button>
                ))}
              </div>

              <div className="space-y-1">
                <Input
                  value={effectText}
                  onChange={(e) => setEffectText(e.target.value)}
                  placeholder="Add a message (optional, formed in particles)…"
                />
                {effectTextLen > 0 && (
                  <div
                    className={`text-[11px] ${
                      effectTextValid ? 'text-[var(--halo-text-secondary)]' : 'text-[var(--halo-danger)]'
                    }`}
                  >
                    {effectTextLen} of {EFFECT_PICKER_MAX_MESSAGE_LENGTH}
                  </div>
                )}
              </div>

              <Input
                value={effectSearch}
                onChange={(e) => setEffectSearch(e.target.value)}
                placeholder={`Search ${EFFECT_CATALOG.length} effects…`}
              />
              <div className="flex gap-1 overflow-x-auto pb-1">
                <button
                  type="button"
                  onClick={() => setEffectCategory('all')}
                  className={`shrink-0 rounded-full px-2.5 py-1 text-[11px] font-medium cursor-pointer ${
                    effectCategory === 'all'
                      ? 'bg-[var(--halo-accent)] text-[var(--halo-on-accent)]'
                      : 'bg-[var(--halo-bg-secondary)] text-[var(--halo-text-secondary)]'
                  }`}
                >
                  All
                </button>
                <button
                  type="button"
                  onClick={() => setEffectCategory('favorites')}
                  className={`shrink-0 rounded-full px-2.5 py-1 text-[11px] font-medium cursor-pointer ${
                    effectCategory === 'favorites'
                      ? 'bg-[var(--halo-accent)] text-[var(--halo-on-accent)]'
                      : 'bg-[var(--halo-bg-secondary)] text-[var(--halo-text-secondary)]'
                  }`}
                >
                  ★ Saved ({preferences.favoriteEffects.length})
                </button>
                <button
                  type="button"
                  onClick={() => setEffectCategory('mine')}
                  className={`shrink-0 rounded-full px-2.5 py-1 text-[11px] font-medium cursor-pointer ${
                    effectCategory === 'mine'
                      ? 'bg-[var(--halo-accent)] text-[var(--halo-on-accent)]'
                      : 'bg-[var(--halo-bg-secondary)] text-[var(--halo-text-secondary)]'
                  }`}
                >
                  Mine ({customEffects.length})
                </button>
                {EFFECT_CATEGORY_ORDER.map((cat) => (
                  <button
                    key={cat}
                    type="button"
                    onClick={() => setEffectCategory(cat)}
                    className={`shrink-0 rounded-full px-2.5 py-1 text-[11px] font-medium cursor-pointer ${
                      effectCategory === cat
                        ? 'bg-[var(--halo-accent)] text-[var(--halo-on-accent)]'
                        : 'bg-[var(--halo-bg-secondary)] text-[var(--halo-text-secondary)]'
                    }`}
                  >
                    {EFFECT_CATEGORY_LABELS[cat]}
                  </button>
                ))}
              </div>

              {effectCategory === 'mine' ? (
                <div className="space-y-2">
                  <Button
                    size="small"
                    variant="secondary"
                    className="w-full"
                    onClick={() => {
                      setEditingCustom(null);
                      setCustomEditorOpen(true);
                    }}
                  >
                    + Create Custom Effect (Schema 5)
                  </Button>
                  <div className="grid grid-cols-2 gap-1.5 max-h-36 overflow-y-auto pr-1">
                    {customEffects.map((cf) => (
                      <div
                        key={cf.id}
                        className={`flex items-center justify-between gap-1 rounded-lg border px-2 py-1.5 text-xs ${
                          selectedCustomRecipe?.id === cf.id
                            ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/10 font-medium'
                            : 'border-[var(--halo-border)]'
                        }`}
                      >
                        <button
                          type="button"
                          onClick={() => {
                            setSelectedCustomRecipe(cf);
                            setPreviewRun(0);
                          }}
                          className="flex items-center gap-1.5 min-w-0 flex-1 text-left cursor-pointer"
                        >
                          <span>{cf.emoji}</span>
                          <span className="truncate">{cf.name}</span>
                        </button>
                        <button
                          type="button"
                          onClick={() => {
                            setEditingCustom(cf);
                            setCustomEditorOpen(true);
                          }}
                          className="text-[10px] text-[var(--halo-text-secondary)] hover:text-[var(--halo-accent)] cursor-pointer"
                        >
                          Edit
                        </button>
                      </div>
                    ))}
                  </div>
                </div>
              ) : (
                <div className="grid grid-cols-3 gap-1.5 max-h-40 overflow-y-auto pr-1">
                  {filteredEffects.map((ef) => {
                    const isFav = favoriteSet.has(ef.id);
                    return (
                      <div
                        key={ef.id}
                        className={`flex items-center gap-1 rounded-lg border px-2 py-1.5 text-xs text-left ${
                          !selectedCustomRecipe && selectedEffect === ef.id
                            ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/10 font-medium'
                            : 'border-[var(--halo-border)] hover:bg-[var(--halo-bg-secondary)]'
                        }`}
                      >
                        <button
                          type="button"
                          onClick={() => {
                            setSelectedCustomRecipe(null);
                            setSelectedEffect(ef.id);
                            setPreviewRun(0);
                          }}
                          className="flex items-center gap-1 min-w-0 flex-1 cursor-pointer"
                        >
                          <span>{ef.emoji}</span>
                          <span className="truncate">{ef.label}</span>
                        </button>
                        <button
                          type="button"
                          aria-label={isFav ? `Unfavorite ${ef.label}` : `Favorite ${ef.label}`}
                          onClick={() => {
                            const next = isFav
                              ? preferences.favoriteEffects.filter((id) => id !== ef.id)
                              : [...preferences.favoriteEffects, ef.id];
                            void updatePreferences({ favoriteEffects: next });
                          }}
                          className={`text-[11px] cursor-pointer ${isFav ? 'text-[var(--halo-warning)]' : 'text-[var(--halo-text-secondary)]/50 hover:text-[var(--halo-warning)]'}`}
                        >
                          {isFav ? '★' : '☆'}
                        </button>
                      </div>
                    );
                  })}
                </div>
              )}

              <div className="flex justify-end gap-2">
                <Button variant="secondary" size="compact" onClick={onClose}>Cancel</Button>
                <Button
                  variant="accent"
                  size="compact"
                  disabled={busy || !effectTextValid}
                  onClick={() => void submitEffect()}
                >
                  Send Effect
                </Button>
              </div>
            </div>
          </>
        )}

        {activeModal === 'card' && (
          <>
            <DialogHeader>
              <DialogTitle>Send Halo Card</DialogTitle>
              <DialogDescription>Issue a redeemable promise or gift card.</DialogDescription>
            </DialogHeader>
            <div className="space-y-3">
              {!isRoomEncrypted && (
                <p role="note" className="rounded-lg border border-[var(--halo-warning)]/40 bg-[var(--halo-warning)]/10 px-3 py-1.5 text-[11px] text-[var(--halo-warning)]">
                  This room is not encrypted. Card titles and notes will be visible to the homeserver.
                </p>
              )}

              {/* Live preview */}
              <div
                className="rounded-[var(--halo-radius-medium)] p-4 space-y-1.5"
                style={{
                  background: cardArt.gradientCss,
                  color: cardArt.usesDarkText ? '#1F1A14' : '#FFFFFF',
                  boxShadow: `inset 0 0 0 1px ${cardArt.frameColor}`,
                }}
              >
                <div className="flex items-center gap-2">
                  <span className="text-2xl">{cardEmoji || '🎁'}</span>
                  <div className="min-w-0">
                    <div className="font-semibold text-sm truncate">{cardTitle || 'Card Title'}</div>
                    <div className="text-[11px] opacity-80 capitalize">{cardCategory}</div>
                  </div>
                </div>
                {cardDesc && <p className="text-xs opacity-90 line-clamp-2">{cardDesc}</p>}
              </div>

              {/* Template gallery */}
              <div className="flex gap-1.5 overflow-x-auto pb-1">
                {CARD_TEMPLATES.map((tpl) => (
                  <button
                    key={tpl.id}
                    type="button"
                    onClick={() => {
                      setCardTemplateId(tpl.id);
                      setCardCategory(tpl.category);
                      setCardArtTemplate(tpl.artwork);
                      setCardEmoji(tpl.emoji);
                      if (tpl.id !== 'custom') {
                        setCardTitle(tpl.title);
                        setCardDesc(tpl.description);
                      }
                    }}
                    className={`shrink-0 rounded-full border px-2.5 py-1 text-[11px] cursor-pointer ${
                      cardTemplateId === tpl.id
                        ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/12 font-medium'
                        : 'border-[var(--halo-border)]'
                    }`}
                  >
                    {tpl.emoji} {tpl.title}
                  </button>
                ))}
              </div>

              {/* Artwork swatches */}
              <div className="flex gap-1.5 overflow-x-auto pb-1">
                {CARD_ARTWORKS.map((art) => (
                  <button
                    key={art.id}
                    type="button"
                    title={art.label}
                    onClick={() => setCardArtTemplate(art.id)}
                    className={`h-7 w-10 shrink-0 rounded-md cursor-pointer ${
                      cardArtTemplate === art.id ? 'ring-2 ring-[var(--halo-accent)] ring-offset-1' : 'opacity-80 hover:opacity-100'
                    }`}
                    style={{ background: art.gradientCss }}
                  />
                ))}
              </div>

              <div className="flex gap-2">
                <Input
                  value={cardEmoji}
                  onChange={(e) => setCardEmoji(e.target.value)}
                  className="w-16 text-center text-lg"
                  aria-label="Card emoji"
                />
                <div className="flex-1 space-y-0.5">
                  <Input
                    value={cardTitle}
                    onChange={(e) => setCardTitle(e.target.value.slice(0, 80))}
                    maxLength={80}
                    placeholder="Card title (e.g. Free Coffee On Me)"
                  />
                  <div className="text-right text-[10px] text-[var(--halo-text-secondary)]">{cardTitle.length}/80</div>
                </div>
              </div>
              <div className="grid grid-cols-2 gap-2">
                <select
                  value={cardCategory}
                  onChange={(e) => setCardCategory(e.target.value as CardCategory)}
                  className="h-9 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-2.5 text-xs"
                >
                  {CARD_CATEGORIES.map((c) => (
                    <option key={c} value={c}>
                      {c.charAt(0).toUpperCase() + c.slice(1)}
                    </option>
                  ))}
                </select>
                <select
                  value={cardRecipient}
                  onChange={(e) => setCardRecipient(e.target.value)}
                  aria-label="Recipient"
                  className="h-9 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-2.5 text-xs"
                >
                  <option value="">Select recipient…</option>
                  {roomMembers
                    .filter((m) => m !== myUserId)
                    .map((m) => (
                      <option key={m} value={m}>{m}</option>
                    ))}
                </select>
              </div>
              <div className="space-y-0.5">
                <Input
                  value={cardDesc}
                  onChange={(e) => setCardDesc(e.target.value.slice(0, 500))}
                  maxLength={500}
                  placeholder="Optional note or terms…"
                />
                <div className="text-right text-[10px] text-[var(--halo-text-secondary)]">{cardDesc.length}/500</div>
              </div>
              <div className="flex flex-wrap items-center gap-1.5 text-[11px]">
                <span className="text-[var(--halo-text-secondary)]">Expires:</span>
                {([
                  ['none', 'Never'],
                  ['1w', '1 week'],
                  ['1m', '1 month'],
                  ['3m', '3 months'],
                  ['custom', 'Date'],
                ] as const).map(([preset, label]) => (
                  <button
                    key={preset}
                    type="button"
                    onClick={() => setCardExpiryPreset(preset)}
                    className={`rounded-full px-2 py-0.5 border cursor-pointer ${
                      cardExpiryPreset === preset
                        ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/12 font-medium'
                        : 'border-[var(--halo-border)]'
                    }`}
                  >
                    {label}
                  </button>
                ))}
                {cardExpiryPreset === 'custom' && (
                  <input
                    type="date"
                    value={cardExpiryDate}
                    onChange={(e) => setCardExpiryDate(e.target.value)}
                    className="h-7 rounded border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-2 text-xs"
                  />
                )}
              </div>
              <div className="flex justify-end gap-2">
                <Button variant="secondary" size="compact" onClick={onClose}>Cancel</Button>
                <Button variant="accent" size="compact" disabled={busy || isHeldBack || !cardTitle.trim() || !cardRecipient} onClick={() => void submitCard()}>
                  Issue Card
                </Button>
              </div>
            </div>
          </>
        )}

        {activeModal === 'location' && (
          <>
            <DialogHeader>
              <DialogTitle>Share Location</DialogTitle>
              <DialogDescription>
                Send a static Matrix location pin (`m.location`) with optional label.
              </DialogDescription>
            </DialogHeader>
            <div className="space-y-3">
              <div className="grid grid-cols-2 gap-2">
                <Input
                  type="number"
                  step="any"
                  value={locationLat}
                  onChange={(e) => setLocationLat(e.target.value)}
                  placeholder="Latitude (-90 to 90)"
                  aria-label="Latitude"
                />
                <Input
                  type="number"
                  step="any"
                  value={locationLon}
                  onChange={(e) => setLocationLon(e.target.value)}
                  placeholder="Longitude (-180 to 180)"
                  aria-label="Longitude"
                />
              </div>
              <Input
                value={locationLabel}
                onChange={(e) => setLocationLabel(e.target.value)}
                placeholder="Description or place name (optional)"
                aria-label="Location label"
              />
              <LocationPinPicker
                latitude={Number(locationLat) || 37.7749}
                longitude={Number(locationLon) || -122.4194}
                onChange={(lat, lon) => {
                  setLocationLat(lat.toFixed(6));
                  setLocationLon(lon.toFixed(6));
                }}
                onAddressFound={(label) => setLocationLabel(label)}
              />
              <Button
                type="button"
                variant="secondary"
                size="compact"
                disabled={locating || busy}
                onClick={() => {
                  setLocationError(null);
                  if (!navigator.geolocation) {
                    setLocationError('Geolocation is not supported by this browser.');
                    return;
                  }
                  setLocating(true);
                  navigator.geolocation.getCurrentPosition(
                    (pos) => {
                      setLocationLat(pos.coords.latitude.toFixed(6));
                      setLocationLon(pos.coords.longitude.toFixed(6));
                      setLocating(false);
                    },
                    (err) => {
                      setLocationError(err.message || 'Could not determine your current location.');
                      setLocating(false);
                    },
                    { enableHighAccuracy: false, timeout: 10_000 },
                  );
                }}
              >
                {locating ? 'Locating…' : 'Use current location'}
              </Button>
              <div className="pt-2 border-t border-[var(--halo-border)] space-y-2">
                <div className="text-[11px] font-medium text-[var(--halo-text-secondary)]">
                  Or share live location (foreground only):
                </div>
                <div className="flex flex-wrap gap-1.5">
                  {LIVE_LOCATION_DURATIONS_MS.map((d) => (
                    <Button
                      key={d.label}
                      type="button"
                      size="small"
                      variant="secondary"
                      disabled={busy}
                      onClick={() => {
                        const client = haloMatrix.getClient();
                        if (!client) return;
                        setLocationError(null);
                        setBusy(true);
                        void startLiveLocationShare(client, roomId, d.ms, {
                          description: locationLabel.trim() || undefined,
                          onError: (msg) => setLocationError(msg),
                        })
                          .then(() => onClose())
                          .catch((err) => setLocationError(err instanceof Error ? err.message : 'Could not start live location.'))
                          .finally(() => setBusy(false));
                      }}
                    >
                      Live · {d.label}
                    </Button>
                  ))}
                </div>
              </div>
              {locationError && (
                <p role="alert" className="text-xs text-[var(--halo-danger)]">
                  {locationError}
                </p>
              )}
              <div className="flex justify-end gap-2">
                <Button variant="secondary" size="compact" onClick={onClose}>Cancel</Button>
                <Button
                  variant="accent"
                  size="compact"
                  disabled={busy || !locationLat.trim() || !locationLon.trim()}
                  onClick={() => {
                    void (async () => {
                      setLocationError(null);
                      const lat = Number(locationLat);
                      const lon = Number(locationLon);
                      setBusy(true);
                      try {
                        await haloMatrix.sendLocation(roomId, {
                          latitude: lat,
                          longitude: lon,
                          label: locationLabel,
                        });
                        setLocationLat('');
                        setLocationLon('');
                        setLocationLabel('');
                        onClose();
                      } catch (err) {
                        setLocationError(err instanceof Error ? err.message : 'Failed to send location.');
                      } finally {
                        setBusy(false);
                      }
                    })();
                  }}
                >
                  Send Location
                </Button>
              </div>
            </div>
          </>
        )}
      </DialogContent>

      {session?.userId && (
        <CustomEffectEditorModal
          open={customEditorOpen}
          onOpenChange={setCustomEditorOpen}
          userId={session.userId}
          initial={editingCustom}
          onSaved={(saved) => {
            setCustomEffects((prev) => [saved, ...prev.filter((c) => c.id !== saved.id)]);
            setSelectedCustomRecipe(saved);
            setEffectCategory('mine');
            setPreviewRun(0);
          }}
          onDeleted={(id) => {
            setCustomEffects((prev) => prev.filter((c) => c.id !== id));
            if (selectedCustomRecipe?.id === id) setSelectedCustomRecipe(null);
          }}
        />
      )}
    </Dialog>
  );
}
