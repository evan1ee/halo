import { useLayoutEffect, useRef, type CSSProperties } from 'react';
import type { BackgroundStyleSpec, Mesh, Tile } from '@/domain/appearance';
import { artUrl, MESH_PIXELS, meshPixels, tileSize } from './backdropArt';
import { drawScenic } from './scenicArt';

const FILL = 'absolute inset-0 h-full w-full';

/** The chat's picture, behind the whole window: the panels float over it. */
export function ChatBackdrop({ spec, tileScale = 1 }: { spec: BackgroundStyleSpec; tileScale?: number }) {
  if (spec.kind === 'plain') return null;
  return (
    <div aria-hidden="true" className="pointer-events-none absolute inset-0 overflow-hidden">
      {spec.kind === 'photo' ? (
        <>
          <img
            src={spec.dataUrl}
            alt=""
            decoding="sync"
            className="h-full w-full object-cover"
            // Blurring fades the edges, so they are pushed out of sight.
            style={spec.blurPx > 0 ? { filter: `blur(${spec.blurPx}px)`, transform: 'scale(1.08)' } : undefined}
          />
          <div
            className="absolute inset-0 bg-[var(--halo-bg-primary)] opacity-[var(--veil)] contrast-more:opacity-[max(var(--veil),0.5)]"
            style={{ '--veil': spec.veil } as CSSProperties}
          />
        </>
      ) : (
        <>
          {'picture' in spec ? (
            <ScenicPicture name={spec.picture} dark={spec.dark} boost={spec.boost} />
          ) : (
            <>
              <Paint paint={spec.canvas} />
              {spec.tile && <TiledArt tile={spec.tile} scale={tileScale} />}
            </>
          )}
          {spec.kind === 'graphic' && <div className="absolute inset-0 hidden bg-[var(--halo-bg-primary)] opacity-[0.18] contrast-more:block" />}
        </>
      )}
    </div>
  );
}

function Paint({ paint, style }: { paint: string | Mesh; style?: CSSProperties }) {
  return typeof paint === 'string' ? <div className={FILL} style={{ ...style, backgroundColor: paint }} /> : <MeshCanvas mesh={paint} style={style} />;
}

function TiledArt({ tile, scale }: { tile: Tile; scale: number }) {
  const url = artUrl(tile.art);
  if (!url) return null;
  const [width, height] = tileSize(tile.art);
  const mask = { maskImage: `url("${url}")`, maskSize: `${width * scale}px ${height * scale}px` };
  return <Paint paint={tile.ink} style={{ ...mask, opacity: tile.opacity }} />;
}

// Both canvases are drawn before the browser paints: a blank one would flash.
function MeshCanvas({ mesh, style }: { mesh: Mesh; style?: CSSProperties }) {
  const ref = useRef<HTMLCanvasElement>(null);
  // The colours come from the catalogue, so they stay the same object between renders; the mesh around them doesn't.
  const { colors, center: [x, y] } = mesh;
  useLayoutEffect(() => {
    ref.current?.getContext('2d')?.putImageData(new ImageData(meshPixels({ colors, center: [x, y] }), MESH_PIXELS, MESH_PIXELS), 0, 0);
  }, [colors, x, y]);
  return <canvas ref={ref} width={MESH_PIXELS} height={MESH_PIXELS} className={FILL} style={style} />;
}

function ScenicPicture({ name, dark, boost }: { name: string; dark: boolean; boost: number }) {
  const ref = useRef<HTMLCanvasElement>(null);
  useLayoutEffect(() => {
    const canvas = ref.current;
    if (!canvas) return;
    const draw = () => {
      const { clientWidth: width, clientHeight: height } = canvas;
      const context = canvas.getContext('2d');
      if (!context || width === 0 || height === 0) return;
      const scale = Math.min(window.devicePixelRatio || 1, 2);
      canvas.width = Math.round(width * scale);
      canvas.height = Math.round(height * scale);
      context.scale(scale, scale);
      drawScenic(name, context, width, height, dark, boost);
    };
    const observer = new ResizeObserver(draw);
    observer.observe(canvas);
    return () => observer.disconnect();
  }, [name, dark, boost]);
  return <canvas ref={ref} className={FILL} />;
}
