# Halo Effects Engine (HEE)

The engine that plays celebration effects (`express.effect`, [PROTOCOL](PROTOCOL.md) §7): one extensible subsystem, so a new
effect is a choreography and a catalog line, not new playback, sync, sound or haptics code. [DECISION] D158 (builds on D157).

## 1. What it guarantees
- **Same show everywhere.** An effect is a pure function of `(effect ID, seed, intensity, screen size)`: every random number
  comes from a SplitMix stream seeded by the sender's `seed` (D157), positions are fractions of the screen, cue times never
  depend on its size. Every Halo client plays the same show, scaled. [VERIFIED] `EffectScriptTests.deterministic`, `.scaled`.
- **Picture, sound and buzz in step.** One `EffectScript` holds the particles and the cues; the renderer draws a frame from the
  time since start, and the audio buffer and haptic pattern are scheduled from the same cues at the same instant.
- **Budgets.** ≤ 5 s (`EffectPlayer.maximumDuration`); < 1,400 particles at any intensity; Low Power Mode drops ~45 % of the
  small particles after the show is built (timing and sound unchanged); ≤ 16 haptic taps, ≥ 0.06–0.11 s apart; one full-screen
  show at a time. [VERIFIED] `EffectScriptTests.budget`, `.haptics`.
- **The four effects of D157 are unchanged.** Moved verbatim; golden fingerprints from before the refactor still match
  (`EffectScriptTests.unchanged`).

## 2. Parts
```mermaid
flowchart LR
  subgraph HaloDomain
    Catalog[EffectCatalog\nIDs, emoji, fallback, category, inline/full-screen]
    Resolver[EffectResolver\nroot + event → EffectRequest]
    Module[EffectModule\nRoot: effect, text, seed, intensity]
  end
  subgraph FeatureTimeline
    Coord[EffectPlaybackCoordinator\nwhen, how often, queue, cancel]
    Picker[EffectPicker\ncategories, preview, favourites, recents, intensity]
    Views[EffectsOverlay · EffectCardView · EffectShow]
  end
  subgraph HaloDesignSystem
    Player[EffectPlayer]
    Registry[EffectRegistry\nID → choreography]
    Stage[EffectStage\nseeded primitives]
    Script[EffectScript]
    Renderer[EffectRenderer]
    Audio[EffectAudioEngine]
    Haptics[EffectHapticsEngine]
  end
  Module --> Resolver --> Coord --> Views --> Player
  Catalog --> Resolver
  Picker --> Module
  Player --> Registry --> Stage --> Script
  Script --> Renderer
  Script --> Audio
  Script --> Haptics
```

| Part | Module | Job |
|---|---|---|
| `EffectCatalog`, `EffectID`, `EffectIntensity` | HaloDomain | What the protocol knows: wire IDs, emoji and English fallback sentence (D129), picker category, presentation. Linux-tested. |
| `EffectResolver` | HaloDomain | Root + event ID → `EffectRequest` (ID, seed, clamped intensity, presentation); `nil` for an unknown effect (its card shows the fallback text). |
| `EffectPlaybackCoordinator` | FeatureTimeline | Autoplay once per device (live < 2 min, or first card sighting < 24 h, D157), full-screen queue (1 playing + 3 waiting), inline effects in their card, tap to stop or replay, `cancelAll()` on leaving the room or the foreground. The played log (`PlayedEffectsLog`, 400 event IDs in `UserDefaults`) is derived data. |
| `EffectPicker` | FeatureTimeline | All effects by category, favourites and recently used on top (`PreferencesSnapshot.favoriteEffects`, `.recentEffects`), a looping silent preview, intensity (Subtle · Normal · Epic), optional message, Send. |
| `EffectPlayer` | HaloDesignSystem | Builds the script off the main actor, starts picture, sound and haptics together, ends and releases them when done or when its view goes away (sound rings out 0.6 s). |
| `EffectRegistry` + `Library/` | HaloDesignSystem | ID → choreography. One file per effect, each an `EffectStage` extension. |
| `EffectStage` | HaloDesignSystem | The only way a choreography adds things: seeded `unit/range/chance/pick`, `count(_:)` (intensity), `cue`, `light/front/back`, `flash`, `confetti`. |
| `EffectRenderer` | HaloDesignSystem | Stateless frame drawing in one `Canvas`: veil and flashes, back (smoke, glow), added light (spark, comet, flash), front (confetti/petal, glyph, balloon, flake, star). |
| `EffectAudioEngine` | HaloDesignSystem | Synthesises the cues into one stereo buffer (no assets): 13 voices, pan, echo, soft limiter; `.ambient` (Ring/Silent switch, mixes); silent while other audio plays. |
| `EffectHapticsEngine` | HaloDesignSystem | Cues → one CoreHaptics pattern: transients (+ short rumble) for booms, bangs, pops, cannons, beats, meteors and hugs; nothing for wind, chimes or whistles. |

## 3. Effects (v1 catalog)
| ID | Category | Plays | Haptics |
|---|---|---|---|
| `fireworks` | Celebrate | full screen | booms |
| `firecrackers` | Celebrate | full screen | pops, bang |
| `celebration` | Celebrate | full screen | cannons |
| `balloons` | Celebrate | full screen | pops |
| `sparkles` | Celebrate | **inline** (its card) | none |
| `heart` | Love & Care | full screen | heartbeats |
| `heart_rain` | Love & Care | full screen | two beats |
| `hug` | Love & Care | full screen | two long squeezes |
| `star_shower` | Sky & Seasons | full screen, night veil | feather taps |
| `cherry_blossom` | Sky & Seasons | full screen | none |
| `snow` | Sky & Seasons | full screen | none |

**Intensity:** subtle = 55 % of the particles and 70 % loudness; epic = 130 % (fireworks: one more shell, closer, and a
four-shell finale). Normal is the D157 show and is left out of the payload.

## 4. Adding an effect
1. `HaloDomain/Interactive/EffectCatalog.swift`: an `EffectID` constant and a descriptor (emoji, English sentence, category,
   presentation).
2. `HaloDesignSystem/Components/Effects/Library/<Name>.swift`: `extension EffectStage { mutating func name() }`, following the
   rules in `EffectStage`'s doc comment (all randomness from the stage, sizes from `width/height/scale`, cue times independent
   of size, under 5 s, counts through `count(_:)`). New particle looks or sounds go in `EffectRenderer` / `EffectAudioEngine`.
3. One line in `EffectRegistry.definitions`; its name in `EffectText.name` (FeatureTimeline) and `scripts/sync-strings.py`.
4. Tests run for it automatically (`EffectScriptTests` iterate the registry; `catalogMatchesRegistry` keeps both lists equal).

Older Halo builds show a new effect as its fallback text (`EffectModule.decode` rejects unknown IDs), and so do other clients.

## 5. Settings and accessibility
Settings → Effects: **Effect sounds** and **Effect haptics** (both on by default, `halo.effects.sound`, `halo.effects.haptics`).
Reduce Motion plays nothing (the card stays). The overlay is never hit-testable and hidden from VoiceOver; the card says
"Tap to play again" or "Tap to stop".

## 6. Performance
One `Canvas(rendersAsynchronously:)` per show, closed-form motion (no state per particle), script and audio built off the main
actor. Measured: `HaloPerformanceTests.test7EffectHitches` (fireworks, 5 replays) on the iPhone 16; results in
[ROADMAP](../ROADMAP.md) M23-10.
