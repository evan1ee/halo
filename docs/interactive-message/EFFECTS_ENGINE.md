# Halo Effects Engine (HEE)

The engine that plays celebration effects (`express.effect`, [PROTOCOL](PROTOCOL.md) §7): one extensible subsystem, so a new
effect is a choreography and a catalog line, not new playback, sync, sound or haptics code. [DECISION] D158 (builds on D157);
the Express library, tab and preview are D159.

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
    Tab[ExpressTab\nsearch, shelves, collections]
    Picker[EffectPicker\npreview, intensity, message]
    Views[EffectsOverlay · EffectCardView · EffectShow]
  end
  subgraph HaloDesignSystem
    Player[EffectPlayer]
    Registry[EffectRegistry\nID → choreography]
    Stage[EffectStage\nseeded primitives]
    TextForm[EffectTextFormation\nStyle A glyph particles]
    Script[EffectScript]
    Renderer[EffectRenderer]
    Audio[EffectAudioEngine]
    Haptics[EffectHapticsEngine]
  end
  Module --> Resolver --> Coord --> Views --> Player
  Catalog --> Resolver
  Tab --> Picker --> Module
  Player --> Registry --> Stage --> Script
  Player --> TextForm --> Script
  Script --> Renderer
  Script --> Audio
  Script --> Haptics
```

| Part | Module | Job |
|---|---|---|
| `EffectCatalog`, `EffectID`, `EffectIntensity` | HaloDomain | What the protocol knows: wire IDs, emoji and English fallback sentence (D129), picker category, presentation. Linux-tested. |
| `EffectResolver` | HaloDomain | Root + event ID → `EffectRequest` (ID, seed, clamped intensity, trimmed optional `message`, presentation — promoted to `.fullScreen` when carrying a message); `nil` for an unknown effect (its card shows the fallback text). |
| `EffectPlaybackCoordinator` | FeatureTimeline | Autoplay once per device (live < 2 min, or first card sighting < 24 h, D157), full-screen queue (1 playing + 3 waiting), inline effects in their card, tap to stop or replay, `cancelAll()` on leaving the room or the foreground. The played log (`PlayedEffectsLog`, 400 event IDs in `UserDefaults`) is derived data. |
| `ExpressTab` | FeatureTimeline | The attachment panel's Express tab (D159): search (name, description, category, wire name), shelves (Featured, Favorites, Recent, seven categories, nine collections) and a grid; a tile opens the preview, a long press sends at once or toggles a favourite. |
| `EffectPicker` | FeatureTimeline | One effect's preview sheet: a pinned looping silent preview (compacts while typing and live-previews element-formed text), its description, its category's other effects to switch to, intensity (Subtle · Normal · Epic), optional message (≤ 30 characters in the composer), favourite star, Send. |
| `EffectPlayer` | HaloDesignSystem | Builds the script off the main actor, starts picture, sound and haptics together, ends and releases them when done or when its view goes away (sound rings out 0.6 s). |
| `EffectRegistry` + `Library/` | HaloDesignSystem | ID → choreography (`EffectStage` extensions covering all 63 effects, including `Library/Express/ExpandedA.swift` and `ExpandedB.swift`). |
| `EffectStage` | HaloDesignSystem | The only way a choreography adds things: seeded `unit/range/chance/pick`, `count(_:)` (intensity), `cue`, `light/front/back`, `flash`, `confetti`. |
| `EffectTextFormation` | HaloDesignSystem | Optional Style A element-formed text: off-main-thread CoreText/CoreGraphics glyph sampling (regular weight + tracking, Latin/CJK/multi-line, uniform stride) producing closed-form particles in each effect's native element. Untouched when `message` is nil/blank. |
| `EffectRenderer` | HaloDesignSystem | Stateless frame drawing in one `Canvas`: veil and flashes, back (smoke, glow, sun rays, aurora curtains), added light (spark, comet, flash, lightning bolt), front (confetti/petal/leaf, glyph, balloon, flake, star, drawn heart, soap bubble, butterfly, rain streak, shock ring, comic burst), and optional `textParticles`. |
| `EffectAudioEngine` | HaloDesignSystem | Synthesises the cues into one stereo buffer (no assets): 21 voices (D159 adds thunder, zap, fizz, clap, boing, fanfare, rain, lullaby), pan, echo, soft limiter; `.ambient` (Ring/Silent switch, mixes); silent while other audio plays. |
| `EffectHapticsEngine` | HaloDesignSystem | Cues → one CoreHaptics pattern: transients (+ short rumble) for booms, bangs, pops, cannons, beats, meteors, hugs, thunder (long rumble), zaps, claps, boings and fanfares; nothing for wind, chimes, whistles, fizz, rain or lullabies. |

## 3. Effects (catalog — 63 effects)
Every effect is full screen except standalone `sparkles`, which plays inline over its own emblem (and promotes to full screen when carrying an optional message). "Calm" shows never buzz.

| Category | ID | Signature | Sound · haptics |
|---|---|---|---|
| Celebrate | `fireworks` | rockets, shells, finale | launch, whistles, booms · booms |
| Celebrate | `firecrackers` | strings of crackers, smoke | crackle, pops, bang · pops, bang |
| Celebrate | `celebration` | confetti cannons and poppers | cannons · cannons |
| Celebrate | `balloons` | a bunch floating up, some popping | pops · pops |
| Celebrate | `sparkles` | glitter on the emblem (**inline** when text-free) | shimmer · calm |
| Celebrate | `champagne` | cork pop, golden spray, fizzing bubbles, a clink | pop, fizz, chime · pop |
| Celebrate | `golden_rain` | gold streaks and glitter at dusk | shimmer, rain · calm |
| Celebrate | `victory` | trophy rising into rays, gold cannons | fanfare · fanfare, cannons |
| Celebrate | `birthday_cake` | flickering candles blow out into confetti & smoke | shimmer, pop, chime · pop |
| Celebrate | `sky_lanterns` | warm glowing lanterns drifting up into dusk | breeze, lullaby, shimmer · calm |
| Celebrate | `red_envelopes` | lucky red packets, gold coins & sparks | cannon, pop, chime · cannon, pop |
| Celebrate | `disco_ball` | spinning mirror ball casting rainbow beams | pop, shimmer, chime · pop |
| Love & Romance | `heart` | a big heart beating | heartbeats · beats |
| Love & Romance | `heart_rain` | drawn and emoji hearts, some glowing | beats, chime · two beats |
| Love & Romance | `heartbeat` | one drawn heart, three lub-dubs, rings | heartbeats · beats |
| Love & Romance | `rose_petals` | deep red petals, a few roses | breeze, lullaby · calm |
| Love & Romance | `love_bubbles` | bubbles with hearts inside, popping | fizz, pops · light pops |
| Love & Romance | `flying_kisses` | lipstick kisses trailing hearts and pink sparks | pops, shimmer, chime · pops |
| Love & Romance | `love_letter` | sealed envelope swoops in and bursts into hearts | swoosh, pop, chime · swoosh, pop |
| Love & Romance | `ring_sparkle` | diamond ring with golden rings and star glints | shimmer, chime · calm |
| Fun | `lol` | laughing faces bouncing in arcs | boings · boings |
| Fun | `boom` | comic burst, speed lines, smoke | bang, boom · bang |
| Fun | `slap` | a hand whooshes in, smack, dizzy stars | swoosh, clap, boing · clap |
| Fun | `ghost_boo` | playful ghosts swooping through misty moonlight | swooshes, boing · swooshes, boing |
| Fun | `popcorn_pop` | kernels bursting up into tumbling popcorn | pops, boing · pops, boing |
| Fun | `make_it_rain` | banknotes fluttering down in a shimmering gust | cannon, swooshes · cannon, swooshes |
| Fun | `silly_honk` | comic bursts, goofy icons and rainbow streamers | boings, cannon, pop · boings, cannon |
| Fun | `freeze` | icy frost from edges with crystalline flakes | zap, shimmer, chime · zap |
| Fun | `wind_gust` | silver wind ribbons and swirling leaves | breeze, shimmer · calm |
| Mood | `sunshine` | warm veil, turning sun rays, motes | chime, breeze · calm |
| Mood | `rain` | grey veil, slanting rain, splashes | rain · calm |
| Mood | `good_night` | moonrise, stars, 💤 | lullaby · calm |
| Mood | `fired_up` | flames along the bottom, embers, 🔥 | swoosh, crackle · swooshes |
| Mood | `mind_blown` | 🤯 swells and bursts into rings and sparks | whistle, bang · bang |
| Mood | `rainbow` | luminous prism ribbons with mist sparkles | breeze, shimmer, chime · calm |
| Mood | `cozy_steam` | warm coffee-house glow and rising steam curls | breeze, chime, shimmer · calm |
| Mood | `sleepy_zzz` | indigo twilight, drifting 💤, clouds & stars | lullaby, breeze, shimmer · calm |
| Mood | `steam_puff` | red heat haze with twin steam puffs | pops, boom, fizz · pops, boom |
| Nature & Seasons | `cherry_blossom` | petals on a breeze | breeze, chime · calm |
| Nature & Seasons | `snow` | flakes of every size | breeze, chime · calm |
| Nature & Seasons | `autumn_leaves` | two gusts of tumbling leaves | breeze · calm |
| Nature & Seasons | `butterflies` | drawn butterflies flapping upwards | shimmer, breeze · calm |
| Nature & Seasons | `fireflies` | glowing, wandering lights at dusk | lullaby · calm |
| Nature & Seasons | `ocean_wave` | turquoise wave bands breaking into sea foam | breeze, rain, fizz · calm |
| Nature & Seasons | `dandelion_wishes` | fluffy white seeds drifting on a gentle breeze | breeze, shimmer, chime · calm |
| Nature & Seasons | `lucky_clovers` | emerald four-leaf clovers swirling with gold glints | breeze, chime, shimmer · calm |
| Nature & Seasons | `spooky_bats` | flapping bats past a glowing harvest moon | swooshes, thunder · swooshes, thunder |
| Nature & Seasons | `holiday_lights` | twinkling fairy-light garlands with soft snow | shimmer, chime, lullaby · calm |
| Magic | `star_shower` | night veil, meteors, dust | swooshes · feather taps |
| Magic | `lightning` | storm clouds, forked bolts, flashes, rain | zap, thunder · crack + rumble |
| Magic | `aurora` | rippling curtains of light, stars | breeze, shimmer · calm |
| Magic | `crystal_aura` | concentric violet mystic rings & floating sparks | breeze, shimmer, chime · calm |
| Magic | `magic_wand` | glittering sweep bursting into stardust | swoosh, pop, chime · swoosh, pop |
| Magic | `ufo_beam` | hovering UFO casting a neon tractor beam | swoosh, zap, shimmer · swoosh, zap |
| Magic | `comet` | blazing cyan & gold comet streaking diagonally | swoosh, boom, shimmer · swoosh, boom |
| Support | `hug` | warm arms, a glowing heart, 🤗 squeezes | squeezes · long squeezes |
| Support | `high_five` | two hands meet, rings, stars | clap · clap |
| Support | `thank_you` | warm glow, 🙏 bows, rising motes | squeezes, chime · soft squeezes |
| Support | `you_got_this` | 💪 flexes, rays, a cheer of stars | fanfare, pops · fanfare |
| Support | `standing_ovation` | rhythmic clapping hands, rings & gold sparkles | claps, shimmer · claps |
| Support | `flower_bouquet` | assorted blossoms and petals bursting up | cannon, shimmer, chime · cannon |
| Support | `get_well_soon` | soothing mint glow with gentle floating hearts | lullaby, chime, shimmer · calm |
| Support | `graduation_caps` | mortarboards tossing high with gold confetti | fanfare, cannons · fanfare, cannons |

**Featured:** hug, heartbeat, star shower, lightning, cherry blossom, champagne, aurora, high five. **Collections** (local
lists of the effects above, never on the wire): Birthday, Congratulations, Romance, Friendship, Good Morning, Good Night,
Lunar New Year, Winter Holidays, Valentine's Day (`EffectCatalog.collections`).

**Intensity:** subtle = 55 % of the particles (80 % for element-formed text) and 70 % loudness; epic = 130 % (120 % for
element-formed text; fireworks adds an extra shell, tighter cadence, and a four-shell finale; lightning guarantees a third bolt).
Normal is the D157 show and is left out of the payload.

## 4. Adding an effect
1. `HaloDomain/Interactive/EffectCatalog.swift`: an `EffectID` constant and a descriptor (emoji, English sentence, category,
   presentation).
2. `HaloDesignSystem/Components/Effects/Library/<Name>.swift`: `extension EffectStage { mutating func name() }`, following the
   rules in `EffectStage`'s doc comment (all randomness from the stage, sizes from `width/height/scale`, cue times independent
   of size, under 5 s, counts through `count(_:)`). New particle looks or sounds go in `EffectRenderer` / `EffectAudioEngine`.
3. One line in `EffectRegistry.definitions`; its name and one-line description in `EffectText.name` / `.summary`
   (FeatureTimeline), then `scripts/sync-strings.py`. Optionally add it to `EffectCatalog.featured` or a collection.
4. Tests run for it automatically (`EffectScriptTests` iterate the registry; `catalogMatchesRegistry` keeps both lists equal).

Older Halo builds show a new effect as its fallback text (`EffectModule.decode` rejects unknown IDs), and so do other clients.

## 5. Settings and accessibility
Settings → Effects: **Effect sounds** and **Effect haptics** (both on by default, `halo.effects.sound`, `halo.effects.haptics`).
Reduce Motion plays nothing for standalone effects (the emblem stays), and shows a calm static overlay briefly when an effect
carries an optional message. The overlay is never hit-testable and hidden from VoiceOver; the timeline renders effects as a
text-free floating emoji over a soft semantic radial background glow with no bubble, outer stroke ring, or play icon. When the
sender adds an optional message, it does not appear as a normal chat bubble — instead, `EffectTextFormation` (Style A) forms the
text directly on screen out of the effect's own native elements (sparks, balloons, hearts, confetti, petals, snow, fireflies, etc.),
while effects without text play the original choreography untouched. The Effect Picker caps composer messages at **30 characters**
so particle-formed letters stay crisp on screen (wire decoding keeps `EffectModule.maximumTextLength = 200` for compatibility).
VoiceOver still announces the effect name, optional message, and "Plays the effect again" / "Stops the effect" hints.

## 5a. Interactive expressions (D159)
**Send back** is the one recipient interaction shipped: someone else's effect emblem offers an icon-only circular Liquid Glass
**Send back** button beside it (`arrowshape.turn.up.left`, labelled for VoiceOver), and it sends the same effect as a
new `express.effect` root through the ordinary path (E2EE, local echo, dedup unchanged; no new state). Pop-the-balloons,
mystery gift, two-sided high five and shared celebrations need per-root state that every client agrees on (IMP update ops,
like lists and ledgers): deferred until there is a design for it, so effects stay immutable messages.

## 6. Performance
One `Canvas(rendersAsynchronously:)` per show, closed-form motion (no state per particle), script and audio built off the main
actor. Measured: `HaloPerformanceTests.test7EffectHitches` (fireworks, 5 replays) and `test7bEpicEffectHitches` on the iPhone 16; results in
[ROADMAP](../ROADMAP.md) M23-10.
