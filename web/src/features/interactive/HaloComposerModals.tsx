import { useState } from 'react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { buildDiceRootContent, rollDice } from '@/domain/interactive/dice';
import { buildEffectRootContent, EFFECT_CATALOG } from '@/domain/interactive/effect';
import { buildListRootContent, type ListMode } from '@/domain/interactive/list';
import { buildLedgerRootContent } from '@/domain/interactive/ledger';
import { buildCoinFlipRootContent, buildWheelRootContent } from '@/domain/interactive/wheel';
import { buildCardRootContent, CARD_CATEGORIES, type CardCategory } from '@/domain/interactive/card';
import { buildPollStartContent } from '@/domain/interactive/poll';
import { generateRandomId, generateUuid } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';

export type ComposerModalKind =
  | null
  | 'poll'
  | 'list'
  | 'ledger'
  | 'wheel'
  | 'dice'
  | 'effect'
  | 'card';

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

  // Poll state
  const [pollQ, setPollQ] = useState('');
  const [pollOpts, setPollOpts] = useState(['', '']);
  const [pollSecret, setPollSecret] = useState(false);

  // List state
  const [listTitle, setListTitle] = useState('');
  const [listMode, setListMode] = useState<ListMode>('todo');
  const [listItemsText, setListItemsText] = useState('');

  // Ledger state
  const [ledgerTitle, setLedgerTitle] = useState('');
  const [ledgerCurrency, setLedgerCurrency] = useState('USD');

  // Wheel state
  const [wheelTitle, setWheelTitle] = useState('');
  const [wheelItemsText, setWheelItemsText] = useState('Ramen\nSushi\nTacos\nPizza');
  const [wheelMaxPlays, setWheelMaxPlays] = useState('');

  // Dice state
  const [diceCount, setDiceCount] = useState(2);
  const [diceSides, setDiceSides] = useState(6);

  // Effect state
  const [effectSearch, setEffectSearch] = useState('');
  const [selectedEffect, setSelectedEffect] = useState('fireworks');
  const [effectText, setEffectText] = useState('');

  // Card state
  const [cardTitle, setCardTitle] = useState('');
  const [cardDesc, setCardDesc] = useState('');
  const [cardCategory, setCardCategory] = useState<CardCategory>('gift');
  const [cardEmoji, setCardEmoji] = useState('☕');
  const [cardRecipient, setCardRecipient] = useState(
    roomMembers.find((m) => m !== myUserId) ?? '',
  );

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
    setBusy(true);
    try {
      const content = buildEffectRootContent({
        effectId: selectedEffect,
        text: effectText.trim() || undefined,
      });
      await haloMatrix.sendCustomEvent(roomId, 'm.room.message', content);
      setEffectText('');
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

  const filteredEffects = EFFECT_CATALOG.filter(
    (e) =>
      !effectSearch.trim() ||
      e.label.toLowerCase().includes(effectSearch.toLowerCase()) ||
      e.id.includes(effectSearch.toLowerCase()),
  );

  return (
    <Dialog open={activeModal !== null} onOpenChange={(open) => !open && onClose()}>
      <DialogContent>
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
              <DialogDescription>Real-time collaborative list via Halo IMP v1 (`organize.list`).</DialogDescription>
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
                <Button variant="accent" size="compact" disabled={busy} onClick={() => void submitList()}>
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
                <Button variant="accent" size="compact" disabled={busy} onClick={() => void submitLedger()}>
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
              <DialogDescription>Provably deterministic SHA-256 draw (`play.wheel`), 100% compatible with Halo iOS.</DialogDescription>
            </DialogHeader>
            <div className="space-y-3">
              <Button variant="secondary" size="compact" className="w-full" disabled={busy} onClick={() => void submitWheel(true)}>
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
                <Button variant="accent" size="compact" disabled={busy} onClick={() => void submitWheel(false)}>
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
              <DialogDescription>Roll 1–5 dice with 4–100 sides (`play.dice`).</DialogDescription>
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
              <DialogTitle>Express Effect</DialogTitle>
              <DialogDescription>Send one of 63 Halo Express effects (`express.effect`).</DialogDescription>
            </DialogHeader>
            <div className="space-y-3">
              <Input
                value={effectSearch}
                onChange={(e) => setEffectSearch(e.target.value)}
                placeholder="Search 63 effects…"
              />
              <div className="grid grid-cols-3 gap-1.5 max-h-48 overflow-y-auto pr-1">
                {filteredEffects.map((ef) => (
                  <button
                    key={ef.id}
                    type="button"
                    onClick={() => setSelectedEffect(ef.id)}
                    className={`flex items-center gap-1.5 rounded-lg border px-2 py-1.5 text-xs text-left cursor-pointer ${
                      selectedEffect === ef.id
                        ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/10 font-medium'
                        : 'border-[var(--halo-border)] hover:bg-[var(--halo-secondary-bg)]'
                    }`}
                  >
                    <span>{ef.emoji}</span>
                    <span className="truncate">{ef.label}</span>
                  </button>
                ))}
              </div>
              <Input
                value={effectText}
                onChange={(e) => setEffectText(e.target.value)}
                placeholder="Optional message banner…"
              />
              <div className="flex justify-end gap-2">
                <Button variant="secondary" size="compact" onClick={onClose}>Cancel</Button>
                <Button variant="accent" size="compact" disabled={busy} onClick={() => void submitEffect()}>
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
              <DialogDescription>Issue a redeemable promise or gift card (`give.card`).</DialogDescription>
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
                <Button variant="accent" size="compact" disabled={busy} onClick={() => void submitCard()}>
                  Issue Card
                </Button>
              </div>
            </div>
          </>
        )}
      </DialogContent>
    </Dialog>
  );
}
