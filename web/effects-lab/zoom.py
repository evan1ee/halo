# Crop the same canvas region from every cell of a scale=1 lab sheet and tile it: rows = variants, cols = times.
# usage: python3 zoom.py in.png out.png x y w h ncols nrows [factor]
import sys
from PIL import Image
src, out, x, y, w, h, ncols, nrows = sys.argv[1], sys.argv[2], *map(int, sys.argv[3:9])
f = float(sys.argv[9]) if len(sys.argv) > 9 else 1.0
im = Image.open(src)
# lab layout at scale=1: row padding 4px, label 16px + gap 6px, left pad 6px, cells 390x844 + 6px gap, caption ~18px
cw, ch = 390, 844
tiles = []
for r in range(nrows):
    for c in range(ncols):
        ox = 6 + 16 + 6 + c * (cw + 6)
        oy = 4 + r * (ch + 18 + 8)
        tiles.append(im.crop((ox + x, oy + y, ox + x + w, oy + y + h)).resize((int(w * f), int(h * f))))
W, H = int(w * f), int(h * f)
sheet = Image.new('RGB', (ncols * (W + 4), nrows * (H + 4)), (128, 128, 128))
for i, t in enumerate(tiles):
    sheet.paste(t, ((i % ncols) * (W + 4), (i // ncols) * (H + 4)))
sheet.save(out)
