# Halo Effects — Creative Roadmap for Effects 120–200

Part of the [Effect Diversity Audit](HALO_EFFECT_DIVERSITY_AUDIT.md). Date: 2026-12-08. Baseline `41bf96de`.

Labels: **[V]** verified; **[O]** observation; **[R]** recommendation. Nothing in this document is built.

## 0. Starting point: 56 of the 81 slots are already filled

The brief asks for a roadmap for the "remaining 81" effects after 119. At the baseline commit the iOS registry already holds **175** effects [V]:

- Wave A: 9 hand-written (`ExpandedG.swift`).
- Wave B: 47 recipes (`EffectRecipes.json`).
- Wave C (`seasons`, 25 effects): planned in the [expansion plan](../expansion/HALO_EFFECTS_EXPANSION_PLAN.md), not built. The `seasons` category and the 8 × 25 shape were decided on 2026-12-08 and are kept here.

So this roadmap has three parts: fix what was built (§1), redesign the last 25 so they add capability rather than permutations (§2), and seed the 200 → 500 run (§3).

## 1. Effects 120–175: design passes on what exists [R]

From the [Similarity Report §3](HALO_VISUAL_SIMILARITY_REPORT.md). IDs, emoji and sentences stay; only the shows change (goldens updated on purpose). Each pass uses a capability the effect's concept already implies.

| Effect | Problem (from renders) | Design pass | Needs |
|---|---|---|---|
| `jackpot` | Reels don't spin; static glyph in halo | Three drawn reels scroll (vertical tiling strip with motion blur) and lock one by one on beats; coin fountain on the third | Named shape `reel` + timeline beats |
| `chocolate_box` | Glyph + brown specks | Foil-wrapped chocolates (foil material) tumble on bezier paths into a drawn heart box that closes | Shapes `chocolate`, `heartBox`; bezier in recipes |
| `waterfall` | Reads as rain | A continuous sheet: dense streak curtain with a lip at the top, spray *volume* at the base, mist drifting sideways | Field & Flow (mist advection) or a `sheet` generator |
| `in_the_zone` | Ring around a glyph | The edges of the screen genuinely blur and darken inward, leaving a sharp centre | Light & Surface: radial blur/vignette-narrowing post pass |
| `dino_stomp` | Sparse | Three impacts: screen shake, ground-line dust *billows*, cups/objects hop on each stomp | Shakes + billow + bounce motion in recipes |
| `care_package` / `study_buddy` | R2 pair (Dark 0.856) | Keep `care_package` as is; rebuild `study_buddy` as a horizontal band of pages flipping (paper material) with ideas rising as small lit bulbs | Shapes `page`, `bulb` |
| `magic_mirror` | Generic: NN of six effects | Mirror surface ripples outward (ring height field) and reflects a flipped copy of the particles above it | Field & Flow (ripple) + mirror transform |
| `golden_ticket`, `promotion`, `proud_of_you` | Centre-glyph halo, close to `thank_you`/`cheers` | `golden_ticket`: ticket flips in 3-D toward the camera (scaleX flip + foil glint, per plan); `promotion`: progress bar fills then a ladder of steps climbs; `proud_of_you`: medal swings on its ribbon (pendulum) | Shapes; pendulum (spring) motion |
| `thunderstorm`, `stormy` | Grey/olive disc artefact (unverified as bug) | Check on device; if confirmed, fix the stray orb/glow | — |

## 2. Effects 176–200: the 25 `seasons` effects, redesigned

### 2.1 Design brief for this wave

Using the [guidelines](HALO_EFFECT_DIVERSITY_GUIDELINES.md) catalogue-level rules:

- **Zero Centre-glyph halo effects** in this wave (the template already holds 66 of 175).
- **Glyph heroes ≤ 40%**: hero is a drawn shape, a surface or a pattern wherever possible.
- **Every effect adds or exercises a capability** that has ≤ 2 users today. The capability gap list comes from [Similarity Report §2.5](HALO_VISUAL_SIMILARITY_REPORT.md) and [Multi-Engine §1.4](HALO_MULTI_ENGINE_ARCHITECTURE.md).
- **Rhythm mix**: impacts, builds, pulsed and sustained all present.
- IDs and emoji are those already checked for uniqueness in the expansion plan; the *looks* change.

### 2.2 The 25

Columns follow the six identity dimensions. Tier: A standard recipe, B advanced recipe (needs schema v2 and/or a module), C native.

| # | ID | Emoji | Concept (D1 hero) | D2 motion verb | D3 driver / module | D4 composition | D5 palette | D6 rhythm | Tier | Creative rationale: what is new |
|---|---|---|---|---|---|---|---|---|---|---|
| 176 | `new_year_countdown` | 🎇 | Numerals 3·2·1 drawn as **fuses** that burn along their shape, then "0" ignites a crossette ring | burn along a path | Shape & Growth: propagation along a path; combustion + ember | centre, large type | white-gold on black | pulsed ×3 → impact | B | Fire that *travels* (today fire only stands or falls); type as material |
| 177 | `lion_dance` | 🦁 | Drawn lion head leading a **segmented ribbon body** that follows its S-path | follow-the-leader | Organic motion: chain follow (each segment = the head's path with a time lag; closed-form) | traverse, S-curve | red, gold | drum-pulsed | B | First articulated creature; driven by drum beats |
| 178 | `mooncakes` | 🥮 | A mould **rosette pattern** grows outward from centre in relief, lantern light rakes across it | grow radially | Shape & Growth: radial-symmetry generator; light sweep (dust/beam) | centre, pattern | amber, cream | slow build, hold | B | Procedural ornament; avoids a third moon scene (`full_moon`, `good_night` exist) |
| 179 | `water_festival` | 💦 | Water **arcs** from both edges collide mid-air, break into droplets that **stick to the glass and run down** | splash, then run | Field & Flow (baked) + Environment (wet surface) | sides → centre → whole screen | clear, cyan, sun-white | impact → long trickle | B (baked) | First liquid with a surface; first persistent screen state |
| 180 | `spring_eggs` | 🥚 | Painted eggs wobble then **crack** along Voronoi seams; light spills from inside | wobble, shatter | Shape & Growth: Voronoi shatter; spring wobble | bottom row of eggs | pastel + gold light | tension → 3 cracks | B | First fracture simulation |
| 181 | `color_festival` | 🎨 | Bursts of coloured **powder volumes** collide and **mix colours** as they billow | billow, mix | Field & Flow: advected density with colour mixing (baked); billow material | full screen | saturated magenta, saffron, green, blue | bursts on beats → drift | B/C first | First colour-mixing volume; greens and blues the catalogue lacks |
| 182 | `eid_mubarak` | 🕌 | A gold **geometric star tessellation** draws itself across the sky; crescent glow; lanterns sway | draw, tile | Shape & Growth: tessellation generator; strokes | full-field pattern, crescent top | deep teal, gold | slow continuous build | B | Procedural tiling; respectful, non-figurative imagery |
| 183 | `menorah` | 🕎 | The shamash flame **travels** candle to candle; each lit flame raises the whole scene's warmth | hop along an arc | Timeline beats; combustion; Light: scene brightness accumulates | horizontal band, low | blue night → warm gold | 8+1 pulsed build | A (with timeline) | Light that accumulates; sibling of `blow_candles` (inverse story, R1 by design) |
| 184 | `sleigh_ride` | 🛷 | **Camera pans** across a 3-depth snowy landscape; sleigh crosses with a kicked-up snow trail | camera pan + parallax | Choreography: camera; depth layers; defocus snow | wide, horizon | moonlit blue-white | sustained glide | B | First camera move |
| 185 | `snowman` | ⛄ | Snow falls and **piles up** along the bottom, then rolls up into a snowman | settle, accumulate, assemble | Environment: accumulation (baked heightline); spring assemble | bottom-anchored, growing | white, cold blue, carrot orange | slow build → reveal | B (baked) | First accumulation |
| 186 | `holiday_cookies` | 🍪 | Cookie cutters **stamp shapes out** of a dough sheet that fills the screen; sugar sparkles on the cut edges | stamp, lift | Light & Surface: mask/cutout; foil sparkle | full-screen surface | dough beige, icing white, red | stamp ×4 | B | First cut-out/mask composition |
| 187 | `santa_cheer` | 🎅 | Rows of bells swing as a **pendulum wave** (phase drift makes travelling patterns) | coupled swing | Closed-form pendulums (spring/orbit maths) | horizontal rows | red, gold, white | rhythmic, evolving | A | Emergent pattern from simple physics |
| 188 | `wind_chimes` | 🎐 | Glass chimes sway; light passing through throws **moving caustic spots** across the screen | sway; caustics | Light & Surface: caustic field | top hang, light spills down | glass cyan, prism | gentle sustained | B/C | First refraction/caustic optics |
| 189 | `give_thanks` | 🦃 | Autumn leaves fall and **settle into a wreath** where they land, tiling as they arrive | fall → settle → tile | Environment: settle on target; glide | ring forming at centre-low | russet, amber, olive | long build → hold | B | Falling things that *stay*; contrast with `autumn_leaves` (they leave) |
| 190 | `beach_day` | 🏖️ | **Top-down shoreline**: a wave washes up the sand and recedes, leaving a wet sheen and foam lines | wash in/out | Field & Flow: 1-D height field shoreline | diagonal band | turquoise, sand, foam white | two swells | B/C | Top-down water; distinct from `ocean_wave` (side view) |
| 191 | `ice_cream` | 🍦 | A soft-serve **spiral** pipes up, then **melts**: viscous drips slide down | spiral up, drip | Shape & Growth: spiral generator; Field & Flow: viscous drip (baked) | centre-bottom → down | pastel pink, vanilla, mint | build → slow decay | B | First viscous liquid |
| 192 | `watermelon` | 🍉 | A blade **slices the screen**; the two halves of the frame slide apart; seeds pop out | cut, split | Light & Surface: screen split mask | whole frame | red, green, black seeds | single impact | B | The effect cuts the screen itself |
| 193 | `sweater_weather` | 🧣 | The screen border is **knitted row by row** into a cosy frame; a few leaves drift past | grow along rows | Shape & Growth: textile tessellation | edge frame | oatmeal, rust, forest green | steady build | B | First edge-frame composition; textile texture |
| 194 | `april_showers` | ☔ | Where drops land, **flowers grow** (branching stems, then buds open) | grow upward | Shape & Growth: L-system growth | bottom field | spring green, pink, yellow | rain → growth | B | First botanical growth; distinct from `spring_sprout` (pop-up tulips) |
| 195 | `pride_flag` | 🏳️‍🌈 | A full-width rainbow **cloth** ripples and billows in wind | ripple | Field & Flow: cloth-lite grid (baked) | full-width band | six-stripe rainbow | sustained wave | B (baked) | First cloth |
| 196 | `earth_day` | 🌏 | A dot-matrix **globe rotates**; a **flock** of birds circles it | rotate; flock | Geometry: projected point sphere; Field & Flow: boids (baked) | centre sphere + orbit | ocean blue, leaf green | sustained | B | First 3-D-projected geometry and first flock |
| 197 | `carnival` | 🪇 | Feathers, sequins and streamers burst **exactly on a samba pattern**; the screen sways with the groove | beat-synced bursts | Choreography: beat grid from the timeline; foil | multi-point bursts | hot pink, emerald, gold | pulsed (syncopated) | A (with timeline) | Rhythm as the identity |
| 198 | `apple_picking` | 🍎 | Apples drop, **bounce and roll** into a basket and stack | fall, bounce, roll | Field & Flow: collision with static shapes (baked) | top → basket bottom-right | red, green, wicker | staggered impacts | B (baked) | First collision with scenery |
| 199 | `dragon_boat` | 🛶 | Boats race across a water surface leaving **V-shaped wakes** that interfere; paddles hit on drum beats | race; wake | Field & Flow: wave interference (height field) | horizontal lanes | jade water, red/gold boats | drum-pulsed | B | First wave interference |
| 200 | `corn_maze` | 🌽 | A **maze generates** across the screen (top-down), then a light traces the solving path | carve; trace | Shape & Growth: maze generator + path trace | full-field grid | straw gold, green, warm light | build → reveal | B | Procedural structure as the show (experimental) |


### 2.3 What this wave changes in the catalogue

| Measure (Wave C vs Wave B) | Wave B | Wave C proposal |
|---|---|---|
| Centre-glyph halo effects | 17 of 47 | 0 of 25 |
| Effects whose hero is an emoji glyph | 47 of 47 | ≤ 6 of 25 (`lion_dance` uses a drawn head; glyphs only as accents) |
| New capabilities introduced | 0 (recipe interpreter only) | path propagation, articulated chain, radial ornament, liquid + wet surface, fracture, colour-mixing volume, tessellation, light accumulation, camera, accumulation, mask/cutout, pendulum wave, caustics, settle/tile, shoreline, viscous drip, screen split, edge knit, L-system growth, cloth, projected sphere, flock, beat grid, collision, interference, maze |
| Rhythm mix | 70% swell-release | all of pulsed, build, impact and sustained (see D6 column); no more than 6 swell-release |

### 2.4 Sequencing and fallback

The wave depends on modules that don't exist. Build them in the order that unlocks the most effects ([Scalability Plan §4](HALO_500_EFFECT_SCALABILITY_PLAN.md)):

| Sub-wave | Prerequisite | Effects |
|---|---|---|
| C1 | Schema v2: named shapes, timeline/beats, bezier/bounce in recipes | `menorah`, `santa_cheer`, `carnival`, `lion_dance`, `new_year_countdown` (fuse as traced stroke + ember) |
| C2 | Shape & Growth module | `mooncakes`, `eid_mubarak`, `spring_eggs`, `april_showers`, `sweater_weather`, `corn_maze`, `ice_cream` (spiral) |
| C3 | Field & Flow module (baked tracks) | `water_festival`, `color_festival`, `beach_day`, `pride_flag`, `dragon_boat`, `apple_picking`, `earth_day` |
| C4 | Environment + Light & Surface | `snowman`, `give_thanks`, `wind_chimes`, `holiday_cookies`, `watermelon`, `sleigh_ride` |

**Fallback if a module slips:** ship the sub-wave's effects only when their identity survives without the module. Acceptable fallbacks: `sleigh_ride` (parallax layers without camera), `give_thanks` (spring-to-target instead of settle), `menorah`, `santa_cheer`, `carnival`. Everything else waits; reaching 200 a release later is better than 15 more halo-and-spray effects. ([O] This trades schedule for the principle in the brief; the decision is the product owner's.)

## 3. Seeds for 200 → 500 [R]

Themes the brief lists that `seasons` doesn't reach. Each names the capability it would exercise; none is a commitment.

| Theme | Concept seeds | Capability |
|---|---|---|
| Energy & electromagnetism | Magnetic field lines snapping iron filings into shape; Tesla arcs that branch and seek the nearest point; a plasma globe that follows the touch-free centre | Field & Flow (field lines), branching growth |
| Cosmic & gravitational | Gravitational lensing warping the timeline behind it; a binary-star orbit flinging debris; a nebula forming from dust | Light & Surface distortion, baked n-body |
| Procedural geometry & fractals | A Koch-snowflake that grows its edges; a Mandelbrot zoom into a heart-shaped bulb; a Voronoi stained-glass window catching light | Shape & Growth, Light |
| Advanced optics | Soap-film interference colours; a prism that splits the timeline's own light; heat haze over a road | Light & Surface |
| Environmental transformation | The screen frosts over and a breath clears a circle; ink drops blooming in water; a sandstorm that erodes and reveals a word | Environment + Field |
| Fluid & organic | Murmuration that forms a heart; slime-mould paths finding the message; jellyfish with trailing tentacle physics | Boids, growth, chain physics |
| Reactive (deterministic inputs only) | Effects that respond to local time of day (sunrise vs night version), to Light vs Dark as a *design* rather than a veil, or to the message's length | Input-parameterised recipes; inputs fixed at script-build time so shows stay deterministic per device |
| Experimental | Typography that becomes the effect (letters of the sender's name rain, then assemble); a "glitch" that tears the screen into scanlines; silence-and-stillness pieces with one moving element | Text as material, post passes |

Gate every seed with the [guidelines](HALO_EFFECT_DIVERSITY_GUIDELINES.md) before it gets an ID.
