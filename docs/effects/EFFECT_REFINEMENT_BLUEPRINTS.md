# Halo Effects — Concrete Refinement Blueprints

> **Execution Status (2026-12-08):** **100% Implemented across iOS & Web.** All 6 shared engine primitives (P0.1–P0.6), all 18 Tier-D critical redesigns, all 26 Tier-B upgrades, all 64 Tier-C craft refinements, and Round-2 blind-test visual polish have been shipped with 100% iOS/Web structural parity while preserving the 11 Tier-A benchmarks. See [`EFFECT_QUALITY_SCORECARD.md`](EFFECT_QUALITY_SCORECARD.md) and [`../../HALO_EFFECTS_FINAL_RELEASE_ACCEPTANCE.md`](../../HALO_EFFECTS_FINAL_RELEASE_ACCEPTANCE.md).

**Audit Date:** 2026-12-08  
**Scope:** Actionable redesign blueprints for **6 shared engine primitives** and all **108 effects requiring refinement** (18 Critical Tier-D + 26 Tier-B + 64 Tier-C), plus explicit preservation rules for the **11 Tier-A benchmark effects**.  
**Rule:** Do not rewrite the effects engine. Every blueprint below operates within `EffectScript` / `EffectRenderer` / `EffectAudioEngine` / `EffectHapticsEngine` on both iOS and Web.

---

## Section 1 — Shared Engine Primitive Blueprints (Execute First)

Fixing these 6 rendering primitives in `EffectRenderer.swift` and `effectRenderer.ts` immediately upgrades ~70 effects without adding new engine complexity.

### Engine Blueprint P0.1 — `drawFront` `.smoke` Support & Layer-Safety Guard (Fixes `full_moon`)
- **Files:** `ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/Engine/EffectRenderer.swift` (`drawFront`, L209–447), `web/src/features/effects/effectRenderer.ts` (`drawFront`, L320–620).
- **Existing Bug:** `drawFront` has no `case .smoke:` branch; `.smoke` particles placed in `front` (such as `full_moon`'s 16 clouds) fall through to `default:` (confetti rectangle), rendering giant spinning opaque squares!
- **Proposed Fix:** Add `case .smoke:` in `drawFront` delegating to the multi-lobe volumetric radial puff renderer used in `drawBack` (extract shared `drawSmokePuff` helper).
- **Required Regression Tests:** Add a test in `EffectScriptTests.swift` and `effectsEngine.test.ts` iterating over all 119 effects and asserting every particle's `kind` is in the explicitly supported set for its layer (`back`, `light`, `front`).

### Engine Blueprint P0.2 — Rewrite `drawBokeh` (Eliminates Soap-Bubble Epidemic Across 39 Effects)
- **Files:** `EffectRenderer.swift` (`drawBokeh`, L899–911), `effectRenderer.ts` (`drawBokeh`).
- **Existing Code Flaw:** Uses a hollow-center radial gradient (`0.28 -> 0.55 -> 0.95` brightest at edge) PLUS a crisp white rim stroke (`lineWidth: max(0.8, r * 0.06)`), which reads unmistakably as a **soap bubble**.
- **Proposed Fix:** Replace with genuine soft photographic out-of-focus bokeh:
  - Radial gradient stops: `[color.opacity(alpha * 0.65), color.opacity(alpha * 0.52), color.opacity(alpha * 0.18), color.opacity(0)]` at radii `0.0, 0.58, 0.85, 1.0`.
  - **Delete the `context.stroke(disc, ...)` rim line completely.**
  - Reduce default peak alpha from `0.42` to `0.26` and remove breathing size oscillation (`0.9 + 0.12 * sin(...)` → subtle `0.97 + 0.03 * sin(...)`).
- **iOS/Web Parity:** Identical radial gradient stops in SwiftUI `Gradient.Stop` and Canvas `addColorStop`.

### Engine Blueprint P0.3 — Upgrade `.flake` Rendering (Soft Snow Tufts + 3 Crystal Silhouettes)
- **Files:** `EffectRenderer.swift` (`drawFront` case `.flake`, L266–293), `effectRenderer.ts` (`case 'flake'`).
- **Existing Code Flaw:** Non-crystal flakes (`twinkle == false`, 91.7% of `snow`) draw a solid circle with a `0.8pt` blue-grey `stroke` rim — looks like tiny soda/soap bubbles on light mode!
- **Proposed Fix:**
  - **When `twinkle == false` (soft atmospheric snow tuft):** Remove the `stroke` completely. Draw a **soft feathered radial puff** (`white` core `0.95` → `0.55` at `0.55r` → `0` at `1.0r`), preceded by a very soft, slightly wider cool-slate shadow halo (`rgb(0.45, 0.58, 0.76)` at `0.18` alpha, feathered to `0` at `1.35r`) so pure white snow reads cleanly on Light mode WITHOUT any crisp bubble rim! For larger midground tufts (`size > 3.5`), offset 2 micro-lobes slightly (`±0.25r`) for organic irregular snow-clump silhouettes.
  - **When `twinkle == true` (crystalline snowflakes):** Select 3 silhouettes by `Int(particle.trail) % 3`:
    - `0`: Classic 6-arm dendrite with twin angled chevron branches.
    - `1`: Hexagonal stellar plate (delicate inner hexagon + 6 short tipped rays).
    - `2`: Fern-like 6-arm crystal with dual branch tiers (at `0.45r` and `0.72r`).
    - Render with a subtle soft cool-blue outer glow (`opacity: 0.22`) behind the white crystal strokes so crystals remain crisp on Light mode too.

### Engine Blueprint P0.4 — Rewrite `drawFlame` (Organic Turbulent Fire Tongues)
- **Files:** `EffectRenderer.swift` (`drawFlame`, L706–723), `effectRenderer.ts` (`drawFlame`).
- **Existing Code Flaw:** Draws a single symmetric teardrop + a static circular white dot (`side * 0.28`), looking like clip-art candle drops/lightbulbs.
- **Proposed Fix:**
  - Replace static symmetric curves with an **asymmetric S-curved tapering flame tongue** whose tip sways laterally (`tipX = sin(age * 13 + phase) * side * 0.35`), wider organic base, and pinched tapering tip.
  - Layer 3 passes: (1) soft feathered warm-orange radial heat aura behind base (`alpha * 0.35`); (2) main flame body filled with vertical gradient from deep fiery red-orange at tip → bright amber → luminous gold at base; (3) slender inner incandescent tongue (not a round dot!) scaling with flicker phase.

### Engine Blueprint P0.5 — Soften `drawBeam` Lateral Edges (Volumetric Light Cones)
- **Files:** `EffectRenderer.swift` (`drawBeam`, L641–663), `effectRenderer.ts` (`drawBeam`).
- **Existing Code Flaw:** Draws a single sharp-edged triangle cone (`origin -> p1 -> p2`), looking like a flat cardboard cutout in `aurora`, `spotlight`, `tropical_bloom`, `crown_royalty`.
- **Proposed Fix:** Render 3 concentric nested cones at spreads `1.45 * spread` (`alpha * 0.20`), `1.0 * spread` (`alpha * 0.48`), and `0.55 * spread` (`alpha * 0.40`), softening the lateral edge falloff dramatically at negligible draw cost.

### Engine Blueprint P0.6 — Upgrade `drawButterfly` (Default) & `drawBalloon` & Add 2 Needed Subtypes
- **Files:** `EffectRenderer.swift` (`drawBalloon` L248–265, `drawButterfly` L582–597, `confetti` switch L363–444), `effectRenderer.ts`.
- **Proposed Fixes:**
  1. **`drawButterfly` (default `trail == 0`):** Replace the 4 black-outlined ellipses with organic swept Bezier forewings (pointed outer upper tip) + scalloped teardrop hindwings, filled with a 2-stop gradient (rich wing color → luminous translucent wingtip) and delicate thin dark-umber body + tiny curved antennae (no `1pt` black cartoon border).
  2. **`drawBalloon`:** Replace flat `.color(particle.color)` fill with an offset radial gradient (upper-left bright specular highlight → rich midtone → slightly darkened lower-right translucent bounce rim).
  3. **`confetti` subtypes (justified minimal additions):**
     - `trail == 11`: **Notched Sakura Petal** (heart-notched rounded tip, soft gradient) for `cherry_blossom` & `sakura_night`.
     - `trail == 12`: **Puffy Buttered Popcorn Kernel** (3-lobe organic cream cloud with warm butter-gold center crevice) for `popcorn_pop`.
     - `trail == 13`: **Beveled 5-Point Gold Star** for `gold_star`.

---

## Section 2 — Deep Blueprints for All 18 Critical (Tier-D) Effects

### 1. `snow` (❄️ Classic — P0 Flagship)
- **A. Creative Direction**
  - *Emotion:* Hushed, peaceful winter stillness and gentle cold.
  - *Visual Reference:* Looking up through a quiet snowy twilight streetlamp — soft drifting snow tufts in the distance, crisp varied ice crystals tumbling lazily close to the lens, zero soap bubbles.
  - *Signature Moment:* A gentle diagonal winter gust sweeping 3 distinct parallax tiers of soft tufts and crystalline snowflakes across a subtle cool-dusk atmospheric veil.
  - *Atmosphere:* Quiet, weightless, crystalline, restrained.
- **B. Visual Implementation**
  - *Shapes & Materials:* 100% upgraded `.flake` (P0.3): 45% distant soft feathered snow-dust puffs (`size: 1.8–3.0pt`), 27% midground irregular 2-lobe snow tufts (`size: 3.4–5.4pt`), 28% foreground rotating crystalline snowflakes across 3 crystal variants (`trail: 0, 1, 2`, `size: 6.5–11.5pt`). **Zero `.bokeh` particles.**
  - *Lighting & Contrast:* Subtle cool winter-twilight atmospheric veil (`backdrop: 0.16`, color `rgb(0.10, 0.16, 0.26)`) + delicate frost-blue edge `vignette` (`strength: 0.18`). Ensures pure white snow reads crisply on **both** Light and Dark chat themes without harsh blue outlines!
  - *Motion & Physics:* Spawn above/near top edge (`y: height * range(-0.14, 0.12)`) so flakes enter naturally instead of popping in mid-screen. Depth-correlated fall velocity and wind shear (`layer 0`: slow gentle drift; `layer 2`: slightly faster with organic varied sway rates `0.5–1.6 rad/s` and slow crystal rotation).
  - *Timeline:* `0.0–0.5s` cool veil + first crystals enter; `0.5–3.2s` full 3-layer hushed snowfall + 8 tiny cold diamond glints (`front:star`); `3.2–4.2s` graceful taper out (trim dead `4.95s` tail).
- **C. Audio Design**
  - *Character:* Soft winter wind (`breeze`, pitch `1.12`) + airy `crystalChoir` (`intensity: 0.28`) + 3–4 sparse, delicate high `windChime` notes (replace repetitive `notePluck` motif). `acousticSpace = .cathedral`.
- **D. Haptic Design**
  - *Sensation:* **Intentionally absent** (zero haptics). Snow is silent and weightless; mechanical taps break the hushed winter atmosphere.
- **E. Implementation Guidance**
  - *Files:* `ios/.../Library/Snow.swift` (`snow()`), `web/src/features/effects/library/classics.ts` (`snow`).
  - *Changes:* Delete the 14 `.bokeh` loop, add `backdrop = 0.16` cool twilight veil, change `isCrystal` from `index % 12 == 2` to `layer == 2` (~33%) with `trail = Double(index % 3)`, spawn `y` from `-0.14..0.12`, trim duration to `4.2s`, remove the 3 `haptic(.tap)` calls.
  - *Parity & Tests:* Verify visually on both `#12151C` and `#F4F6FA` backgrounds; verify `snow` contains `0` `.bokeh` and `>= 25%` crystal flakes.

---

### 2. `full_moon` (🌕 Expanded Pack 2 — P0 Critical Rendering Bug)
- **A. Creative Direction**
  - *Emotion:* Serene Mid-Autumn wonder and quiet nocturnal stillness.
  - *Visual Reference:* A luminous golden-ivory harvest moon glowing through wisps of translucent silver clouds in a deep indigo sky.
  - *Signature Moment:* Soft translucent silver mist clouds drifting gently across the moon's warm corona without obscuring it.
- **B. Visual Implementation**
  - *Shapes & Materials:* Retain `orb:moon` + subtle `back:glow` + twinkling `light:star` field. Fix the 16 `smoke` clouds via P0.1 (`drawFront` `.smoke` support, low alpha `0.18–0.26`, large soft multi-lobe puffs drifting slowly horizontally). Replace the hard circular top `.arc` with a soft radial lunar halo.
  - *Timeline:* `0.0–0.6s` night sky & moon rise gently; `0.6–3.2s` gossamer clouds drift past; `3.2–4.0s` tranquil fade.
- **C. Audio Design**
  - `breeze` + `padSwell` + `windChime` (`cathedral` space); drop generic `notePluck`.
- **D. Haptic Design**
  - Intentionally absent (or one ultra-soft `swell` at `0.4s`, intensity `0.12`).
- **E. Implementation Guidance**
  - *Files:* `ios/.../Library/Express/ExpandedC.swift` (`fullMoon()`), `web/src/features/effects/library/expandedC.ts` (`fullMoon`), plus Engine Blueprint P0.1.
  - *Tests:* Regression test asserting `full_moon` has zero unrendered/fallback particle kinds.

---

### 3. `campfire` (🏕️ Expanded Pack 3 — P0 Wrong Visual Metaphor)
- **A. Creative Direction**
  - *Emotion:* Cozy, nostalgic woodland warmth and crackling hearth comfort.
  - *Visual Reference:* Sitting beside a crackling nighttime campfire — crossed dark timber logs glowing ember-orange underneath, dancing layered flames, and lazy sparks spiraling up into the dark pines.
  - *Signature Moment:* Warm layered flames leaping from crossed firewood logs as golden embers drift upward into a dark starry night.
- **B. Visual Implementation**
  - *Shapes & Materials:* **Delete `🏕️` tent emoji completely!** Draw 2 crossed timber logs at `(width/2, height*0.76)` using thick dark-umber `.stroke` segments (`additive: false`, warm charcoal-brown) with a glowing ember-red `.glow` underneath. Stack 14–18 upgraded organic `.flame` tongues (P0.4) at the hearth center + 35 lazy spiraling ember `.spark`s + gentle thin woodsmoke `.smoke` drifting up.
  - *Lighting:* Deep nocturnal `backdrop: 0.66` + warm pulsing amber hearth `vignette`.
  - *Timeline:* `0.0–0.4s` night settles & hearth ignites; `0.4–2.8s` lively crackling flames & spiraling embers; `2.8–3.6s` warm glowing coals fade.
- **C. Audio Design**
  - `fire` + `crackle` (`outdoor` space); remove generic `notePluck` so authentic campfire crackle breathes.
- **D. Haptic Design**
  - Very subtle, irregular crackle micro-taps (`intensity: 0.14–0.22`) or absent.
- **E. Implementation Guidance**
  - *Files:* `ios/.../Library/Express/ExpandedE.swift` (`campfire()`), `web/src/features/effects/library/expandedE.ts` (`campfire`).
  - *Changes:* Remove `glyphs = ["🏕️"]` and its `.glyph` particle; draw crossed log `.stroke`s (`additive: false`) + upgraded `.flame` cluster + warm ember `.glow`.

---

### 4. `fired_up` (🔥 Core Express)
- **A. Creative Direction**
  - *Emotion:* Visceral, unstoppable hype and roaring determination.
  - *Visual Reference:* A wall of roaring orange-gold flames surging up from the bottom edge of the frame, launching turbulent sparks and heat haze.
  - *Signature Moment:* Overlapping turbulent flames surging across the full bottom width with a warm crimson-amber heat vignette.
- **B. Visual Implementation**
  - *Shapes & Materials:* Use upgraded organic `.flame` tongues (P0.4) clustered densely along the bottom edge (`y: 0.84..1.04`, full width) in 3 heat tiers (outer crimson, mid orange, inner gold). **Delete the random curved `.stroke` worm lines.** Add 45 fast swirling ember `.spark`s with `wave` upward motion.
  - *Lighting:* Brief warm-dark ember scrim (`backdrop: 0.24`, dark mahogany) + pulsing bottom heat `vignette` so fire pops on **both** Light and Dark themes.
- **C. Audio Design**
  - `fire` + `crackle` + `bassDrop` (`studio` space). Keep strong.
- **D. Haptic Design**
  - Energetic rising low-rumble `swell` -> crisp `thud` at surge climax (`t=0.45s`).
- **E. Implementation Guidance**
  - *Files:* `ios/.../Library/Express/Mood.swift` (`firedUp()`), `web/src/features/effects/library/express.ts` (`firedUp`).

---

### 5. `aurora` (🌌 Core Express)
- **A. Creative Direction**
  - *Emotion:* Awe-inspiring Arctic wonder and silent celestial beauty.
  - *Visual Reference:* Tall, silky vertical curtains of emerald, teal, and violet light rippling gracefully across a starry polar night.
  - *Signature Moment:* 5–6 overlapping translucent aurora curtains undulating in opposite phases over a crisp twinkling starfield.
- **B. Visual Implementation**
  - *Shapes & Materials:* **Delete all sharp triangular `.beam` cones.** Stack 6 tall, soft `.ribbon` curtains (`size: 160–240 * scale`) staggered across `y: 0.08..0.38` with varied `sway`, `swayRate`, and opposite wave directions in emerald (`rgb(0.15, 0.95, 0.62)`), polar teal, and soft ultraviolet, over a crisp dark-indigo `backdrop: 0.76` and 45 tiny twinkling stars.
- **C. Audio Design**
  - `crystalChoir` + `padSwell` (`cathedral` space). Keep unchanged.
- **D. Haptic Design**
  - Intentionally absent (aurora is silent sky light).
- **E. Implementation Guidance**
  - *Files:* `ios/.../Library/Express/Magic.swift` (`aurora()`), `web/src/features/effects/library/express.ts` (`aurora`).

---

### 6. `wind_gust` (💨 Expanded Pack 1) & 7. `alpine_gust` (🏔️ Expanded Pack 3) — Coordinated Pair
- **A. Creative Direction**
  - *`wind_gust`:* Crisp autumn-park breeze whipping curly streamlines and tumbling leaves briskly across the screen.
  - *`alpine_gust`:* Piercing high-altitude snowstorm blast driving diagonal spindrift snow streaks and sharp icy wind curls across a dark mountain night.
- **B. Visual Implementation**
  - **Both:** **Delete all horizontal `.ribbon` bands** (they read as wavy grey stripes/underwater currents).
  - *`wind_gust`:* 7 slender, fast calligraphic looping wind-curl `.stroke`s (`segment: 0.35`, pale silver-mint, `width: 2.0–3.2`) whipping left-to-right at `t=0.05..2.0s`, carrying 45 fast-spinning veined `confetti:leaf` particles on `wave` trajectories + light dust streaks.
  - *`alpine_gust`:* Dark alpine `backdrop: 0.54`, icy edge `vignette`, 5 razor-thin cyan-white diagonal gust `.stroke`s, 60 high-velocity diagonal snow-streak `drop`s + 45 fast-spinning upgraded crystal `.flake`s blasted at a sharp 25°–30° angle (`dx: 250, dy: 110`).
- **C. Audio Design**
  - *`wind_gust`:* `breeze` (pitch `0.95`) + `swoosh` + `flutter` (leaves).
  - *`alpine_gust`:* `breeze` (pitch `1.35`, howling) + `ice` (crystalline bite).
- **D. Haptic Design**
  - Smooth horizontal sweeping `swell` (`duration: 0.8s`, low sharpness `0.25` for `wind_gust`; crisper `0.55` for `alpine_gust`).
- **E. Implementation Guidance**
  - *Files:* `ExpandedA.swift` / `expandedA.ts` (`windGust`) and `ExpandedE.swift` / `expandedE.ts` (`alpineGust`).

---

### 8. `cherry_blossom` (🌸 Classic) & 9. `rose_petals` (🌹 Core Express) — Coordinated Pair
- **A. Creative Direction**
  - *`cherry_blossom`:* Airy, joyful Japanese spring breeze carrying notched blush-pink sakura petals diagonally across sunlit air.
  - *`rose_petals`:* Slow, sensual, romantic descent of large velvety crimson rose petals spiraling languidly in warm candlelight.
- **B. Visual Implementation**
  - **Both:** **Delete all 14 `.bokeh` soap bubbles!**
  - *`cherry_blossom`:* Use new notched sakura petal subtype (`confetti` `trail: 11`, P0.6) in blush pink/ivory/pale coral, driven by a **diagonal spring breeze** (`dx: 45..95, dy: 70..120`, `wave` motion) with gentle flutter. Subtle warm-blush top mist (`glow`, `alpha: 0.14`).
  - *`rose_petals`:* Larger, broader cupped petals (`size: 11–17 * scale`, deep crimson/burgundy/velvet-rose palette) falling **slowly** (`dy: 40..75`) in wide languid horizontal spirals (`sway: 28..52`, slow `swayRate: 0.8..1.4`) with a warm candlelight amber-rose edge `vignette`.
- **C. Audio Design**
  - *`cherry_blossom`:* `breeze` + pentatonic `windChime` (`outdoor` space). Remove `notePluck`.
  - *`rose_petals`:* Warm `padSwell` + soft `harp` chords (`intimate` space). Remove `notePluck` & `breeze` so they sound completely distinct!
- **D. Haptic Design**
  - Intentionally absent on both (delicate weightless petals).
- **E. Implementation Guidance**
  - *Files:* `CherryBlossom.swift` / `classics.ts` (`cherryBlossom`) and `Love.swift` / `express.ts` (`rosePetals`).

---

### 10. `butterflies` (🦋 Core Express)
- **A. Creative Direction**
  - *Emotion:* Weightless, sunlit garden enchantment.
  - *Visual Reference:* Delicate monarch, morpho, and swallowtail butterflies weaving and darting gracefully along curved figure-8 and S-curve paths across the screen.
- **B. Visual Implementation**
  - **Delete all 12 `.bokeh` soap bubbles.** Rely on upgraded Bezier-wing `drawButterfly` (P0.6). Replace vertical balloon-rise velocity with meandering `bezier`, `figureEight`, and `wave` flight paths with `orientToPath = true` and varied wing-beat speeds (`flip: 2.2..4.0`). Add 18 tiny warm-gold sunlit pollen motes (`front:spark` / soft dots) drifting lazily.
- **C. Audio Design**
  - `flutter` + delicate `windChime` (`outdoor` space); drop `notePluck`.
- **D. Haptic Design**
  - 2 ultra-light `.flutter` bursts (`intensity: 0.14`, `sharpness: 0.35`) when hero butterflies pass center.
- **E. Implementation Guidance**
  - *Files:* `Nature.swift` / `express.ts` (`butterflies`), plus Engine Blueprint P0.6 (`drawButterfly`).

---

### 11. `freeze` (🧊 Expanded Pack 1)
- **A. Creative Direction**
  - *Emotion:* Instant, crisp winter chill freezing the glass of the screen.
  - *Visual Reference:* Organic branching fern-like frost crystals creeping inward from all four corners of a frozen windowpane.
- **B. Visual Implementation**
  - **Delete all sci-fi `.hex` tiles and blown-out white additive blobs.** Grow 8–12 delicate branching dendritic frost trees (`.stroke` paths with side branches) spreading inward from all 4 screen corners + crisp icy-cyan edge `vignette` (`strength: 0.42`) + 24 sharp faceted ice `.shard`s and upgraded crystal `.flake`s.
- **C. Audio Design**
  - `ice` + crisp `breeze` (`cathedral` space). Keep strong.
- **D. Haptic Design**
  - Crisp brittle ice-crack `flutter` (`sharpness: 0.96`, `intensity: 0.42`) as frost creeps inward.
- **E. Implementation Guidance**
  - *Files:* `ExpandedA.swift` / `expandedA.ts` (`freeze`).

---

### 12. `popcorn_pop` (🍿 Expanded Pack 1)
- **A. Creative Direction**
  - *Emotion:* Cheeky, joyful "grab the popcorn" entertainment excitement.
  - *Visual Reference:* Dozens of puffy, buttered cream-and-gold popcorn kernels erupting rapidly from the bottom edge and bouncing playfully.
- **B. Visual Implementation**
  - **Replace 22 flying `🍿` striped buckets** with 45 custom-drawn puffy popcorn kernels (`confetti` `trail: 12`, P0.6) erupting from bottom-center with `bounce` physics (`restitution: 0.45..0.65`) and varied spin + optional single hero `🍿` tub tilting gently at bottom-center.
- **C. Audio Design**
  - Staggered irregular `pop` cues (`8–12` pops over `0.1..2.0s`) + `laughChime`.
- **D. Haptic Design**
  - Crisp irregular micro-pop `tap`s (`sharpness: 0.88`, `intensity: 0.35`) synced to the kernel bursts.
- **E. Implementation Guidance**
  - *Files:* `ExpandedA.swift` / `expandedA.ts` (`popcornPop`), plus Engine Blueprint P0.6 (`confetti` `trail: 12`).

---

### 13. `star_shower` (🌠 Classic)
- **A. Creative Direction**
  - *Emotion:* Quiet cosmic awe watching a Perseid meteor shower.
  - *Visual Reference:* Crisp diagonal shooting stars streaking cleanly across a deep velvet night sky with glowing tapered ionization tails.
- **B. Visual Implementation**
  - **Delete the horizontal purple `.ribbon` stripe and the giant bubble-like `.ring` at `t=3.06s`.** Keep deep indigo `backdrop: 0.74` + 50 varied-size background twinkling stars + 3 staggered waves of diagonal blazing `.comet` meteors (white-hot heads, tapered cyan/gold tails, trailing micro-spark debris) culminating in one luminous hero bolide crossing the full diagonal.
- **C. Audio Design**
  - `swoosh` + `shimmer` + `crystalChoir` (`cathedral` space).
- **D. Haptic Design**
  - Intentionally absent (or one whisper-light `swell` during the hero bolide).
- **E. Implementation Guidance**
  - *Files:* `StarShower.swift` / `classics.ts` (`starShower`).

---

### 14. `sparkles` (✨ Classic — Inline) & 15. `sunshine` (☀️ Core Express) — Light-Mode Contrast Fixes
- **A. Creative Direction**
  - *`sparkles`:* Crisp champagne-gold fairy dust sparkling vividly on **both** white and dark message cards.
  - *`sunshine`:* Warm golden morning sunlight streaming diagonally from the top-right without washing out light-mode text.
- **B. Visual Implementation**
  - *`sparkles`:* Move primary 4-point `.star` glints from additive `light` to `front` with rich warm-gold body (`rgb(0.96, 0.72, 0.16)`) + crisp white core dot so they pop on white cards; replace jagged polygonal `.stroke` with a graceful curved S-arc dust trail.
  - *`sunshine`:* **Delete all 14 `.bokeh` bubbles.** Replace blinding pale-yellow backdrop (`0.18`) with minimal top-right warm glow (`backdrop: 0.04`), deepen volumetric god-rays (P0.5 softened `drawBeam`) to rich honey-amber (`rgb(1.0, 0.70, 0.15)`) so they remain legible on white backgrounds, and add 20 tiny warm golden drifting dust motes.
- **C. Audio Design**
  - *`sparkles`:* `shimmer` + `sparklePing`.
  - *`sunshine`:* `harp` + warm `padSwell` + soft `breeze` (drop `notePluck`).
- **D. Haptic Design**
  - *`sparkles`:* 2 delicate `tap`s (`intensity: 0.16`, `sharpness: 0.92`).
  - *`sunshine`:* Single warm gentle `swell` (`intensity: 0.18`, `sharpness: 0.12`).
- **E. Implementation Guidance**
  - *Files:* `Sparkles.swift` / `classics.ts` (`sparkles`) and `Mood.swift` / `express.ts` (`sunshine`).

---

### 16. `tropical_bloom` (🌺 Pack 2), 17. `flower_bouquet` (💐 Pack 1), 18. `diwali_lamps` (🪔 Pack 2)
- **A. Creative Direction**
  - *`tropical_bloom`:* Sun-drenched island breeze carrying coral hibiscus petals and emerald palm leaves (no spotlight triangle, no cyan bubbles!).
  - *`flower_bouquet`:* Lush blooming floral gift fanning colorful botanical petals outward (no neon pink ring, no soap bubbles!).
  - *`diwali_lamps`:* Sacred, intimate Festival of Lights with warm flickering diyas arranged in perspective depth (no 15-ring UI grid, no soap bubbles!).
- **B. Visual Implementation**
  - *`tropical_bloom`:* Delete `.bubble` and sharp `.beam`; use lush coral/magenta `confetti:petal` + emerald `confetti:leaf` swirling diagonally + soft warm-gold top-corner `.glow` + 3 accent `🌺`.
  - *`flower_bouquet`:* Delete `.ring` and all 12 `.bokeh`; rise 1 hero `💐` from bottom-center, unfurling 3 radial waves of pastel `confetti:petal` + green `confetti:leaf`.
  - *`diwali_lamps`:* Delete all 15 per-lamp `.ring`s and all 12 `.bokeh`; arrange 8 `🪔` lamps along a graceful perspective curve in the lower half, each with a warm flickering `.glow` halo + upgraded organic `.flame` + rising warm gold ember dust.
- **C. Audio Design**
  - *`tropical_bloom`:* `breeze` + `windChime` + `flutter`.
  - *`flower_bouquet`:* `flutter` + `harp` (drop `notePluck`).
  - *`diwali_lamps`:* `bell` + `fire` + `padSwell` (`cathedral` space).
- **D. Haptic Design**
  - Subtle/absent on all three (gentle single warm pulse on `flower_bouquet` bloom).
- **E. Implementation Guidance**
  - *Files:* `ExpandedC.swift` / `expandedC.ts` (`tropicalBloom`, `diwaliLamps`) and `ExpandedA.swift` / `expandedA.ts` (`flowerBouquet`).

---

## Section 3 — Coordinated Family Blueprints for All Remaining 90 Effects (Tier-B & Tier-C)

Each family below is redesigned as a **coordinated set** so shared rendering primitives produce **distinct visual identities** rather than color-swapped clones.

---

### Family A — Magic & Cosmic De-Cloning (`crystal_aura`, `spellbook`, `black_hole`, `time_warp`, `magic_wand`, `portal`, `phoenix`, `dragon_flight`, `solar_eclipse`, `lightning`, `glitch_rain`, `new_journey`)

- **A. Creative Direction:** End the "cyan/purple neon ring + hexagon" monopoly. Every magic effect gets its own physical metaphor and color temperature:
  - `crystal_aura` (`ExpandedA.swift` / `expandedA.ts`): Amethyst quartz refraction — misty lavender-violet nebula + orbiting faceted crystal `.shard` prisms around `🔮` (**zero `.hex`, zero thick `.ring`**).
  - `spellbook` (`ExpandedE.swift` / `expandedE.ts`): Warm antique-gold fantasy grimoire — 5 luminous calligraphic rune `.stroke` flourishes rising out of `📖` (**zero `.hex`, zero `.ring`**).
  - `black_hole` (`ExpandedE.swift` / `expandedE.ts`): Relativistic incandescent singularity — replace thick cyan neon `.ring`s with warm amber-gold/white tilted orbital accretion `.stroke` arcs + inward-spiraling starlight.
  - `time_warp` (`ExpandedC.swift` / `expandedC.ts`): Warm brass-gold chronomancy — replace cyan neon `.ring`s with two counter-clockwise sweeping golden clock-hand `.stroke`s around `⏳` + golden sand sparks reversing upward.
  - `magic_wand` (`ExpandedA.swift` / `expandedA.ts`): Fairy-tale wand flourish — retain the sweeping golden `.stroke` dust trail, **delete the giant purple finale `.ring`**, replace with a crisp golden 4-point starburst cascade.
  - `portal` (`ExpandedC.swift` / `expandedC.ts`): Keeps nested spinning `.hex` vortex cleanly (now unique alongside `shield_up`); add inward-spiraling `orbital` spark streaks.
  - `phoenix` (`ExpandedC.swift` / `expandedC.ts`): **Delete horizontal `.ribbon` and fragile `🐦‍🔥` ZWJ emoji**; draw twin sweeping symmetrical fiery wing `.stroke`s erupting into 20+ luminous custom `butterfly:feather` plumes.
  - `dragon_flight` (`ExpandedE.swift` / `expandedE.ts`): **Delete horizontal `.ribbon`**; fly `🐉` along a bold diagonal S-curve `bezier` path trailing a jade-gold calligraphic `.stroke` wake + clustered organic `.flame` breath.
  - `solar_eclipse` (`ExpandedE.swift` / `expandedE.ts`): Replace thick upper `.arc` bracket with an asymmetrical white-gold "diamond ring" rim `.star` + `.flash` on the upper-right limb of totality.
  - `lightning` (`Magic.swift` / `express.ts`): Add 2–3 thinner branching sub-`.bolt` forks + secondary distant sheet-lightning flash at `t=2.3s`; trim empty tail to `3.2s`.
  - `glitch_rain` (`ExpandedC.swift` / `expandedC.ts`): Preserve emerald matrix rain; add 3 brief horizontal cyan/magenta scanline `.stroke` glitch flickers.
  - `new_journey` (`ExpandedE.swift` / `expandedE.ts`): **Delete `.ribbon` and `.ring`**; curve a golden navigation `.stroke` upward from `🧭` toward a bright Polaris `.star` at top-center.
- **C. Audio Design:** Differentiate timbres — `spellbook` (`flutter` + `harp`), `crystal_aura` (`crystalChoir` + `padSwell`), `time_warp` (`vortex` + reversing `lockClick` ticks), `new_journey` (`lockClick` + `harp`).
- **D. Haptic Design:** `black_hole`/`portal`/`solar_eclipse` keep deep gravitational `swell`; `time_warp` uses crisp ticking `tap`s; `magic_wand`/`spellbook` use delicate `flutter`; `crystal_aura` uses one soft `swell`.

---

### Family B — Romance & Cozy De-Cloning (`heart`, `heart_rain`, `hug`, `heartbeat`, `cupid_arrow`, `love_lock`, `love_letter`, `flying_kisses`, `ring_sparkle`, `blush`, `slow_dance`, `starry_kiss`, `cozy_steam`, `warm_bowl`, `cuddle_bear`, `get_well_soon`, `thank_you`, `housewarming`, `sleepy_zzz`, `good_night`)

- **A. Creative Direction:** Eliminate all 10–14 soap-bubble `.bokeh` loops and generic pink `.ring` stamps across this entire family; give each intimate emotion an unmistakable visual gesture:
  - `heart` (`Hearts.swift` / `classics.ts`): Delete 14 `.bokeh` + thick `.ring`; deepen ruby-rose gradient for Light-mode pop; pulse soft warm `.glow` on each beat.
  - `heart_rain` (`HeartRain.swift` / `classics.ts`): Delete 14 `.bokeh`; enrich 3-tier parallax sizes/opacities of `.heart`.
  - `hug` (`Hug.swift` / `classics.ts`): **Break identity collision with `heart`** — delete giant center `.heart`, `.ring`, and 14 `.bokeh`; draw **two warm amber-peach luminous ribbon-arms (`.stroke`)** sweeping inward from left/right screen edges to overlap in a warm embracing cocoon + breathing peach `vignette`.
  - `heartbeat` (`Love.swift` / `express.ts`): Replace floating heart clutter with a sweeping crimson **ECG pulse line (`.stroke`)** racing horizontally across center with two sharp lub-dub peaks synced to `heartbeat` cues + deep crimson radial vignette.
  - `cupid_arrow` (`ExpandedC.swift` / `expandedC.ts`): **Break 1.00 clone of `love_lock`** — animate a crisp diagonal golden `.stroke` arrow piercing a drawn ruby `.heart` with a golden sparkle burst (no static `💘` inside a neon ring).
  - `love_lock` (`ExpandedE.swift` / `expandedE.ts`): Delete pink neon `.ring`; focus on crisp `🔓` → `🔒` mechanical snap with warm golden metallic glint `.star`s in `front` synced to `lockClick`.
  - `love_letter` (`ExpandedA.swift` / `expandedA.ts`): Delete center `.ring`; glide `💌` in on a `bezier` arc, releasing an elegant S-curve plume of rose-gold hearts + warm cream-rose edge `vignette`.
  - `flying_kisses` (`ExpandedA.swift` / `expandedA.ts`): Switch vertical float to playful diagonal blown-kiss `bezier`/`wave` arcs with `front` rose-gold sparkle trails.
  - `ring_sparkle` (`ExpandedA.swift` / `expandedA.ts`): **Delete `.hex`agons and thick outer `.ring`**; fire crisp multi-angle prismatic diamond `.star` glints + tiny faceted `.shard` refractions directly off the diamond crown of `💍`.
  - `blush` (`ExpandedC.swift` / `expandedC.ts`): Delete 10 `.bokeh`; bloom **two symmetric warm rose-peach cheek-blush `.glow`s** on left and right edges (`x=0.18w, 0.82w`) + 6 shy floating mini-hearts.
  - `slow_dance` (`ExpandedC.swift` / `expandedC.ts`): Delete 12 `.bokeh`; rely on P0.5 softened warm spotlight `.beam` gently swaying over `💃🕺` + drawn `.note`s.
  - `starry_kiss` (`ExpandedE.swift` / `expandedE.ts`): Delete `.ring`; sweep one luminous midnight stardust `.stroke` carrying rose-gold heart-kiss glints.
  - `cozy_steam` (`ExpandedA.swift` / `expandedA.ts`): Delete 10 `.bokeh`; keep the lovely rising calligraphic steam `.stroke`s over `☕️` with subtle warm taupe contrast for Light mode.
  - `warm_bowl` (`ExpandedC.swift` / `expandedC.ts`): **Break 0.96 clone of `cuddle_bear`** — delete 12 `.bokeh` and `.heart`s; add 4 wide curling aromatic broth steam `.stroke`s + warm amber culinary glow around `🍜`.
  - `cuddle_bear` (`ExpandedE.swift` / `expandedE.ts`): **Delete nonsensical `.smoke` and 12 `.bokeh`**; give `🧸` gentle rhythmic squeeze `beats` + warm honey-peach breathing `.glow` + soft floating `.heart`s.
  - `get_well_soon` (`ExpandedA.swift` / `expandedA.ts`), `thank_you` (`Support.swift` / `express.ts`), `housewarming` (`ExpandedE.swift` / `expandedE.ts`): Delete all `.bokeh` and `.ring` stamps from all three; give `get_well_soon` a soothing mint-peach vignette, `thank_you` warm golden-hour rising dust, and `housewarming` slender chimney smoke aligned to the roof of `🏡`.
  - `sleepy_zzz` (`ExpandedA.swift` / `expandedA.ts`) & `good_night` (`Mood.swift` / `express.ts`): Delete 12 `.bokeh` from `sleepy_zzz` (use clean ascending `wave` of 6 `💤`); remove the spinner-like `.arc` around the moon in `good_night`.
- **C. Audio Design:** Strip `notePluck` from `heart_rain`, `thank_you`, `get_well_soon`, `warm_bowl`, `cuddle_bear`, `blush`, `sleepy_zzz`, `housewarming`, `love_letter` — use `harp`, `padSwell`, `squeeze`, `lullaby`, `windChime`, and `bell` instead.
- **D. Haptic Design:** Keep `hug`/`cuddle_bear` warm `swell`, `heartbeat` crisp lub-dub, `love_lock` sharp `lockClick`; make `good_night`, `sleepy_zzz`, `heart_rain`, `warm_bowl` absent/ultra-soft.

---

### Family C — Celebration & Showcase De-Cloning (`celebration`, `balloons`, `firecrackers`, `champagne`, `golden_rain`, `victory`, `birthday_cake`, `sky_lanterns`, `red_envelopes`, `cheers`, `pinata`, `gold_star`, `crown_royalty`, `first_place`, `spotlight`, `sunset_glow`, `wedding_bells`, `ribbon_cut`, `pizza_party`, `standing_ovation`, `graduation_caps`, `make_it_rain`, `drumroll`)

- **A. Creative Direction:** Break the "sunburst + neon ring + bokeh + emoji" showcase clone and clean up classic party effects:
  - `celebration` (`Celebration.swift` / `classics.ts`): **Delete giant white-gold `.ring` and laser-wire `.stroke`s**; fire crisp corner bursts of tumbling `confetti:streamer` + metallic foil confetti.
  - `balloons` (`Balloons.swift` / `classics.ts`): **Delete 14 `.bokeh` bubbles**; upgrade 3D radial shading via P0.6 (`drawBalloon`).
  - `firecrackers` (`Firecrackers.swift` / `classics.ts`): Add brief warm charcoal scrim (`backdrop: 0.22`) for Light-mode spark contrast; replace finale `.ring` with 3 tight multi-pop red-gold spark clusters.
  - `champagne` (`Celebrate.swift` / `express.ts`) & `cheers` (`ExpandedC.swift` / `expandedC.ts`): Delete all `.bokeh` bubbles and bottle `.ring`; focus `champagne` on fine vertical gold micro-bubble fizz streams, and `cheers` on a golden foam-droplet clink splash in `front`.
  - `golden_rain` (`Celebrate.swift` / `express.ts`): Delete 14 `.bokeh`; switch audio from `rain`/`notePluck` to metallic `clink` + `sparklePing`.
  - `sky_lanterns` (`ExpandedA.swift` / `expandedA.ts`): Delete 12 `.bokeh`; add 6–8 tiny distant slow-rising lanterns for deep parallax.
  - `birthday_cake` (`ExpandedA.swift` / `expandedA.ts`): Benefit from upgraded `drawFlame` (P0.4); trim confetti tail by ~0.7s.
  - `red_envelopes` (`ExpandedA.swift` / `expandedA.ts`): Delete yellow `.ring` and grey `🪙` emoji; showcase drawn gold `confetti:coin` + red-gold `confetti:bill`.
  - `gold_star` (`ExpandedC.swift` / `expandedC.ts`): **Break 1.00 clone of `crown_royalty`** — delete `.ring` and full-screen `.ray`; stamp a beveled **5-point gold star (`confetti` `trail: 13`, P0.6)** with `spring` overshoot + crisp tight sparkle glints.
  - `crown_royalty` (`ExpandedE.swift` / `expandedE.ts`): Delete 2 harsh `.beam` triangles; frame `👑` with royal velvet-amethyst `vignette` + jewel-toned `.shard` glints (`fanfare` + `sparklePing`).
  - `first_place` (`ExpandedE.swift` / `expandedE.ts`): Delete 12 `.bokeh`, `.ring`, and `.ray`; lean 100% into **paparazzi camera-flash strobes** (5–6 edge `.flash` + crisp lens-flare `.star`s synced to `cameraSnap`).
  - `victory` (`Celebrate.swift` / `express.ts`): Delete `.ring`; add subtle warm gold scrim (`backdrop: 0.14`) so trophy rays/confetti read on Light mode.
  - `spotlight` (`ExpandedE.swift` / `expandedE.ts`) vs `sunset_glow` (`ExpandedC.swift` / `expandedC.ts`): **Break 1.00 clone** — `spotlight` deletes 12 `.bokeh` + `.ring`, uses P0.5 softened dual sweeping theater `.beam`s + tiny warm dust motes; `sunset_glow` deletes 12 `.bokeh` + thick orange `.arc`, lowers `orb:sunCore` setting softly behind 3 coral-gold horizon `.ribbon` clouds.
  - `wedding_bells` (`ExpandedE.swift` / `expandedE.ts`): Delete 12 `.bokeh` + `.ring`; sway twin `🔔` in upper third emitting delicate champagne chime `.arc`s + ivory petals.
  - `ribbon_cut` (`ExpandedE.swift` / `expandedE.ts`): Replace wavy `.ribbon` + `.ring` with two taut crimson `.stroke` halves visibly parting when `✂️` snips center.
  - `pinata` (`ExpandedC.swift` / `expandedC.ts`) & `pizza_party` (`ExpandedE.swift` / `expandedE.ts`) & `drumroll` (`ExpandedE.swift` / `expandedE.ts`): Delete generic yellow 12-spike `.burst` + `.ring` from all three; `pinata` enlarges custom wrapped `confetti:candy` 1.4×; `pizza_party` fans 8 `🍕` slices radially like a whole pizza; `drumroll` builds 1.4s of accelerating rhythmic sparks/beats before a crisp gold cymbal-crash flash.
  - `standing_ovation` (`ExpandedA.swift` / `expandedA.ts`): Delete 12 `.bokeh` + `.ring`; add warm theater scrim (`backdrop: 0.28`) + 6–8 lower-third bouncing `👏`.
  - `graduation_caps` (`ExpandedA.swift` / `expandedA.ts`) & `make_it_rain` (`ExpandedA.swift` / `expandedA.ts`): Trim emoji density (`18 → 11` caps, `22 → 2` hero cash emojis letting drawn `confetti:bill` shine); move gold glints to `front` for Light-mode legibility.

---

### Family D — Nature, Mood & Fun Craft Polish (`fireflies`, `autumn_leaves`, `dandelion_wishes`, `holiday_lights`, `sakura_night`, `rainbow`, `zen_lotus`, `jellyfish`, `coral_reef`, `volcano`, `rocket_launch`, `spooky_bats`, `lucky_clovers`, `spring_sprout`, `steam_puff`, `lol`, `boom`, `slap`, `silly_honk`, `high_five`, `fist_bump`, `you_got_this`, `mind_blown`, `chefs_kiss`, `music_vibe`, `recharge`, `level_up`, `facepalm`, `duck_parade`, `brain_freeze`, `bubble_tea`, `ghost_boo`, `mic_drop`, `ninja_vanish`, `shield_up`)

- **Quick-Win Bokeh / Clutter Removals (Elevates 10+ Effects Immediately to Tier A):**
  - `fireflies` (`Nature.swift` / `express.ts`): Delete 8 `.bokeh` bubbles; give 6 hero fireflies `figureEight` drift.
  - `dandelion_wishes` (`ExpandedA.swift` / `expandedA.ts`): Delete 12 `.bokeh` bubbles; warm-tint pappus slightly for Light-mode legibility.
  - `holiday_lights` (`ExpandedA.swift` / `expandedA.ts`): Delete/soften 12 `.bokeh`; benefit from P0.3 upgraded `.flake`.
  - `sakura_night` (`ExpandedE.swift` / `expandedE.ts`): Delete 14 `.bokeh`; use notched sakura petal (`trail: 11`).
  - `rainbow` (`ExpandedA.swift` / `expandedA.ts`): Delete 12 `.bokeh`; move 7 rainbow arch bands to `front` so they read vividly on Light mode!
  - `zen_lotus` (`ExpandedC.swift` / `expandedC.ts`): Delete 10 `.bokeh`; desaturate 3 neon cyan/magenta `.ring`s into soft pearl-sage water ripples in `front`.
  - `jellyfish` (`ExpandedC.swift` / `expandedC.ts`) & `coral_reef` (`ExpandedE.swift` / `expandedE.ts`): Delete all `.bokeh` circles (redundant with real `.bubble`s); give `jellyfish` soft trailing bioluminescent `.glow`s and school `coral_reef` fish in a graceful `wave`.
  - `autumn_leaves` (`Nature.swift` / `express.ts`): Remove or gossamer-soften the 2 thick white `.stroke` worms.
  - `lucky_clovers` (`ExpandedA.swift` / `expandedA.ts`): Delete thick yellow `.ring`; enlarge `confetti:clover` 1.3×.
- **Fire & Impact Craft Upgrades:**
  - `volcano` (`ExpandedC.swift` / `expandedC.ts`): Emphasize high-arcing gravity-drooping molten `.comet` lava bombs + multi-point dark ash `.smoke` plume (with P0.4 upgraded `.flame`).
  - `rocket_launch` (`ExpandedC.swift` / `expandedC.ts`): Billow launchpad `.smoke` left/right horizontally (`dx: ±60`); soften apex `.ring`.
  - `steam_puff` (`ExpandedA.swift` / `expandedA.ts`): Delete `.flame` teardrops and `fire` cue; blast twin directional cool-grey pressurized `.smoke` jets left and right + crimson edge `vignette`.
  - `boom`, `slap` (`Fun.swift` / `express.ts`), `high_five` (`Support.swift` / `express.ts`), `fist_bump` (`ExpandedC.swift` / `expandedC.ts`), `chefs_kiss` (`ExpandedC.swift` / `expandedC.ts`), `you_got_this` (`Support.swift` / `express.ts`): Fix Light-mode contrast collapse by moving key impact rays/stars/chevrons to `front` with rich warm-amber/crimson contrast (or adding brief `0.14–0.25` contrast scrim); remove `.flame` from `you_got_this`; remove `.ring` from `chefs_kiss` and `slap`.
  - `mind_blown` (`Mood.swift` / `express.ts`): Add brief cosmic violet scrim (`backdrop: 0.45`) during explosion climax + spiral orbital spark trails.
- **Fun, Music & Light Polish:**
  - `lol` (`Fun.swift` / `express.ts`): Reduce from 35 cluttered emojis to ~12 well-spaced `bounce`-arcing emojis; delete generic comic `.burst`.
  - `silly_honk` (`ExpandedA.swift` / `expandedA.ts`): Replace generic `.burst` with sideways comic sound-wave `.arc`s + `spring` bounce.
  - `music_vibe` (`ExpandedC.swift` / `expandedC.ts`): Delete 10 `.bokeh` + 14 `🎵🎶` emojis; let vibrant drawn `.note`s dance on a sinusoidal equalizer `wave`.
  - `facepalm` (`ExpandedE.swift` / `expandedE.ts`): Delete 18 celebratory `.star`s; lean into deadpan downward slump + crisp cartoon sweatdrop.
  - `spring_sprout` (`ExpandedC.swift` / `expandedC.ts`) & `duck_parade` (`ExpandedE.swift` / `expandedE.ts`): Move dew glints / elliptical pond ripples from `light` to `front` for Light-mode legibility.
  - `recharge` (`ExpandedC.swift` / `expandedC.ts`) & `level_up` (`ExpandedE.swift` / `expandedE.ts`): Keep `arcade` audio exclusive to `level_up`; remove smooth circular `.ring` from `level_up` to keep 8-bit geometry pure.
  - `spooky_bats` (`ExpandedA.swift` / `expandedA.ts`), `ghost_boo` (`ExpandedA.swift` / `expandedA.ts`), `mic_drop` (`ExpandedC.swift` / `expandedC.ts`), `ninja_vanish` (`ExpandedC.swift` / `expandedC.ts`), `bubble_tea` (`ExpandedE.swift` / `expandedE.ts`), `brain_freeze` (`ExpandedE.swift` / `expandedE.ts`), `shield_up` (`ExpandedE.swift` / `expandedE.ts`): Minor polish only (route bats across moon, trim mini-ghost count, add secondary floor ripple on `mic_drop`, add 4 clearing leaves on `ninja_vanish`, warm-tint `bubble_tea` bubbles for Light mode).

---

## Section 4 — Preserve List (11 Tier-A Benchmark Effects — Do NOT Over-Engineer)

These 11 effects already achieve strong visual identity, theme accuracy, and sensory coherence. Keep their choreographies intact (only inheriting automatic Phase 0 beam/bokeh improvements where applicable):

1. `fireworks` (`Fireworks.swift` / `classics.ts`)
2. `disco_ball` (`ExpandedA.swift` / `expandedA.ts`)
3. `forever_infinity` (`ExpandedE.swift` / `expandedE.ts`)
4. `red_thread` (`ExpandedC.swift` / `expandedC.ts`)
5. `prism_beam` (`ExpandedE.swift` / `expandedE.ts`)
6. `comet` (`ExpandedA.swift` / `expandedA.ts`)
7. `ufo_beam` (`ExpandedA.swift` / `expandedA.ts`)
8. `red_alert` (`ExpandedC.swift` / `expandedC.ts`)
9. `ocean_wave` (`ExpandedA.swift` / `expandedA.ts`)
10. `rain` (`Mood.swift` / `express.ts`)
11. `love_bubbles` (`Love.swift` / `express.ts` — optional 1-line deletion of redundant `.bokeh` only)

---

## Section 5 — Verification & Regression Test Checklist (For Next Implementation Round)

1. **Automated Layer-Safety Test (iOS & Web):** Every `Particle.Kind` in `script.back`, `script.light`, and `script.front` across all 119 effects must be explicitly handled by `drawBack` / `drawLight` / `drawFront` (catches `full_moon`'s `front:smoke` bug at test time).
2. **Dual-Theme Visual Contact-Sheet QA:** Render all modified effects at `18%, 42%, 65%, 85%` duration on **both** Dark (`#12151C`) and Light (`#F4F6FA`) backgrounds with simulated chat bubbles and visually inspect before merge.
3. **iOS / Web Parity Test:** Confirm identical particle counts, durations, acoustic spaces, and cue timelines for fixed seed `42` between Swift (`EffectScriptTests`) and TypeScript (`effectsEngine.test.ts`).
4. **Full Halo Verification Gate:** Run `swift test --package-path ios/Packages/HaloCore -Xswiftc -warnings-as-errors`, `scripts/check-boundaries.sh`, `swiftlint --strict`, and `npm test` in `web/`.
