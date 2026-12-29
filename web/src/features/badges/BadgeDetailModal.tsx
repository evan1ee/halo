import { Check, X } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { HaloPill } from '@/components/ui/badge';
import type { BadgeGrant } from '@/domain/badge/reducer';
import { badgeSymbolGlyph } from '@/domain/badge/catalog';
import { ParametricMedalSvg } from './BadgesDrawer';

interface BadgeDetailModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  grant: BadgeGrant | null;
  myUserId: string;
  isAdmin: boolean;
  busy?: boolean;
  onRespond?: (awardEventId: string, answer: 'accept' | 'decline') => void;
  onRevoke?: (grant: BadgeGrant, reason: string) => void;
}

export function BadgeDetailModal({
  open,
  onOpenChange,
  grant,
  myUserId,
  isAdmin,
  busy = false,
  onRespond,
  onRevoke,
}: BadgeDetailModalProps) {
  if (!grant) return null;
  const isRecipient = grant.recipient === myUserId;
  const isSelfAward = grant.issuer === grant.recipient;
  const glyph = badgeSymbolGlyph(grant.definition.artwork.symbol, grant.definition.name);

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,460px)]">
        <DialogHeader>
          <div className="flex flex-col items-center text-center gap-2 pt-2">
            <ParametricMedalSvg
              shape={grant.definition.artwork.shape}
              material={grant.definition.artwork.material}
              symbol={grant.definition.artwork.symbol}
              label={grant.definition.name}
              size={84}
            />
            <DialogTitle>{grant.definition.name}</DialogTitle>
            <DialogDescription>
              {grant.definition.description || `${grant.definition.artwork.material.replace('_', ' ')} ${grant.definition.artwork.shape} (${glyph})`}
            </DialogDescription>
          </div>
        </DialogHeader>

        <div className="space-y-3 text-xs">
          <div className="flex items-center justify-between">
            <span className="text-[var(--halo-text-secondary)]">Status</span>
            <HaloPill
              tone={
                grant.status === 'accepted'
                  ? 'success'
                  : grant.status === 'pending'
                    ? 'warning'
                    : grant.status === 'revoked' || grant.status === 'declined'
                      ? 'danger'
                      : 'neutral'
              }
              className="capitalize"
            >
              {grant.status}
            </HaloPill>
          </div>
          <div className="flex items-center justify-between gap-2">
            <span className="text-[var(--halo-text-secondary)]">Recipient</span>
            <span className="font-mono truncate">{grant.recipient}</span>
          </div>
          <div className="flex items-center justify-between gap-2">
            <span className="text-[var(--halo-text-secondary)]">Awarded by</span>
            <span className="font-mono truncate">
              {grant.issuer}
              {isSelfAward ? ' (self-award)' : ''}
            </span>
          </div>
          <div className="flex items-center justify-between">
            <span className="text-[var(--halo-text-secondary)]">Date</span>
            <span>{new Date(grant.issuedAt).toLocaleDateString()}</span>
          </div>
          {grant.definition.status === 'archived' && (
            <p className="rounded bg-[var(--halo-bg-secondary)] px-3 py-1.5 text-[var(--halo-text-secondary)]">
              This badge definition has been archived.
            </p>
          )}
          {grant.message && (
            <div className="rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3 text-sm">
              “{grant.message}”
            </div>
          )}
          {grant.status === 'revoked' && grant.revokeReason && (
            <div className="rounded-lg border border-[var(--halo-danger)]/35 bg-[var(--halo-danger)]/10 p-3 text-[var(--halo-danger)]">
              Revoked: {grant.revokeReason}
            </div>
          )}

          <div className="flex flex-wrap justify-end gap-2 pt-2 border-t border-[var(--halo-border)]">
            {grant.status === 'pending' && isRecipient && onRespond && (
              <>
                <Button
                  size="compact"
                  variant="secondary"
                  disabled={busy}
                  onClick={() => {
                    if (window.confirm('Decline this badge? This choice is permanent.')) {
                      onRespond(grant.awardEventId, 'decline');
                      onOpenChange(false);
                    }
                  }}
                >
                  <X className="h-3.5 w-3.5" /> Decline
                </Button>
                <Button
                  size="compact"
                  variant="accent"
                  disabled={busy}
                  onClick={() => {
                    onRespond(grant.awardEventId, 'accept');
                    onOpenChange(false);
                  }}
                >
                  <Check className="h-3.5 w-3.5" /> Accept Honor
                </Button>
              </>
            )}
            {isAdmin && (grant.status === 'pending' || grant.status === 'accepted') && onRevoke && (
              <Button
                size="compact"
                variant="danger"
                disabled={busy}
                onClick={() => {
                  const reason = window.prompt('Optional reason for revoking this badge:') ?? '';
                  if (window.confirm(`Revoke "${grant.definition.name}" from ${grant.recipient}?`)) {
                    onRevoke(grant, reason);
                    onOpenChange(false);
                  }
                }}
              >
                Revoke
              </Button>
            )}
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
