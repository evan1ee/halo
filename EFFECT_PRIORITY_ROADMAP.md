# Halo Effects — Priority Implementation Roadmap

> **Completion Status (2026-12-08):** **Phases 0, 1, 2, 3, and 4 COMPLETE across iOS (`HaloDesignSystem`) and Web (`web/src/features/effects`), plus Round-2 blind-test polish.** Independent human blind recognition testing and physical-device speaker/Taptic Engine validation remain pending; see [`EFFECT_FINAL_ACCEPTANCE_REPORT.md`](EFFECT_FINAL_ACCEPTANCE_REPORT.md).

**Audit Date:** 2026-12-08  
**Strategy:** Fix **high-leverage shared engine primitives first** (which instantly lifts 60+ effects without bloating complexity), then fix **Critical broken-language / buggy effects**, then de-clone **repetitive clusters**, then polish **audio/haptic restraint and iOS/Web parity**.

---

## Phase 0 — Critical Bug & Engine Primitive Foundations (Highest ROI — Lifts ~70 Effects)

**Why First:** Fixing 6 shared primitives in `EffectRenderer.swift` and `effectRenderer.ts` immediately eliminates the "soap bubble epidemic", fixes the `full_moon` white-square bug, and upgrades fire, snow, butterflies, and light beams across dozens of effects at once.

| # | Work Item | Files (iOS & Web) | Effects Improved | Reason |
| --- | --- | --- | --- | --- |
| **0.1** | **Fix `full_moon` layer bug + add renderer layer-safety test** | `ExpandedC.swift` / `expandedC.ts` (`fullMoon`), `EffectScriptTests.swift`, `effectsEngine.test.ts` | `full_moon` (+ prevents future regressions across all 119) | **Critical Bug:** 16 `front:smoke` particles fall through to confetti rectangles, drawing giant opaque white squares over the moon. Move to `back` (or add `.smoke` support to `drawFront`) and add an automated test asserting every particle kind is supported by its assigned layer. |
| **0.2** | **Rewrite `drawBokeh` to genuine soft photographic defocus** | `EffectRenderer.swift` (L899–911), `effectRenderer.ts` (`drawBokeh`) | **39 effects** | Eliminates the hollow-center, crisp white-rimmed **soap bubble** artifact across 1/3 of the entire catalog. Replace with a soft, center-weighted feathered disc (radial falloff `0.6 -> 0.45 -> 0.15 -> 0`, zero hard stroke rim). |
| **0.3** | **Upgrade `.flake` (non-crystal & crystal variants)** | `EffectRenderer.swift` (L266–293), `effectRenderer.ts` (`case 'flake'`) | `snow`, `freeze`, `alpine_gust`, `holiday_lights`, `brain_freeze` | Eliminates hard-outlined "bubble/bead" dots. Replace non-crystal `.flake` with a soft feathered radial snow puff (plus subtle cool-slate shadow halo for light-mode legibility without a crisp stroke ring) and add 2–3 crystal silhouette variants (6-arm dendrite, stellar plate, soft tuft). |
| **0.4** | **Rewrite `drawFlame` from candle-teardrop to organic fire tongue** | `EffectRenderer.swift` (L706–723), `effectRenderer.ts` (`drawFlame`) | **11 fire effects** (`fired_up`, `campfire`, `volcano`, `phoenix`, `dragon_flight`, `birthday_cake`, `diwali_lamps`, `steam_puff`, `you_got_this`, etc.) | Replaces clip-art symmetric teardrops + static white dots with asymmetrical swaying flame tongues (S-curved Bezier taper, feathered ember aura, incandescent inner tongue). |
| **0.5** | **Soften `drawBeam` lateral edges** | `EffectRenderer.swift` (L641–663), `effectRenderer.ts` (`drawBeam`) | **16 effects** (`aurora`, `spotlight`, `tropical_bloom`, `ufo_beam`, `red_alert`, `sunshine`, `sunset_glow`, `crown_royalty`, etc.) | Replaces razor-sharp geometric triangle cutouts with soft-edged volumetric light cones (layered wider low-alpha outer cone + inner core cone). |
| **0.6** | **Upgrade `drawButterfly` (default variant) & `drawBalloon`** | `EffectRenderer.swift` (L248–265, L582–597), `effectRenderer.ts` | `butterflies`, `balloons` | Replaces flat black-outlined bowtie butterflies with tapered forewing/hindwing Bezier silhouettes with soft translucent veining; adds 3D radial shading + soft rim bounce light to `balloon`. |

---

## Phase 1 — Critical Wrong-Visual-Language Overhauls (18 Tier-D Effects)

**Why Second:** These 18 effects currently communicate the **wrong subject** or collapse on light mode. Users notice these immediately.

| Order | Effects | Core Fix |
| --- | --- | --- |
| **1.1** | `snow` | Remove all 14 `.bokeh` bubbles; increase crystal ratio from 8% to ~30% across 3 organic flake types; spawn above top edge (`y: -0.15..0.05`) with gentle wind-shear drift; add subtle cool-twilight atmospheric veil (`backdrop: 0.14` cool blue-grey) so white snow reads crisply on **both** Light and Dark mode; silence/soften haptics. |
| **1.2** | `campfire` | Replace the burning `🏕️` tent emoji with drawn crossed timber logs + layered hearth flame + rising embers + warm nocturnal vignette. |
| **1.3** | `fired_up` | Replace floating teardrops + stroke worms with a roaring bottom-anchored flame wall, rising ember sparks, heat-shimmer vignette, and subtle warm-dark contrast base. |
| **1.4** | `aurora` | Remove the sharp geometric triangle `drawBeam` cones; stack 5–6 tall, soft, undulating vertical-curtain gradients with shimmering top-edge luminescence. |
| **1.5** | `wind_gust`, `alpine_gust` | Remove thick horizontal `drawRibbon` stripes; draw slender, fast calligraphic looping gust streamlines (`drawStroke`) + tumbling veined leaves (`wind_gust`) or slanting spindrift snow streaks (`alpine_gust`). |
| **1.6** | `cherry_blossom`, `rose_petals` | Remove all 14 `.bokeh` bubbles from both; break the 1.00 clone by giving `cherry_blossom` notched sakura petals on a diagonal spring gust, and `rose_petals` large velvety cupped crimson petals spiraling slowly downward. |
| **1.7** | `butterflies` | Remove `.bokeh` bubbles; use upgraded Bezier wing silhouette; replace vertical balloon-rise motion with organic `figureEight` / `wave` meandering flight paths across the screen. |
| **1.8** | `freeze` | Remove sci-fi `drawHex` honeycomb grid; grow branching dendritic frost crystals (`drawStroke` + crystal `flake`) inward from all 4 screen corners + icy edge vignette. |
| **1.9** | `popcorn_pop` | Replace flying `🍿` striped movie buckets with custom-drawn puffy cream/butter popcorn kernels (`confetti` subtype or multi-lobe puff) popping with `bounce` physics from bottom. |
| **1.10** | `star_shower` | Remove the horizontal purple `ribbon` stripe and giant bubble-like ring at `t=3.06s`; focus on diagonal parallax meteor streaks with crisp glowing tails. |
| **1.11** | `sunshine`, `sparkles` | Fix light-mode contrast collapse: give `sunshine` warm golden-amber contrast rays + warm sky tint (no blinding whiteout); give `sparkles` warm gold-champagne core + subtle dark-gold outline/halo so it reads on white chat bubbles. |
| **1.12** | `tropical_bloom`, `flower_bouquet`, `diwali_lamps` | Remove harsh spotlight cone & bubbles from `tropical_bloom` (use drifting hibiscus/monstera botanical silhouettes + warm golden breeze); remove neon pink ring & bokeh from `flower_bouquet` (radial blooming petals); remove 15-ring grid & bokeh from `diwali_lamps` (arrange warm staggered oil lamps with soft flickering flame halos). |

---

## Phase 2 — De-Cloning Overlapping Clusters & Removing Ring/Bokeh Clutter (26 Tier-B + High-Impact Tier-C Effects)

**Why Third:** Eliminates the "same template, different emoji/color" fatigue across the Magic, Romance, Celebration, and Cozy categories.

1. **Magic Cluster De-Cloning:** `crystal_aura` (amethyst prism facets, no hex), `spellbook` (calligraphic rune strokes rising from book, no hex), `black_hole` (warm amber-white relativistic accretion disk, no cyan neon rings), `time_warp` (reversing clock-hand + sand vortex), `magic_wand` (remove giant purple shockwave ring at end).
2. **Romance & Support Cluster De-Cloning:** `hug` (embracing dual warm light-arms, no center heart clone), `heart` & `heart_rain` (remove soap-bubble bokeh & harsh ring), `heartbeat` (ECG pulse line + double-thump radial wash), `cupid_arrow` (visible flying golden arrow piercing drawn heart), `love_lock` (metallic shackle lock-snap + warm gold keyhole glint), `warm_bowl` vs `cuddle_bear` vs `cozy_steam` (remove bokeh from all three; remove smoke from `cuddle_bear` and hearts from `warm_bowl`).
3. **Celebration & Showcase Cluster De-Cloning:** `celebration` (remove giant white/gold neon ring at `t=0.57s`), `balloons` (remove 14 bokeh bubbles behind balloons), `champagne` (keep golden fizz & cork pop, remove giant bokeh bubbles), `gold_star` vs `crown_royalty` vs `first_place` vs `victory` (distinct 5-point star / royal velvet / camera-strobe / trophy confetti), `sunset_glow` vs `spotlight` (horizon sunset gradient vs crisp dual theater cones), `zen_lotus` (soft water-ripple rings, not neon cyan/magenta UI circles, remove bokeh).
4. **Tier-B Quick Polish to Tier-A:** Remove soap-bubble bokeh from `sky_lanterns`, `dandelion_wishes`, `holiday_lights`, `fireflies`, `rainbow`, `sakura_night`, `jellyfish`, `coral_reef`; soften `solar_eclipse`'s thick arc into a delicate diamond-ring flare; trim `lightning`'s 1.5s empty tail.

---

## Phase 3 — Remaining Tier-C Craft Upgrades (Emoji-Heavy & Fun/Support Polish)

**Why Fourth:** Elevates the remaining ~35 functional-but-generic expanded effects (`lol`, `silly_honk`, `pinata`, `pizza_party`, `drumroll`, `make_it_rain`, `red_envelopes`, `graduation_caps`, `standing_ovation`, `high_five`, `fist_bump`, `slap`, `boom`, `thank_you`, `you_got_this`, `get_well_soon`, `wedding_bells`, `ribbon_cut`, `cheers`, `blush`, `slow_dance`, `chefs_kiss`, `music_vibe`, `recharge`, `spring_sprout`, `facepalm`, `duck_parade`, `brain_freeze`, `housewarming`, `new_journey`, `flying_kisses`, `love_letter`, `ring_sparkle`, `sleepy_zzz`, `steam_puff`, `lucky_clovers`, `dragon_flight`, `phoenix`, `volcano`) by:
- Reducing raw emoji reliance where drawn shapes read cleaner (e.g., drawn golden envelopes/coins, drawn streamers/ribbons, drawn musical staves, drawn comic speed-lines).
- Fixing light-mode readability on all remaining zero-backdrop light-heavy effects (`you_got_this`, `fist_bump`, `high_five`, `chefs_kiss`, `cheers`, `lucky_clovers`, `spring_sprout`, `standing_ovation`).

---

## Phase 4 — Audio Diversity, Haptic Restraint & Cross-Platform Parity

1. **Reduce `notePluck` Monotony (59 → ≤20 effects):** Re-assign atmospheric/nature/cozy/celebration effects to existing underused voices (`windChime`, `harp`, `lullaby`, `bell`, `padSwell`, `flutter`) or add 2–3 truly distinct timbres (warm felt-piano chord, soft marimba/kalimba, acoustic nylon strum) only where justified.
2. **Haptic Restraint Audit:** Remove or soften unnecessary haptics on quiet/ethereal effects (`snow`, `dandelion_wishes`, `good_night`, `sleepy_zzz`, `cherry_blossom`, `aurora`, `zen_lotus`). Reserve crisp/heavy haptics for physical impacts (`fireworks`, `firecrackers`, `boom`, `slap`, `fist_bump`, `mic_drop`, `volcano`, `lightning`, `heartbeat`).
3. **Web Sensory Parity:** Document and gracefully handle Web `navigator.vibrate` limitations (no-op on iOS Safari/desktop); add subtle visual micro-pulse compensation only where appropriate, and keep iOS/Web choreography parity enforced by automated snapshot/render tests.
4. **Automated Visual Regression Harness:** Promote our Playwright contact-sheet renderer into an opt-in visual QA tool (`scripts/` or `web/e2e/`) so every future effect change is inspected on both Dark and Light backgrounds before merge.
