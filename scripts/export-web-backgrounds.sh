#!/usr/bin/env bash
# Exports the chat backgrounds' line art to the web app from the code that draws it in the Apple apps, so both show the
# same pictures. Needs Xcode and pdftocairo (poppler). The output is committed; run it again after changing the art.
# Usage: scripts/export-web-backgrounds.sh [folder for PNGs of every drawing as the Apple apps render it, to compare with]
set -euo pipefail
cd "$(dirname "$0")/.."
art=ios/Packages/HaloApple/Sources/HaloDesignSystem/Components
out=web/src/features/appearance/art
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# One file, so the exporter can reach the private drawing functions.
{
  cat "$art/RoomBackdropGraphicArt.swift" "$art/RoomBackdropPatterns.swift"
  cat <<'SWIFT'

public enum FeatureIconTone {
    public struct RGB: Equatable, Sendable {
        let r: Double, g: Double, b: Double
        static func hex(_ value: UInt32) -> RGB {
            RGB(r: Double((value >> 16) & 0xFF) / 255, g: Double((value >> 8) & 0xFF) / 255, b: Double(value & 0xFF) / 255)
        }
    }
}
enum RoomBackdropGraphic: String, CaseIterable { case everyday, cosmos, cafe, botanical, voyage, pets, seigaiha, peaks, lanterns, editorial }

extension RoomBackdropGraphicArt {
    static func pdf(_ url: URL, _ size: CGSize, _ draw: (CGContext) -> Void) {
        var box = CGRect(origin: .zero, size: size)
        let cg = CGContext(url as CFURL, mediaBox: &box, nil)!
        cg.beginPDFPage(nil)
        cg.translateBy(x: 0, y: size.height)
        cg.scaleBy(x: 1, y: -1)
        draw(cg)
        cg.endPDFPage()
        cg.closePDF()
    }

    static func exportTile(_ graphic: RoomBackdropGraphic, mask: Bool, to url: URL) {
        pdf(url, CGSize(width: tileSize, height: tileSize)) { cg in
            cg.setLineCap(.round); cg.setLineJoin(.round); cg.setLineWidth(2.15)
            cg.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            cg.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            drawTile(graphic, in: cg, isMask: mask)
        }
    }

    /// One repeat of a motif, taken a repeat in from the corner, where its neighbours reach into it.
    static func exportMotif(_ motif: RoomBackdropMotif, _ tile: CGSize, to url: URL) {
        let renderer = ImageRenderer(content: Canvas { context, _ in
            var moved = context
            moved.translateBy(x: -tile.width, y: -tile.height)
            RoomBackdropPatterns.draw(motif, in: &moved, size: CGSize(width: tile.width * 2, height: tile.height * 2), color: .black)
        }.frame(width: tile.width, height: tile.height))
        renderer.render { _, draw in
            var box = CGRect(origin: .zero, size: tile)
            let cg = CGContext(url as CFURL, mediaBox: &box, nil)!
            cg.beginPDFPage(nil); draw(cg); cg.endPDFPage(); cg.closePDF()
        }
    }

    static func referenceTile(_ graphic: RoomBackdropGraphic, mask: Bool, to url: URL) throws {
        let image = tileImage(for: graphic, color: .init(r: 0, g: 0, b: 0), scale: 2, tileScale: 1, isMask: mask)
        try image.pngData()!.write(to: url)
    }

    @MainActor static func referenceMotif(_ motif: RoomBackdropMotif, to url: URL) throws {
        let renderer = ImageRenderer(content: Canvas { context, size in
            RoomBackdropPatterns.draw(motif, in: &context, size: size, color: .black)
        }.frame(width: 900, height: 900))
        try renderer.uiImage!.pngData()!.write(to: url)
    }

    @MainActor static func exportScenic(_ graphic: RoomBackdropGraphic, dark: Bool, to url: URL) throws {
        let renderer = ImageRenderer(content: Canvas { context, size in
            drawScenic(graphic, in: &context, size: size, dark: dark, boost: 1)
        }.frame(width: 900, height: 600))
        try renderer.uiImage!.pngData()!.write(to: url)
    }
}

@main struct Export {
    @MainActor static func main() throws {
        let work = URL(fileURLWithPath: CommandLine.arguments[1])
        for graphic in RoomBackdropGraphic.allCases.prefix(7) {
            RoomBackdropGraphicArt.exportTile(graphic, mask: false, to: work.appendingPathComponent("\(graphic.rawValue).pdf"))
            RoomBackdropGraphicArt.exportTile(graphic, mask: true, to: work.appendingPathComponent("\(graphic.rawValue)-dark.pdf"))
        }
        let motifs: [(String, RoomBackdropMotif, CGFloat, CGFloat)] = [
            ("dawn", .sunbeams, 220, 220), ("lagoon", .tide, 240, 140), ("meadow", .botanical, 180, 180), ("lavender", .ripples, 220, 220),
            ("sand", .dunes, 260, 150), ("blossom", .petals, 180, 360), ("graphite", .linen, 64, 64), ("starlight", .constellation, 200, 400),
            ("paper", .paper, 96, 96), ("aurora", .aurora, 260, 200), ("doodle", .doodles, 192, 192), ("terracotta", .arches, 200, 160),
        ]
        for (scene, motif, width, height) in motifs {
            RoomBackdropGraphicArt.exportMotif(motif, CGSize(width: width, height: height), to: work.appendingPathComponent("scene-\(scene).pdf"))
        }
        if CommandLine.arguments.count > 2 {
            let references = URL(fileURLWithPath: CommandLine.arguments[2])
            for graphic in RoomBackdropGraphic.allCases.prefix(7) {
                try RoomBackdropGraphicArt.referenceTile(graphic, mask: false, to: references.appendingPathComponent("\(graphic.rawValue).png"))
                try RoomBackdropGraphicArt.referenceTile(graphic, mask: true, to: references.appendingPathComponent("\(graphic.rawValue)-dark.png"))
            }
            for (scene, motif, _, _) in motifs {
                try RoomBackdropGraphicArt.referenceMotif(motif, to: references.appendingPathComponent("scene-\(scene).png"))
            }
            for graphic in [RoomBackdropGraphic.peaks, .lanterns, .editorial] {
                for dark in [false, true] {
                    try RoomBackdropGraphicArt.exportScenic(graphic, dark: dark, to: references.appendingPathComponent("\(graphic.rawValue)-\(dark ? "dark" : "light").png"))
                }
            }
        }
    }
}
SWIFT
} > "$work/export.swift"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
xcrun swiftc -parse-as-library -swift-version 6 -suppress-warnings -target "$(uname -m)-apple-ios26.0-macabi" -sdk "$sdk" \
  -Fsystem "$sdk/System/iOSSupport/System/Library/Frameworks" "$work/export.swift" -o "$work/export"
"$work/export" "$work" "$@"

mkdir -p "$out"
for pdf in "$work"/*.pdf; do
  pdftocairo -svg "$pdf" "$out/$(basename "$pdf" .pdf).svg"
done
# Two decimals are finer than any screen. The waves are drawn by clearing each circle before its rings, which the converter
# turns into a solid circle: each one becomes a mask over everything drawn before it.
python3 -I - "$out" <<'PY'
import pathlib, re, sys
for path in pathlib.Path(sys.argv[1]).glob('*.svg'):
    text = re.sub(r'-?\d+\.\d{3,}', lambda m: f'{float(m[0]):.2f}'.rstrip('0').rstrip('.'), path.read_text())
    text = re.sub(r'\n\s*', '\n', text).rstrip() + '\n'
    if path.stem.startswith('seigaiha'):
        head, body = re.match(r'(.*?<svg[^>]*>\n)(.*)</svg>\n$', text, re.S).groups()
        masks, drawn = [], ''
        for line in body.splitlines():
            if 'fill-opacity="1"' in line and ' stroke=' not in line:
                hole = re.search(r' d="[^"]*"', line)[0]
                masks.append(f'<mask id="m{len(masks)}" maskUnits="userSpaceOnUse" x="0" y="0" width="240" height="240">'
                             f'<path fill="#fff" d="M0 0H240V240H0Z"/><path{hole}/></mask>')
                drawn = f'<g mask="url(#m{len(masks) - 1})">\n{drawn}</g>\n'
            else:
                drawn += line + '\n'
        text = head + '<defs>\n' + '\n'.join(masks) + '\n</defs>\n' + drawn + '</svg>\n'
    path.write_text(text)
PY
echo "Wrote $(ls "$out"/*.svg | wc -l | tr -d ' ') drawings to $out."
