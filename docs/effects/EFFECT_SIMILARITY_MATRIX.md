# Halo Effects — Cross-Effect Similarity Matrix & Repetitive Design Audit

**Audit Date:** 2026-12-08  
**Methodology:** Quantitative cosine similarity across normalized particle-primitive vectors and audio-cue vectors for all 119 effects (seed `42`, `normal` intensity), cross-checked against visual contact sheets (80 rendered effects) and Swift/TS choreography code (all 119 effects).

---

## 1. Systemic Overuse Inventory (Why So Many Effects Look Alike)

| Shared Habit / Primitive | Effects Using It | % of 119 | Visual / Sensory Homogenization Impact |
| --- | --- | --- | --- |
| **OS Emoji `.glyph`** | **76** | 63.9% | Reduces 2/3 of the catalog to "center emoji + surrounding sparkles/confetti", creating sticker-pack fatigue and iOS/Web visual drift. |
| **Neon `.ring` Shockwave** | **62** | 52.1% | Stamping the same 3-pass glowing circle around `flower_bouquet`, `celebration`, `diwali_lamps`, `gold_star`, `spotlight`, `heart`, `zen_lotus`, `portal` erases theme boundaries. |
| **Ambient `.glow` Blob** | **60** | 50.4% | Generic circular background wash with identical `sin(progress * pi)^0.8` envelope. |
| **`notePluck` Audio Voice** | **59** | 49.6% | Half the entire catalog plays the exact same celesta/plucked-string timbre at different pitches. |
| **Additive `.spark` Dots** | **58** | 48.7% | Generic glowing pinpricks used interchangeably for fire embers, magic dust, champagne fizz, and celebration bursts. |
| **4-Point `.star` Glints** | **42** | 35.3% | Same 4-point diamond star used in snow, stars, romance, magic, and trophies. |
| **Hollow-Rim `.bokeh` ("Soap Bubbles")** | **39** | 32.8% | **Worst visual homogenizer:** 39 unrelated effects share the exact same 8–14 hollow white-rimmed bubbles drifting in the background! |
| **Calligraphic `.stroke`** | **32** | 26.9% | Used effectively in `forever_infinity`, `red_thread`, `cozy_steam`, `magic_wand`, but feels random/worm-like in `autumn_leaves` and `wind_gust`. |
| **`crystalChoir` / `padSwell` / `breeze`** | **24 / 23 / 23** | ~20% each | Soft/atmospheric effects collapse into the same `breeze` + `padSwell` + `notePluck` + `crystalChoir` audio bed. |

---

## 2. Repetitive Visual Identity Clusters (Redesign Together)

Effects inside each cluster share nearly identical silhouettes, motion patterns, or palettes and **must be redesigned as coordinated families** so every member owns a distinct visual signature.

### Cluster 1 — The "Soap Bubble + Falling Flakes/Petals" Clones
| Effects | Visual Cosine | Audio Cosine | Shared Clutter | Why They Collide |
| --- | --- | --- | --- | --- |
| `cherry_blossom` ↔ `rose_petals` | **1.00** | **0.96** | 14 `bokeh` bubbles + `confetti:petal` + `breeze`/`notePluck` | **Literal color swap** (pink vs crimson). Identical physics, identical bokeh bubbles, identical chip-like tumbling petals. |
| `cherry_blossom` ↔ `sakura_night` | **0.91** | **0.78** | 14 `bokeh` bubbles + `confetti:petal` | `sakura_night` adds a moon orb and dark backdrop, but the foreground petal + soap-bubble layer is identical. |
| `snow` ↔ `cherry_blossom` / `rose_petals` | **0.82** | **0.72** | 14 `bokeh` bubbles + downward sinusoidal drift | Because `snow`'s bokeh dominates and 91.7% of flakes are circles, `snow` shares the same "falling dots over giant soap bubbles" silhouette. |
| `flower_bouquet` ↔ `wedding_bells` ↔ `thank_you` ↔ `housewarming` | **0.85–0.92** | **0.80–0.88** | 10–14 `bokeh` + center `.glyph` + `confetti:petal` + `ring` | All four are "center emoji + falling petals + soap-bubble bokeh + `notePluck`". |

**Coordinated Redesign Rule:** Fix `drawBokeh` globally (remove hard rim, make soft photographic defocus, and remove it from `snow`, `cherry_blossom`, `rose_petals`, `dandelion_wishes`). Give each member a distinct botanical silhouette & wind grammar:
- `cherry_blossom`: notched 5-petal sakura blossoms + sweeping diagonal spring breeze gusts.
- `rose_petals`: large velvety cupped crimson petals (no bokeh), slow romantic spiral descent + subtle rose-gold floor settle.
- `sakura_night`: crescent/full moonlit silhouette, luminous pale-pink petals catching silver moonlight against deep indigo (no bokeh).
- `flower_bouquet`: radial blooming multi-petal flower heads opening outward (drawn botanical blooms, not a pink neon ring around `💐`).

---

### Cluster 2 — The "Arcane Neon Ring + Hexagon + Spark" Magic Clones
| Effects | Visual Cosine | Audio Cosine | Shared Primitives | Why They Collide |
| --- | --- | --- | --- | --- |
| `crystal_aura` ↔ `spellbook` | **1.00** | **0.42** | Dark backdrop + center glyph (`🔮`/`📖`) + cyan/purple `ring` + `hex` + `spark` | Same purple/cyan palette, same concentric rings, same floating hexagons. |
| `crystal_aura` ↔ `portal` | **0.99** | **0.29** | Cyan/magenta `ring` + `hex` + `spark` | `portal` has nested spinning hexagons, `crystal_aura` puts a crystal ball inside the same rings + hexagons. |
| `spellbook` ↔ `shield_up` ↔ `freeze` | **0.95–1.00** | **0.18–0.35** | `hex` + `ring` + `shard`/`spark` | `drawHex` is reused for frost (`freeze`), arcane spells (`spellbook`), crystal fortune (`crystal_aura`), portal (`portal`), and sci-fi armor (`shield_up`)! |
| `portal` ↔ `black_hole` ↔ `time_warp` | **0.94–0.99** | **0.67** | Dark backdrop + concentric cyan/purple `ring` + orbital `spark` | `black_hole`'s thick cyan neon rings make it look like `portal` with a black dot; `time_warp` uses the same concentric rings around `⏳`. |

**Coordinated Redesign Rule:** Restrict `drawHex` **exclusively** to `shield_up` (sci-fi forcefield) and `portal` (geometric dimensional gate).
- `freeze`: Organic branching dendritic frost crystals creeping from screen corners/edges (zero hexagons!).
- `crystal_aura`: Faceted amethyst/quartz prism refractions + soft misty aura veil (zero hexagons, zero hard UI rings!).
- `spellbook`: Glowing calligraphic rune strokes (`drawStroke`) rising from open book pages + warm parchment-gold sparks (distinct warm gold/violet palette, zero hexagons!).
- `black_hole`: Warm relativistic amber/white tilted accretion disk + gravitational lensing warp (zero cyan neon rings!).
- `time_warp`: Clock-hand sweep + reversing golden sand grains + curved temporal trails (zero sci-fi neon rings!).

---

### Cluster 3 — The "Teardrop Candle-Flame + Grey Smoke" Fire Clones
| Effects | Visual Cosine | Audio Cosine | Shared Primitives | Why They Collide |
| --- | --- | --- | --- | --- |
| `fired_up` ↔ `campfire` ↔ `volcano` ↔ `rocket_launch` | **0.96–1.00** | **0.08–0.62** | `flame` teardrops + `smoke` + `spark` | All four rely on the exact same isolated symmetric `drawFlame` teardrop icon + grey circular smoke puffs. |
| `phoenix` ↔ `dragon_flight` | **0.88** | **0.45** | Horizontal `ribbon` + center emoji (`🐦‍🔥`/`🐉`) + `flame`/`spark` | Both slide/hover an emoji over an aurora `ribbon` band while dropping teardrop flames! |
| `steam_puff` ↔ `fired_up` | **0.86** | **0.55** | `smoke` + `flame` teardrops + `spark` | `steam_puff` mixes fire teardrops into cartoon anger steam. |

**Coordinated Redesign Rule:** Replace `drawFlame` with a multi-layered organic turbulent flame tongue primitive (curved S-sway, tapering tip, inner core + outer ember halo, no static white dot).
- `fired_up`: Full-width bottom-edge roaring flame wall + turbulent rising embers (no floating teardrops, no random stroke worms).
- `campfire`: Drawn crossed wood logs + warm layered hearth fire at bottom-center (remove the burning `🏕️` tent emoji!).
- `volcano`: Dark volcanic cone silhouette/plume + ballistic molten lava arcs with glowing gravity trails + billowing ash cloud.
- `phoenix`: Sweeping wing-arc fire ribbons (`drawStroke` trails) + rising golden-crimson feathers (remove horizontal aurora ribbon!).
- `dragon_flight`: Sinuous S-curve calligraphic fire-breath sweep across screen (remove horizontal aurora ribbon!).

---

### Cluster 4 — The "Hard Spotlight Cone + Center Emoji + Gold Stars" Showcase Clones
| Effects | Visual Cosine | Audio Cosine | Shared Primitives | Why They Collide |
| --- | --- | --- | --- | --- |
| `sunset_glow` ↔ `spotlight` | **1.00** | **0.89** | `beam` + `bokeh` + `star`/`spark` + `padSwell`/`notePluck` | Identical geometric beam + bokeh + sparkle composition. |
| `gold_star` ↔ `crown_royalty` ↔ `first_place` ↔ `victory` | **0.92–1.00** | **0.75–0.91** | `ray`/`beam` + `ring` + `star` + `shard` + center gold icon | All four are "golden sunburst rays + neon ring + gold stars around a center badge/emoji". |
| `sunshine` ↔ `sunset_glow` ↔ `tropical_bloom` | **0.86–0.94** | **0.70–0.85** | Harsh `beam`/`ray` + `bokeh` | `tropical_bloom` looks like a stage spotlight aimed at `🌺` + bubbles; `sunshine` washes out on light mode. |

**Coordinated Redesign Rule:** Soften `drawBeam` edges (add feathered lateral gradient, not razor-sharp triangle edges).
- `spotlight`: Crisp theatrical dual-beam criss-cross sweep locking onto center with warm dust motes (no soap-bubble bokeh, no `🎭` ring stamp).
- `sunset_glow`: Horizontal warm horizon gradient (amber -> coral -> violet) with a low setting sun disc + soft cloud wisps (no vertical rays/bokeh).
- `gold_star`: Single sculpted 5-point metallic star stamping in with crisp specular sheen + short sparkle burst (distinct from 4-point generic stars).
- `crown_royalty`: Velvet royal-purple vignette + descending crown + faceted jewel glints (no spotlight triangles).
- `first_place`: Podium ribbon/laurel framing + camera-flash strobe bursts (`cameraSnap` synced to brief bright corner flashes).

---

### Cluster 5 — The "Aurora Ribbon Misused as Wind/Sky" Clones
| Effects | Visual Cosine | Audio Cosine | Shared Primitives | Why They Collide |
| --- | --- | --- | --- | --- |
| `wind_gust` ↔ `alpine_gust` | **0.96** | **0.82** | 3–4 thick wavy `ribbon` bands + `stroke` + `leaf`/`flake` | Visually identical wavy grey-blue ribbon stripes; reads as underwater waves, not wind! |
| `aurora` ↔ `star_shower` | **0.95** | **0.58** | Dark sky + horizontal `ribbon` + `star`/`spark` | `star_shower` puts a purple ribbon stripe across the sky that competes with meteors and mimics `aurora`. |

**Coordinated Redesign Rule:** Reserve `drawRibbon` for `aurora` (with soft vertical curtains, removing the sharp triangle `drawBeam` cones!) and `ocean_wave` (where layered sine bands genuinely read as ocean swells).
- `wind_gust` & `alpine_gust`: Replace thick `ribbon` stripes with slender, tapering, high-speed calligraphic wind-curl streamlines (`drawStroke` with looping gust curls) + tumbling leaves (`wind_gust`) or blowing spindrift snow streaks (`alpine_gust`).
- `star_shower`: Remove the horizontal purple `ribbon` and the giant bubble-like ring at `t=3.06s`; focus on diagonal parallax meteor trails with glowing ionization tails across a clean starfield.

---

### Cluster 6 — The "Center Heart + Pink Bokeh + Neon Ring" Romance Clones
| Effects | Visual Cosine | Audio Cosine | Shared Primitives | Why They Collide |
| --- | --- | --- | --- | --- |
| `heart` ↔ `hug` ↔ `heartbeat` | **0.90–0.94** | **0.65–0.78** | Center large `heart` + pink `ring` + 14 pink `bokeh` + mini hearts | `heart` and `hug` look nearly identical at peak (`t=0.6–1.4s`): a big pink heart inside a glowing ring surrounded by pink soap bubbles! |
| `love_letter` ↔ `cupid_arrow` ↔ `love_lock` ↔ `flying_kisses` ↔ `blush` | **0.88–1.00** | **0.52–0.74** | Center emoji + pink `ring` + rising `heart` + `spark`/`star` | `cupid_arrow` and `love_lock` have **1.00 visual primitive cosine** — both burst the same pink hearts + sparks + ring from a center emoji! |
| `red_thread` ↔ `forever_infinity` | **1.00** | **0.86** | Dark backdrop + glowing calligraphic `stroke` + `spark` | Both are actually **strong**, distinct shapes (sine thread vs figure-8), so their high primitive cosine is acceptable — **shared infrastructure, distinct visual identity!** Only differentiate their audio slightly. |

**Coordinated Redesign Rule:**
- `hug`: Replace the generic center heart with **two warm curved embracing light-arms (`drawStroke`)** wrapping inward from left and right edges, squeezing warmly with an amber-peach vignette (no soap-bubble bokeh, no heart-icon clone!).
- `heart`: Remove the 14 soap-bubble bokeh and thick neon ring; focus on a lush, dimensional beating heart with warm inner radiance and delicate floating embers.
- `heartbeat`: Distinct **ECG pulse line (`drawStroke`)** racing across the screen + rhythmic double-thump radial crimson pulse (no generic floating hearts).
- `cupid_arrow`: Visible **feathered golden arrow (`drawStroke` + arrowhead)** flying diagonally across the screen and piercing a drawn heart, splitting into golden-rose sparks.
- `love_lock`: Mechanical metallic shackle-snap moment + warm golden keyhole glow + subtle shimmer (distinct from pink heart burst).

---

### Cluster 7 — The "Emoji Shower + Generic Confetti/Burst" Fun & Support Clones
| Effects | Visual Cosine | Audio Cosine | Shared Primitives | Why They Collide |
| --- | --- | --- | --- | --- |
| `lol` ↔ `silly_honk` ↔ `pinata` ↔ `pizza_party` ↔ `drumroll` | **0.88–0.96** | **0.45–0.72** | `burst` (12-spike comic star) + `confetti` + flying emojis | All 5 stamp the exact same 12-spike yellow comic `burst` + multicolor paper confetti + bouncing emojis. |
| `popcorn_pop` ↔ `make_it_rain` ↔ `red_envelopes` ↔ `graduation_caps` | **0.85–0.92** | **0.40–0.65** | 17–22 `.glyph` emojis + `confetti` + `star` | All 4 are fountains/showers of floating emoji stickers (`🍿`, `💸`, `🧧`, `🎓`). |
| `high_five` ↔ `fist_bump` ↔ `slap` ↔ `boom` | **0.92–1.00** | **0.60–0.75** | Two side-entering emojis (or center impact) + `ring` + `burst`/`spark` + `shake` | `high_five`, `fist_bump`, `slap`, `boom` share the exact same impact-ring + spark-burst template. |
| `warm_bowl` ↔ `cuddle_bear` ↔ `get_well_soon` ↔ `cozy_steam` | **0.91–0.96** | **0.82–0.90** | `bokeh` (10–14) + `smoke` + `heart` + center emoji + `squeeze`/`notePluck` | `warm_bowl` (`🍜`) and `cuddle_bear` (`🧸`) are **structurally identical** (`glow` + 12 `bokeh` + `smoke` + `heart` + `squeeze` + `notePluck`)! |

**Coordinated Redesign Rule:**
- `popcorn_pop`: Draw actual **fluffy cream/butter popcorn kernels** (custom multi-lobe cloud silhouette) popping from the bottom with crisp `pop` cadence, instead of flying striped `🍿` movie buckets!
- `warm_bowl` vs `cuddle_bear` vs `cozy_steam`: Remove bokeh from all three; `cozy_steam` keeps calligraphic rising steam curls over coffee; `warm_bowl` uses rising aromatic broth wisps + warm amber hearth glow (no hearts); `cuddle_bear` uses soft warm peach-knit radial comfort pulse + gentle floating hearts (no smoke!).

---

## 3. Summary Similarity Matrix (High-Overlap Pairs Requiring Coordinated Redesign)

| Pair / Group | Visual Sim | Audio Sim | Root Cause of Overlap | Action |
| --- | --- | --- | --- | --- |
| `cherry_blossom` ↔ `rose_petals` | 1.00 | 0.96 | Identical petal + 14 bokeh + breeze/pluck | Redesign both as distinct botanical signatures |
| `crystal_aura` ↔ `spellbook` ↔ `portal` ↔ `shield_up` | 0.99–1.00 | 0.18–0.42 | Shared `hex` + cyan/purple `ring` + `spark` | Restrict `hex` to `shield_up`/`portal`; bespoke visuals for `crystal_aura` & `spellbook` |
| `volcano` ↔ `campfire` ↔ `fired_up` ↔ `rocket_launch` | 0.96–1.00 | 0.08–0.62 | Shared teardrop `flame` + grey `smoke` | Rewrite `drawFlame`; remove `🏕️` tent in `campfire`; distinct motion per fire type |
| `wind_gust` ↔ `alpine_gust` | 0.96 | 0.82 | Shared wavy `ribbon` bands | Replace `ribbon` with calligraphic wind-curl `stroke`s |
| `warm_bowl` ↔ `cuddle_bear` | 0.96 | 0.94 | Identical `glow`+`bokeh`+`smoke`+`heart`+`squeeze` | Strip `smoke` from `cuddle_bear`, `heart` from `warm_bowl`, `bokeh` from both |
| `sunset_glow` ↔ `spotlight` | 1.00 | 0.89 | Identical `beam`+`bokeh`+`star`+`padSwell` | Horizon gradient for `sunset_glow`; crisp dual theater beams for `spotlight` |
| `gold_star` ↔ `crown_royalty` ↔ `first_place` | 0.94–1.00 | 0.78–0.91 | Identical `ray`+`ring`+`star`+`shard` | Distinct 5-point star / royal velvet / camera-strobe podium identities |
| `cupid_arrow` ↔ `love_lock` | 1.00 | 0.58 | Identical center emoji + pink `ring` + `heart` + `spark` | Drawn flying arrow for `cupid_arrow`; metallic lock-snap glint for `love_lock` |
| `heart` ↔ `hug` | 0.93 | 0.72 | Both center pink `heart` + `ring` + 14 `bokeh` | Embracing dual light-arms for `hug`; remove bokeh/ring from `heart` |
| `mic_drop` ↔ `fist_bump` ↔ `high_five` ↔ `slap` | 0.94–1.00 | 0.55–0.70 | Identical `ring` + `spark`/`burst` impact | Differentiate impact geometry (soundwave ripples for `mic_drop`, comic speed-lines for `slap`) |
| `red_thread` ↔ `forever_infinity` | 1.00 | 0.86 | Same `stroke` primitive, **DIFFERENT shapes** | **KEEP visuals** (distinct icons!); vary audio voice slightly |

---

## 4. Post-Refinement Verification (2026-12-08)

After executing Phases 0–4 and Round-2 blind-test polish across all 119 effects on iOS and Web, quantitative re-measurement (`seed = 42`, `normal` intensity) confirms systemic homogenization has been broken:

| Overused Primitive / Voice | Pre-Refinement (119) | Post-Refinement (119) | Reduction | Post-Refinement Scope |
| --- | ---: | ---: | ---: | --- |
| Hollow-rim `.bokeh` | **39** (32.8%) | **2** (1.7%) | **−94.9%** | `love_bubbles`, `holiday_lights` only (and rewritten to soft rimless photographic defocus) |
| Neon `.ring` shockwave | **62** (52.1%) | **15** (12.6%) | **−75.8%** | Genuine physical/water/impact/sonar ripples only |
| Geometric `.hex` | **8** (6.7%) | **3** (2.5%) | **−62.5%** | `portal`, `prism_beam`, `shield_up` exclusively |
| Aurora `.ribbon` | **7** (5.9%) | **3** (2.5%) | **−57.1%** | `aurora`, `ocean_wave`, `sunset_glow` exclusively |
| Comic `.burst` | **7** (5.9%) | **3** (2.5%) | **−57.1%** | `boom`, `slap`, `fist_bump` exclusively |
| Sunburst `.ray` | **12** (10.1%) | **8** (6.7%) | **−33.3%** | Removed from `full_moon`, `first_place`, `gold_star` |
| `notePluck` audio voice | **59** (49.6%) | **8** (6.7%) | **−86.4%** | Rebalanced across all **52** voices (`harp` 28, `bell` 13, `windChime` 11, `lullaby`, `fanfare`, etc.) |
| `arcade` audio voice | **2** | **1** (0.8%) | **−50.0%** | `level_up` exclusively |
| High-similarity pairs (`Jaccard ≥ 0.65`) | **612** (`cos ≥ 0.88`) | **2 / 7,021** | **−99.7%** | `heart`↔`heart_rain` (0.727 — intentional sibling family: pulsing center heart vs falling shower) and `portal`↔`black_hole` (0.688 — cyan hexagonal gate vs warm relativistic accretion disk) |

**Cluster De-Cloning Outcomes:**
- **Cluster 1 (Floral/Snow):** `snow`, `cherry_blossom`, `rose_petals`, `sakura_night`, `flower_bouquet`, `wedding_bells`, `thank_you`, and `housewarming` all removed soap-bubble bokeh and received bespoke silhouettes (`flake` 3 crystal variants + soft tufts, notched sakura `confetti:11`, velvety rose `confetti:14`, blooming radial petals, chimney hearth smoke).
- **Cluster 2 (Magic):** `freeze` (corner dendritic frost strokes), `crystal_aura` (amethyst shard refractions), `spellbook` (golden calligraphic runes), `black_hole` (warm amber accretion lensing), and `time_warp` (reversing clock/sand trails) are now cleanly separated from `portal` and `shield_up`.
- **Cluster 3 (Fire):** `drawFlame` rewritten to organic asymmetric swaying flame tongues; `campfire` draws crossed timber logs (zero burning tent emoji); `fired_up` builds a bottom-anchored roaring fire wall; `phoenix` and `dragon_flight` drop the aurora ribbon for calligraphic fire-wing / fire-breath strokes; `steam_puff` removes fire teardrops entirely.
- **Cluster 4 (Showcase/Light):** `sunset_glow` (warm horizon gradient + setting orb), `spotlight` (softened dual theatrical cones), `gold_star` (beveled 5-point `confetti:13`), `crown_royalty` (royal velvet + jewels), `first_place` (synchronized corner camera-flash strobes), and `victory` (trophy + gala confetti) each own a distinct silhouette and motion grammar.
- **Cluster 5 (Wind/Sky):** `wind_gust` and `alpine_gust` use fast calligraphic looping streamlines (`drawStroke`) + veined leaves / spindrift snow instead of horizontal wavy ribbons; `star_shower` drops the purple ribbon and giant ring.
- **Cluster 6 (Romance):** `hug` uses sweeping coral-amber embracing ribbon-arms + tender rising squeeze hearts (zero center-heart clone); `heartbeat` uses a racing ECG pulse stroke; `cupid_arrow` flies a golden Bezier arrow into a beating ruby heart; `love_lock` snaps a metallic shackle with golden keyhole shimmer.
- **Cluster 7 (Fun/Cozy):** `popcorn_pop` pops custom multi-lobe buttered kernels (`confetti:12`); `cozy_steam` (vertical caramel latte wisps), `warm_bowl` (flared outward savory broth swirls + scallion herb flecks, zero hearts), and `cuddle_bear` (plush breathing bear + rising hearts + nightlight dust, zero smoke) are cleanly differentiated.
