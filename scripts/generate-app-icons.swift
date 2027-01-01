#!/usr/bin/env swift
// Draws Halo's alternate app icons and every icon's Settings preview into the app's asset catalogue.
// Usage: swift scripts/generate-app-icons.swift (from the repository root). The output is committed.
// It also draws the primary AppIcon set's light and dark images; only the tinted one is the original artwork.
// The web app's icons come from the same default icon.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let assets = URL(fileURLWithPath: "ios/App/Resources/Assets.xcassets", isDirectory: true)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let canvas: CGFloat = 1024
let center = CGPoint(x: 512, y: 512)
/// The primary icon's disc, so every icon sits on the same grid.
let radius: CGFloat = 358.5

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        colorSpace: space,
        components: [CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, alpha]
    )!
}

struct Ramp {
    let top: UInt32
    let bottom: UInt32
    init(_ top: UInt32, _ bottom: UInt32) { (self.top, self.bottom) = (top, bottom) }
    init(_ solid: UInt32) { (top, bottom) = (solid, solid) }
}

enum Mark { case disc, ripple }

struct Look {
    let background: Ramp
    let mark: Ramp
    let shape: Mark
}

struct Design {
    let name: String
    let light: Look
    let dark: Look
}

let mint = Ramp(0x5CC497, 0x52B299)
let designs = [
    Design(name: "Sunrise",
           light: Look(background: Ramp(0xFFF6EA, 0xFFEBD8), mark: Ramp(0xFFB443, 0xF0625F), shape: .disc),
           dark: Look(background: Ramp(0x21130F), mark: Ramp(0xFFB443, 0xF0625F), shape: .disc)),
    Design(name: "Tide",
           light: Look(background: Ramp(0xF2F8FF, 0xE3F0FF), mark: Ramp(0x46B8E8, 0x2F6FDB), shape: .disc),
           dark: Look(background: Ramp(0x0B1524), mark: Ramp(0x46B8E8, 0x2F6FDB), shape: .disc)),
    Design(name: "Dusk",
           light: Look(background: Ramp(0xFAF6FF, 0xF6EAF7), mark: Ramp(0x8E6BE0, 0xD0609E), shape: .disc),
           dark: Look(background: Ramp(0x2A1B4A, 0x46213F), mark: Ramp(0xB99BFF, 0xE487BC), shape: .disc)),
    Design(name: "Ripple",
           light: Look(background: Ramp(0xFFFFFF), mark: mint, shape: .ripple),
           dark: Look(background: Ramp(0x0F1C1A), mark: mint, shape: .ripple)),
]

/// Tinted icons are grayscale on black; iOS applies the person's tint.
func tinted(_ shape: Mark) -> Look {
    Look(background: Ramp(0x000000), mark: Ramp(0xFFFFFF, 0xC8C8C8), shape: shape)
}

func context(_ size: Int) -> CGContext {
    // No alpha channel: App Store icons must be opaque.
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.interpolationQuality = .high
    return context
}

func fill(_ context: CGContext, _ ramp: Ramp, from top: CGFloat, to bottom: CGFloat) {
    let gradient = CGGradient(colorsSpace: space, colors: [color(ramp.top), color(ramp.bottom)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: bottom),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

func circle(_ radius: CGFloat) -> CGRect {
    CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
}

func render(_ look: Look) -> CGImage {
    let context = context(Int(canvas))
    // CoreGraphics counts y from the bottom, so a ramp's "top" is the larger y.
    fill(context, look.background, from: canvas, to: 0)

    var extent = radius
    if look.shape == .ripple {
        // Three fading rings of the mark's colour around a solid centre.
        for (ring, alpha) in [(400, 0.18), (310, 0.35), (220, 0.6)] as [(CGFloat, CGFloat)] {
            context.setFillColor(color(look.mark.top, alpha))
            context.fillEllipse(in: circle(ring))
        }
        extent = 135
    }

    context.saveGState()
    context.addEllipse(in: circle(extent))
    context.clip()
    fill(context, look.mark, from: center.y + extent, to: center.y - extent)
    context.restoreGState()
    return context.makeImage()!
}

func resized(_ image: CGImage, to size: Int) -> CGImage {
    let context = context(size)
    context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    return context.makeImage()!
}

func write(_ image: CGImage, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

func folder(_ name: String) throws -> URL {
    let url = assets.appendingPathComponent(name, isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

func writeContents(_ images: [[String: Any]], in folder: URL) throws {
    let json: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
    var data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
    data.append(0x0A)
    try data.write(to: folder.appendingPathComponent("Contents.json"))
}

func appearance(_ value: String) -> [[String: String]] { [["appearance": "luminosity", "value": value]] }

func iconImage(_ filename: String, _ luminosity: String? = nil) -> [String: Any] {
    var image: [String: Any] = ["filename": filename, "idiom": "universal", "platform": "ios", "size": "1024x1024"]
    if let luminosity { image["appearances"] = appearance(luminosity) }
    return image
}

/// Settings draws the icon itself: an app can't load an icon set's artwork reliably.
func writePreview(_ name: String, light: CGImage, dark: CGImage) throws {
    let set = try folder("AppIconPreview-\(name).imageset")
    try write(resized(light, to: 360), to: set.appendingPathComponent("light.png"))
    try write(resized(dark, to: 360), to: set.appendingPathComponent("dark.png"))
    try writeContents([
        ["filename": "light.png", "idiom": "universal"],
        ["filename": "dark.png", "idiom": "universal", "appearances": appearance("dark")],
    ], in: set)
}

for design in designs {
    let set = try folder("AppIcon-\(design.name).appiconset")
    let light = render(design.light), dark = render(design.dark)
    try write(light, to: set.appendingPathComponent("light.png"))
    try write(dark, to: set.appendingPathComponent("dark.png"))
    try write(render(tinted(design.light.shape)), to: set.appendingPathComponent("tinted.png"))
    try writeContents([iconImage("light.png"), iconImage("dark.png", "dark"), iconImage("tinted.png", "tinted")], in: set)
    try writePreview(design.name, light: light, dark: dark)
}

func load(_ path: String) throws -> CGImage {
    let url = assets.appendingPathComponent(path)
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw CocoaError(.fileReadCorruptFile) }
    return image
}

let original = assets.appendingPathComponent("AppIcon.appiconset")

// The default icon: a two-hue disc like the alternates. Its tinted image is the original artwork.
let halo = Ramp(0x8BE06A, 0x129C9A)
let haloLight = render(Look(background: Ramp(0xF4FCF8, 0xE6F6EF), mark: halo, shape: .disc))
try write(haloLight, to: original.appendingPathComponent("AppIcon-Light.png"))
try write(render(Look(background: Ramp(0x0F1C1A), mark: halo, shape: .disc)),
          to: original.appendingPathComponent("AppIcon-Dark.png"))

// The default icon's preview is the primary artwork itself, byte for byte: redrawing it could shift its colours.
let preview = try folder("AppIconPreview-Halo.imageset")
for (source, name) in [("AppIcon-Light.png", "light.png"), ("AppIcon-Dark.png", "dark.png")] {
    try Data(contentsOf: original.appendingPathComponent(source)).write(to: preview.appendingPathComponent(name))
}
try writeContents([
    ["filename": "light.png", "idiom": "universal"],
    ["filename": "dark.png", "idiom": "universal", "appearances": appearance("dark")],
], in: preview)

// A browser tab has no room for the background, so its mark is the disc alone. Phones cut the others to their own shape.
let web = URL(fileURLWithPath: "web/public", isDirectory: true)
func hex(_ value: UInt32) -> String { String(format: "#%06X", value) }
try """
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
  <defs>
    <linearGradient id="halo-disc" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="\(hex(halo.top))" />
      <stop offset="1" stop-color="\(hex(halo.bottom))" />
    </linearGradient>
  </defs>
  <circle cx="32" cy="32" r="30" fill="url(#halo-disc)" />
</svg>

""".write(to: web.appendingPathComponent("halo-mark.svg"), atomically: true, encoding: .utf8)
for (name, size) in [("apple-touch-icon", 180), ("icon-192", 192), ("icon-512", 512)] {
    try write(resized(haloLight, to: size), to: web.appendingPathComponent("\(name).png"))
}

print("Wrote \(designs.count) alternate icons and \(designs.count + 1) previews, and the web icons.")
