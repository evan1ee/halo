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
import { buildPollStartContent } from '@/domain/interactive/poll';
import { generateRandomId, generateUuid } from '@/lib/utils';
import { IdentityNotices } from '@/features/identity/IdentityNotices';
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
  const [busy, setBusy] = useState(false);

  const [pollQ, setPollQ] = useState('');
  const [pollOpts, setPollOpts] = useState(['', '']);
  const [pollSecret, setPollSecret] = useState(false);

  const [listTitle, setListTitle] = useState('');
  const [listMode, setListMode] = useState<ListMode>('todo');
  const [listItemsText, setListItemsText] = useState('');

  const [ledgerTitle, setLedgerTitle] = useState('');
  const [ledgerCurrency, setLedgerCurrency] = useState('USD');

  const [wheelTitle, setWheelTitle] = useState('');
  const [wheelItemsText, setWheelItemsText] = useState('Ramen\nSushi\nTacos\nPizza');
  const [wheelMaxPlays, setWheelMaxPlays] = useState('');

  const [diceCount, setDiceCount] = useState(2);
  const [diceSides, setDiceSides] = useState(6);

  const [effectSearch, setEffectSearch] = useState('');
  const [effectCategory, setEffectCategory] = useState<EffectCategory | 'all'>('all');
  const [selectedEffect, setSelectedEffect] = useState('firework_burst');
  const [effectIntensity, setEffectIntensity] = useState<1 | 2 | 3>(2);
  const [effectText, setEffectText] = useState('');
  const [previewRun, setPreviewRun] = useState(0);
  const [previewMessage, setPreviewMessage] = useState<string | undefined>(undefined);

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

  const [cardTitle, setCardTitle] = useState('');
  const [cardDesc, setCardDesc] = useState('');
  const [cardCategory, setCardCategory] = useState<CardCategory>('gift');
  const [cardEmoji, setCardEmoji] = useState('☕');
  const [cardRecipientDraft, setCardRecipientDraft] = useState<{ roomId: string; value: string } | null>(null);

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
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
      setPollQ('');
      setPollOpts(['', '']);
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
      const content = coinFlipPreset
        ? buildCoinFlipRootContent()
        : buildWheelRootContent({
            title: wheelTitle.trim() || 'Lucky Wheel',
            items: wheelItemsText
              .split('\n')
              .map((l) => l.trim())
              .filter(Boolean)
              .slice(0, 50)
              .map((label) => ({ id: generateRandomId(6), label, weight: 1 })),
            maxPlays: wheelMaxPlays ? Math.max(1, Math.min(100, Number(wheelMaxPlays))) : undefined,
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
        effectId: selectedEffect,
        text: trimmed || undefined,
        intensity: effectIntensity,
      });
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
      const content = buildCardRootContent({
        cardId: generateUuid(),
        template: cardCategory,
        category: cardCategory,
        title: cardTitle.trim(),
        description: cardDesc.trim() || undefined,
        emoji: cardEmoji.trim() || '🎁',
        recipient: rec,
      });
      await haloMatrix.sendCustomEvent(roomId, 'm.room.message', content);
      setCardTitle('');
      setCardDesc('');
      onClose();
    } finally {
      setBusy(false);
    }
  }

  const filteredEffects = searchEffects(effectSearch).filter(
    (e) => effectCategory === 'all' || e.category === effectCategory,
  );
  const selectedEffectEntry = EFFECT_BY_ID.get(selectedEffect);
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
              {pollOpts.length < 8 && (
                <Button size="small" variant="secondary" onClick={() => setPollOpts([...pollOpts, ''])}>
                  + Add option
                </Button>
              )}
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
              <textarea
                value={wheelItemsText}
                onChange={(e) => setWheelItemsText(e.target.value)}
                rows={4}
                placeholder="One option per line (2–50 items)"
                className="w-full rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3 text-sm focus:outline-none focus:border-[var(--halo-accent)]"
              />
              <Input
                type="number"
                value={wheelMaxPlays}
                onChange={(e) => setWheelMaxPlays(e.target.value)}
                placeholder="Max spins per person (optional)"
              />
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
                  effect={selectedEffect}
                  seed={previewSeed}
                  intensity={wireIntensityToPlayer(effectIntensity)}
                  message={previewMessage}
                  sound={false}
                  onFinished={() => setPreviewRun((r) => r + 1)}
                  className="pointer-events-none absolute inset-0 overflow-hidden"
                />
                <div className="pointer-events-none absolute inset-x-3 bottom-2 flex items-center justify-between text-xs font-semibold text-white/95 drop-shadow">
                  <span>
                    {selectedEffectEntry?.emoji} {selectedEffectEntry?.label}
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

              <div className="grid grid-cols-3 gap-1.5 max-h-40 overflow-y-auto pr-1">
                {filteredEffects.map((ef) => (
                  <button
                    key={ef.id}
                    type="button"
                    onClick={() => {
                      setSelectedEffect(ef.id);
                      setPreviewRun(0);
                    }}
                    className={`flex items-center gap-1.5 rounded-lg border px-2 py-1.5 text-xs text-left cursor-pointer ${
                      selectedEffect === ef.id
                        ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/10 font-medium'
                        : 'border-[var(--halo-border)] hover:bg-[var(--halo-bg-secondary)]'
                    }`}
                  >
                    <span>{ef.emoji}</span>
                    <span className="truncate">{ef.label}</span>
                  </button>
                ))}
              </div>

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
              <div className="flex gap-2">
                <Input
                  value={cardEmoji}
                  onChange={(e) => setCardEmoji(e.target.value)}
                  className="w-16 text-center text-lg"
                  aria-label="Card emoji"
                />
                <Input
                  value={cardTitle}
                  onChange={(e) => setCardTitle(e.target.value)}
                  placeholder="Card title (e.g. Free Coffee On Me)"
                  className="flex-1"
                />
              </div>
              <select
                value={cardCategory}
                onChange={(e) => setCardCategory(e.target.value as CardCategory)}
                className="h-10 w-full rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-3 text-sm"
              >
                {CARD_CATEGORIES.map((c) => (
                  <option key={c} value={c}>
                    {c.charAt(0).toUpperCase() + c.slice(1)}
                  </option>
                ))}
              </select>
              <Input
                value={cardRecipient}
                onChange={(e) => setCardRecipient(e.target.value)}
                placeholder="Recipient (@user:server)"
              />
              <Input
                value={cardDesc}
                onChange={(e) => setCardDesc(e.target.value)}
                placeholder="Optional note or terms…"
              />
              <div className="flex justify-end gap-2">
                <Button variant="secondary" size="compact" onClick={onClose}>Cancel</Button>
                <Button variant="accent" size="compact" disabled={busy || isHeldBack} onClick={() => void submitCard()}>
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
    </Dialog>
  );
}
