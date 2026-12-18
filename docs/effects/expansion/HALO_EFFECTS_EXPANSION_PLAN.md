# Halo Effects — Expansion Plan (119 → 200 → 500)

Status: proposal, nothing built. Date: 2026-12-08.

**Platform order: iOS first.** All new effects are built on iOS only. The Web port starts once the catalogue reaches 500 and has been polished on iOS. Until then:

- **Web catalogue frozen.** The Web catalogue (`web/src/domain/interactive/effect.ts`) and choreographies stay at today's 119.
- **Fallback on Web.** When Web receives a new effect, `decodeEffect` returns `null` for the unknown ID, and the event should show as its plain message body (emoji + sentence). Confirm this in the Web UI before Wave A ships.
- **No new gates from parity.** iOS/Web parity covers the existing 119 only. New effects add no parity gate until the Web port.

## 1. Targets

| Milestone | Effects | Shape |
|---|---|---|
| Today | 119 | 7 categories × 17 |
| **M1** | **200** | 8 categories × 25 (adds `seasons`) |
| M2 | 500 | 10 categories × 50 (see §5) |

## 2. Rules every new effect must pass

1. **Unique emoji.** The catalogue emoji must not already appear anywhere in `ios/Packages` or `web/src`. That covers catalogue entries, collection icons, effect particles, and UI pickers, including the emoji keyboard data in `NativeEmoji.swift`. All 81 effects below were checked with `git grep` on 2026-12-08.
2. **Unique ID.** No clash, in snake_case or camelCase, with `HaloCore` or `web/src/domain`.
3. **Distinct identity.** In the similarity census, the new effect must not be closer to any existing effect than today's closest pair. Today's maximum pairwise similarity is the ceiling.
   - The current census runs in the Web effects lab, which cannot see iOS-only effects.
   - iOS census: `EffectSimilarityCensusTests` (opt-in: `TEST_RUNNER_HALO_EFFECT_CENSUS=1`, plus `TEST_RUNNER_HALO_EFFECT_CENSUS_DIR=<dir>` for the JSON matrix).
   - It measures each fingerprint as distance from the theme background and compares fingerprints by correlation (cosine after removing the mean). With the web lab's raw-RGB cosine, Light scored every pair about 0.99 and Dark was dominated by backdrop veils.
   - Ceilings for the original 119 (2026-12-08):
     - Dark: 0.914 (`cheers` ↔ `gold_star`); the median nearest neighbour is 0.765.
     - Light: 0.989 (`comet` ↔ `alpine_gust`). Backdrop veils still dominate Light, so it is the weaker gate; Dark is the one that discriminates.
4. **Determinism.**
   - Seeded RNG with a fixed, documented draw order, so the later Web port can match it exactly.
   - Swift golden test.
   - The iOS-vs-Web mean-absolute-difference gate (≤ 4/255) applies when the Web port is built.
5. **Sensory.**
   - Flashes stay within the safe-flash cap.
   - Haptics stay inside the existing envelope.
   - Calm effects carry no haptic spikes.
6. **Performance.** p95 frame time stays within the budget in `../advanced/HALO_ADVANCED_EFFECTS_PERFORMANCE_REPORT.md`, measured on iOS (`HaloPerformanceTests`). Physical-device numbers stay PENDING until someone measures them on a real device.

## 3. M1: the 81 new effects

The "Reuses" column names the existing engine technique each effect builds on:

- **fire**: combustion fire
- **smoke**: billow smoke
- **depth**: depth layers
- **glide**: plate glide
- **dust**: beam-lit dust
- **foil/paper**: material descriptors
- **text**: text formation

### celebrate (+8 → 25)

| ID | Emoji | Sentence | Look | Reuses |
|---|---|---|---|---|
| `blow_candles` | 🕯️ | made a wish | A row of candle flames, a gust, then each goes out with a smoke curl; sparkles | fire, smoke |
| `baby_arrival` | 🍼 | welcomed a little one | Pastel balloons rise, tiny footprints cross, soft rattle haptic | glide |
| `kite_festival` | 🪁 | flew kites with you | Kites with ribbon tails swoop on wind paths | glide, paper |
| `promotion` | 💼 | got the promotion | Briefcase pops open, paper confetti, a "level" bar fills | paper |
| `retirement` | 🎣 | started retirement | Sunset lake, line casts, ripples, slow fade | depth |
| `cheer_squad` | 📣 | is cheering you on | Megaphone pulses, pom-pom confetti bursts in rhythm | foil |
| `first_day` | 🎒 | is starting something new | Backpack bounces in, pencils and stars spill out | glide |
| `golden_ticket` | 🎫 | got the golden ticket | A foil ticket flips toward the camera, glinting | foil |

### love (+8 → 25)

| ID | Emoji | Sentence | Look | Reuses |
|---|---|---|---|---|
| `miss_you` | 🥺 | misses you | Two soft lights drift from opposite edges, pass close, leave a fading trail | dust |
| `paper_cranes` | 🦢 | folded you paper cranes | Paper cranes glide down, see-sawing | glide, paper |
| `lovebirds` | 🕊️ | sent lovebirds | Two doves meet; their wing trails form a heart | glide |
| `love_potion` | 🧪 | brewed a love potion | Pink flask bubbles over; heart bubbles rise in steam | smoke |
| `love_song` | 🎻 | serenaded you | Violin notes curve upward, trailing hearts | glide |
| `chocolate_box` | 🍫 | sent chocolates | Foil-wrapped chocolates tumble into a heart box | foil |
| `jar_of_hearts` | 🫙 | filled a jar with love | Hearts drop into a jar, which glows fuller | depth |
| `honey_drip` | 🍯 | calls you honey | Honey drips slowly from the top edge, catching light | dust |

### fun (+8 → 25)

| ID | Emoji | Sentence | Look | Reuses |
|---|---|---|---|---|
| `plot_twist` | 😱 | didn't see that coming | Dramatic zoom, speed lines, a big "!?" punches in | text |
| `paper_planes` | ✈️ | sent paper planes | Paper planes loop; one crash-lands centre | glide, paper |
| `dino_stomp` | 🦖 | stomped in | Three heavy steps, screen shake, dust puffs | smoke |
| `bullseye` | 🎯 | nailed it | Dart thunks centre, rings ripple, "100" pops | text |
| `peekaboo` | 🙈 | is peeking at you | Paws cover the screen, then slide away | — |
| `banana_slip` | 🍌 | slipped on a banana | Peel skids across, cartoon spin, stars circle | — |
| `frog_hop` | 🐸 | hopped in | Frogs hop across lily pads, splash rings | depth |
| `jackpot` | 🎰 | hit the jackpot | Three reels spin and lock; foil coins spill | foil |

### mood (+8 → 25)

| ID | Emoji | Sentence | Look | Reuses |
|---|---|---|---|---|
| `rainy_window` | 🪟 | is watching the rain | Drops run down glass at three depths, blurred lights behind | depth |
| `sun_after_rain` | 🌤️ | is feeling brighter | Rain slows, clouds part, warm shafts break through | dust |
| `night_owl` | 🦉 | is up late | Owl eyes blink in the dark; moonlit dust drifts | dust |
| `stormy` | 🌩️ | is feeling stormy | A small personal rain cloud hovers and grumbles | — |
| `daydream` | 💭 | is daydreaming | Thought bubbles drift up holding soft shapes | glide |
| `in_the_zone` | 🧠 | is in the zone | Edges blur and narrow to a calm, focused tunnel | — |
| `slow_sunday` | 🛋️ | is having a lazy day | Slow light shifts, a cushion sinks, dust floats | dust |
| `brew_calm` | 🫖 | is brewing some calm | Teapot pours; steam curls into soft spirals | smoke |

### nature (+8 → 25)

| ID | Emoji | Sentence | Look | Reuses |
|---|---|---|---|---|
| `morning_fog` | 🌫️ | sent a misty morning | Fog rolls in, then thins to reveal sun rays | smoke, dust |
| `thunderstorm` | ⛈️ | brought the storm | Heavy rain, distant flash (within the safe-flash cap), rumble haptic | depth |
| `golden_fields` | 🌾 | sent golden fields | Wheat sways under passing gusts; seeds lift | glide, depth |
| `glow_forest` | 🍄 | found a glowing forest | Bioluminescent spores rise and pulse | depth |
| `bee_buzz` | 🐝 | is busy as a bee | Bees on flight paths, pollen glints | glide |
| `whale_song` | 🐋 | sent a whale song | Whale silhouette glides deep; light rays from above | depth, dust |
| `desert_heat` | 🌵 | sent desert heat | Heat shimmer, drifting sand, a rolling tumbleweed | smoke |
| `waterfall` | 🏞️ | sent a waterfall | Falling sheets of water, spray mist at the base | smoke |

### magic (+8 → 25)

| ID | Emoji | Sentence | Look | Reuses |
|---|---|---|---|---|
| `fairy_dust` | 🧚 | sprinkled fairy dust | A curving glitter trail swirls and settles | foil, glide |
| `constellation` | 🔭 | wrote in the stars | Stars appear one by one, then link into a heart or initial | text |
| `genie_lamp` | 🧞 | granted your wish | Lamp glints, smoke pours out and swirls, sparkle burst | smoke, foil |
| `planet_rings` | 🪐 | sent you into orbit | Rings sweep round; their particles catch the light | dust |
| `unicorn_dash` | 🦄 | galloped by on a unicorn | Silhouette dashes across, leaving a pastel shimmer trail | glide |
| `magic_mirror` | 🪞 | showed you a magic mirror | An oval mirror ripples like water and shines | foil |
| `levitation` | 🪶 | made everything float | Objects lift weightlessly and bob, feathers drift | glide |
| `moon_phases` | 🌗 | turned the moon | Moon cycles through its phases along an arc | — |

### support (+8 → 25)

| ID | Emoji | Sentence | Look | Reuses |
|---|---|---|---|---|
| `proud_of_you` | 🏅 | is so proud of you | Warm light rises, a foil medal turns once, soft clapping | foil, dust |
| `lighthouse` | 🗼 | is a light for you | A rotating beam sweeps through mist, lighting specks | dust, smoke |
| `umbrella` | ☂️ | has you covered | Rain falls; an umbrella opens and drops slide off around it | glide |
| `puzzle_piece` | 🧩 | is your missing piece | Two pieces snap together; a foil shine runs along the seam | foil |
| `care_package` | 📦 | sent a care package | Box opens; warm items float out | paper |
| `finish_line` | 🏁 | says you're almost there | Ribbon tape stretches and breaks, confetti | paper |
| `study_buddy` | 📚 | is cheering on your studies | Pages flip, ideas sparkle up | paper |
| `summit` | ⛰️ | says you reached the top | A flag plants on the peak; the wind ripples it | glide |

### seasons (new category, 25)

| ID | Emoji | Sentence | Look | Reuses |
|---|---|---|---|---|
| `new_year_countdown` | 🎇 | counted down to midnight | 3·2·1 formed of sparks, then fireworks and foil confetti | text, foil |
| `lion_dance` | 🦁 | brought the lion dance | Lion head bounces in to drum beats; red and gold ribbons | foil |
| `mooncakes` | 🥮 | shared mooncakes | Mooncakes under a lantern-lit full moon | dust |
| `water_festival` | 💦 | started a water fight | Water splashes in arcs from the sides | glide |
| `spring_eggs` | 🥚 | hid spring eggs | Painted eggs pop up from grass and wobble | — |
| `color_festival` | 🎨 | threw festival colours | Clouds of coloured powder burst and drift | smoke |
| `eid_mubarak` | 🕌 | wished you Eid Mubarak | Crescent glow, hanging lanterns, soft stars | dust |
| `menorah` | 🕎 | lit the menorah | Candles light one by one | fire |
| `sleigh_ride` | 🛷 | sent a sleigh ride | Sleigh glides across a snowy sky, bells jingle | glide, depth |
| `snowman` | ⛄ | built a snowman | Snowballs roll and stack; a scarf flutters | depth |
| `holiday_cookies` | 🍪 | baked holiday cookies | Cookies tumble from a tray, sugar sparkles | — |
| `santa_cheer` | 🎅 | sent holiday cheer | Santa hat bounces, gift boxes pop open | paper |
| `wind_chimes` | 🎐 | hung summer wind chimes | Glass chimes sway and catch the light | foil |
| `give_thanks` | 🦃 | is giving thanks | Warm table glow, autumn leaves fall | glide |
| `beach_day` | 🏖️ | is at the beach | Waves wash in, sun glints, a beach ball bounces | depth |
| `ice_cream` | 🍦 | is having ice cream | Scoops stack and wobble, sprinkles fall | — |
| `watermelon` | 🍉 | is in summer mode | Slices spin in, seeds pop | — |
| `sweater_weather` | 🧣 | is in sweater weather | Knit pattern frames the screen, leaves drift | glide |
| `april_showers` | ☔ | sent spring showers | Light rain, then flowers sprout where drops land | depth |
| `pride_flag` | 🏳️‍🌈 | is celebrating pride | Rainbow flag waves across the screen | glide |
| `earth_day` | 🌏 | is celebrating our planet | Globe turns, leaves and birds circle it | glide |
| `carnival` | 🪇 | started the carnival | Maracas shake in rhythm, feathers and foil fly | foil |
| `apple_picking` | 🍎 | went apple picking | Apples drop from branches into a basket | depth |
| `dragon_boat` | 🛶 | raced dragon boats | Boats race across, paddles splash on drum beats | glide |
| `corn_maze` | 🌽 | got lost in a corn maze | Corn stalks part as a path winds through | depth |

## 4. M1 rollout waves

| Wave | Effects | Contents | Extra work |
|---|---|---|---|
| A | 9 | 🕯️ 🦢 🌫️ 🗼 🧞 🌤️ ☂️ 🍼 🧩 | iOS census harness (rule 3); new `ExpandedG.swift` |
| B | 47 | The remaining non-seasons effects in §3 | Swift recipe interpreter (`EffectRecipe.swift`) |
| C | 25 | `seasons` | New `EffectCategory` case, tone, l10n strings, picker tab, collections (iOS) |

Cost of each new effect (iOS only):

- **Catalogue entry** in `EffectCatalog.swift`: label, summary, tone, plus l10n for every language.
- **Choreography** in Swift.
- **Swift golden test.**
- **iOS re-run**: census, similarity, perf.

**Older clients:** they must fall back to the emoji and sentence for unknown IDs. Verify this before Wave A ships.

### Wave A status (2026-12-08): built on iOS

All 9 effects are in `ExpandedG.swift`, registered after the original 119.

- **Goldens:** `EffectExpansionTests` pins each effect at seed 7 by a hash of every particle, its motion and material, every cue and flash, and the backdrop. It also checks flash strength (≤ 0.2) and that the calm effects have no flashes or shakes.
- **Advanced-effects allowlist:** extended in `EffectAdvancedTests`.
- **Evidence:** [Dark](evidence/wave_a_dark.jpg) and [Light](evidence/wave_a_light.jpg) contact sheets, one row per effect, frames at 0.6 s, 1.4 s, 2.2 s and 3.0 s.
- **Design change:** `morning_fog` uses plain soft smoke rather than billow smoke, because billow darkens in Light Mode and turned the fog into smog.

Similarity census, nearest neighbour for each new effect:

| Effect | Dark nearest | Dark | Light nearest | Light |
|---|---|---|---|---|
| `blow_candles` | `warm_bowl` | 0.393 | `sky_lanterns` | 0.958 |
| `baby_arrival` | `gold_star` | 0.694 | `high_five` | 0.641 |
| `paper_cranes` | `sun_after_rain` | 0.348 | `sky_lanterns` | 0.940 |
| `sun_after_rain` | `snow` | 0.680 | `sunshine` | 0.526 |
| `morning_fog` | `celebration` | 0.462 | `comet` | 0.972 |
| `genie_lamp` | `rose_petals` | 0.496 | `magic_wand` | 0.942 |
| `lighthouse` | `jellyfish` | 0.361 | `rocket_launch` | 0.940 |
| `umbrella` | `time_warp` | 0.705 | `alpine_gust` | 0.722 |
| `puzzle_piece` | `get_well_soon` | 0.821 | `get_well_soon` | 0.752 |

All 9 are under both ceilings.

Still to do:

- **Physical device: PENDING.** Run a p95 frame-time check on a real iPhone.
- **Web:** frozen at 119, per the platform order above.

### Wave B status (2026-12-08): built on iOS as recipes

All 47 effects are JSON recipes in `HaloDesignSystem/Resources/EffectRecipes.json`, interpreted by `EffectRecipe.swift` and registered after Wave A. No Wave B effect has hand-written Swift choreography.

- **Interpreter contract:** each recipe particle draws exactly 20 random numbers in a fixed order (x, y, vx, vy, speed, angle, delay, life, size, trail, spin, flip, sway, swayRate, phase, wave amplitude, wave frequency, radius, spinRate, colour). The order holds whether or not a field is used, so a Web port that keeps it reproduces iOS.
- **Self-validation:** `EffectRecipe.problems` checks every name (kind, layer, material, cue, haptic, space) and shape. It also checks that each particle kind is drawn on the layer it names. The book leaves out any recipe with problems, and `EffectRecipeTests` fails on it.
- **Goldens:** `EffectExpansionTests.waveB` pins all 47 effects at seed 7. A registry-order test keeps them after Wave A. The sensory test covers both waves: flash strength stays at or below 0.2, and calm effects have no flashes or shakes.
- **Renderer change:** glyphs that aren't emoji (the `!?` in `plot_twist` and the `100` in `bullseye`) draw in heavy, rounded, warm gold, so they read in both themes. Emoji glyphs are unchanged.
- **Evidence:** [Dark](evidence/wave_b_dark.jpg) and [Light](evidence/wave_b_light.jpg) contact sheets, frames at 0.5 s, 1.2 s, 2.0 s and 2.9 s.
- **Design changes from review:**
  - Billow smoke is replaced by plain smoke wherever it read as a grey smudge in Light: `love_potion`, `brew_calm` and `waterfall`.
  - Orbs that rendered with moon craters became glows: the suns in `desert_heat` and `retirement`.
  - `planet_rings` moved up and gained a violet sky, because its first version was too close to `time_warp` (Dark 0.923).

Similarity census, nearest neighbour for each Wave B effect (Dark ceiling 0.914, Light ceiling 0.989):

| Effect | Dark nearest | Dark | Light nearest | Light |
|---|---|---|---|---|
| `kite_festival` | `cherry_blossom` | 0.739 | `whale_song` | 0.860 |
| `promotion` | `thank_you` | 0.850 | `silly_honk` | 0.778 |
| `retirement` | `sunset_glow` | 0.737 | `firecrackers` | 0.886 |
| `cheer_squad` | `golden_ticket` | 0.770 | `cheers` | 0.680 |
| `first_day` | `sun_after_rain` | 0.702 | `flower_bouquet` | 0.719 |
| `golden_ticket` | `thank_you` | 0.864 | `golden_rain` | 0.915 |
| `miss_you` | `crystal_aura` | 0.758 | `magic_wand` | 0.919 |
| `lovebirds` | `promotion` | 0.791 | `heart` | 0.774 |
| `love_potion` | `jar_of_hearts` | 0.813 | `jar_of_hearts` | 0.616 |
| `love_song` | `retirement` | 0.533 | `golden_rain` | 0.715 |
| `chocolate_box` | `jar_of_hearts` | 0.791 | `jar_of_hearts` | 0.787 |
| `jar_of_hearts` | `care_package` | 0.828 | `chocolate_box` | 0.787 |
| `honey_drip` | `sun_after_rain` | 0.504 | `sun_after_rain` | 0.429 |
| `plot_twist` | `birthday_cake` | 0.712 | `paper_cranes` | 0.724 |
| `paper_planes` | `first_day` | 0.431 | `snow` | 0.281 |
| `dino_stomp` | `waterfall` | 0.565 | `duck_parade` | 0.614 |
| `bullseye` | `drumroll` | 0.607 | `first_day` | 0.624 |
| `peekaboo` | `flower_bouquet` | 0.788 | `retirement` | 0.636 |
| `banana_slip` | `study_buddy` | 0.721 | `care_package` | 0.703 |
| `frog_hop` | `banana_slip` | 0.400 | `study_buddy` | 0.394 |
| `jackpot` | `magic_mirror` | 0.856 | `cuddle_bear` | 0.825 |
| `rainy_window` | `mic_drop` | 0.408 | `rocket_launch` | 0.922 |
| `night_owl` | `cherry_blossom` | 0.621 | `magic_wand` | 0.899 |
| `stormy` | `full_moon` | 0.712 | `morning_fog` | 0.873 |
| `daydream` | `celebration` | 0.592 | `high_five` | 0.357 |
| `in_the_zone` | `magic_mirror` | 0.854 | `steam_puff` | 0.431 |
| `slow_sunday` | `boom` | 0.447 | `golden_ticket` | 0.791 |
| `brew_calm` | `chocolate_box` | 0.499 | `chocolate_box` | 0.460 |
| `thunderstorm` | `snow` | 0.564 | `star_shower` | 0.885 |
| `golden_fields` | `fired_up` | 0.472 | `fired_up` | 0.479 |
| `glow_forest` | `waterfall` | 0.634 | `comet` | 0.908 |
| `bee_buzz` | `flower_bouquet` | 0.834 | `warm_bowl` | 0.577 |
| `whale_song` | `jellyfish` | 0.662 | `alpine_gust` | 0.975 |
| `desert_heat` | `heart_rain` | 0.588 | `phoenix` | 0.539 |
| `waterfall` | `glow_forest` | 0.634 | `comet` | 0.876 |
| `fairy_dust` | `brain_freeze` | 0.620 | `magic_wand` | 0.972 |
| `constellation` | `moon_phases` | 0.625 | `star_shower` | 0.979 |
| `planet_rings` | `full_moon` | 0.835 | `slow_dance` | 0.922 |
| `unicorn_dash` | `bubble_tea` | 0.486 | `cuddle_bear` | 0.437 |
| `magic_mirror` | `birthday_cake` | 0.886 | `new_journey` | 0.867 |
| `levitation` | `glow_forest` | 0.223 | `sun_after_rain` | 0.286 |
| `moon_phases` | `ninja_vanish` | 0.832 | `constellation` | 0.961 |
| `proud_of_you` | `care_package` | 0.613 | `victory` | 0.515 |
| `care_package` | `study_buddy` | 0.856 | `study_buddy` | 0.805 |
| `finish_line` | `rainbow` | 0.258 | `rainbow` | 0.261 |
| `study_buddy` | `care_package` | 0.856 | `care_package` | 0.805 |
| `summit` | `planet_rings` | 0.411 | `popcorn_pop` | 0.340 |

All 47 are under both ceilings.

Still to do:

- **Physical device: PENDING.** Run a p95 frame-time check and a haptics and audio pass on a real iPhone.
- **Web:** frozen at 119, per the platform order above.

### Showcase experiences (2026-12-09): built on iOS as schema 3 recipes

The eight representative experiences of the [Unified Experience Engine](../experience/HALO_UNIFIED_EXPERIENCE_ENGINE_ARCHITECTURE.md) joined the catalogue (product decision, 2026-12-09), taking it to 183 on iOS. They are the first catalogue recipes to use the timeline, cinematic modules, sound and haptic tracks, interaction and variation profiles. Ids avoid the existing effects they echo:

| Id | Name | Emoji | Category | Echoes |
|---|---|---|---|---|
| `event_horizon` | Event Horizon | ⚫ | magic | `black_hole` |
| `rift` | Rift | 💫 | magic | `portal` |
| `explosion` | Explosion | 💣 | fun | `boom` |
| `fire_and_smoke` | Fire and Smoke | 🪵 | nature | `campfire` |
| `energy_shield` | Energy Shield | ⚛️ | magic | `shield_up` |
| `disintegrate` | Disintegrate | 🫥 | magic | — |
| `grand_finale` | Grand Finale | 🎇 | celebrate | `fireworks` |
| `tidal_wave` | Tidal Wave | 🏄 | nature | `ocean_wave` |

To meet the catalogue rules (more than 10 particles, seed-dependent, larger with intensity, thinned by Low Power Mode), Explosion gained ember debris, Energy Shield sparks orbiting its ring and Disintegrate drifting dust; the fragment shapes and passes are unchanged. All pass the catalogue suite, including the similarity census. `ExperienceBook` in the tests now reads these recipes from the shipped file instead of keeping copies. Web shows them as the plain message text until the Web port (unknown ids decode to no effect). Device check: pending.

## 5. Path to 500 — what has to change

Hand-writing another 381 effects in Swift is already heavy. Porting about 500 to TypeScript afterwards would double that work. Proposed changes:

1. **Recipe format, built on iOS first.**
   - Most effects become data: a JSON recipe made of an archetype, its parameters, a palette, glyphs, cues and a material.
   - The Swift engine interprets recipes from M1 Wave B onward.
   - At the Web port, only the recipe interpreter plus about 50 hand-made headline effects need writing in TypeScript; every recipe effect then works on Web for free.
   - The interpreter fixes the RNG draw order, so Web matches iOS as long as the interpreter itself is ported faithfully.
   - Archetypes to start with: `rain`, `burst`, `glide`, `rise`, `orbit`, `sweep`, `formation`, `combustion`, `billow`, `layers`.
2. **Identity gate in CI.**
   - The lab similarity census runs on every recipe.
   - A recipe closer than the threshold to any existing effect fails the build.
   - At 500 effects this is the main defence against look-alikes.
3. **Catalogue shape: 10 × 50.**
   - Add two categories beyond `seasons`. Candidates: `food`, and `play` (sports, games, hobbies).
   - Food items currently spread across categories stay where they are, so existing identities don't change.
4. **Picker UX.**
   - Keyword search.
   - Recents and favourites.
   - Seasonal surfacing, e.g. `seasons` effects shown near their date.
   - More collections.
   - A 500-item grid is not browsable on its own.
5. **Emoji budget.**
   - Rule 1 ("not used anywhere") becomes infeasible near 500, because particles and pickers consume emoji too.
   - Proposed relaxation for M2: unique among catalogue entries and collection icons, and not the primary particle of another effect.
6. **Localisation.** Each effect adds 3 strings (label, summary, sentence). At 500 effects that is roughly 1,500 strings per language; budget translation per wave.
7. **CI time.** Golden tests and lab sheets grow linearly. Shard the lab runs and keep golden tests per recipe compact (hash of the frame state, not full images).
8. **Web port (after 500 and iOS polish).**
   - Port the recipe interpreter and the headline effects.
   - Add the 381 entries to the Web catalogue.
   - Run the full iOS/Web parity sweep on all 500.
   - Repeat the census and perf runs on Web.

## 6. Decisions

Decided 2026-12-08:

- **Platform:** iOS first; Web port after 500 effects and iOS polish.
- **Categories:** `seasons` becomes the 8th category in M1, giving 8 × 25 = 200.
- **Authoring:** recipe format. Wave A is hand-written in Swift; Wave B onward are recipes run by the Swift interpreter.

Still open:

- Relaxing the emoji rule at M2 (§5.5).
