import { useState } from 'react';
import { Award, FileText, MessageSquare, Sparkles } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { haloMatrix } from '@/matrix/client';
import { HaloStorage } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';

const ACKNOWLEDGEMENTS: Array<{ name: string; license: string; purpose: string }> = [
  { name: 'matrix-js-sdk', license: 'Apache-2.0', purpose: 'Matrix client-server API & sync engine' },
  { name: '@matrix-org/matrix-sdk-crypto-wasm', license: 'Apache-2.0', purpose: 'Rust Olm/Megolm end-to-end encryption' },
  { name: 'React & React Router', license: 'MIT', purpose: 'Web UI runtime and client-side routing' },
  { name: 'Tailwind CSS', license: 'MIT', purpose: 'Design token styling & utility system' },
  { name: 'Zustand', license: 'MIT', purpose: 'Lightweight client state management' },
  { name: '@tanstack/react-virtual', license: 'MIT', purpose: 'Virtualized timeline and room list scrolling' },
  { name: 'idb', license: 'ISC', purpose: 'Typed IndexedDB wrapper for derived local caches' },
  { name: 'lucide-react', license: 'ISC', purpose: 'UI iconography' },
];

export function SettingsUtilitiesSection() {
  const { session, syncState, cryptoReady } = useAuthStore();
  const roomCount = useMatrixStore((s) => s.rooms.length);
  const [whatsNewOpen, setWhatsNewOpen] = useState(false);
  const [ackOpen, setAckOpen] = useState(false);
  const [status, setStatus] = useState<string | null>(null);

  async function handleExportDiagnostics() {
    setStatus(null);
    const userId = session?.userId ?? '';
    const searchCount = userId ? await HaloStorage.countSearchEntries(userId).catch(() => null) : null;
    const est = navigator.storage?.estimate ? await navigator.storage.estimate().catch(() => null) : null;
    const secInfo = await haloMatrix.getDeviceSecurityInfo().catch(() => null);

    // Privacy-redacted snapshot: zero message content, zero access tokens, zero recovery keys.
    const report = {
      generatedAt: new Date().toISOString(),
      client: 'halo-web',
      syncState,
      cryptoReady,
      crossSigningReady: secInfo?.crossSigningReady ?? null,
      keyBackupActive: secInfo?.keyBackupActive ?? null,
      identityState: secInfo?.identity ?? null,
      deviceCount: secInfo?.devices.length ?? null,
      roomCount,
      searchIndexCount: searchCount,
      storageUsageBytes: est?.usage ?? null,
      storageQuotaBytes: est?.quota ?? null,
      userAgent: typeof navigator !== 'undefined' ? navigator.userAgent : 'unknown',
    };

    const blob = new Blob([JSON.stringify(report, null, 2)], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `halo-web-diagnostics-${Date.now()}.json`;
    a.click();
    URL.revokeObjectURL(url);
    setStatus('Redacted diagnostics exported.');
  }

  return (
    <section className="space-y-2 pt-2 border-t border-[var(--halo-border)] text-xs">
      <h4 className="font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
        About &amp; Diagnostics
      </h4>
      <div className="flex flex-wrap gap-2">
        <Button size="small" variant="secondary" onClick={() => setWhatsNewOpen(true)}>
          <Sparkles className="h-3.5 w-3.5" /> What&apos;s New &amp; Feedback
        </Button>
        <Button size="small" variant="secondary" onClick={() => setAckOpen(true)}>
          <Award className="h-3.5 w-3.5" /> Acknowledgements
        </Button>
        <Button size="small" variant="secondary" onClick={() => void handleExportDiagnostics()}>
          <FileText className="h-3.5 w-3.5" /> Export Diagnostics
        </Button>
      </div>
      {status && <p role="status" className="text-[var(--halo-success)]">{status}</p>}

      <Dialog open={whatsNewOpen} onOpenChange={setWhatsNewOpen}>
        <DialogContent className="w-[min(94vw,460px)]">
          <DialogHeader>
            <DialogTitle className="flex items-center gap-2">
              <MessageSquare className="h-4 w-4 text-[var(--halo-accent)]" /> What&apos;s New &amp; Feedback
            </DialogTitle>
            <DialogDescription>Recent Halo Web parity updates and how to share feedback.</DialogDescription>
          </DialogHeader>
          <div className="space-y-3 text-xs">
            <ul className="list-disc pl-4 space-y-1 text-[var(--halo-text-secondary)]">
              <li>Spaces hierarchy, Explore Public Rooms, Quick Switcher (⌘K), Services Hub &amp; Today Agenda.</li>
              <li>Full interactive widget parity: Lists, Expense Ledger (ISO-4217), Polls, Wheel, Dice, Effects, Cards, Coin, Badges, LifeShare.</li>
              <li>Room Admin suite (incl. v12 creator PL &amp; encrypted room export), MSC2545 Stickers, inline custom emoji &amp; Klipy GIFs.</li>
              <li>Registration UIAA &amp; OIDC create, multi-account switcher, E2EE identity reset, push rule defaults, mood status &amp; custom photo backgrounds.</li>
            </ul>
            <p className="text-[var(--halo-text-secondary)]">
              To report a bug, attach the redacted file from <strong>Export Diagnostics</strong> (no messages, tokens, or keys are included).
            </p>
          </div>
        </DialogContent>
      </Dialog>

      <Dialog open={ackOpen} onOpenChange={setAckOpen}>
        <DialogContent className="w-[min(94vw,480px)] max-h-[80vh] overflow-y-auto">
          <DialogHeader>
            <DialogTitle>Acknowledgements &amp; Licenses</DialogTitle>
            <DialogDescription>Open-source packages powering Halo Web.</DialogDescription>
          </DialogHeader>
          <div className="divide-y divide-[var(--halo-border)] text-xs">
            {ACKNOWLEDGEMENTS.map((item) => (
              <div key={item.name} className="py-2 flex items-center justify-between gap-2">
                <div className="min-w-0">
                  <div className="font-semibold truncate">{item.name}</div>
                  <div className="text-[11px] text-[var(--halo-text-secondary)]">{item.purpose}</div>
                </div>
                <span className="shrink-0 rounded-full bg-[var(--halo-secondary-bg)] px-2 py-0.5 text-[10px] font-medium">
                  {item.license}
                </span>
              </div>
            ))}
          </div>
        </DialogContent>
      </Dialog>
    </section>
  );
}
