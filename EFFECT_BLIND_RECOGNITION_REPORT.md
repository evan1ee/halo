# Halo Effects — Blind Visual Recognition Test Report

**Test Date:** 2026-12-08  
**Methodology:** Mandatory unlabelled multi-frame evaluation on rendered Web HTML5 Canvas animations (`seed = 42`, `normal` intensity) across **both Dark (`#12151C`) and Light (`#FFFFFF` / `#F4F6FA`) backgrounds** with simulated chat bubbles, sampling entrance (`20%`), climax (`45%`), and late/ending (`72%`) frames. All effect IDs, display names, categories, and descriptions were stripped (`--blind`) prior to reviewer inspection.

> **Honesty Disclosure — Preliminary Internal Blind Review vs. Independent Human Testing:**  
> Independent human blind reviewers unfamiliar with the product were **not available** in this environment. Therefore, **independent human blind testing is explicitly marked `PENDING`**. The results below come from **fresh, isolated internal AI reviewer subagents** (`Blind Visual Reviewer A`, `Blind Visual Reviewer B`, and `Blind Visual Reviewer R2`) given **ONLY the unlabelled PNG contact sheets** with strict prohibition against inspecting source code, JSON mappings, or audit documents. These internal blind results provide strong preliminary visual evidence, not a substitute for independent human validation.

---

## 1. Executive Summary

| Evaluation Round | Scope | Reviewers (Isolated, Unlabelled PNGs Only) | Blind Theme Recognition | Critical Confusion / Defects Surfaced | Disposition |
| --- | --- | --- | :---: | --- | --- |
| **Round 1** | **60 effects** across all 10 formerly-overlapping & Tier-D clusters (`blind_01..10.png`) | Reviewer A (sheets 1–5, 30 effects) + Reviewer B (sheets 6–10, 30 effects) | **59 / 60 (98.3%)** | 1 semantic ambiguity (`hug` read as "Intertwined Rings / Connection"); Light-mode contrast/composition issues on `snow`, `cherry_blossom`, `wind_gust`, `sakura_night`, `dandelion_wishes`, `cozy_steam`, `warm_bowl`, `cheers`, `wedding_bells`, `popcorn_pop`, `full_moon`. | Fixed all 12 items on iOS & Web |
| **Round 2** | **12 retested effects** (`blind_r2_01.png`, `blind_r2_02.png`) | Reviewer R2 (fresh isolated subagent) | **12 / 12 (100.0%)** | `hug` now recognized as "warm connection / hug / embrace"; surfaced 4 aesthetic polish defects: muddy bottom-left glow on `dandelion_wishes`, brown Light-mode `.smoke` on `cozy_steam` & `warm_bowl`, and sunbeam-like `.ray` on `full_moon`. | Fixed all 4 items in Round-2B & visually re-verified |
| **Combined Internal Preliminary Total** | **60 unique high-risk/cluster effects** | 3 isolated blind reviewers | **60 / 60 (100.0%)** | Zero remaining theme-recognition failures across tested set; residual systemic trade-offs documented honestly in Section 4. | **Preliminary Pass** |
| **Independent Human Blind Test** | All 119 effects (animated playback, iOS & Web) | Unfamiliar human reviewers | **PENDING** | Not yet executed — required before final human sign-off. | **PENDING** |

---

## 2. Round-1 Unlabelled Blind Review Results (60 Effects, 10 Sheets)

The 60 effects were deliberately chosen to stress-test **every formerly-cloned cluster** and **every Tier-D overhaul** side by side (e.g., `heart` vs `heart_rain` vs `hug` vs `heartbeat` vs `cupid_arrow` vs `love_lock`; `snow` vs `cherry_blossom` vs `rose_petals` vs `sakura_night` vs `wind_gust` vs `alpine_gust`; `fired_up` vs `campfire` vs `volcano` vs `phoenix` vs `dragon_flight` vs `steam_puff`; `portal` vs `crystal_aura` vs `spellbook` vs `shield_up` vs `black_hole` vs `time_warp`; `full_moon` vs `solar_eclipse` vs `star_shower` vs `aurora` vs `sunshine` vs `sunset_glow`).

### Standout Purely Drawn Blind Recognitions (Zero Emoji Props)
- **`phoenix`**: Immediately recognized blind as *"Phoenix / Firebird Rising"* from sweeping fire-wing strokes and rising golden-crimson flames alone.
- **`campfire`**: Immediately recognized blind as *"Campfire / Cozy Hearth Fire"* from drawn crossed timber logs + layered organic flames + rising embers (eliminated the baseline burning-tent defect).
- **`music_vibe`**: Immediately recognized blind as *"Music / Musical Equalizer Vibe"* from drawn notes dancing along sinusoidal waves (zero emoji props).
- **`new_journey`**: Immediately recognized blind as *"Compass / Journey / Guiding Star"* from compass alignment and Polaris trail.
- **`freeze`**: Immediately recognized blind as *"Frost / Freeze / Ice"* from corner branching dendritic frost strokes (zero hexagons).
- **`snow`**: Immediately recognized blind as *"Snow / Winter Snowfall"* (zero soap-bubble confusion!).
- **`cherry_blossom` vs `rose_petals`**: Both cleanly distinguished blind as *"Cherry Blossoms / Sakura"* vs *"Falling Red Rose Petals"* — 1.00 clone broken!
- **`crystal_aura` vs `spellbook` vs `portal` vs `shield_up` vs `black_hole` vs `time_warp`**: All 6 magic/sci-fi effects distinguished cleanly blind without colliding.

### Round-1 Failure & Light-Mode Defects Found
1. **`hug` (ONLY Theme-Recognition Miss — 1/60):** Read as *"Intertwined Rings / Connection / Energy Embrace"* — visually distinctive from `heart`, but lacked an overt warm affection cue so reviewers weren't sure if it meant "hug" or "connection".
2. **Light-Mode Contrast & Palette Weaknesses:**
   - `snow`, `cherry_blossom`, `wind_gust`, `dandelion_wishes`, `cozy_steam`, `warm_bowl`, `cheers`, `wedding_bells`, `cuddle_bear`, `popcorn_pop` had pale foreground particles or strokes that softened too much on pure white Light mode.
   - `sakura_night` spawned petals near `x = -20`, trapping most petals on the left third at early frames.
   - `full_moon` used warm golden `.ray` that slightly echoed golden `solar_eclipse`.

---

## 3. Round-2 Polish, Blind Retest & Round-2B Follow-Up

### Round-2 Edits Applied (iOS + Web 1:1)
- **`hug`**: Deepened warm coral/amber embrace ribbon colors for Light mode + added 14 affectionate floating coral-peach `.heart`s rising softly from the embrace center on both squeeze pulses (`t = 0.55s, 1.32s`), preserving its unique dual-arm cocoon silhouette distinct from `heart`.
- **`snow` & `EffectRenderer` `.flake`**: Strengthened cool frost backing halos (`alpha 0.34–0.38`) and cool-ice flake tints for Light-mode clarity.
- **`cherry_blossom`, `wind_gust`, `dandelion_wishes`, `cheers`, `wedding_bells`, `cuddle_bear`, `popcorn_pop`**: Deepened foreground palettes & popcorn kernel outline (`trail == 12`) for crisp Light-mode legibility; extended `wind_gust` streamline life (`1.25 → 1.75`).
- **`sakura_night`**: Spread petal spawn `origin.x` across `width * range(-0.10, 0.72)` so petals sweep naturally under the moon across the full viewport.

### Round-2 Blind Reviewer R2 Results (12 / 12 Themes Recognized — 100%)
- **`hug` (`blind_r2_01 #1`)**: Recognized blind as *"Abstract warm connection / hug / embrace / intertwined ribbons"* (Light-mode legibility **4/5**).
- **All other 11 retested effects (`snow`, `cherry_blossom`, `wind_gust`, `sakura_night`, `dandelion_wishes`, `cozy_steam`, `warm_bowl`, `cheers`, `wedding_bells`, `popcorn_pop`, `full_moon`)**: All **11/11** themes recognized immediately blind.

### Round-2B Aesthetic Fixes Triggered by Reviewer R2's Ruthless Critique
Reviewer R2 honestly flagged 4 specific visual regressions caused by naive darkening for Light mode, which were immediately fixed on both iOS & Web and re-verified on fresh renders (`blind_r2_01.png`, `blind_r2_02.png`):
1. **`dandelion_wishes`**: Darkening the bottom-left corner `.glow` created a brown smudge on pure white. **Fix:** Restored sunlit butter-gold whisper glow (`rgb(1, 0.94, 0.72)`, smaller `120 * scale`) while keeping seeds high-contrast, plus widened Bezier control & spin variance for natural tumbling flight.
2. **`cozy_steam`**: Darkening `.smoke` to taupe-brown looked like exhaust fumes on pure white. **Fix:** Restored translucent ivory-white `.smoke` and slender sunlit caramel-gold aroma curls (`width: 2.2 * scale`).
3. **`warm_bowl`**: Same murky `.smoke` on white + looked too similar to `cozy_steam`. **Fix:** Restored airy ivory `.smoke` and differentiated composition with twin flared outward golden savory-broth aroma swirls + green scallion flecks.
4. **`full_moon`**: 360° radiating `.ray` spokes looked slightly like cartoon sunbeams. **Fix:** Removed `.ray` entirely in favor of a serene silver-blue concentric lunar halo + faster drifting translucent silver mist clouds (`dx: 88..168`) for clear progression across `20% → 45% → 72%`.

---

## 4. Honest Remaining Visual Limitations (Documented for Human Review)

Even after Round-2B, Reviewer R2's critique highlights three honest design trade-offs inherent to the current engine architecture that should be evaluated during independent human testing:
1. **Nocturnal Full-Screen Scrims on Light Mode (`full_moon`, `sakura_night`, `star_shower`, `aurora`, `fireflies`, `snow`):** Dark-sky effects rely on a semi-opaque `backdrop` veil over white chat themes so bright celestial/snow elements remain legible. On pure white, this temporarily tints the chat viewport slate/blue-grey. A future engine enhancement could adopt theme-aware radial vignette masking or dynamic Light-mode palettes.
2. **Stock OS Emoji Props on Food/Party Effects (`cozy_steam`, `warm_bowl`, `cheers`, `wedding_bells`, `popcorn_pop`):** While reduced across the catalog (and eliminated entirely from `campfire`, `phoenix`, `music_vibe`, `gold_star`, `lucky_clovers`), 73 effects still pair an OS emoji centerpiece with custom vector particles, creating minor style contrast between Apple Color Emoji (iOS) and Noto/Segoe/Apple Emoji (Web).
3. **Static-Frame vs. Live Motion Evaluation:** Blind contact sheets capture 3 keyframes (`20%`, `45%`, `72%`) per theme rather than 60fps video playback, so temporal physics (spring bounce, orbital curl, easing) and iOS Metal SwiftUI rendering require live human playback review on physical iOS and Web browsers.
