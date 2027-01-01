#!/usr/bin/env swift
// Writes Halo's app icons as Icon Composer files, and the pictures of them that the iOS and web apps show.
// Usage: swift scripts/generate-app-icons.swift (from the repository root, with Xcode installed). The output is committed.
// The layers are flat on purpose: the system adds the highlights, shadows and clear and tinted looks.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let resources = URL(fileURLWithPath: "ios/App/Resources", isDirectory: true)
let assets = resources.appendingPathComponent("Assets.xcassets", isDirectory: true)
let web = URL(fileURLWithPath: "web/public", isDirectory: true)
/// Every disc has this radius on the 1024-point canvas, so the icons sit on the same grid.
let radius = 358.5

struct Ramp {
    let top: UInt32
    let bottom: UInt32
    init(_ top: UInt32, _ bottom: UInt32) { (self.top, self.bottom) = (top, bottom) }
    init(_ solid: UInt32) { (top, bottom) = (solid, solid) }
}

/// A circle of the mark's colours. Listed front to back.
struct Layer {
    let name: String
    let radius: Double
    var opacity = 1.0
}

struct Design {
    let name: String
    let light: Ramp
    let dark: Ramp
    let mark: Ramp
    var layers = [Layer(name: "disc", radius: radius)]
    /// The default icon's file has no suffix.
    var file: String { name == "Halo" ? "AppIcon" : "AppIcon-\(name)" }
}

let halo = Design(name: "Halo", light: Ramp(0xF4FCF8, 0xE6F6EF), dark: Ramp(0x0F1C1A), mark: Ramp(0x8BE06A, 0x129C9A))
let designs = [
    halo,
    Design(name: "Sunrise", light: Ramp(0xFFF6EA, 0xFFEBD8), dark: Ramp(0x21130F), mark: Ramp(0xFFB443, 0xF0625F)),
    Design(name: "Tide", light: Ramp(0xF2F8FF, 0xE3F0FF), dark: Ramp(0x0B1524), mark: Ramp(0x46B8E8, 0x2F6FDB)),
    Design(name: "Dusk", light: Ramp(0xFAF6FF, 0xF6EAF7), dark: Ramp(0x2A1B4A, 0x46213F), mark: Ramp(0x8E6BE0, 0xD0609E)),
    Design(name: "Ripple", light: Ramp(0xFFFFFF), dark: Ramp(0x0F1C1A), mark: Ramp(0x5CC497, 0x52B299), layers: [
        Layer(name: "centre", radius: 135),
        Layer(name: "ring-1", radius: 220, opacity: 0.6),
        Layer(name: "ring-2", radius: 310, opacity: 0.35),
        Layer(name: "ring-3", radius: 400, opacity: 0.18),
    ]),
]
/// The mark in clear and tinted icons, where only its brightness counts.
let mono = Ramp(0xFFFFFF, 0xC8C8C8)

func folder(_ url: URL) throws -> URL {
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

func writeJSON(_ json: [String: Any], to url: URL) throws {
    var data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
    data.append(0x0A)
    try data.write(to: url)
}

// MARK: Icon Composer files

func hex(_ value: UInt32) -> String { String(format: "#%06X", value) }

func circleSVG(_ ramp: Ramp, center: Double, radius: Double, canvas: Int) -> String {
    """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 \(canvas) \(canvas)">
      <defs>
        <linearGradient id="halo-disc" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stop-color="\(hex(ramp.top))" />
          <stop offset="1" stop-color="\(hex(ramp.bottom))" />
        </linearGradient>
      </defs>
      <circle cx="\(String(format: "%g", center))" cy="\(String(format: "%g", center))" r="\(String(format: "%g", radius))" fill="url(#halo-disc)" />
    </svg>

    """
}

func gradient(_ ramp: Ramp) -> [String: Any] {
    func component(_ value: UInt32, _ shift: UInt32) -> String { String(format: "%.5f", Double((value >> shift) & 0xFF) / 255) }
    func color(_ value: UInt32) -> String { "srgb:\(component(value, 16)),\(component(value, 8)),\(component(value, 0)),1.00000" }
    return ["linear-gradient": [color(ramp.top), color(ramp.bottom)]]
}

func writeIcon(_ design: Design) throws -> URL {
    let icon = try folder(resources.appendingPathComponent("\(design.file).icon", isDirectory: true))
    let images = try folder(icon.appendingPathComponent("Assets", isDirectory: true))
    for layer in design.layers {
        try circleSVG(design.mark, center: 512, radius: layer.radius, canvas: 1024)
            .write(to: images.appendingPathComponent("\(layer.name).svg"), atomically: true, encoding: .utf8)
    }
    try writeJSON([
        "fill-specializations": [["value": gradient(design.light)], ["appearance": "dark", "value": gradient(design.dark)]],
        "groups": [[
            "layers": design.layers.map { layer in
                [
                    "image-name": "\(layer.name).svg", "name": layer.name, "opacity": layer.opacity,
                    "fill-specializations": [["appearance": "tinted", "value": gradient(mono)]],
                ] as [String: Any]
            },
            "shadow": ["kind": "layer-color", "opacity": 0.5],
            "specular": true,
            // Translucent glass washes the mark's colours out.
            "translucency": ["enabled": false, "value": 0.5],
        ] as [String: Any]],
        "supported-platforms": ["squares": "shared"],
    ], to: icon.appendingPathComponent("icon.json"))
    return icon
}

// MARK: Pictures of the icons

func run(_ tool: String, _ arguments: [String]) throws -> String {
    let process = Process(), output = Pipe()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = arguments
    process.standardOutput = output
    try process.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw CocoaError(.executableLoad) }
    return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
}

let iconTool = try run("/usr/bin/xcode-select", ["-p"]) + "/../Applications/Icon Composer.app/Contents/Executables/ictool"

/// The icon as the Home Screen draws it, already cut to shape.
func export(_ icon: URL, _ rendition: String, size: Int, to url: URL) throws {
    try? FileManager.default.removeItem(at: url)
    _ = try run(iconTool, [
        icon.path, "--export-image", "--output-file", url.path, "--platform", "iOS", "--rendition", rendition,
        "--width", "\(size)", "--height", "\(size)", "--scale", "1",
    ])
    // The tool can report success without writing a picture.
    guard FileManager.default.fileExists(atPath: url.path) else { throw CocoaError(.fileWriteUnknown) }
}

for design in designs {
    let icon = try writeIcon(design)
    // An app can't load its own icon's artwork reliably, so the catalogue holds pictures of it.
    let preview = try folder(assets.appendingPathComponent("AppIconPreview-\(design.name).imageset", isDirectory: true))
    try export(icon, "Default", size: 384, to: preview.appendingPathComponent("light.png"))
    try export(icon, "Dark", size: 384, to: preview.appendingPathComponent("dark.png"))
    try writeJSON([
        "images": [
            ["filename": "light.png", "idiom": "universal"],
            ["filename": "dark.png", "idiom": "universal", "appearances": [["appearance": "luminosity", "value": "dark"]]],
        ] as [[String: Any]],
        "info": ["author": "xcode", "version": 1],
    ], to: preview.appendingPathComponent("Contents.json"))
    if design.name == halo.name {
        for theme in ["light", "dark"] {
            let url = web.appendingPathComponent("app-icon-\(theme).png")
            try? FileManager.default.removeItem(at: url)
            try FileManager.default.copyItem(at: preview.appendingPathComponent("\(theme).png"), to: url)
        }
    }
}

// MARK: Web icons

// A browser tab has no room for the background, so its mark is the disc alone.
try circleSVG(halo.mark, center: 32, radius: 30, canvas: 64)
    .write(to: web.appendingPathComponent("halo-mark.svg"), atomically: true, encoding: .utf8)

/// A flat, opaque square: phones cut an installed web app's icon to their own shape.
func flatIcon(_ design: Design, size: Int) -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    func color(_ hex: UInt32) -> CGColor {
        CGColor(colorSpace: space, components: [16, 8, 0].map { CGFloat((hex >> $0) & 0xFF) / 255 } + [1])!
    }
    // CoreGraphics counts y from the bottom, so a ramp's "top" is the larger y.
    func fill(_ ramp: Ramp, from top: CGFloat, to bottom: CGFloat) {
        let gradient = CGGradient(colorsSpace: space, colors: [color(ramp.top), color(ramp.bottom)] as CFArray, locations: [0, 1])!
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: bottom), options: [])
    }
    fill(design.light, from: 1024, to: 0)
    context.addEllipse(in: CGRect(x: 512 - radius, y: 512 - radius, width: radius * 2, height: radius * 2))
    context.clip()
    fill(design.mark, from: 512 + radius, to: 512 - radius)
    return context.makeImage()!
}

for (name, size) in [("apple-touch-icon", 180), ("icon-192", 192), ("icon-512", 512)] {
    let url = web.appendingPathComponent("\(name).png")
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(destination, flatIcon(halo, size: size), nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

print("Wrote \(designs.count) icons with their pictures, and the web icons.")
