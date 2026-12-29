import { useId, useState } from 'react';
import { Archive, Award, Check, Edit3, Plus, X } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { HaloPill } from '@/components/ui/badge';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import {
  BADGE_EVENT_TYPES,
  BADGE_MATERIALS,
  BADGE_SHAPES,
  BadgeAnchorKey,
  buildBadgeAwardContent,
  buildBadgeDefinitionContent,
  buildBadgeResponseContent,
  buildBadgeRevokeContent,
  type BadgeMaterial,
  type BadgeShape,
} from '@/domain/badge/protocol';
import {
  BADGE_CATALOG_ENTRIES,
  BADGE_PROBLEM_LABELS,
  BADGE_SYMBOLS,
  badgeSymbolGlyph,
} from '@/domain/badge/catalog';
import { filterVisibleGrants, type BadgeDefinition, type BadgeGrant, type RoomBadgeState } from '@/domain/badge/reducer';
import { generateBase64UrlToken } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';
import { IdentityNotices } from '@/features/identity/IdentityNotices';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';
import { BadgeDetailModal } from './BadgeDetailModal';

const MATERIAL_GRADIENTS: Record<BadgeMaterial, [string, string]> = {
  gold: ['#F7D060', '#C98A1C'],
  silver: ['#E5E9F0', '#8F9BB3'],
  bronze: ['#DDA15E', '#8C4A1C'],
  rose_gold: ['#F4B6C2', '#B76E79'],
  graphite: ['#4C566A', '#242933'],
  enamel_ruby: ['#E03131', '#8B1A1A'],
  enamel_sapphire: ['#1971C2', '#0B3D91'],
  enamel_emerald: ['#2F9E44', '#165B24'],
  enamel_amethyst: ['#7950F2', '#4925A8'],
};

export function ParametricMedalSvg({
  shape,
  material,
  symbol = 'star.fill',
  label,
  size = 44,
}: {
  shape: BadgeShape;
  material: BadgeMaterial;
  symbol?: string;
  label: string;
  size?: number;
}) {
  const [c1, c2] = MATERIAL_GRADIENTS[material] ?? MATERIAL_GRADIENTS.gold;
  const uid = useId();
  const gradId = `medal-${uid.replace(/[^a-z0-9_-]/gi, '')}`;
  const glyph = badgeSymbolGlyph(symbol, label);

  return (
    <svg width={size} height={size} viewBox="0 0 64 64" className="shrink-0 drop-shadow-xs">
      <defs>
        <linearGradient id={gradId} x1="0" y1="0" x2="1" y2="1">
          <stop offset="0%" stopColor={c1} />
          <stop offset="100%" stopColor={c2} />
        </linearGradient>
      </defs>
      {shape === 'shield' && (
        <path
          d="M32 5 L55 13 V31 C55 46 44 55 32 60 C20 55 9 46 9 31 V13 Z"
          fill={`url(#${gradId})`}
          stroke="rgba(255,255,255,0.45)"
          strokeWidth="2.5"
        />
      )}
      {shape === 'hexagon' && (
        <polygon
          points="32,4 56,18 56,46 32,60 8,46 8,18"
          fill={`url(#${gradId})`}
          stroke="rgba(255,255,255,0.45)"
          strokeWidth="2.5"
        />
      )}
      {shape === 'rosette' && (
        <circle
          cx="32"
          cy="32"
          r="26"
          fill={`url(#${gradId})`}
          stroke="rgba(255,255,255,0.55)"
          strokeWidth="4"
          strokeDasharray="6 3"
        />
      )}
      {shape === 'medal' && (
        <circle
          cx="32"
          cy="32"
          r="27"
          fill={`url(#${gradId})`}
          stroke="rgba(255,255,255,0.45)"
          strokeWidth="2.5"
        />
      )}
      <text
        x="32"
        y="34"
        fill="#FFFFFF"
        fontSize="22"
        fontWeight="700"
        textAnchor="middle"
        dominantBaseline="central"
      >
        {glyph}
      </text>
    </svg>
  );
}

interface BadgesDrawerProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  roomId: string;
  badges: RoomBadgeState | null;
  roomMembers: string[];
  onUpdated: () => Promise<void>;
}

export function BadgesDrawer({
  open,
  onOpenChange,
  roomId,
  badges,
  roomMembers,
  onUpdated,
}: BadgesDrawerProps) {
  const { session } = useAuthStore();
  const myUserId = session?.userId ?? '';

  const [tab, setTab] = useState<'grants' | 'manage' | 'create' | 'award'>('grants');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [detailGrant, setDetailGrant] = useState<BadgeGrant | null>(null);

  const [editingDef, setEditingDef] = useState<BadgeDefinition | null>(null);
  const [name, setName] = useState('');
  const [description, setDescription] = useState('');
  const [shape, setShape] = useState<BadgeShape>('medal');
  const [material, setMaterial] = useState<BadgeMaterial>('gold');
  const [symbol, setSymbol] = useState('star.fill');

  const [selectedBadgeId, setSelectedBadgeId] = useState('');
  const [selectedRecipients, setSelectedRecipients] = useState<string[]>([]);
  const [message, setMessage] = useState('');

  const defs = badges ? Array.from(badges.definitions.values()) : [];
  const activeDefs = defs.filter((d) => d.status === 'active');
  const isAdmin =
    haloMatrix.getClient()?.getRoom(roomId)?.currentState.maySendStateEvent(BADGE_EVENT_TYPES.anchor, myUserId) ?? false;
  const visibleGrants = badges ? filterVisibleGrants(badges.grants, myUserId, isAdmin) : [];

  const { needsVerification, changedIdentities } = useMatrixStore((state) => state.activeTrust);
  const problems = badges?.problems ?? [];

  const awardDef = activeDefs.find((d) => d.badgeId === (selectedBadgeId || activeDefs[0]?.badgeId)) ?? null;

  function toggleRecipient(userId: string) {
    setSelectedRecipients((prev) =>
      prev.includes(userId) ? prev.filter((u) => u !== userId) : [...prev, userId],
    );
  }

  function alreadyHoldsBadge(badgeId: string, userId: string): boolean {
    return (badges?.grants ?? []).some(
      (g) => g.badgeId === badgeId && g.recipient === userId && (g.status === 'pending' || g.status === 'accepted'),
    );
  }

  async function handleSaveDefinition() {
    if (!name.trim()) return;
    setError(null);
    setBusy(true);
    try {
      const badgeId = editingDef?.badgeId ?? generateBase64UrlToken(12);
      const rev = (editingDef?.rev ?? 0) + 1;
      const content = buildBadgeDefinitionContent({
        badgeId,
        rev,
        status: 'active',
        name: name.trim(),
        description: description.trim(),
        artwork: { shape, material, symbol },
        salt: generateBase64UrlToken(12),
      });
      await haloMatrix.sendAnchoredBadgeEvent({
        roomId,
        eventType: BADGE_EVENT_TYPES.definition,
        content,
        anchorStateKey: BadgeAnchorKey.definition(badgeId, rev),
      });
      setEditingDef(null);
      setName('');
      setDescription('');
      setTab('manage');
      await onUpdated();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to save badge (admin power level required)');
    } finally {
      setBusy(false);
    }
  }

  async function handleArchiveDefinition(def: BadgeDefinition) {
    if (!window.confirm(`Archive "${def.name}"? Existing honors stay visible, but no new ones can be awarded.`)) return;
    setError(null);
    setBusy(true);
    try {
      const rev = def.rev + 1;
      const content = buildBadgeDefinitionContent({
        badgeId: def.badgeId,
        rev,
        status: 'archived',
        name: def.name,
        description: def.description,
        artwork: def.artwork,
        salt: generateBase64UrlToken(12),
      });
      await haloMatrix.sendAnchoredBadgeEvent({
        roomId,
        eventType: BADGE_EVENT_TYPES.definition,
        content,
        anchorStateKey: BadgeAnchorKey.definition(def.badgeId, rev),
      });
      await onUpdated();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to archive badge');
    } finally {
      setBusy(false);
    }
  }

  async function handleAward() {
    if (!awardDef || selectedRecipients.length === 0) return;
    setError(null);
    setBusy(true);
    try {
      const awardId = generateBase64UrlToken(12);
      const content = buildBadgeAwardContent({
        awardId,
        badgeId: awardDef.badgeId,
        definitionEventId: awardDef.eventId,
        recipients: selectedRecipients,
        message: message.trim() || undefined,
        salt: generateBase64UrlToken(12),
      });
      await haloMatrix.sendAnchoredBadgeEvent({
        roomId,
        eventType: BADGE_EVENT_TYPES.award,
        content,
        anchorStateKey: BadgeAnchorKey.award(awardId),
      });
      // Send lightweight timeline notice so recipients see the honor in-chat
      await haloMatrix
        .sendCustomEvent(roomId, 'm.room.message', {
          msgtype: 'm.notice',
          body: `🏅 Awarded "${awardDef.name}" to ${selectedRecipients.map((u) => u.split(':')[0]).join(', ')}`,
          'm.mentions': { user_ids: selectedRecipients },
          [BADGE_EVENT_TYPES.notifyKey]: {
            award_id: awardId,
            badge_id: awardDef.badgeId,
            name: awardDef.name,
            recipients: selectedRecipients,
          },
        })
        .catch(() => {});
      setMessage('');
      setSelectedRecipients([]);
      setTab('grants');
      await onUpdated();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to award badge');
    } finally {
      setBusy(false);
    }
  }

  async function handleRespond(awardEventId: string, answer: 'accept' | 'decline') {
    setBusy(true);
    try {
      const content = buildBadgeResponseContent({
        awardEventId,
        answer,
        opId: generateBase64UrlToken(12),
      });
      await haloMatrix.sendCustomEvent(roomId, BADGE_EVENT_TYPES.response, content);
      await onUpdated();
    } finally {
      setBusy(false);
    }
  }

  async function handleRevoke(grant: BadgeGrant, reason: string) {
    setError(null);
    setBusy(true);
    try {
      const content = buildBadgeRevokeContent({
        awardEventId: grant.awardEventId,
        awardId: grant.awardId,
        recipient: grant.recipient,
        reason: reason.trim() || undefined,
        salt: generateBase64UrlToken(12),
      });
      await haloMatrix.sendAnchoredBadgeEvent({
        roomId,
        eventType: BADGE_EVENT_TYPES.revoke,
        content,
        anchorStateKey: BadgeAnchorKey.revoke(grant.awardId, grant.recipient),
      });
      await onUpdated();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to revoke badge');
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,620px)] max-h-[88vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Award className="h-5 w-5 text-[var(--halo-accent)]" /> Halo Badges (Honors &amp; Awards)
          </DialogTitle>
          <DialogDescription>
            Parametric medals backed by encrypted records and room-verified anchors.
          </DialogDescription>
        </DialogHeader>

        <div className="flex flex-wrap gap-1.5 mb-4">
          <Button size="small" variant={tab === 'grants' ? 'accent' : 'secondary'} onClick={() => setTab('grants')}>
            Honors ({visibleGrants.length})
          </Button>
          {isAdmin && (
            <>
              <Button size="small" variant={tab === 'manage' ? 'accent' : 'secondary'} onClick={() => setTab('manage')}>
                Catalog ({defs.length})
              </Button>
              <Button
                size="small"
                variant={tab === 'create' ? 'accent' : 'secondary'}
                onClick={() => {
                  setEditingDef(null);
                  setName('');
                  setDescription('');
                  setShape('medal');
                  setMaterial('gold');
                  setSymbol('star.fill');
                  setTab('create');
                }}
              >
                <Plus className="h-3.5 w-3.5" /> New
              </Button>
              <Button
                size="small"
                variant={tab === 'award' ? 'accent' : 'secondary'}
                disabled={activeDefs.length === 0}
                onClick={() => setTab('award')}
              >
                Award
              </Button>
            </>
          )}
        </div>

        <IdentityNotices needsVerification={needsVerification} changed={changedIdentities} />
        {problems.length > 0 && (
          <div role="note" className="mb-3 rounded-lg bg-[var(--halo-bg-secondary)] px-3 py-2 text-[11px] text-[var(--halo-text-secondary)] space-y-0.5">
            <div className="font-semibold">
              {problems.length} badge {problems.length === 1 ? 'record' : 'records'} couldn&apos;t be verified:
            </div>
            {Array.from(
              problems.reduce((m, p) => m.set(p.reason, (m.get(p.reason) ?? 0) + 1), new Map<string, number>()),
            ).map(([reason, count]) => (
              <div key={reason}>
                • {BADGE_PROBLEM_LABELS[reason] ?? reason}: {count}
              </div>
            ))}
          </div>
        )}
        {error && (
          <div role="alert" className="mb-3 rounded-lg border border-[var(--halo-danger)]/35 bg-[var(--halo-danger)]/10 px-3 py-2 text-xs text-[var(--halo-danger)]">
            {error}
          </div>
        )}

        {tab === 'grants' && (
          <div className="space-y-3">
            {visibleGrants.length === 0 ? (
              <p className="text-xs text-[var(--halo-text-secondary)] py-6 text-center">
                No honors awarded in this room yet.
              </p>
            ) : (
              visibleGrants.map((g) => (
                <div
                  key={`${g.awardEventId}-${g.recipient}`}
                  onClick={() => setDetailGrant(g)}
                  className="flex items-center gap-3 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3 cursor-pointer hover:border-[var(--halo-accent)] transition-colors"
                >
                  <ParametricMedalSvg
                    shape={g.definition.artwork.shape}
                    material={g.definition.artwork.material}
                    symbol={g.definition.artwork.symbol}
                    label={g.definition.name}
                  />
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center gap-2">
                      <span className="font-semibold text-sm truncate">{g.definition.name}</span>
                      <HaloPill
                        tone={
                          g.status === 'accepted'
                            ? 'success'
                            : g.status === 'pending'
                              ? 'warning'
                              : 'neutral'
                        }
                        className="capitalize"
                      >
                        {g.status}
                      </HaloPill>
                    </div>
                    <div className="text-xs text-[var(--halo-text-secondary)]">
                      Awarded to {g.recipient.split(':')[0]}
                    </div>
                    {g.message && <p className="text-xs mt-1 truncate">{g.message}</p>}
                  </div>
                  {g.status === 'pending' && g.recipient === myUserId && (
                    <div className="flex gap-1" onClick={(e) => e.stopPropagation()}>
                      <Button size="iconSm" variant="accent" disabled={busy || needsVerification} onClick={() => void handleRespond(g.awardEventId, 'accept')} title="Accept">
                        <Check className="h-3.5 w-3.5" />
                      </Button>
                      <Button size="iconSm" variant="secondary" disabled={busy || needsVerification} onClick={() => void handleRespond(g.awardEventId, 'decline')} title="Decline">
                        <X className="h-3.5 w-3.5" />
                      </Button>
                    </div>
                  )}
                </div>
              ))
            )}
          </div>
        )}

        {tab === 'manage' && (
          <div className="space-y-2">
            {defs.length === 0 ? (
              <p className="text-xs text-[var(--halo-text-secondary)] py-6 text-center">No badge definitions yet.</p>
            ) : (
              defs.map((d) => (
                <div
                  key={d.badgeId}
                  className="flex items-center gap-3 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3"
                >
                  <ParametricMedalSvg
                    shape={d.artwork.shape}
                    material={d.artwork.material}
                    symbol={d.artwork.symbol}
                    label={d.name}
                  />
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center gap-2">
                      <span className="font-semibold text-sm truncate">{d.name}</span>
                      <HaloPill tone={d.status === 'active' ? 'success' : 'neutral'} className="capitalize">
                        {d.status} · rev {d.rev}
                      </HaloPill>
                    </div>
                    {d.description && (
                      <p className="text-xs text-[var(--halo-text-secondary)] truncate">{d.description}</p>
                    )}
                  </div>
                  {d.status === 'active' && (
                    <div className="flex gap-1">
                      <Button
                        size="iconSm"
                        variant="ghost"
                        title="Edit badge"
                        disabled={busy || needsVerification}
                        onClick={() => {
                          setEditingDef(d);
                          setName(d.name);
                          setDescription(d.description);
                          setShape(d.artwork.shape);
                          setMaterial(d.artwork.material);
                          setSymbol(d.artwork.symbol);
                          setTab('create');
                        }}
                      >
                        <Edit3 className="h-3.5 w-3.5" />
                      </Button>
                      <Button
                        size="iconSm"
                        variant="ghost"
                        title="Archive badge"
                        disabled={busy || needsVerification}
                        onClick={() => void handleArchiveDefinition(d)}
                      >
                        <Archive className="h-3.5 w-3.5" />
                      </Button>
                    </div>
                  )}
                </div>
              ))
            )}
          </div>
        )}

        {tab === 'create' && (
          <div className="space-y-3">
            {!editingDef && (
              <div className="flex gap-1.5 overflow-x-auto pb-1">
                {BADGE_CATALOG_ENTRIES.map((entry) => (
                  <button
                    key={entry.id}
                    type="button"
                    onClick={() => {
                      setShape(entry.template.shape);
                      setMaterial(entry.template.material);
                      setSymbol(entry.template.symbol);
                      if (!name.trim()) setName(entry.suggestedName);
                    }}
                    className="flex flex-col items-center gap-1 rounded-lg border border-[var(--halo-border)] px-2 py-1.5 text-[10px] hover:border-[var(--halo-accent)] shrink-0 cursor-pointer"
                  >
                    <ParametricMedalSvg
                      shape={entry.template.shape}
                      material={entry.template.material}
                      symbol={entry.template.symbol}
                      label={entry.suggestedName}
                      size={28}
                    />
                    <span className="truncate max-w-[60px]">{entry.suggestedName}</span>
                  </button>
                ))}
              </div>
            )}
            <div className="flex items-center gap-4">
              <ParametricMedalSvg shape={shape} material={material} symbol={symbol} label={name || 'H'} size={64} />
              <div className="flex-1 space-y-2">
                <Input value={name} onChange={(e) => setName(e.target.value)} maxLength={48} placeholder="Badge name (1–48 chars)" />
                <Input value={description} onChange={(e) => setDescription(e.target.value)} maxLength={500} placeholder="Description…" />
              </div>
            </div>
            <div className="grid grid-cols-2 gap-2">
              <select
                value={shape}
                onChange={(e) => setShape(e.target.value as BadgeShape)}
                className="h-9 rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-2.5 text-xs"
              >
                {BADGE_SHAPES.map((s) => (
                  <option key={s} value={s}>{s}</option>
                ))}
              </select>
              <select
                value={material}
                onChange={(e) => setMaterial(e.target.value as BadgeMaterial)}
                className="h-9 rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-2.5 text-xs"
              >
                {BADGE_MATERIALS.map((m) => (
                  <option key={m} value={m}>{m.replace('_', ' ')}</option>
                ))}
              </select>
            </div>
            <div className="space-y-1">
              <div className="text-[11px] font-medium text-[var(--halo-text-secondary)]">Symbol</div>
              <div className="flex flex-wrap gap-1">
                {BADGE_SYMBOLS.map((sym) => (
                  <button
                    key={sym}
                    type="button"
                    onClick={() => setSymbol(sym)}
                    title={sym}
                    className={`h-8 w-8 rounded-lg border text-sm cursor-pointer ${
                      symbol === sym
                        ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/15'
                        : 'border-[var(--halo-border)] hover:bg-[var(--halo-bg-secondary)]'
                    }`}
                  >
                    {badgeSymbolGlyph(sym)}
                  </button>
                ))}
              </div>
            </div>
            <Button variant="accent" className="w-full" disabled={busy || needsVerification || !name.trim()} onClick={() => void handleSaveDefinition()}>
              {editingDef ? `Save Revision ${editingDef.rev + 1}` : 'Create Anchored Badge'}
            </Button>
          </div>
        )}

        {tab === 'award' && (
          <div className="space-y-3">
            <select
              value={awardDef?.badgeId ?? ''}
              onChange={(e) => {
                setSelectedBadgeId(e.target.value);
                setSelectedRecipients([]);
              }}
              className="h-10 w-full rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-3 text-sm"
            >
              {activeDefs.map((d) => (
                <option key={d.badgeId} value={d.badgeId}>{d.name}</option>
              ))}
            </select>
            <div className="space-y-1">
              <div className="text-[11px] font-medium text-[var(--halo-text-secondary)]">
                Select Recipients ({selectedRecipients.length})
              </div>
              <div className="max-h-40 overflow-y-auto rounded-lg border border-[var(--halo-border)] divide-y divide-[var(--halo-border)]">
                {roomMembers.map((memberId) => {
                  const held = awardDef ? alreadyHoldsBadge(awardDef.badgeId, memberId) : false;
                  const checked = selectedRecipients.includes(memberId);
                  return (
                    <label
                      key={memberId}
                      className={`flex items-center justify-between gap-2 px-3 py-1.5 text-xs ${
                        held ? 'opacity-50 cursor-not-allowed' : 'cursor-pointer hover:bg-[var(--halo-bg-secondary)]'
                      }`}
                    >
                      <span className="flex items-center gap-2 min-w-0">
                        <input
                          type="checkbox"
                          disabled={held}
                          checked={checked}
                          onChange={() => toggleRecipient(memberId)}
                        />
                        <span className="truncate font-mono">{memberId}</span>
                      </span>
                      {held ? (
                        <span className="text-[10px] text-[var(--halo-text-secondary)]">Already holds</span>
                      ) : memberId === myUserId ? (
                        <span className="text-[10px] text-[var(--halo-text-secondary)]">You</span>
                      ) : null}
                    </label>
                  );
                })}
              </div>
            </div>
            <Input value={message} onChange={(e) => setMessage(e.target.value)} maxLength={1000} placeholder="Recognition message (optional)" />
            <Button
              variant="accent"
              className="w-full"
              disabled={busy || needsVerification || !awardDef || selectedRecipients.length === 0}
              onClick={() => void handleAward()}
            >
              Award Honor ({selectedRecipients.length})
            </Button>
          </div>
        )}
      </DialogContent>

      <BadgeDetailModal
        open={detailGrant !== null}
        onOpenChange={(openNow) => {
          if (!openNow) setDetailGrant(null);
        }}
        grant={detailGrant}
        myUserId={myUserId}
        isAdmin={isAdmin}
        busy={busy || needsVerification}
        onRespond={(awardEventId, answer) => void handleRespond(awardEventId, answer)}
        onRevoke={(grant, reason) => void handleRevoke(grant, reason)}
      />
    </Dialog>
  );
}
