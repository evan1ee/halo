import { useId, useState } from 'react';
import { Award, Check, Plus, X } from 'lucide-react';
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
  type BadgeMaterial,
  type BadgeShape,
} from '@/domain/badge/protocol';
import { filterVisibleGrants, type RoomBadgeState } from '@/domain/badge/reducer';
import { generateBase64UrlToken } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';
import { IdentityNotices } from '@/features/identity/IdentityNotices';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';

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
  label,
  size = 44,
}: {
  shape: BadgeShape;
  material: BadgeMaterial;
  label: string;
  size?: number;
}) {
  const [c1, c2] = MATERIAL_GRADIENTS[material] ?? MATERIAL_GRADIENTS.gold;
  const uid = useId();
  const gradId = `medal-${uid.replace(/[^a-z0-9_-]/gi, '')}`;
  const glyph = label.trim().slice(0, 2).toUpperCase() || '★';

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
        fontSize="18"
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

  const [tab, setTab] = useState<'grants' | 'create' | 'award'>('grants');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const [name, setName] = useState('');
  const [description, setDescription] = useState('');
  const [shape, setShape] = useState<BadgeShape>('medal');
  const [material, setMaterial] = useState<BadgeMaterial>('gold');

  const [selectedBadgeId, setSelectedBadgeId] = useState('');
  const [recipientDraft, setRecipientDraft] = useState<{ roomId: string; value: string } | null>(null);
  const recipient =
    recipientDraft?.roomId === roomId
      ? recipientDraft.value
      : (roomMembers.find((m) => m !== myUserId) ?? '');
  const setRecipient = (value: string) => setRecipientDraft({ roomId, value });
  const [message, setMessage] = useState('');

  const defs = badges ? Array.from(badges.definitions.values()) : [];
  const isAdmin =
    haloMatrix.getClient()?.getRoom(roomId)?.currentState.maySendStateEvent(BADGE_EVENT_TYPES.anchor, myUserId) ?? false;
  const visibleGrants = badges ? filterVisibleGrants(badges.grants, myUserId, isAdmin) : [];

  const { needsVerification, changedIdentities } = useMatrixStore((state) => state.activeTrust);
  const doubtful = badges?.problems.filter(({ reason }) => reason === 'unproven').length ?? 0;

  async function handleCreateDefinition() {
    if (!name.trim()) return;
    setError(null);
    setBusy(true);
    try {
      const badgeId = generateBase64UrlToken(12);
      const content = buildBadgeDefinitionContent({
        badgeId,
        rev: 1,
        status: 'active',
        name: name.trim(),
        description: description.trim(),
        artwork: { shape, material, symbol: 'star.fill' },
        salt: generateBase64UrlToken(12),
      });
      await haloMatrix.sendAnchoredBadgeEvent({
        roomId,
        eventType: BADGE_EVENT_TYPES.definition,
        content,
        anchorStateKey: BadgeAnchorKey.definition(badgeId, 1),
      });
      setName('');
      setDescription('');
      setTab('grants');
      await onUpdated();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to create badge (admin power level required)');
    } finally {
      setBusy(false);
    }
  }

  async function handleAward() {
    const def = defs.find((d) => d.badgeId === (selectedBadgeId || defs[0]?.badgeId));
    if (!def || !recipient.trim().startsWith('@')) return;
    setError(null);
    setBusy(true);
    try {
      const awardId = generateBase64UrlToken(12);
      const content = buildBadgeAwardContent({
        awardId,
        badgeId: def.badgeId,
        definitionEventId: def.eventId,
        recipients: [recipient.trim()],
        message: message.trim() || undefined,
        salt: generateBase64UrlToken(12),
      });
      await haloMatrix.sendAnchoredBadgeEvent({
        roomId,
        eventType: BADGE_EVENT_TYPES.award,
        content,
        anchorStateKey: BadgeAnchorKey.award(awardId),
      });
      setMessage('');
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

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,600px)]">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Award className="h-5 w-5 text-[var(--halo-accent)]" /> Halo Badges (Honors &amp; Awards)
          </DialogTitle>
          <DialogDescription>
            Parametric medals backed by encrypted records and room-verified anchors.
          </DialogDescription>
        </DialogHeader>

        <div className="flex gap-1.5 mb-4">
          <Button size="small" variant={tab === 'grants' ? 'accent' : 'secondary'} onClick={() => setTab('grants')}>
            Honors ({visibleGrants.length})
          </Button>
          <Button size="small" variant={tab === 'create' ? 'accent' : 'secondary'} onClick={() => setTab('create')}>
            <Plus className="h-3.5 w-3.5" /> New Badge
          </Button>
          <Button
            size="small"
            variant={tab === 'award' ? 'accent' : 'secondary'}
            disabled={defs.length === 0}
            onClick={() => setTab('award')}
          >
            Award
          </Button>
        </div>

        <IdentityNotices needsVerification={needsVerification} changed={changedIdentities} />
        {doubtful > 0 && (
          <p role="note" className="mb-3 text-xs text-[var(--halo-text-secondary)]">
            {doubtful} badge {doubtful === 1 ? 'record' : 'records'} can't be verified, so {doubtful === 1 ? "it isn't" : "they aren't"} counted.
          </p>
        )}
        {error && (
          <div className="mb-3 rounded-lg border border-[var(--halo-danger)]/35 bg-[var(--halo-danger)]/10 px-3 py-2 text-xs text-[var(--halo-danger)]">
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
                  className="flex items-center gap-3 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3"
                >
                  <ParametricMedalSvg
                    shape={g.definition.artwork.shape}
                    material={g.definition.artwork.material}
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
                    {g.message && <p className="text-xs mt-1">{g.message}</p>}
                  </div>
                  {g.status === 'pending' && g.recipient === myUserId && (
                    <div className="flex gap-1">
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

        {tab === 'create' && (
          <div className="space-y-3">
            <div className="flex items-center gap-4">
              <ParametricMedalSvg shape={shape} material={material} label={name || 'H'} size={64} />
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
            <Button variant="accent" className="w-full" disabled={busy || needsVerification || !name.trim()} onClick={() => void handleCreateDefinition()}>
              Create Anchored Badge
            </Button>
          </div>
        )}

        {tab === 'award' && (
          <div className="space-y-3">
            <select
              value={selectedBadgeId || defs[0]?.badgeId || ''}
              onChange={(e) => setSelectedBadgeId(e.target.value)}
              className="h-10 w-full rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-3 text-sm"
            >
              {defs.map((d) => (
                <option key={d.badgeId} value={d.badgeId}>{d.name}</option>
              ))}
            </select>
            <Input value={recipient} onChange={(e) => setRecipient(e.target.value)} placeholder="@recipient:server" />
            <Input value={message} onChange={(e) => setMessage(e.target.value)} maxLength={1000} placeholder="Recognition message (optional)" />
            <Button variant="accent" className="w-full" disabled={busy || needsVerification} onClick={() => void handleAward()}>
              Award Honor
            </Button>
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
