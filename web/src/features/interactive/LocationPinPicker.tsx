import { useState, type MouseEvent } from 'react';
import { Map as MapIcon, MapPin, Minus, Plus, Search } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { latLonToOsmTile, offsetLatLonByPixels } from '@/domain/location';

interface LocationPinPickerProps {
  latitude: number;
  longitude: number;
  onChange: (lat: number, lon: number) => void;
  onAddressFound?: (label: string) => void;
}

const TILE_SIZE = 256;

export function LocationPinPicker({ latitude, longitude, onChange, onAddressFound }: LocationPinPickerProps) {
  // Opt-in only: do not send third-party requests to tile.openstreetmap.org until requested.
  const [mapVisible, setMapVisible] = useState(false);
  const [zoom, setZoom] = useState(14);
  const [lookingUp, setLookingUp] = useState(false);
  const [lookupError, setLookupError] = useState<string | null>(null);

  const safeLat = Number.isFinite(latitude) ? latitude : 37.7749;
  const safeLon = Number.isFinite(longitude) ? longitude : -122.4194;
  const { x, y, z } = latLonToOsmTile(safeLat, safeLon, zoom);
  const centerTileX = Math.floor(x);
  const centerTileY = Math.floor(y);
  const fracX = (x - centerTileX) * TILE_SIZE;
  const fracY = (y - centerTileY) * TILE_SIZE;
  const maxTile = 2 ** z;

  function handleMapClick(e: MouseEvent<HTMLDivElement>) {
    const rect = e.currentTarget.getBoundingClientRect();
    const dx = e.clientX - (rect.left + rect.width / 2);
    const dy = e.clientY - (rect.top + rect.height / 2);
    const next = offsetLatLonByPixels(safeLat, safeLon, z, dx, dy);
    onChange(Number(next.latitude.toFixed(6)), Number(next.longitude.toFixed(6)));
  }

  // Explicit user-initiated reverse geocoding only (never auto-called on modal open).
  async function handleReverseGeocode() {
    if (!onAddressFound) return;
    setLookingUp(true);
    setLookupError(null);
    try {
      const resp = await fetch(
        `https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=${encodeURIComponent(safeLat.toFixed(6))}&lon=${encodeURIComponent(safeLon.toFixed(6))}`,
        { headers: { Accept: 'application/json' } },
      );
      if (!resp.ok) throw new Error(`Lookup failed (${resp.status}).`);
      const json = (await resp.json()) as { display_name?: string; name?: string };
      const label = (json.name || json.display_name || '').trim();
      if (!label) {
        setLookupError('No address found for these coordinates.');
        return;
      }
      onAddressFound(label.slice(0, 120));
    } catch (err) {
      setLookupError(err instanceof Error ? err.message : 'Address lookup failed.');
    } finally {
      setLookingUp(false);
    }
  }

  const tiles: Array<{ tx: number; ty: number; left: number; top: number }> = [];
  if (mapVisible) {
    for (let dy = -1; dy <= 1; dy++) {
      for (let dx = -1; dx <= 1; dx++) {
        const ty = centerTileY + dy;
        if (ty < 0 || ty >= maxTile) continue;
        const tx = ((centerTileX + dx) % maxTile + maxTile) % maxTile;
        tiles.push({
          tx,
          ty,
          left: dx * TILE_SIZE - fracX,
          top: dy * TILE_SIZE - fracY,
        });
      }
    }
  }

  return (
    <div className="space-y-1.5">
      {!mapVisible ? (
        <Button size="small" variant="secondary" type="button" onClick={() => setMapVisible(true)}>
          <MapIcon className="h-3.5 w-3.5" /> Show interactive map preview (loads OpenStreetMap tiles)
        </Button>
      ) : (
        <div
          role="button"
          tabIndex={0}
          aria-label="Click map to move pin"
          onClick={handleMapClick}
          onKeyDown={() => {}}
          className="relative h-44 w-full overflow-hidden rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] cursor-crosshair select-none"
        >
          <div className="pointer-events-none absolute left-1/2 top-1/2 h-0 w-0">
            {tiles.map((t) => (
              <img
                key={`${z}-${t.tx}-${t.ty}`}
                src={`https://tile.openstreetmap.org/${z}/${t.tx}/${t.ty}.png`}
                alt=""
                draggable={false}
                className="absolute max-w-none"
                style={{ width: TILE_SIZE, height: TILE_SIZE, left: t.left, top: t.top }}
              />
            ))}
          </div>

          <div className="pointer-events-none absolute left-1/2 top-1/2 -translate-x-1/2 -translate-y-full text-[var(--halo-danger)] drop-shadow">
            <MapPin className="h-7 w-7 fill-[var(--halo-danger)]/20" />
          </div>

          <div
            className="absolute right-2 top-2 flex flex-col gap-1"
            onClick={(e) => e.stopPropagation()}
          >
            <Button size="iconSm" variant="secondary" type="button" onClick={() => setZoom((cur) => Math.min(18, cur + 1))} aria-label="Zoom in">
              <Plus className="h-3.5 w-3.5" />
            </Button>
            <Button size="iconSm" variant="secondary" type="button" onClick={() => setZoom((cur) => Math.max(3, cur - 1))} aria-label="Zoom out">
              <Minus className="h-3.5 w-3.5" />
            </Button>
          </div>

          <div className="pointer-events-none absolute bottom-1 right-1.5 rounded bg-black/55 px-1.5 py-0.5 text-[9px] text-white/90">
            © OpenStreetMap · Click to move pin
          </div>
        </div>
      )}

      {onAddressFound && (
        <div className="flex items-center justify-between gap-2">
          <Button size="small" variant="secondary" type="button" disabled={lookingUp} onClick={() => void handleReverseGeocode()}>
            <Search className="h-3 w-3" /> {lookingUp ? 'Looking up…' : 'Look up address'}
          </Button>
          {lookupError && <span className="text-[10px] text-[var(--halo-danger)] truncate">{lookupError}</span>}
        </div>
      )}
    </div>
  );
}
