import Foundation
import HaloDomain
import SwiftUI
import Testing
@testable import HaloBadgeRendering
#if canImport(UIKit)
import UIKit
#endif

@MainActor
@Suite("HaloBadge medal")
struct HaloBadgeMedalTests {
    @Test func everyTemplateRendersAtEverySize() {
        for entry in HaloBadgeCatalog.entries {
            for size: CGFloat in [24, 40, 64, 160] {
                let renderer = ImageRenderer(content: HaloBadgeMedal(template: entry.template, size: size).padding(8))
                renderer.scale = 2
                #expect(renderer.cgImage != nil, "\(entry.id) at \(size)")
            }
        }
    }

    #if canImport(UIKit)
    @Test func everyOfferedSymbolExists() {
        for symbol in HaloBadgeCatalog.symbols + HaloBadgeCatalog.entries.map(\.template.symbol) {
            #expect(UIImage(systemName: symbol) != nil, "\(symbol)")
            #expect(HaloBadgeWire.isIdentifier("x") == false)  // keeps HaloDomain linked for the symbol-name rule below
        }
    }
    #endif

    @Test func catalogNamesAreUniqueAndTemplatesValid() {
        let entries = HaloBadgeCatalog.entries
        #expect(Set(entries.map(\.id)).count == entries.count)
        #expect(Set(entries.map(\.suggestedName)).count == entries.count)
        for entry in entries {
            let definition = HaloBadgeDefinition(badgeID: "badge_check", revision: 1, status: .active, name: entry.suggestedName, description: "",
                                                 artwork: .template(entry.template))
            #expect((try? HaloBadgeWire.definition(definition, salt: "salt_check")) != nil, "\(entry.id)")
        }
    }

    @Test func shapesHaveTheirOwnSilhouette() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        let bounds = HaloBadgeShape.allCases.map { HaloBadgeOutline($0).path(in: rect).boundingRect }
        #expect(bounds.allSatisfy { $0.width > 80 && $0.height > 80 })
        #expect(HaloBadgeOutline(.medal).inset(by: 10).path(in: rect).boundingRect.width == 80)
    }

    /// Writes a review sheet of every template in light and dark, a size ladder and the muted treatment, when
    /// `HALO_BADGE_GALLERY_DIR` is set (`TEST_RUNNER_HALO_BADGE_GALLERY_DIR` through xcodebuild).
    @Test func gallery() throws {
        guard let directory = ProcessInfo.processInfo.environment["HALO_BADGE_GALLERY_DIR"] else { return }
        for scheme in [ColorScheme.light, .dark] {
            let renderer = ImageRenderer(content: GallerySheet().environment(\.colorScheme, scheme))
            renderer.scale = 2
            #if canImport(UIKit)
            let data = try #require(renderer.uiImage?.pngData())
            try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("badge-gallery-\(scheme == .dark ? "dark" : "light").png"))
            #endif
        }
    }
}

private struct GallerySheet: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(150), spacing: 20), count: 4), spacing: 24) {
                ForEach(HaloBadgeCatalog.entries) { entry in
                    VStack(spacing: 10) {
                        HaloBadgeMedal(template: entry.template, size: 120)
                        Text(entry.suggestedName).font(.footnote.weight(.semibold))
                        Text("\(entry.template.material.displayName) · \(entry.template.shape.displayName)").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            HStack(alignment: .bottom, spacing: 22) {
                ForEach([CGFloat(24), 32, 44, 64, 96], id: \.self) { size in
                    HaloBadgeMedal(template: HaloBadgeCatalog.entries[0].template, size: size)
                }
                Spacer().frame(width: 20)
                ForEach([CGFloat(24), 32, 44], id: \.self) { size in
                    HaloBadgeMedal(template: HaloBadgeCatalog.entries[2].template, size: size)
                }
                Spacer().frame(width: 20)
                HaloBadgeMedal(template: HaloBadgeCatalog.entries[5].template, size: 96, treatment: .muted)
                HaloBadgeMedal(template: HaloBadgeCatalog.entries[3].template, size: 96, sheen: 0.7)
            }
        }
        .padding(32)
        .frame(width: 760)
        .background(scheme == .dark ? Color(white: 0.07) : Color(white: 0.96))
        .foregroundStyle(scheme == .dark ? Color.white : Color.black)
    }
}
