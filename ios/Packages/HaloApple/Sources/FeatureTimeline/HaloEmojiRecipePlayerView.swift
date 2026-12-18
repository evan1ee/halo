#if canImport(SwiftUI)
import Foundation
import HaloDomain
import HaloFX
import SwiftUI

/// Plays an ADR-0013 custom shared Halo Emoji recipe through `HaloFX.HaloFXEngine`. Catalogue effects play through
/// `EffectPlayer` on `EffectLibrary.haloEmojiWithArchive`; only a recipe carried in the message needs the engine's
/// validate-then-play path, which plays the recipe whole or its fallback, never half of it (halo-emoji AGENTS.md #3).
struct HaloEmojiRecipePlayerView: View {
    let recipe: Data
    let request: EffectRequest
    let preferences: EffectSensoryPreferences
    let onFinished: () -> Void

    @State private var engine = HaloFXEngine(library: .haloEmojiWithArchive)
    @State private var surface = HaloFXSurface()

    var body: some View {
        HaloFXSurfaceView(surface)
            .allowsHitTesting(false)
            .task {
                let options = PlayOptions(seed: request.seed, variation: request.variation, intensity: request.intensity.player,
                                          message: request.message, preferences: preferences)
                let handle = engine.playRecipe(HaloFXRecipe(data: recipe), options: options, in: surface)
                await handle.finished()
                if !Task.isCancelled { onFinished() }
            }
            .onDisappear { engine.stop() }
    }
}
#endif
