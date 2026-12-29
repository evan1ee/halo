import { useState } from 'react';
import { Search } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { haloMatrix } from '@/matrix/client';

interface KlipyPanelModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  roomId: string;
}

interface KlipyResult {
  slug: string;
  title: string;
  url: string;
}

const KLIPY_API_KEY = (import.meta.env.VITE_KLIPY_API_KEY as string | undefined)?.trim() || '';

export function KlipyPanelModal({ open, onOpenChange, roomId }: KlipyPanelModalProps) {
  const [kind, setKind] = useState<'gifs' | 'stickers'>('gifs');
  const [query, setQuery] = useState('');
  const [results, setResults] = useState<KlipyResult[]>([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function runSearch() {
    if (!KLIPY_API_KEY) return;
    setBusy(true);
    setError(null);
    try {
      const endpoint = query.trim()
        ? `https://api.klipy.com/api/v1/${encodeURIComponent(KLIPY_API_KEY)}/${kind}/search?q=${encodeURIComponent(query.trim())}&per_page=24`
        : `https://api.klipy.com/api/v1/${encodeURIComponent(KLIPY_API_KEY)}/${kind}/trending?per_page=24`;
      const resp = await fetch(endpoint);
      if (!resp.ok) throw new Error(`Klipy returned ${resp.status}.`);
      const json = (await resp.json()) as { data?: { data?: Array<Record<string, unknown>> } };
      const items = json.data?.data ?? [];
      const mapped: KlipyResult[] = [];
      for (const item of items) {
        const file = item.file as Record<string, Record<string, { url?: string }>> | undefined;
        const url = file?.sm?.gif?.url ?? file?.hd?.gif?.url ?? file?.sm?.webp?.url ?? '';
        if (url && /^https:\/\/static[a-z0-9-]*\.klipy\.com\//i.test(url)) {
          mapped.push({
            slug: typeof item.slug === 'string' ? item.slug : url,
            title: typeof item.title === 'string' ? item.title : 'Klipy',
            url,
          });
        }
      }
      setResults(mapped);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Klipy search failed.');
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,540px)] max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle>Klipy GIFs &amp; Stickers</DialogTitle>
          <DialogDescription>
            Sends direct Klipy media URLs that render inline on Halo iOS and Halo Web.
          </DialogDescription>
        </DialogHeader>

        {!KLIPY_API_KEY ? (
          <p className="py-6 text-center text-xs text-[var(--halo-text-secondary)]">
            Set <code>VITE_KLIPY_API_KEY</code> in your Web build environment to enable Klipy search. Incoming Klipy GIFs already render inline.
          </p>
        ) : (
          <div className="space-y-3 text-xs">
            <div className="flex gap-1.5">
              <Button size="small" variant={kind === 'gifs' ? 'accent' : 'secondary'} onClick={() => setKind('gifs')}>GIFs</Button>
              <Button size="small" variant={kind === 'stickers' ? 'accent' : 'secondary'} onClick={() => setKind('stickers')}>Stickers</Button>
            </div>
            <div className="flex gap-2">
              <Input
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                onKeyDown={(e) => e.key === 'Enter' && void runSearch()}
                placeholder={`Search ${kind} (blank for trending)…`}
                className="flex-1 text-xs"
              />
              <Button variant="accent" size="compact" disabled={busy} onClick={() => void runSearch()}>
                <Search className="h-3.5 w-3.5" />
              </Button>
            </div>
            {error && <p role="alert" className="text-[var(--halo-danger)]">{error}</p>}
            <div className="grid grid-cols-3 gap-2">
              {results.map((r) => (
                <button
                  key={r.slug}
                  type="button"
                  onClick={() => {
                    void haloMatrix.sendTextMessage(roomId, r.url).then(() => onOpenChange(false));
                  }}
                  className="overflow-hidden rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] hover:border-[var(--halo-accent)] cursor-pointer"
                >
                  <img src={r.url} alt={r.title} loading="lazy" className="h-24 w-full object-cover" />
                </button>
              ))}
            </div>
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
