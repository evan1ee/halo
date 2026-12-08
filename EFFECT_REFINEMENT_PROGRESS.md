# Halo Effects — 3 × 100x Refinement Progress (All 119 Effects)

**Date:** 2026-12-08  
**Scope:** Complete execution ledger for **Phase 0** (6 shared engine primitives + layer-safety guard), **Phase 1** (18 Critical Tier-D redesigns), **Phase 2** (cluster de-cloning across Classics, Core Express, and Expanded Packs), **Phase 3** (remaining craft, Light-mode, and sensory upgrades), **Phase 4** (audio voice diversity + haptic restraint), and **Round-2 Blind-Test Visual Polish** across **iOS (`HaloDesignSystem`)** and **Web (`web/src/features/effects`)**.

---

## 1. Phase-Level Summary

| Phase | Scope | Status | iOS/Web Parity |
| --- | --- | --- | --- |
| **Phase 0 — Engine Primitives & Layer Safety** | `drawFront` `.smoke` support + `rendererLayerSafety` tests; rimless soft `drawBokeh`; 3-variant crystal + soft-tuft `.flake`; organic turbulent swaying `drawFlame`; 3-pass feathered `drawBeam`; Bezier `drawButterfly` & 3D radial `drawBalloon`; confetti shapes `11` (notched sakura), `12` (puffy buttered popcorn), `13` (beveled 5-pt gold star), `14` (velvet bloom petal). | **COMPLETE** | 100% |
| **Phase 1 — 18 Critical Tier-D Overhauls** | `snow`, `full_moon`, `campfire`, `fired_up`, `aurora`, `wind_gust`, `alpine_gust`, `cherry_blossom`, `rose_petals`, `butterflies`, `freeze`, `popcorn_pop`, `star_shower`, `sunshine`, `sparkles`, `tropical_bloom`, `flower_bouquet`, `diwali_lamps`. | **COMPLETE** | 100% |
| **Phase 2 — Cluster De-Cloning & Tier-B Wins** | Magic (`crystal_aura`, `spellbook`, `black_hole`, `time_warp`, `magic_wand`), Romance (`hug`, `heart`, `heart_rain`, `heartbeat`, `cupid_arrow`, `love_lock`), Showcase (`celebration`, `balloons`, `champagne`, `gold_star`, `crown_royalty`, `first_place`, `victory`, `sunset_glow`, `spotlight`, `zen_lotus`), Tier-B quick wins. | **COMPLETE** | 100% |
| **Phase 3 — Remaining Expanded Craft Upgrades** | All remaining Expanded Pack 1/2/3 effects (69 effects across `ExpandedA..F.swift` & `expandedA..F.ts`). | **COMPLETE** | 100% |
| **Phase 4 — Audio Diversity & Haptic Restraint** | `notePluck` reduced **59 → 8** (`−86.4%`); all **52** procedural audio voices actively utilized; `arcade` exclusive to `level_up`; **17** quiet/ethereal effects softened to whisper-light haptics (`≤0.16`). | **COMPLETE** | 100% |
| **Round-2 Blind-Test Polish** | Targeted visual fixes from Round-1 & Round-2 unlabelled blind reviews: `hug`, `snow`, `cherry_blossom`, `wind_gust`, `sakura_night`, `dandelion_wishes`, `cozy_steam`, `warm_bowl`, `cheers`, `wedding_bells`, `popcorn_pop`, `full_moon`, `cuddle_bear`, plus `.flake` & popcorn outlines. | **COMPLETE** | 100% |

---

## 2. Complete 119-Effect Refinement Ledger (Canonical Registry Order)

| # | Effect ID | Pack | Baseline Tier | Post Tier | Status | Key Refinements Applied (iOS + Web 1:1) |
| ---: | --- | --- | :---: | :---: | --- | --- |
| 1 | `fireworks` | Classic | A | **A** | Preserved (Benchmark) | Preserved 7-archetype pyrotechnic choreography (`peony`/`chrysanthemum`/`willow`/etc.) & outdoor acoustics. |
| 2 | `firecrackers` | Classic | C | **A** | Refined | Replaced sci-fi finale `.ring` with multi-pop crimson-gold spark clusters + brief contrast backdrop (`0.22`). |
| 3 | `celebration` | Classic | C | **A** | Refined | Removed artificial white/gold neon `.ring` and laser `.stroke` wires; pure multi-shape confetti & curly streamers. |
| 4 | `balloons` | Classic | C | **A** | Refined | Removed 14 soap-bubble `.bokeh` circles; upgraded `drawBalloon` to 3D offset radial specular shading. |
| 5 | `sparkles` | Classic | D | **A** | Refined (P1) | Fixed Light-mode invisibility by moving warm champagne-gold 4/6-pt stars to `front` + smooth curved Bezier arc. |
| 6 | `heart` | Classic | C | **A** | Refined | Removed 14 `.bokeh` bubbles & thick neon `.ring`; deepened ruby-rose gradient for Light-mode clarity + `harp` cadence. |
| 7 | `heart_rain` | Classic | C | **A** | Refined | Removed 14 `.bokeh` bubbles; 3-layer parallax heart shower + `harp` melody + softened gentle haptics. |
| 8 | `hug` | Classic | C | **A** | Refined + R2 | De-cloned from `heart`: sweeping coral-amber embracing ribbon-arms, warm vignette squeeze, and tender rising squeeze hearts (R2). |
| 9 | `star_shower` | Classic | D | **A** | Refined (P1) | Removed purple aurora `.ribbon` & giant bubble `.ring`; clean deep-indigo starfield + diagonal bolide meteors + trailing embers. |
| 10 | `cherry_blossom` | Classic | D | **A** | Refined (P1+R2) | De-cloned from `rose_petals`: zero `.bokeh`, notched sakura petals (`confetti:11`), diagonal spring gusts, Light-mode contrast deepen (R2), `windChime`, whisper haptic. |
| 11 | `snow` | Classic | D | **A** | Refined (P1+R2) | Removed 14 `.bokeh` soap bubbles; 3-layer feathered snow tufts + 3 crystal silhouettes (`flake`), cool frost halo & Light-mode legibility (R2), `windChime`, whisper haptic (`0.08`). |
| 12 | `champagne` | Core Express | B | **A** | Refined | Removed giant `.bokeh` bubbles; crisp cork-pop fountain of golden effervescent `.bubble`s + fine gold foil confetti. |
| 13 | `golden_rain` | Core Express | B | **A** | Refined | Softened `drawBeam` cones, removed generic `.bokeh`, elevated metallic gold droplets & coin flutter + `harp` cascade. |
| 14 | `victory` | Core Express | C | **A** | Refined | Differentiated from `gold_star`/`first_place`: stadium beam fan, gala confetti, `fanfare` + `applause`, removed neon `.ring`. |
| 15 | `heartbeat` | Core Express | B | **A** | Refined | Crisp ECG pulse `.stroke` racing horizontally across viewport synced to rhythmic double-thump crimson wash & haptics. |
| 16 | `rose_petals` | Core Express | D | **A** | Refined (P1) | De-cloned from `cherry_blossom`: zero `.bokeh`, lush velvety cupped crimson rose petals (`confetti:14`) on slow romantic spiral descent + `harp`. |
| 17 | `love_bubbles` | Core Express | A | **A** | Preserved (Benchmark) | Preserved benchmark glossy soap-bubble choreography; automatically inherits rimless soft `drawBokeh` upgrade. |
| 18 | `lol` | Core Express | C | **B** | Refined | De-cluttered emoji pile to well-spaced `bounce`-arcing `😂`, removed generic 12-spike comic `.burst`, added comic teardrop arcs. |
| 19 | `boom` | Core Express | C | **A** | Refined | Improved Light-mode shock contrast (warm amber/crimson core + `front` debris) while preserving signature impact `.burst` & shake. |
| 20 | `slap` | Core Express | C | **B** | Refined | Removed generic `.ring`, added directional comic speed-line `.stroke`s + crisp impact `.burst` & Light-mode contrast. |
| 21 | `sunshine` | Core Express | D | **A** | Refined (P1) | Fixed Light-mode whiteout: warm golden-amber sun orb + feathered sunbeams (`drawBeam`) + gentle sunlit meadow `harp` & whisper haptic. |
| 22 | `rain` | Core Express | A | **A** | Preserved (Benchmark) | Preserved benchmark diagonal rain streaks, ground splash rings, and cool overcast atmospheric mood. |
| 23 | `good_night` | Core Express | B | **A** | Refined | Removed `.bokeh` bubbles; peaceful crescent moon + floating drawn `.note`s + `lullaby` + whisper-soft haptic (`0.09`). |
| 24 | `fired_up` | Core Express | D | **A** | Refined (P1) | Replaced floating candle teardrops with roaring bottom-anchored turbulent `.flame` wall (P0.4) + rising embers + warm-charcoal base contrast. |
| 25 | `mind_blown` | Core Express | C | **A** | Refined | Added cosmic violet climax scrim (`backdrop: 0.45`), spiral orbital spark trails, and crisp radial shard explosion. |
| 26 | `autumn_leaves` | Core Express | B | **A** | Refined | Removed thick white `.stroke` worms & `.bokeh`; rich maple/amber/russet veined leaves (`confetti:4`) on swirling autumn gusts + `harp`. |
| 27 | `butterflies` | Core Express | D | **A** | Refined (P1) | Removed `.bokeh`; upgraded `drawButterfly` to organic tapered Bezier forewings/hindwings; replaced vertical rise with meandering `figureEight` / `wave` flight + `harp`. |
| 28 | `fireflies` | Core Express | B | **A** | Refined | Removed 14 `.bokeh` soap bubbles; warm bioluminescent nocturnal firefly blinks drifting on gentle curved trajectories + whisper haptic. |
| 29 | `lightning` | Core Express | B | **A** | Refined | Trimmed dead tail time; sharper multi-branch jagged `.bolt` strikes, electric storm flash, and rain-drop streaks. |
| 30 | `aurora` | Core Express | D | **A** | Refined (P1) | Removed razor-sharp triangle `.beam` cones; layered shimmering vertical polar curtains (`.ribbon`) + polar starfield + whisper haptic (`0.09`). |
| 31 | `high_five` | Core Express | C | **A** | Refined | Added crisp celebratory shockwave streaks & rich Light-mode contrast stars on twin-hand meet, removed generic `.ring`. |
| 32 | `thank_you` | Core Express | C | **A** | Refined | Removed `.bokeh` bubbles & neon `.ring`; warm amber gratitude burst with floating velvet petals + `harp` cadence. |
| 33 | `you_got_this` | Core Express | C | **A** | Refined | Removed misplaced `.flame` teardrops; energetic rising gold/cyan chevron `.pixel`s & crisp Light-mode boost rays. |
| 34 | `birthday_cake` | Expanded 1 | B | **A** | Refined | Upgraded candle flames via P0.4, removed `.bokeh` bubbles, added celebratory rising confetti & warm wish-blow smoke wisps. |
| 35 | `sky_lanterns` | Expanded 1 | B | **A** | Refined | Removed soap-bubble `.bokeh`; glowing warm paper-lantern `.orb`s drifting serenely into deep indigo night sky + `harp` + whisper haptic. |
| 36 | `red_envelopes` | Expanded 1 | C | **A** | Refined | Removed `.bokeh` & `.ring`; vibrant crimson-and-gold Lunar New Year envelope & metallic coin cascade (`confetti:6`). |
| 37 | `disco_ball` | Expanded 1 | A | **A** | Preserved (Benchmark) | Preserved benchmark rotating faceted mirror ball, club beams, and disco shimmer; benefits from feathered `drawBeam`. |
| 38 | `flying_kisses` | Expanded 1 | C | **B** | Refined | Removed `.bokeh` & generic `.ring`; playful sweeping Bezier kiss/heart trajectories + `kissPop` + `harp`. |
| 39 | `love_letter` | Expanded 1 | C | **A** | Refined | Removed `.bokeh` & `.ring`; wax-seal crimson glow, calligraphic ink-flourish `.stroke`, and unfolding rose hearts + `harp`. |
| 40 | `ring_sparkle` | Expanded 1 | C | **A** | Refined | Removed soap-bubble `.bokeh`; faceted diamond `.shard` glints + crisp specular `.star` cross-flares + `bell`. |
| 41 | `ghost_boo` | Expanded 1 | B | **B** | Refined | Trimmed cluttered mini-ghosts; eerie violet mist `.smoke` + playful peek-a-boo spring pop. |
| 42 | `popcorn_pop` | Expanded 1 | D | **A** | Refined (P1+R2) | Replaced flying striped boxes with 56 custom-drawn puffy buttered popcorn kernels (`confetti:12`) bouncing out of one hero tub + deepened kernel outline (R2). |
| 43 | `make_it_rain` | Expanded 1 | C | **B** | Refined | Bottom-center cash-flick fan launch with rapid papery bill flutter, golden coin glints, and punchy bass drop. |
| 44 | `silly_honk` | Expanded 1 | C | **B** | Refined | Replaced generic comic `.burst` with sideways cartoon horn-blast `.stroke` waves + bouncy spring clown confetti. |
| 45 | `freeze` | Expanded 1 | D | **A** | Refined (P1) | Removed sci-fi `.hex` honeycomb; branching dendritic frost `.stroke`s creeping inward from all 4 corners + crystal `.flake`s & icy vignette. |
| 46 | `wind_gust` | Expanded 1 | D | **A** | Refined (P1+R2) | Removed horizontal wavy `.ribbon`s; 7 fast calligraphic looping wind streamlines (`drawStroke`) + tumbling veined leaves; deepened Light-mode legibility & extended life (R2). |
| 47 | `rainbow` | Expanded 1 | B | **A** | Refined | Removed `.bokeh` bubbles; preserved 6-band spectral `.stroke` arch invariant + shimmering sunlit rain-mist glints + `harp`. |
| 48 | `cozy_steam` | Expanded 1 | B | **B** | Refined + R2 | Removed `.bokeh`; slender warm caramel-gold calligraphic latte steam curls + airy white-ivory mist (zero dirty Light-mode smudge after R2B) + `harp`. |
| 49 | `sleepy_zzz` | Expanded 1 | C | **A** | Refined | Removed `.bokeh` bubbles; drowsy indigo twilight cloud drift + gentle floating Zzz waves + whisper haptic. |
| 50 | `steam_puff` | Expanded 1 | C | **A** | Refined | Deleted inappropriate fire `.flame` teardrops & `fire` cue; twin directional pressurized cartoon `.smoke` jets + crimson edge vignette. |
| 51 | `ocean_wave` | Expanded 1 | A | **A** | Preserved (Benchmark) | Preserved benchmark layered rolling ocean `.ribbon` swells, foaming sea spray drops, and surf breeze. |
| 52 | `dandelion_wishes` | Expanded 1 | B | **A** | Refined + R2 | Removed `.bokeh`; handcrafted dandelion pappus seeds (`butterfly:3`) on organic varied Bezier breezes; Light-mode seed contrast & clean sunlit glow (R2/R2B) + `windChime` + whisper haptic. |
| 53 | `lucky_clovers` | Expanded 1 | C | **A** | Refined | Removed thick yellow `.ring`; hero 4-leaf clover + swirling emerald clovers & gleaming gold coins + Irish `harp` jig. |
| 54 | `spooky_bats` | Expanded 1 | B | **A** | Refined | Routed swooping drawn gothic bats (`butterfly:1`) across luminous harvest moon `.orb` with subtle violet lightning. |
| 55 | `holiday_lights` | Expanded 1 | B | **A** | Refined | Upgraded `.bokeh` to soft rimless festive light defocus along scalloped garland `.stroke` + gentle snow `.flake`s + `bell`. |
| 56 | `crystal_aura` | Expanded 1 | C | **A** | Refined | Removed `.hex` & `.bokeh`; faceted amethyst/quartz `.shard` refractions + soft luminous mystical aura + `harp`. |
| 57 | `magic_wand` | Expanded 1 | C | **A** | Refined | Removed giant purple shockwave `.ring`; golden calligraphic wand-sweep `.stroke` trailing sparkling star-dust & faceted glints. |
| 58 | `ufo_beam` | Expanded 1 | A | **A** | Preserved (Benchmark) | Preserved benchmark abduction tractor cone & rising levitation rings; inherits feathered `drawBeam`. |
| 59 | `comet` | Expanded 1 | A | **A** | Preserved (Benchmark) | Preserved benchmark blazing cyan-gold comet streaking diagonally with glowing debris tail. |
| 60 | `standing_ovation` | Expanded 1 | C | **B** | Refined | Softened theatrical `.beam` cones, improved Light-mode star contrast, synced rising ovation bursts to `applause`. |
| 61 | `flower_bouquet` | Expanded 1 | D | **A** | Refined (P1) | Removed pink neon `.ring` & `.bokeh` bubbles; radial botanical bloom of lush multi-color velvet petals (`confetti:14`) + `harp`. |
| 62 | `get_well_soon` | Expanded 1 | C | **B** | Refined | Removed `.bokeh` & `.ring`; warm healing sunlit glow, gentle floating hearts & herbal comfort warmth + `harp`. |
| 63 | `graduation_caps` | Expanded 1 | C | **A** | Refined | Removed `.bokeh` & `.ring`; high-tossing mortarboard caps with gold tassel arcs & celebratory metallic confetti + `fanfare`. |
| 64 | `cheers` | Expanded 2 | C | **A** | Refined + R2 | Removed `.bokeh` & `.ring`; spring-clinking mugs spraying golden foam droplets & deepened amber-gold effervescent bubbles (R2). |
| 65 | `pinata` | Expanded 2 | C | **A** | Refined | 3-act hanging-cord piñata swing → stick-crack smash → wrapped candy (`confetti:8`) & fiesta confetti burst. |
| 66 | `diwali_lamps` | Expanded 2 | D | **A** | Refined (P1) | Replaced 15-ring emoji grid & `.bokeh` with staggered glowing oil lamps, organic turbulent `.flame`s (P0.4), and warm golden rangoli embers + `bell`. |
| 67 | `full_moon` | Expanded 2 | D | **A** | Refined (P0+P1+R2) | **Fixed critical `front:smoke` white-square bug** (P0.1); removed sunbeam pinwheel `.ray` (R2B); serene cratered lunar `.orb` + silver-blue halo + faster parallax mist clouds + `windChime` + whisper haptic. |
| 68 | `cupid_arrow` | Expanded 2 | C | **A** | Refined | De-cloned from `love_lock`: golden Bezier `.stroke` arrow flies diagonally to pierce a beating ruby `.heart`, bursting into rose sparks & mini hearts. |
| 69 | `blush` | Expanded 2 | C | **B** | Refined | Removed `.bokeh` & `.ring`; soft rosy cheek-warmth radial glow + shy twinkling stars & tiny hearts + `harp`. |
| 70 | `red_thread` | Expanded 2 | A | **A** | Preserved (Benchmark) | Preserved benchmark glowing crimson thread of fate weaving seamlessly across screen. |
| 71 | `slow_dance` | Expanded 2 | C | **A** | Refined | Removed `.bokeh`; feathered ballroom spotlight cones + swaying drawn musical `.note`s + warm `harp` waltz. |
| 72 | `mic_drop` | Expanded 2 | B | **A** | Refined | Added secondary floor acoustic ripple `.ring` + crisp bounce-impact sparks & screen shake. |
| 73 | `chefs_kiss` | Expanded 2 | C | **A** | Refined | Removed generic `.ring` & `.bokeh`; warm gourmet gold star/heart flourish with Light-mode contrast + `harp`. |
| 74 | `ninja_vanish` | Expanded 2 | B | **A** | Refined | Crisp smoke-bomb poof + swift kunai slash `.stroke` + clearing veined autumn/bamboo leaves. |
| 75 | `red_alert` | Expanded 2 | A | **A** | Preserved (Benchmark) | Preserved benchmark sweeping crimson alarm cones, warning strobe, and siren cadence; inherits feathered `drawBeam`. |
| 76 | `music_vibe` | Expanded 2 | C | **A** | Refined | Deleted 10 `.bokeh` & 14 stock music emojis; purely drawn colorful `.note`s dancing along sinusoidal calligraphic equalizer waves! |
| 77 | `zen_lotus` | Expanded 2 | C | **A** | Refined | Removed `.bokeh` & neon UI circles; serene expanding pond water-ripple `.ring`s, temple `bell`, and whisper haptic (`0.10`). |
| 78 | `recharge` | Expanded 2 | C | **A** | Refined | Removed `arcade` audio collision (now `level_up`-exclusive); crisp emerald charging `.pixel` bars + energized pulse. |
| 79 | `sunset_glow` | Expanded 2 | C | **A** | Refined | De-cloned from `spotlight`: warm amber→coral→violet horizon `.ribbon`s + descending sun `.orb` + soft dusk cloud wisps + `harp`. |
| 80 | `jellyfish` | Expanded 2 | B | **A** | Refined | Removed `.bokeh` (kept authentic `.bubble`s); pulsing bioluminescent cyan-violet underwater `.glow`s on graceful `wave` drift + whisper haptic. |
| 81 | `tropical_bloom` | Expanded 2 | D | **A** | Refined (P1) | Removed harsh stage-spotlight `.beam` & `.bokeh`; lush tropical hibiscus petals (`confetti:14`) & sunlit golden island breeze + `harp`. |
| 82 | `spring_sprout` | Expanded 2 | C | **B** | Refined | Moved sunlit dew glints & raindrops to `front` for Light-mode legibility + feathered warm sunbeams + `harp`. |
| 83 | `volcano` | Expanded 2 | C | **A** | Refined | Upgraded molten `.flame`s (P0.4), high-arcing gravity-drooping lava `.comet` bombs, and billowing volcanic ash `.smoke` plume. |
| 84 | `portal` | Expanded 2 | B | **A** | Refined | Preserved signature nested spinning cyan-violet `.hex` dimensional gate; removed redundant `.ring` clutter & tuned orbital sparks. |
| 85 | `phoenix` | Expanded 2 | C | **A** | Refined | Removed horizontal aurora `.ribbon` & stock bird emoji; purely drawn sweeping fire-wing `.stroke` ribbons + rising golden-crimson `.flame`s & `.butterfly` wing silhouette! |
| 86 | `time_warp` | Expanded 2 | B | **A** | Refined | De-cloned from `portal`: sweeping clock-hand `.stroke` + reversing golden temporal sand spirals + `bell` chimes. |
| 87 | `glitch_rain` | Expanded 2 | B | **A** | Refined | Crisp neon-matrix falling `.pixel` & `.drop` columns + horizontal digital scanline glitch `.stroke`s. |
| 88 | `fist_bump` | Expanded 2 | C | **A** | Refined | Improved Light-mode impact readability with rich crimson-gold shock `.burst`, faceted `.shard`s, and crisp screen shake. |
| 89 | `rocket_launch` | Expanded 2 | B | **A** | Refined | Billowed launchpad exhaust `.smoke` horizontally left/right + upgraded turbulent booster `.flame`s + `orientToPath` rocket flight. |
| 90 | `warm_bowl` | Expanded 2 | C | **B** | Refined + R2 | De-cloned from `cuddle_bear` & `cozy_steam`: removed `.bokeh` & romantic `.heart`s; flared outward savory broth `.stroke` swirls + airy ivory steam (R2B) + green scallion flecks + `harp`. |
| 91 | `gold_star` | Expanded 2 | C | **A** | Refined | De-cloned from `victory`/`first_place`: purely drawn beveled 5-point metallic gold star emblem (`confetti:13`) stamping cleanly with `bell` & orbiting mini 5-pt stars. |
| 92 | `wedding_bells` | Expanded 3 | C | **B** | Refined + R2 | Removed `.bokeh` & `.ring`; deepened dusty-rose & champagne-gold velvet petals (`confetti:14`) for crisp Light-mode visibility (R2) + stereo `bell` carillon. |
| 93 | `ribbon_cut` | Expanded 3 | C | **A** | Refined | 3-act taut crimson ceremonial `.stroke` ribbon → rising scissors → crisp metallic `snip` splitting into 2 fluttering severed ribbon halves + gala confetti. |
| 94 | `pizza_party` | Expanded 3 | C | **B** | Refined | Removed generic comic `.burst`; warm cheesy golden confetti & playful bouncing pizza slices. |
| 95 | `crown_royalty` | Expanded 3 | C | **A** | Refined | De-cloned from `gold_star`/`first_place`: royal velvet-purple vignette, descending crown, faceted ruby/sapphire `.shard` glints + `bell`. |
| 96 | `love_lock` | Expanded 3 | C | **A** | Refined | De-cloned from `cupid_arrow`: metallic shackle snap (`lockClick`), warm golden keyhole `.shard` shimmer, and twin lock glyphs (`glyphs.count == 2`). |
| 97 | `cuddle_bear` | Expanded 3 | C | **B** | Refined + R2 | De-cloned from `warm_bowl`: removed `.bokeh` & `.smoke`; deepened honey/coral floating hearts (R2) + warm nursery nightlight `.spark`s (fixes Low Power Mode thinning!) + `harp`. |
| 98 | `starry_kiss` | Expanded 3 | C | **A** | Refined | Removed generic `.ring`; glowing rose-gold calligraphic stardust `.stroke` sweeping left-to-right into a 7-star destination constellation. |
| 99 | `forever_infinity` | Expanded 3 | A | **A** | Preserved (Benchmark) | Preserved benchmark glowing figure-eight infinity `.stroke` loop and luminous starlight embers. |
| 100 | `drumroll` | Expanded 3 | C | **B** | Refined | Removed generic comic `.burst`; accelerating snare cadence building to golden spotlight flash, confetti pop, and `applause`. |
| 101 | `level_up` | Expanded 3 | C | **A** | Refined | Removed smooth circular `.ring` to keep 8-bit `.pixel` aesthetic pure; exclusive owner of `arcade` audio voice. |
| 102 | `facepalm` | Expanded 3 | C | **B** | Refined | Deleted 18 celebratory `.star`s; deadpan downward slump motion + crisp cartoon sweatdrop `.drop` + subtle sigh. |
| 103 | `duck_parade` | Expanded 3 | C | **A** | Refined | Preserved left-to-right mirrored `flip < 0` ducklings; moved elliptical pond water ripples & bubbles cleanly for Light-mode contrast. |
| 104 | `brain_freeze` | Expanded 3 | B | **A** | Refined | Crisp jagged icy-blue `.bolt`s + crystalline `.flake` frost halo + subtle chilly shiver haptics. |
| 105 | `spotlight` | Expanded 3 | C | **A** | Refined | De-cloned from `sunset_glow`: removed `.bokeh` & `.ring`; crisp feathered dual theatrical `.beam` cones locking onto center with warm dust motes. |
| 106 | `bubble_tea` | Expanded 3 | B | **A** | Refined | Warm-tinted milk-tea `.bubble`s & chewy dark tapioca pearl `.orb`s bouncing crisply on both Dark & Light backgrounds. |
| 107 | `campfire` | Expanded 3 | D | **A** | Refined (P1) | **Deleted burning `🏕️` tent emoji!** Purely drawn crossed dark-umber timber logs (`.stroke`), layered turbulent hearth `.flame`s (P0.4), glowing embers, and authentic `fire`/`crackle` audio. |
| 108 | `solar_eclipse` | Expanded 3 | B | **A** | Refined | Preserved twin `.orb` invariant; softened thick arc into a delicate golden diamond-ring corona flare & twinkling totality starfield. |
| 109 | `sakura_night` | Expanded 3 | B | **A** | Refined + R2 | Removed `.bokeh`; luminous moon `.orb` + notched moonlit sakura petals (`confetti:11`) spread across full sky width (R2) + Hirajoshi `harp`. |
| 110 | `coral_reef` | Expanded 3 | B | **A** | Refined | Removed redundant `.bokeh` (kept underwater `.bubble`s); preserved `flip < 0` schooling fish + feathered underwater caustic sunbeams. |
| 111 | `alpine_gust` | Expanded 3 | D | **A** | Refined (P1) | Removed horizontal wavy `.ribbon`s; sharp diagonal calligraphic alpine wind `.stroke`s + slanting blowing spindrift `.drop`s & crystal `.flake`s. |
| 112 | `dragon_flight` | Expanded 3 | C | **A** | Refined | Removed horizontal aurora `.ribbon`; preserved `flip < 0` soaring dragon + sinuous S-curve calligraphic fire-breath `.stroke` & upgraded `.flame`s. |
| 113 | `prism_beam` | Expanded 3 | A | **A** | Preserved (Benchmark) | Preserved benchmark white beam splitting through hexagonal prism into spectral rainbow rays. |
| 114 | `spellbook` | Expanded 3 | C | **A** | Refined | De-cloned from `crystal_aura`/`portal`: removed `.hex` & `.ring`; glowing warm-gold/violet calligraphic rune `.stroke`s rising from open book pages + `harp`. |
| 115 | `black_hole` | Expanded 3 | B | **A** | Refined | De-cloned from `portal`: removed cyan neon rings; warm amber-white tilted relativistic accretion `.stroke`s + inward orbital lensing sparks + gravity shake. |
| 116 | `shield_up` | Expanded 3 | B | **A** | Refined | Preserved signature interlocking sci-fi `.hex` energy barrier + crisp protective lock-on `.arc` & metallic `lockClick`. |
| 117 | `housewarming` | Expanded 3 | C | **A** | Refined | Removed 10 `.bokeh` bubbles; cozy chimney `.smoke` aligned to cottage roofline + warm golden hearth glow + doorbell `bell` & `windChime`. |
| 118 | `first_place` | Expanded 3 | C | **A** | Refined | De-cloned from `gold_star`/`crown_royalty`/`victory`: removed `.bokeh`, `.ring`, and generic `.ray`; 6 synchronized edge paparazzi camera-flash strobes timed to `cameraSnap` + `applause`. |
| 119 | `new_journey` | Expanded 3 | C | **A** | Refined | Removed wavy `.ribbon` & `.ring`; clean celestial compass alignment locking onto a bright top-center Polaris `.star` with sweeping golden trail `.stroke` + `harp`. |

**Totals:** `119 / 119` accounted for — **108 effects refined + 11 Tier-A benchmarks preserved = 119 effects complete with 100% iOS/Web structural parity.**
