#if canImport(SwiftUI)
import Foundation
import HaloFX
import SwiftUI

/// Bridges Halo's `EffectID` wire names and ADR-0013 custom shared recipes onto the official `HaloFX.EffectLibrary.haloEmoji`
/// Schema 5 runtime (30 emoji-first procedural effects).
enum HaloEmojiRecipeLibrary {
    /// Legacy Halo wire IDs migrated onto their Schema 5 Halo Emoji v1.0 counterparts (preserving wire compatibility).
    private static let legacyToHaloEmoji: [String: String] = [
        "fireworks": "firework_burst",
        "celebration": "celebration_burst",
        "firecrackers": "firecracker_burst",
        "red_envelopes": "red_envelope_rain",
        "victory": "victory_burst",
        "heart": "heart_explosion",
        "flying_kisses": "kiss_burst",
        "hug": "warm_hug",
        "lol": "laugh_explosion",
        "mind_blown": "mind_blown",
        "thank_you": "gratitude_burst",
        "boom": "bomb_explosion",
        "lightning": "lightning_strike",
        "fired_up": "inferno_burst",
        "ocean_wave": "tidal_wave",
        "freeze": "frost_explosion",
        "rocket_launch": "rocket_launch",
        "crown_royalty": "royal_crown",
        "make_it_rain": "money_rain",
        "rose_petals": "rose_gift",
        "comet": "meteor_impact",
        "shield_up": "energy_shield",
        "prism_beam": "diamond_glory",
    ]

    /// All official Halo Emoji v1.0 Schema 5 IDs plus migrated legacy aliases.
    static var ids: [String] {
        Array(Set(HaloFX.EffectLibrary.haloEmoji.ids + Array(legacyToHaloEmoji.keys))).sorted()
    }

    /// Resolves a Halo `EffectID` raw value to a playable `EffectLibrary.haloEmoji` ID, or `nil` for legacy-only effects.
    static func resolvedHaloEmojiID(for effectID: String) -> String? {
        if HaloFX.EffectLibrary.haloEmoji.contains(effectID) {
            return effectID
        }
        if let mapped = legacyToHaloEmoji[effectID], HaloFX.EffectLibrary.haloEmoji.contains(mapped) {
            return mapped
        }
        return nil
    }
}

/// Plays either a built-in Schema 5 Halo Emoji v1.0 catalogue effect or an ADR-0013 custom shared recipe JSON
/// through `HaloFX.HaloFXEngine` without conflicting with `HaloDesignSystem.EffectPlayer` or `HaloDomain.EffectIntensity`.
struct HaloEmojiRecipePlayerView: View {
    enum Source: Equatable {
        case catalogue(id: String)
        case customRecipe(Data)
    }

    let source: Source
    let seed: UInt64
    let intensityRaw: Int
    let message: String?
    let sound: Bool
    let haptics: Bool
    let onFinished: () -> Void

    @State private var engine = HaloFXEngine(library: .haloEmoji)
    @State private var surface = HaloFXSurface()

    private var fxIntensity: HaloFX.EffectIntensity {
        switch intensityRaw {
        case 1: .subtle
        case 3: .epic
        default: .normal
        }
    }

    var body: some View {
        HaloFXSurfaceView(surface)
            .allowsHitTesting(false)
            .task {
                let prefs = EffectSensoryPreferences(sound: sound, haptics: haptics)
                let options = PlayOptions(seed: seed, intensity: fxIntensity, message: message, preferences: prefs)
                let handle: EffectHandle
                switch source {
                case let .catalogue(id):
                    handle = engine.play(id, options: options, in: surface)
                case let .customRecipe(data):
                    // EffectRecipeReader validates whole or refuses whole (AGENTS.md #3); invalid/unsupported
                    // custom recipes resolve cleanly to a no-op finish without crashing or playing half a show.
                    handle = engine.playRecipe(HaloFXRecipe(data: data), options: options, in: surface)
                }
                await handle.finished()
                if !Task.isCancelled {
                    onFinished()
                }
            }
            .onDisappear {
                engine.stop()
            }
    }
}
#endif
