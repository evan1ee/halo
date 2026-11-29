#if canImport(SwiftUI) && canImport(UIKit)
import CoreGraphics
import Foundation
import HaloDesignSystem
import SwiftUI
import Testing
import UIKit

/// Visual environments verified by Halo's zero-dependency visual regression suite (ROADMAP M21-4, TEST_STRATEGY §7b).
enum VisualMode: String, CaseIterable, Codable, Sendable {
    case light
    case dark
    case contrast
    case ax5
    case rtl
    case ipad

    var width: CGFloat {
        switch self {
        case .ipad: 820
        case .light, .dark, .contrast, .ax5, .rtl: 390
        }
    }

    var colorScheme: ColorScheme {
        self == .dark ? .dark : .light
    }

    var colorSchemeContrast: ColorSchemeContrast {
        self == .contrast ? .increased : .standard
    }

    var reduceTransparency: Bool {
        self == .contrast
    }

    var legibilityWeight: LegibilityWeight {
        self == .contrast ? .bold : .regular
    }

    var dynamicTypeSize: DynamicTypeSize {
        self == .ax5 ? .accessibility5 : .large
    }

    var layoutDirection: LayoutDirection {
        self == .rtl ? .rightToLeft : .leftToRight
    }
}

/// Compact, deterministic, text-serializable visual signature of a rendered SwiftUI view.
///
/// Captures pixel dimensions, overall RGB/luminance statistics, edge energy (catches missing strokes, text, or icons),
/// and a 16×16 downsampled luminance + chroma grid so regressions in layout, color, contrast, AX5 growth, RTL mirroring,
/// or iPad responsiveness fail cleanly without committing binary PNGs or adding external dependencies (AGENTS §11, §16).
struct VisualFingerprint: Codable, Equatable, Sendable {
    static let defaultGridSize = 16

    let widthPx: Int
    let heightPx: Int
    let meanR: Int
    let meanG: Int
    let meanB: Int
    let meanLuma: Int
    let edgeEnergy: Int
    let gridSize: Int
    let gridLuma: [Int]
    let gridChroma: [Int]

    static func compute(from image: CGImage, gridSize: Int = defaultGridSize) throws -> VisualFingerprint {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else {
            throw VisualHarnessError.emptyImage
        }

        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw VisualHarnessError.bitmapContextFailed
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        var sumR: Int64 = 0
        var sumG: Int64 = 0
        var sumB: Int64 = 0
        var sumLuma: Int64 = 0
        var sumEdge: Int64 = 0
        var edgeSamples: Int64 = 0

        let cellCount = gridSize * gridSize
        var cellLuma = [Int64](repeating: 0, count: cellCount)
        var cellChroma = [Int64](repeating: 0, count: cellCount)
        var cellPixels = [Int64](repeating: 0, count: cellCount)

        for y in 0..<height {
            let gy = min(gridSize - 1, (y * gridSize) / height)
            let rowOffset = y * bytesPerRow
            for x in 0..<width {
                let idx = rowOffset + x * 4
                let r = Int(pixels[idx])
                let g = Int(pixels[idx + 1])
                let b = Int(pixels[idx + 2])
                let luma = (299 * r + 587 * g + 114 * b) / 1000
                let chroma = max(r, max(g, b)) - min(r, min(g, b))

                sumR += Int64(r)
                sumG += Int64(g)
                sumB += Int64(b)
                sumLuma += Int64(luma)

                let gx = min(gridSize - 1, (x * gridSize) / width)
                let cellIdx = gy * gridSize + gx
                cellLuma[cellIdx] += Int64(luma)
                cellChroma[cellIdx] += Int64(chroma)
                cellPixels[cellIdx] += 1

                if x + 1 < width {
                    let nextIdx = idx + 4
                    let nr = Int(pixels[nextIdx])
                    let ng = Int(pixels[nextIdx + 1])
                    let nb = Int(pixels[nextIdx + 2])
                    let nextLuma = (299 * nr + 587 * ng + 114 * nb) / 1000
                    sumEdge += Int64(abs(luma - nextLuma))
                    edgeSamples += 1
                }
                if y + 1 < height {
                    let downIdx = idx + bytesPerRow
                    let dr = Int(pixels[downIdx])
                    let dg = Int(pixels[downIdx + 1])
                    let db = Int(pixels[downIdx + 2])
                    let downLuma = (299 * dr + 587 * dg + 114 * db) / 1000
                    sumEdge += Int64(abs(luma - downLuma))
                    edgeSamples += 1
                }
            }
        }

        let total = Int64(width * height)
        let gridLuma = (0..<cellCount).map { i in
            cellPixels[i] > 0 ? Int(cellLuma[i] / cellPixels[i]) : 0
        }
        let gridChroma = (0..<cellCount).map { i in
            cellPixels[i] > 0 ? Int(cellChroma[i] / cellPixels[i]) : 0
        }
        let edgeEnergy = edgeSamples > 0 ? Int((sumEdge * 100) / edgeSamples) : 0

        return VisualFingerprint(
            widthPx: width,
            heightPx: height,
            meanR: Int(sumR / total),
            meanG: Int(sumG / total),
            meanB: Int(sumB / total),
            meanLuma: Int(sumLuma / total),
            edgeEnergy: edgeEnergy,
            gridSize: gridSize,
            gridLuma: gridLuma,
            gridChroma: gridChroma
        )
    }

    static func lumaGridMAE(_ a: VisualFingerprint, _ b: VisualFingerprint) -> Double {
        guard a.gridLuma.count == b.gridLuma.count, !a.gridLuma.isEmpty else { return 255 }
        let total = zip(a.gridLuma, b.gridLuma).reduce(0) { $0 + abs($1.0 - $1.1) }
        return Double(total) / Double(a.gridLuma.count)
    }

    static func chromaGridMAE(_ a: VisualFingerprint, _ b: VisualFingerprint) -> Double {
        guard a.gridChroma.count == b.gridChroma.count, !a.gridChroma.isEmpty else { return 255 }
        let total = zip(a.gridChroma, b.gridChroma).reduce(0) { $0 + abs($1.0 - $1.1) }
        return Double(total) / Double(a.gridChroma.count)
    }

    static func maxCellDelta(_ a: VisualFingerprint, _ b: VisualFingerprint) -> Int {
        guard a.gridLuma.count == b.gridLuma.count, a.gridChroma.count == b.gridChroma.count else { return 255 }
        let lumaMax = zip(a.gridLuma, b.gridLuma).map { abs($0 - $1) }.max() ?? 0
        let chromaMax = zip(a.gridChroma, b.gridChroma).map { abs($0 - $1) }.max() ?? 0
        return max(lumaMax, chromaMax)
    }
}

/// Text form used in `visual-baselines.json`: four strings per fingerprint, grids as two hex digits per cell.
extension VisualFingerprint {
    private enum CodingKeys: String, CodingKey { case size, stats, luma, chroma }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func corrupt(_ key: CodingKeys) -> DecodingError {
            .dataCorruptedError(forKey: key, in: container, debugDescription: "Malformed \(key.rawValue) in visual baseline")
        }
        let size = try container.decode(String.self, forKey: .size).split(separator: "x").compactMap { Int($0) }
        guard size.count == 2 else { throw corrupt(.size) }
        let stats = try container.decode(String.self, forKey: .stats).split(separator: ",").compactMap { Int($0) }
        guard stats.count == 5 else { throw corrupt(.stats) }
        guard let luma = Self.cells(try container.decode(String.self, forKey: .luma)) else { throw corrupt(.luma) }
        guard let chroma = Self.cells(try container.decode(String.self, forKey: .chroma)), chroma.count == luma.count else {
            throw corrupt(.chroma)
        }
        let side = Int(Double(luma.count).squareRoot())
        guard side > 0, side * side == luma.count else { throw corrupt(.luma) }
        self.init(
            widthPx: size[0], heightPx: size[1],
            meanR: stats[0], meanG: stats[1], meanB: stats[2], meanLuma: stats[3], edgeEnergy: stats[4],
            gridSize: side, gridLuma: luma, gridChroma: chroma
        )
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode("\(widthPx)x\(heightPx)", forKey: .size)
        try container.encode("\(meanR),\(meanG),\(meanB),\(meanLuma),\(edgeEnergy)", forKey: .stats)
        try container.encode(Self.hex(gridLuma), forKey: .luma)
        try container.encode(Self.hex(gridChroma), forKey: .chroma)
    }

    private static func hex(_ cells: [Int]) -> String {
        cells.map { String(format: "%02x", $0) }.joined()
    }

    private static func cells(_ text: String) -> [Int]? {
        let digits = Array(text)
        guard !digits.isEmpty, digits.count.isMultiple(of: 2) else { return nil }
        var cells: [Int] = []
        for start in stride(from: 0, to: digits.count, by: 2) {
            guard let value = Int(String(digits[start...start + 1]), radix: 16) else { return nil }
            cells.append(value)
        }
        return cells
    }
}

struct VisualComparisonResult: Equatable, Sendable {
    let matches: Bool
    let widthDelta: Int
    let heightDelta: Int
    let lumaGridMAE: Double
    let chromaGridMAE: Double
    let maxCellDelta: Int
    let meanRGBDelta: Int
    let summary: String
}

struct VisualComparisonTolerance: Sendable {
    let maxWidthDeltaPx: Int
    let maxHeightDeltaPx: Int
    let maxLumaMAE: Double
    let maxChromaMAE: Double
    let maxCellDelta: Int
    let maxMeanRGBDelta: Int

    static let strict = VisualComparisonTolerance(
        maxWidthDeltaPx: 2,
        maxHeightDeltaPx: 8,
        maxLumaMAE: 5.0,
        maxChromaMAE: 5.0,
        maxCellDelta: 32,
        maxMeanRGBDelta: 4
    )
}

enum VisualHarnessError: Error, LocalizedError {
    case emptyImage
    case bitmapContextFailed
    case missingBaselineFile
    case missingBaselineEntry(scenario: String, mode: VisualMode)

    var errorDescription: String? {
        switch self {
        case .emptyImage:
            "Rendered image has zero width or height."
        case .bitmapContextFailed:
            "Could not create sRGB bitmap context for visual fingerprint."
        case .missingBaselineFile:
            "Missing Baselines/visual-baselines.json in HaloVisualRegressionTests bundle."
        case .missingBaselineEntry(let scenario, let mode):
            "Missing visual baseline entry for '\(scenario)' [\(mode.rawValue)]. Run with TEST_RUNNER_HALO_WRITE_VISUAL_BASELINES=<path> to record."
        }
    }
}

struct VisualBaselineStore: Codable, Equatable, Sendable {
    var version: Int = 1
    /// The runtime the baselines were recorded on: system fonts and symbols change between iOS releases.
    var environment: String
    var scenarios: [String: [String: VisualFingerprint]] = [:]

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    static func loadBundled() throws -> VisualBaselineStore {
        guard let url = Bundle.module.url(forResource: "visual-baselines", withExtension: "json") else {
            throw VisualHarnessError.missingBaselineFile
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(VisualBaselineStore.self, from: data)
    }

    func fingerprint(scenario: String, mode: VisualMode) -> VisualFingerprint? {
        scenarios[scenario]?[mode.rawValue]
    }
}

struct VisualInvariants: Sendable {
    enum Mirroring: Sendable {
        /// Leading-aligned content: mirroring moves enough ink to show in the 16×16 grid.
        case layout
        /// Centred screens: only small parts swap sides, so the check is on the pixels themselves.
        case pixels
    }

    let mirroring: Mirroring

    static let standard = VisualInvariants(mirroring: .layout)
    static let centred = VisualInvariants(mirroring: .pixels)
}

@MainActor
enum VisualRegressionHarness {
    static var currentEnvironment: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "iOS \(version.majorVersion).\(version.minorVersion)"
    }

    static func render<V: View>(_ view: V, mode: VisualMode, scale: CGFloat = 2) throws -> CGImage {
        let styled = view
            .frame(width: mode.width)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.colorScheme, mode.colorScheme)
            .environment(\.haloColorSchemeContrastOverride, mode.colorSchemeContrast)
            .environment(\.haloReduceTransparencyOverride, mode.reduceTransparency)
            .environment(\.haloGlassFallback, true)
            .environment(\.legibilityWeight, mode.legibilityWeight)
            .environment(\.dynamicTypeSize, mode.dynamicTypeSize)
            .environment(\.layoutDirection, mode.layoutDirection)
            .environment(\.locale, Locale(identifier: "en_US"))
        let renderer = ImageRenderer(content: styled)
        renderer.scale = scale
        return try #require(renderer.cgImage)
    }

    static func compare(
        actual: VisualFingerprint,
        expected: VisualFingerprint,
        tolerance: VisualComparisonTolerance = .strict
    ) -> VisualComparisonResult {
        let widthDelta = actual.widthPx - expected.widthPx
        let heightDelta = actual.heightPx - expected.heightPx
        let lumaMAE = VisualFingerprint.lumaGridMAE(actual, expected)
        let chromaMAE = VisualFingerprint.chromaGridMAE(actual, expected)
        let maxCell = VisualFingerprint.maxCellDelta(actual, expected)
        let rgbDelta = max(
            abs(actual.meanR - expected.meanR),
            max(abs(actual.meanG - expected.meanG), abs(actual.meanB - expected.meanB))
        )
        let matches = abs(widthDelta) <= tolerance.maxWidthDeltaPx
            && abs(heightDelta) <= tolerance.maxHeightDeltaPx
            && lumaMAE <= tolerance.maxLumaMAE
            && chromaMAE <= tolerance.maxChromaMAE
            && maxCell <= tolerance.maxCellDelta
            && rgbDelta <= tolerance.maxMeanRGBDelta

        let summary = String(
            format: "size=(%d×%d vs %d×%d, Δ=%+d,%+d) lumaMAE=%.2f chromaMAE=%.2f maxCell=%d meanRGBΔ=%d",
            actual.widthPx, actual.heightPx, expected.widthPx, expected.heightPx,
            widthDelta, heightDelta, lumaMAE, chromaMAE, maxCell, rgbDelta
        )
        return VisualComparisonResult(
            matches: matches,
            widthDelta: widthDelta,
            heightDelta: heightDelta,
            lumaGridMAE: lumaMAE,
            chromaGridMAE: chromaMAE,
            maxCellDelta: maxCell,
            meanRGBDelta: rgbDelta,
            summary: summary
        )
    }

    static func pngData(_ image: CGImage) throws -> Data {
        try #require(UIImage(cgImage: image).pngData())
    }

    static func savePNGIfRequested(_ image: CGImage, scenario: String, mode: VisualMode) throws {
        guard let dir = ProcessInfo.processInfo.environment["HALO_SNAPSHOT_DIR"], !dir.isEmpty else { return }
        let base = URL(fileURLWithPath: dir)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let fileURL = base.appendingPathComponent("\(scenario)-\(mode.rawValue).png")
        try pngData(image).write(to: fileURL)
    }

    /// Renders `view` across all 6 modes (`light`, `dark`, `contrast`, `ax5`, `rtl`, `ipad`), checks structural invariants,
    /// compares every mode against `Baselines/visual-baselines.json`, and returns the captured fingerprints.
    @discardableResult
    static func verifyAllModes<V: View>(
        scenario: String,
        invariants: VisualInvariants = .standard,
        baselines: VisualBaselineStore? = nil,
        @ViewBuilder content: () -> V
    ) throws -> [VisualMode: VisualFingerprint] {
        var images: [VisualMode: CGImage] = [:]
        var fingerprints: [VisualMode: VisualFingerprint] = [:]

        for mode in VisualMode.allCases {
            let image = try render(content(), mode: mode)
            try savePNGIfRequested(image, scenario: scenario, mode: mode)
            let fp = try VisualFingerprint.compute(from: image)
            #expect(fp.widthPx == Int(mode.width * 2), "\(scenario) [\(mode.rawValue)] width mismatch")
            #expect(fp.heightPx > 20, "\(scenario) [\(mode.rawValue)] rendered empty height")
            #expect(fp.edgeEnergy > 0, "\(scenario) [\(mode.rawValue)] rendered blank frame")
            images[mode] = image
            fingerprints[mode] = fp
        }

        let light = try #require(fingerprints[.light])
        let dark = try #require(fingerprints[.dark])
        _ = try #require(fingerprints[.contrast])
        let ax5 = try #require(fingerprints[.ax5])
        let rtl = try #require(fingerprints[.rtl])
        let ipad = try #require(fingerprints[.ipad])

        #expect(
            dark.meanLuma + 40 < light.meanLuma,
            "\(scenario): dark mode should be substantially darker than light (\(dark.meanLuma) vs \(light.meanLuma))"
        )
        let lightPNG = try pngData(try #require(images[.light]))
        #expect(
            try pngData(try #require(images[.contrast])) != lightPNG,
            "\(scenario): Increase Contrast + Reduce Transparency + Bold Text produced identical pixels to standard light"
        )
        #expect(
            ax5.heightPx > light.heightPx,
            "\(scenario): AX5 must expand vertically beyond standard height (\(ax5.heightPx) vs \(light.heightPx))"
        )
        switch invariants.mirroring {
        case .layout:
            let rtlMAE = VisualFingerprint.lumaGridMAE(light, rtl)
            #expect(rtlMAE > 2.0, "\(scenario): RTL layout should visibly mirror content (lumaGridMAE=\(rtlMAE))")
        case .pixels:
            #expect(try pngData(try #require(images[.rtl])) != lightPNG, "\(scenario): RTL render did not mirror anything")
        }
        #expect(
            ipad.heightPx <= light.heightPx + 8,
            "\(scenario): iPad wide layout should not grow taller than narrow iPhone layout (\(ipad.heightPx) vs \(light.heightPx))"
        )

        let isUpdating = ProcessInfo.processInfo.environment["HALO_WRITE_VISUAL_BASELINES"] != nil
        if !isUpdating {
            let store = try baselines ?? VisualBaselineStore.loadBundled()
            for mode in VisualMode.allCases {
                let actual = try #require(fingerprints[mode])
                guard let expected = store.fingerprint(scenario: scenario, mode: mode) else {
                    throw VisualHarnessError.missingBaselineEntry(scenario: scenario, mode: mode)
                }
                let diff = compare(actual: actual, expected: expected)
                #expect(
                    diff.matches,
                    "Visual regression in '\(scenario)' [\(mode.rawValue)] against \(store.environment) baselines (running \(currentEnvironment)): \(diff.summary)"
                )
            }
        }

        return fingerprints
    }
}
#endif
