# Halo Effects — Visual Similarity Report

Part of the [Effect Diversity Audit](HALO_EFFECT_DIVERSITY_AUDIT.md). Date: 2026-12-08. Baseline `41bf96de`, 175 effects on iOS.

Labels: **[V]** verified (measured or read in source), **[O]** observation from renders, **[R]** recommendation.

## 1. Two independent measures

The brief asks to separate *technical* similarity (same building blocks) from *perceptual* similarity (looks the same). This report uses one measure for each and compares them.

| Measure | What it sees | Source |
|---|---|---|
| **Perceptual: rendered census** | 8 rendered frames averaged into a 26×56 RGB fingerprint, as distance from the theme background; Pearson correlation between fingerprints | `EffectSimilarityCensusTests`, run in this audit for all 175 effects, both themes [V] |
| **Technical: structural fingerprint** | Cosine similarity of a vector built from the script: kind mix, motion mix, material mix, hue histogram, launch directions, spawn position mean/spread, live-particle curve, backdrop | Audit harness ([catalogue §1.1](HALO_EFFECT_CATALOG_119.md)) [V] |
| **Visual families** | Auditor's grouping of every Dark contact sheet into 11 families | [Catalogue §1.3](HALO_EFFECT_CATALOG_119.md) [O] |

Reference numbers for the original 119 (7,021 pairs):

| | Max | p99 | p95 | Median pair | Median nearest neighbour | Effects whose NN > 0.85 |
|---|---:|---:|---:|---:|---:|---:|
| Census, Dark | 0.914 | 0.815 | 0.695 | 0.098 | 0.765 | 23 |
| Census, Light | 0.989 | 0.942 | 0.880 | 0.204 | 0.863 | 61 |
| Structural | 0.996 | 0.931 | 0.876 | — | — | — |

The census reproduces the ceilings recorded in the expansion plan (Dark 0.914 `cheers`↔`gold_star`, Light 0.989 `comet`↔`alpine_gust`) [V].

### 1.1 The census agrees with the eye in Dark, not in Light

- **Dark [V]:** pairs inside one visual family average **0.404** correlation; pairs across families average **0.108**. 13 of the 15 most alike original pairs are both in the *Centre-glyph halo* family. The Dark census is a good detector of compositional sameness.
- **Light [V/O]:** inside-family 0.352 vs across 0.269 — barely separated. The top Light pairs (`comet`, `alpine_gust`, `magic_wand`, `rocket_launch`, `star_shower`, `music_vibe`) share the same navy "night window" veil and little else; on the renders they are a comet, a blizzard, a wand trail, a rocket and a meteor shower. **The Light gate measures the veil, not the effect.** Wave A's median Light NN is 0.94, which is about the veil too.

### 1.2 Technical vs perceptual: they disagree often, and that is useful

| Case | Example pairs | Structural | Dark census | Reading of the renders [O] |
|---|---|---:|---:|---|
| **Technically alike, perceptually distinct** (healthy reuse) | `silly_honk`↔`pizza_party` | 0.978 | 0.14 | Both are "glyph + confetti burst"; one is a clown with streamers centre, the other pizza slices flung radially. Different enough |
| | `pinata`↔`ribbon_cut` | 0.977 | 0.09 | Swinging piñata vs ribbon across the screen |
| | `constellation`↔`aurora` | 0.993 | 0.37 | Same star field + backdrop ingredients; the heart constellation vs curtains are unmistakable |
| **Perceptually alike, technically different** (convergent look) | `lightning`↔`alpine_gust` | 0.803 | 0.901 | After the bolt, lightning is dark-blue sky with slanted streaks — as is the blizzard |
| | `ring_sparkle`↔`ninja_vanish` | 0.828 | 0.876 | A false positive: both put a bright white mass at centre (diamond flare vs smoke cloud). Different on sight |
| **Alike on both** (real repetition risk) | see §2 | > 0.90 | > 0.75 | |

[O] Conclusion: sharing modules does *not* predict looking alike, and the census alone over-reports Light and under-reports motion. Governance needs both measures plus a human look ([Guidelines §3](HALO_EFFECT_DIVERSITY_GUIDELINES.md)).

## 2. Repetition risks in the original 119

### 2.1 The dominant template: Centre-glyph halo (45 of 119)

[O, corroborated by census] The single largest source of sameness. Recipe: one emoji in the middle → a radial `glow` behind it (warm gold, rose or violet) → a short spray of `spark`/`star`/`heart`/`confetti` → optional ring pulse → fade. It accounts for 38% of the original catalogue, 44% of Wave A and 36% of Wave B.

Census-confirmed tight cluster inside this family (Dark correlation, all ≥ 0.86) [V]:

| Pair | Dark | Pair | Dark |
|---|---:|---|---:|
| `cheers`↔`gold_star` | 0.914 | `cheers`↔`fist_bump` | 0.898 |
| `cheers`↔`love_lock` | 0.880 | `steam_puff`↔`blush` | 0.879 |
| `love_letter`↔`love_lock` | 0.877 | `blush`↔`gold_star` | 0.877 |
| `cheers`↔`cuddle_bear` | 0.876 | `steam_puff`↔`cheers` | 0.872 |
| `warm_bowl`↔`housewarming` | 0.872 | `gold_star`↔`love_lock` | 0.868 |
| `thank_you`↔`gold_star` | 0.866 | `steam_puff`↔`gold_star` | 0.862 |

On the contact sheets [O] these effects differ mostly in **which emoji sits in the middle and the tint of the glow** — the D1 (hero) and D5 (palette) dimensions only. By the risk classes in the [guidelines](HALO_EFFECT_DIVERSITY_GUIDELINES.md) the tightest of them (`cheers`, `gold_star`, `cuddle_bear`, `blush`, `thank_you`) are **R2 variants** of one another: they differ in rhythm details and sound, which is why they are not R3. They are fine as shipped; the risk is the template's share of future waves.

### 2.2 Other repeated configurations [V/O]

| Configuration | Effects | Note |
|---|---|---|
| Glyph + confetti crash after a build | `birthday_cake`↔`drumroll` (Dark 0.852, struct 0.934), `flower_bouquet`↔`drumroll` (0.762, 0.947) | Same "pause → burst → confetti fall" curve at centre |
| Heart cluster bloom at centre | `cupid_arrow`↔`love_lock` (0.784, 0.969), `love_letter`↔`cupid_arrow` (0.786, 0.929), `love_letter`↔`love_lock` (0.877) | Three love effects end on the same picture |
| Violet ring vortex | `portal`↔`black_hole` (0.769, **0.996**), `crystal_aura`↔`portal` (0.844, 0.929) | Siblings: hex gates vs event horizon vs crystal ball, same violet rings |
| Warm vessel + rising steam | `warm_bowl`↔`housewarming` (0.872, 0.922), `cozy_steam` | Three "cosy" effects share composition and smoke |
| Mint/teal breathing halo | `get_well_soon`↔`zen_lotus` (0.845, 0.933) | Same calm pulse, different glyph |
| Storm sky | `rain`↔`lightning` (0.879, 0.918) | Lightning ends as rain — a deliberate sibling |
| Falling foliage | `cherry_blossom`↔`autumn_leaves` (0.751, 0.901) | Different plate shapes and palettes; acceptable siblings |

### 2.3 Effects differing primarily by colour or scale

[O] No original effect is a pure recolour of another (no R3 in the original 119). The closest are the warm-halo group above, where the difference is glyph + tint + cue choice.

### 2.4 Overused techniques [V]

| Technique | Use in the original 119 | Why it matters |
|---|---|---|
| Edge `vignette` | **85 effects (71%)** | Frames most effects identically; hides composition differences |
| Backdrop veil | 67 effects (56%); in Light Mode it always renders as the same radial navy/violet "night window" | The main reason Light similarity is meaningless; makes Light Mode effects look alike |
| `glow` particle | 65 effects | The halo of the halo template |
| Upward drift as the main direction | 48 effects (40%) | "Things float up" is the default motion verb |
| `ballistic` motion | 84% of all particles | The richer motions (glide, gust, bezier, spring, orbit) are used sparingly |
| Warm palette (red/orange/yellow/rose) | 53% of coloured particles; green 6% | Warm gold is the house colour; greens and deep blues are rare |
| Sound: `harp` 28, `breeze` 24, `crystalChoir` 24, `padSwell` 23 effects | | The same four sounds carry a fifth of the catalogue's identity |

### 2.5 Underrepresented visual categories [O, from the family census and capability map]

| Missing or rare | Present today | Count |
|---|---|---:|
| Full-screen surfaces and textures (water surface, ink, fabric, glass, sand) | `aurora`, `ocean_wave`, `glitch_rain`, `fired_up` | 4 |
| Volumes (smoke/fog/cloud as a body, not puffs) | `ninja_vanish`, partially `morning_fog` | 1–2 |
| Growth and transformation (things that grow, crack, freeze, bloom, weave over time) | `freeze` (frost ferns), `spring_sprout` | 2 |
| Flocks and crowds with collective motion | none (butterflies/bats/fish move independently) | 0 |
| Liquids (pour, splash, drip with surface) | drawn approximations only | 0 |
| Optics (refraction, caustics, lens, distortion) | `prism_beam` (drawn beams), `coral_reef` (cones) | 0 simulated |
| Typography as material | text formation exists, but only for user messages | 0 effects |
| Camera language (zoom, focus pull, parallax move) | shake only | 0 |
| Light-Mode-native design | all designs are Dark-first, Light uses the veil | 0 |
| Green, teal and earth palettes | `lucky_clovers`, `glitch_rain`, `recharge`, `fireflies`, `spring_sprout` | few |

### 2.6 Missing simulation capabilities [V: absent from `EffectScript`]

Particle-particle interaction, force and flow fields, fluids, growth, accumulation and persistent surfaces, post-process passes, camera. Details and a plan are in the [Multi-Engine Architecture §1.4](HALO_MULTI_ENGINE_ARCHITECTURE.md).

## 3. Wave A and Wave B (56 effects after the original 119)

### 3.1 Census

| | Dark NN median | Dark NN max | Light NN median | Light NN max |
|---|---:|---:|---:|---:|
| Original 119 | 0.765 | 0.914 | 0.863 | 0.989 |
| Wave A (9) | 0.531 | 0.821 | 0.940 | 0.972 |
| Wave B (47) | 0.662 | 0.886 | 0.774 | 0.979 |

All 56 pass the existing gate [V]. By that measure the new effects are *more* distinct than the originals. The renders and structure tell a more mixed story.

### 3.2 Findings from renders and structure [O, with V where marked]

1. **Wave B is 100% emoji-led.** All 47 recipes contain glyph particles [V]; 17 are Centre-glyph halo effects. The template's share did not fall.
2. **Wave B is lower energy.** Median peak live particles 53, vs 73 for the originals [V]. Several renders are sparse to the point of reading as an emoji with a few specks: `dino_stomp`, `banana_slip`, `frog_hop`, `paper_planes`, `fairy_dust`, `facepalm`-like moments in `peekaboo`.
3. **Wave B rhythm is flat.** 33 of 47 (70%) are swell-release [V]; 16 use `padSwell` [V]. Few impacts, few builds.
4. **Concept-to-render gaps** — the expansion plan's "Look" column promises motion the recipe can't express, so the effect falls back to a static glyph:
   - `jackpot`: "three reels spin and lock" → a static slot-machine glyph in a halo, coins spill.
   - `chocolate_box`: "chocolates tumble into a heart box" → a heart-chocolate glyph with brown specks falling.
   - `waterfall`: "falling sheets of water, spray mist" → vertical streaks (reads as rain), a small rainbow and a landscape glyph.
   - `dino_stomp`: "three heavy steps, screen shake" → a dinosaur glyph walking along the bottom with faint puffs.
   - `in_the_zone`: "edges blur and narrow to a focused tunnel" → a ring around a brain glyph (there is no blur/vignette-narrowing capability).
5. **Most generic effect: `magic_mirror`.** It is the nearest neighbour of 6 of the 10 closest new pairs (`birthday_cake` 0.886, `time_warp` 0.883, `get_well_soon` 0.882, `ring_sparkle` 0.872, `ninja_vanish` 0.860, `jackpot` 0.856) [V]: a centred object in a cool halo with an orbiting arc.
6. **R2 pair: `care_package`↔`study_buddy`** (Dark 0.856, Light 0.805, both NN of each other) [V]: glyph in a warm halo with things floating out. Recommend redesigning one (e.g. `study_buddy` as pages flipping along a horizontal band) before Wave C.
7. **Technical twins in Wave B** (structural ≥ 0.95, perceptually distinct): `night_owl`↔`planet_rings`, `constellation`↔`aurora`, `moon_phases`↔`aurora`, `thunderstorm`↔`waterfall`, `honey_drip`↔`bee_buzz`. [O] Fine individually; they show the recipe vocabulary repeating itself (star field + glow + glyph + backdrop).
8. **Rendering anomaly to check:** `thunderstorm` shows a large flat grey disc in the upper left at ~60% of its duration, and `stormy` an olive disc behind its cloud. These look like unintended `orb`/`glow` artefacts rather than lightning. **Unverified as a bug** — flag for a visual check on device.

### 3.3 Retroactive risk classification of the 56 [R]

| Class | Effects |
|---|---|
| R0 Distinct | `blow_candles`, `paper_cranes`, `sun_after_rain`, `morning_fog`, `genie_lamp`, `lighthouse`, `umbrella`, `retirement`, `rainy_window`, `honey_drip`, `golden_fields`, `glow_forest`, `whale_song`, `constellation`, `finish_line`, `unicorn_dash`, `levitation`, `love_song`, `lovebirds`, `daydream`, `night_owl`, `brew_calm`, `kite_festival`, `summit`, `desert_heat`, `moon_phases`, `plot_twist`, `bullseye`, `peekaboo`, `stormy`, `thunderstorm`, `slow_sunday` |
| R1 Sibling | `baby_arrival` (balloons), `puzzle_piece` (halo), `planet_rings` (`full_moon`), `bee_buzz` (`butterflies`), `fairy_dust` (`magic_wand`), `love_potion` (`love_bubbles`), `jar_of_hearts`, `waterfall` (`rain`), `paper_planes`, `frog_hop`, `banana_slip`, `dino_stomp`, `miss_you`, `first_day`, `cheer_squad` |
| R2 Variant | `care_package`↔`study_buddy`, `magic_mirror`, `golden_ticket` (`thank_you` 0.864, `cheers` 0.852), `promotion` (`thank_you` 0.850), `jackpot`, `chocolate_box`, `proud_of_you`, `in_the_zone` |
| R3 Re-skin | none |

R2 items are candidates for a design pass, not removal. IDs stay stable; only the shows change (goldens updated deliberately).

## 4. Root causes

1. **One simulation model** (closed-form independent particles) makes every concept that needs fluid, growth, crowd or surface collapse into "particles on a path around a glyph" [V: `EffectScript.Particle`].
2. **Emoji is the cheapest hero.** Drawn heroes need renderer code (`trail` sub-shapes); an emoji needs one string. Recipes made this asymmetry stronger: a recipe can't add a drawn shape [V: `EffectRecipe` has no shape field beyond numeric `trail`].
3. **No timeline.** Rhythm is literal delays; recipes default to one swell [V].
4. **The gate averages time and is dominated by veils** [V: census source; §1.1].
5. **House style defaults** — veil, vignette, glow, warm gold — are applied by habit, so even distinct ideas end up framed the same way [V: §2.4 counts].
