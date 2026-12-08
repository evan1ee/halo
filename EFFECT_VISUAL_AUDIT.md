# Halo Effects — Complete Visual & Sensory Quality Audit (All 119 Effects)

> **Post-Refinement Status (2026-12-08):** The baseline audit documented below has been **executed in full** across iOS (`HaloDesignSystem`) and Web (`web/src/features/effects`). All 6 shared engine primitives were refined, the critical `full_moon` `front:smoke` layer bug was fixed with automated regression tests, all 108 targeted effects were redesigned/polished (while preserving the 11 Tier-A benchmarks), and preliminary internal unlabelled blind recognition testing passed **59/60 in Round 1** and **12/12 in Round 2 (60/60 total)** across Dark and Light renders (independent human blind testing remains **PENDING**). See [`EFFECT_REFINEMENT_PROGRESS.md`](EFFECT_REFINEMENT_PROGRESS.md), [`EFFECT_BLIND_RECOGNITION_REPORT.md`](EFFECT_BLIND_RECOGNITION_REPORT.md), [`EFFECT_SENSORY_QA_REPORT.md`](EFFECT_SENSORY_QA_REPORT.md), and [`EFFECT_FINAL_ACCEPTANCE_REPORT.md`](EFFECT_FINAL_ACCEPTANCE_REPORT.md) for verified post-refinement outcomes.

**Baseline Audit Date:** 2026-12-08  
**Scope:** Individual audit of all **119 Halo Effects** (11 Classics, 22 Core Express, 86 Expanded Express) across iOS (`HaloDesignSystem`) and Web (`web/src/features/effects`).  
**Evidence Tags:**
- **`[Visually Verified]`** — Rendered via Playwright HTML5 Canvas (`buildEffectScript` + `drawEffectScript`, seed `42`, `normal` intensity) and directly inspected in PNG contact sheets (80 effects).
- **`[Code-Audited]`** — Audited via exact Swift & TypeScript source code, particle/layer/motion/cue/haptic extraction, and shared renderer primitive behavior (39 effects; all 119 were also code-audited).
- **Audio & Haptics:** Code-analyzed from `EffectAudioEngine.swift` / `effectAudio.ts` and `EffectHapticsEngine.swift` / `effectHaptics.ts` (not live-listened or physically felt on iPhone Taptic Engine).

---

## Part 1: 11 Classic Effects

### 1. `fireworks` (🎆 Celebrate) `[Visually Verified]`
1. **Current visual experience:** Dark twilight veil (`backdrop=0.48`), climbing rocket comets (`comet`) erupting into multi-color spherical chrysanthemum/peony/willow bursts (`spark` + `flash`), trailing downward with gravity and twinkle.
2. **Intended experience:** Joyful, dramatic night-sky pyrotechnic show with clear launch → burst → golden ember cascade.
3. **Problems:** Minor only — already one of the strongest effects in Halo. Initial burst flash (`t=0.89s`) is slightly flat white-pink on dark backgrounds; zero major flaws.
4. **Root cause:** `Fireworks.swift` / `classics.ts` uses well-tuned ballistic drag + gravity + shell archetypes (`peony`, `chrysanthemum`, `willow`, `ring`, `palm`, `heart`, `glitter`).
5. **Visual direction:** **Preserve as Benchmark (Tier A).** Keep composition intact; optionally warm the initial flash core gradient slightly.
6. **Refinement instructions:** No structural rewrite needed. Keep `Fireworks.swift` and `classics.ts` (`fireworks`) as-is.
7. **Sensory refinement:** `launch`/`whistle`/`boom`/`crackle` + `outdoor` space + core haptics fit naturally. Keep unchanged.
8. **Priority:** Low (Preserve)
9. **Platform impact:** Both (iOS/Web parity is strong; Web lacks CoreHaptics rumble).

### 2. `firecrackers` (🧨 Celebrate) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop (`0.00`), frantic serpentine spark trail snapping across screen with red paper scraps (`confetti:rect`), smoke puffs (`smoke`), flashes, and a large yellow neon `ring` at `t=2.66s`.
2. **Intended experience:** Energetic, crackling Lunar New Year string-of-firecrackers chain with popping red paper wrappers, sharp sparks, and smoky aftermath.
3. **Problems:** (a) Zero backdrop causes the 399 additive `light` sparks to wash out severely on light-mode chat timelines; (b) the large thin yellow `ring` at `t=2.66s` reads as a generic sci-fi shockwave rather than a paper firecracker finale.
4. **Root cause:** `backdrop = 0` with `399/551` particles in additive `light` layer; finale uses `kind: .ring`.
5. **Visual direction:** Add a subtle warm-charcoal contrast scrim (`backdrop: 0.22`) during peak crackle, replace the finale `ring` with a tight red-gold multi-pop spark cluster + shredded red paper burst.
6. **Refinement instructions:** In `Firecrackers.swift` & `classics.ts` (`firecrackers`), add brief `backdrop = 0.22` (warm dark crimson-charcoal), replace finale `.ring` with 3 staggered tight spark/paper pops, and keep the screen shake.
7. **Sensory refinement:** `pop`/`bang`/`crackle` + crisp haptics are strong; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 3. `celebration` (🎉 Celebrate) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, two bottom-corner white/gold `stroke` arcs launch upward into a giant bright white-gold neon `ring` at `t=0.57s`, followed by falling paper confetti (`rect`, `circle`, `streamer`).
2. **Intended experience:** Classic, joyful party-popper confetti blast with crisp curling ribbons and celebratory paper flutter.
3. **Problems:** The giant glowing white/gold `ring` at `t=0.57s` looks like an artificial sci-fi portal/target ring stamped over party confetti, and the two bottom `stroke` trails look like neon laser wires rather than paper streamers.
4. **Root cause:** `Celebration.swift` / `classics.ts` adds a huge additive `.ring` and glowing `.stroke` paths to a physical paper-confetti effect.
5. **Visual direction:** Pure physical party-popper exuberance: crisp twin corner bursts of varied confetti (rectangles, metallic gold foil squares, curly streamers) with buoyant air-drag flutter and zero sci-fi neon ring.
6. **Refinement instructions:** Remove the giant `.ring`; replace the glowing neon `.stroke` wires with fast-ejected tumbling `confetti:streamer` ribbons + small brief pop-flash at the two bottom corners.
7. **Sensory refinement:** `cannon` + `applause` + crisp pop haptics fit well; keep.
8. **Priority:** High
9. **Platform impact:** Both

### 4. `balloons` (🎈 Celebrate) `[Visually Verified]`
1. **Current visual experience:** Colorful flat oval balloons with curly strings rise from the bottom (`t=0.89–3.22s`), popping into confetti near the top, while **14 giant semi-transparent soap bubbles (`bokeh`)** clutter the background.
2. **Intended experience:** Cheerful, buoyant glossy helium balloons floating gently upward with soft 3D sheen and playful pops.
3. **Problems:** (a) 14 hollow-rimmed `bokeh` circles look like soap bubbles competing with the balloons; (b) `drawBalloon` draws flat solid-color ovals with a flat white pill, lacking 3D volume/translucency.
4. **Root cause:** `Balloons.swift` spawns 14 `.bokeh` particles; `EffectRenderer.swift` L263 fills balloon with flat `.color(particle.color)`.
5. **Visual direction:** Clean floating 3D-shaded translucent balloons (radial gradient highlight + rim bounce light + swaying string) with zero background soap bubbles.
6. **Refinement instructions:** Remove all 14 `.bokeh` particles in `Balloons.swift` & `classics.ts`; upgrade `drawBalloon` in `EffectRenderer.swift` & `effectRenderer.ts` to use an offset radial gradient (bright specular upper-left, rich saturated midtone, darker lower-right rim bounce).
7. **Sensory refinement:** `pop` + `notePluck` is playful; consider replacing `notePluck` with light `bubblePop`/`pop` + soft `breeze` so it doesn't sound like 58 other `notePluck` effects.
8. **Priority:** High
9. **Platform impact:** Both

### 5. `sparkles` (✨ Celebrate — Inline) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop (`0.00`), 49 additive `light` particles (pink/white 4-point `.star`s and a jagged pink `.stroke` zigzag line at `t=0.71s`).
2. **Intended experience:** Crisp, magical golden-champagne fairy-dust glints dancing cleanly over an inline message card on both Light and Dark themes.
3. **Problems:** (a) **Invisible on Light Mode:** 100% additive light-layer particles over `backdrop = 0` vanish completely on white/light chat bubbles; (b) the straight-segmented pink `.stroke` at `t=0.71s` looks like a jagged laser line rather than organic sparkle dust.
4. **Root cause:** `Sparkles.swift` puts all 49 particles in `light` (`.plusLighter`) with `backdrop = 0`, and draws a polygonal `.stroke`.
5. **Visual direction:** Warm champagne-gold & pearl 4-point and 6-point glints rendered in `front` (with warm amber outer glow + crisp white core) so they sparkle legibly on BOTH white and dark cards, tracing a smooth curved S-arc instead of a jagged line.
6. **Refinement instructions:** Move primary glint stars to `front` with warm gold fill + white core; smooth the `.stroke` into a curved Bezier flourish with tapered width and reduced opacity.
7. **Sensory refinement:** `shimmer` + `sparklePing` + delicate micro-taps fit well; keep light.
8. **Priority:** Critical (Light-mode invisibility on a Classic effect)
9. **Platform impact:** Both

### 6. `heart` (❤️ Love) `[Visually Verified]`
1. **Current visual experience:** Large pink drawn heart swells in center inside a **thick glowing pink neon `ring`** (`t=0.66s`), surrounded by **14 giant pink soap bubbles (`bokeh`)**, then bursts into smaller hearts.
2. **Intended experience:** Warm, heartfelt, iconic love beat — lush crimson-rose heart radiating genuine warmth and floating mini-hearts.
3. **Problems:** (a) 14 hollow-rimmed `bokeh` circles read as pink soap bubbles; (b) the large neon `ring` makes it look identical to `hug` and `flower_bouquet`; (c) zero backdrop washes out additive hearts on light mode.
4. **Root cause:** `Hearts.swift` spawns 14 `.bokeh` + thick `.ring`; `drawBokeh` renders soap bubbles.
5. **Visual direction:** Sculpted, velvety deep-rose heart pulsing with a soft warm radial aura (no hard neon ring, no soap-bubble bokeh), releasing delicate drifting satin hearts and tiny warm gold glints.
6. **Refinement instructions:** Remove all 14 `.bokeh` particles and the thick `.ring` from `Hearts.swift` & `classics.ts`; deepen heart gradient to rich ruby-rose so it pops on Light mode; add soft radial `.glow` pulse synchronized to heartbeat.
7. **Sensory refinement:** `heartbeat` + `padSwell` + rhythmic double-thump haptic is great; keep.
8. **Priority:** High
9. **Platform impact:** Both

### 7. `heart_rain` (💕 Love) `[Visually Verified]`
1. **Current visual experience:** Pink/coral/peach hearts rain down from top, accompanied by **14 giant pink soap bubbles (`bokeh`)** drifting behind them.
2. **Intended experience:** Joyful, romantic shower of multi-depth fluttering hearts drifting gently down the screen.
3. **Problems:** The 14 giant `bokeh` bubbles dominate the lower half of the screen at `t=0.84s` and `t=1.95s`, distracting from the hearts and turning the scene into "hearts + soap bubbles".
4. **Root cause:** `HeartRain.swift` spawns 14 `.bokeh` particles with `drawBokeh`'s hollow-rim bubble style.
5. **Visual direction:** Clean 3-layer parallax cascade of hearts (distant soft translucent rose, midground glossy crimson, foreground warm coral) with gentle horizontal flutter — zero bokeh bubbles.
6. **Refinement instructions:** Remove all 14 `.bokeh` particles from `HeartRain.swift` & `classics.ts`; increase size/opacity parallax contrast across 3 depth tiers of `.heart`.
7. **Sensory refinement:** Reduce `notePluck` prominence or switch to soft `harp` arpeggio + whisper-light haptics.
8. **Priority:** Medium
9. **Platform impact:** Both

### 8. `hug` (🤗 Support) `[Visually Verified]`
1. **Current visual experience:** Large pink heart in the center with two thin pale curved `stroke` lines touching its sides (`t=0.59–1.38s`), a glowing `ring`, and **14 pink soap bubbles (`bokeh`)**.
2. **Intended experience:** Warm, enveloping physical embrace — the feeling of arms wrapping gently around you and holding close.
3. **Problems:** **Looks nearly identical to `heart`!** A giant pink heart + pink ring + 14 pink soap bubbles communicates "heart", not "hug". The two tiny side strokes are barely readable as an embrace.
4. **Root cause:** `Hug.swift` centers a giant `.heart` + `.ring` + 14 `.bokeh`, duplicating `Hearts.swift`'s silhouette.
5. **Visual direction:** Remove the giant center heart and soap bubbles. Compose **two warm amber-peach luminous ribbon-arms (`drawStroke`)** sweeping inward from left and right screen edges, overlapping in a gentle golden-rose cocoon embrace at center, paired with a warm breathing peach-amber `vignette` squeeze.
6. **Refinement instructions:** Rewrite `Hug.swift` & `classics.ts` (`hug`) around dual sweeping Bezier `.stroke` ribbons converging from `x=0` and `x=width`, warm peach `.glow` + `.vignette` breathing swell, and a small scattering of warm gold/rose embers (no `.bokeh`, no `.ring`, no giant center `.heart`).
7. **Sensory refinement:** `squeeze` + warm `padSwell` + continuous CoreHaptics `.swell`/`.pulse` are already ideal for a hug! Preserve.
8. **Priority:** High (Identity collision with `heart`)
9. **Platform impact:** Both

### 9. `star_shower` (🌠 Magic) `[Visually Verified]`
1. **Current visual experience:** Dark indigo sky (`backdrop=0.74`), **a thick wavy purple horizontal `ribbon` stripe** across the upper third, diagonal thin meteor lines, and at `t=3.06s` a **giant bright white-rimmed circle/orb** that looks like a UFO or soap bubble!
2. **Intended experience:** Breathtaking Perseid meteor shower — crisp diagonal shooting stars streaking across a deep velvet starfield with glowing ionization trails.
3. **Problems:** (a) The horizontal purple `ribbon` looks like an awkward aurora stripe copied from `aurora`; (b) the giant white-rimmed circle at `t=3.06s` (`ring` + `flash`) looks completely out of place (like a bubble/planet impact); (c) meteors are too thin/sparse compared to the distracting background stripe.
4. **Root cause:** `StarShower.swift` injects a `.ribbon` and a large hero `.ring` + `.flash` into a meteor shower.
5. **Visual direction:** Pure nocturnal cosmos: deep indigo-black veil, subtle twinkling background starfield (tiny varied sizes), and 3 staggered waves of diagonal blazing meteors (`comet` + tapered `spark` trails in silver-blue, gold, and cyan) culminating in one dramatic hero bolide streaking across the diagonal with a soft debris tail (no ribbon, no giant ring).
6. **Refinement instructions:** Remove `.ribbon` and the giant `.ring` from `StarShower.swift` & `classics.ts`; increase meteor trail richness (tapered hot white head -> cyan/gold tail + trailing micro-sparks).
7. **Sensory refinement:** `swoosh` + `shimmer` + `crystalChoir` fits well; keep haptics whisper-light or absent.
8. **Priority:** Critical (Wrong visual elements on a Classic effect)
9. **Platform impact:** Both

### 10. `cherry_blossom` (🌸 Nature) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, **14 giant pink soap bubbles (`bokeh`)** dominating the frame while tiny flat pink `confetti:petal` chips tumble downward (`t=0.89–3.22s`).
2. **Intended experience:** Poetic Japanese sakura flurry — unmistakable delicate 5-petal pink blossoms and notched petals carried on a diagonal spring breeze.
3. **Problems:** (a) **1.00 visual / 0.96 audio clone of `rose_petals`**; (b) 14 giant hollow-rimmed soap bubbles overpower the petals; (c) `confetti:petal` is a tiny generic almond sliver that flips flat like paper confetti.
4. **Root cause:** `CherryBlossom.swift` spawns 14 `.bokeh` + generic `petal()` helper; `EffectRenderer.swift` L366 draws a tiny symmetric pointed oval with `scaleBy(y: abs(turn))`.
5. **Visual direction:** Zero bokeh bubbles. Add a notched sakura petal silhouette (heart-notched tip + soft pink-to-white gradient) plus occasional whole 5-petal sakura blossoms drifting on a **graceful diagonal wind-gust sweep** from top-left to bottom-right.
6. **Refinement instructions:** Remove all 14 `.bokeh` particles from `CherryBlossom.swift` & `classics.ts`; add a notched sakura petal variant and diagonal gust wave motion (`wave` + horizontal breeze); add subtle warm-blush top mist (`glow`, very low alpha) for light-mode contrast.
7. **Sensory refinement:** Replace `notePluck` with delicate pentatonic `windChime` + soft `breeze`; make haptics intentionally absent or a single feather-light tap.
8. **Priority:** Critical (Clone + Soap-bubble pollution on a Classic effect)
9. **Platform impact:** Both

### 11. `snow` (❄️ Nature) `[Visually Verified — Dark & Light Closeup]`
1. **Current visual experience:**
   - **Dark mode:** **14 giant hollow-centered white-rimmed soap bubbles (`bokeh`)** dominate the screen while hard-edged white polka dots and only ~9 tiny 6-arm crystals fall through them.
   - **Light mode (`#F4F6FA`):** **Catastrophic failure** — the 103 non-crystal flakes (`flake:circle`) have a crisp blue-grey stroke outline (`lineWidth: 0.8`), making the entire screen look like **tiny blue-outlined soda/soap bubbles** while the 6-arm crystals vanish into white!
2. **Intended experience:** Hushed, atmospheric winter snowfall — soft feathery snow tufts and varied crystalline snowflakes drifting naturally across 3 depth planes in a quiet, cold winter hush.
3. **Problems:**
   - Wrong visual language: reads as **soap bubbles + fizzy beads**, NOT snow.
   - 14 giant `.bokeh` circles (`size: 18–36pt`, hollow radial gradient + white rim stroke).
   - 91.7% (103/112) of `.flake` particles use `twinkle: false`, which renders a hard-edged solid circle with a `0.8pt` blue-grey outline.
   - Only 8.3% (~9 particles) are 6-arm crystals, and they all share one rigid stick-figure geometry.
   - Many flakes spawn mid-screen (`y: height * range(-0.12, 0.45)`) instead of entering naturally from above, and `t=4.21s` leaves a nearly empty tail.
   - Completely breaks on Light mode (`backdrop = 0`).
4. **Root cause:** `Snow.swift` lines 16–35 (`14 .bokeh`, `isCrystal = layer == 2 && index % 4 == 2`, `backdrop = 0`); `EffectRenderer.swift` lines 266–293 (`drawFront` case `.flake`) and lines 899–911 (`drawBokeh`).
5. **Visual direction:** **Quiet Winter Snowfall:**
   - Zero soap-bubble bokeh.
   - Subtle cool slate-blue atmospheric twilight veil (`backdrop: 0.16`, cool icy slate `#1B283B` on light/dark or subtle cool tint) + delicate frost-edge vignette so pure white snowflakes read crisply on **both** Light and Dark themes.
   - 3 genuine snow-flake material tiers: (1) distant soft feathered snow-dust puffs (radial gradient white-to-transparent, zero hard outline), (2) midground soft irregular snow-tuft clusters (2–3 overlapping soft radial lobes), (3) ~25–30% foreground crisp crystalline snowflakes with **3 distinct silhouettes** (classic 6-arm dendrite, hexagonal stellar plate, delicate fern-star) rotating slowly.
   - Natural atmospheric drift: flakes enter smoothly from `y: -0.15..0.15` with depth-correlated wind shear (distant flakes drift slowly, foreground flakes tumble gently with varied sway rates).
6. **Refinement instructions:**
   - Delete the 14 `.bokeh` loop in `Snow.swift` & `classics.ts`.
   - Rewrite `case .flake` in `EffectRenderer.swift` & `effectRenderer.ts`: remove the hard `stroke` outline on non-crystal flakes; draw soft radial feathered snow puffs (with an ultra-soft, wide, low-opacity cool-blue shadow halo underneath so white snow still reads on light backgrounds without looking like a bubble rim).
   - Add 3 crystal silhouette variants selected by `Int(particle.trail)` (`0` = soft tuft, `1` = 6-arm dendrite, `2` = stellar crystal plate) and increase crystal share to ~28%.
   - Add subtle `backdrop = 0.16` (cool winter dusk blue) and tighten duration to `4.2s` so there is no dead tail.
7. **Sensory refinement:** `breeze` + `crystalChoir` is lovely; reduce `notePluck` volume or replace with delicate high `windChime` tones; **remove haptics** (snow is silent and weightless — mechanical taps break the hushed winter mood).
8. **Priority:** **CRITICAL (P0 Flagship Example)**
9. **Platform impact:** Both (especially catastrophic on Light mode on both iOS and Web)

---

## Part 2: 22 Core Express Effects

### 12. `champagne` (🍾 Celebrate) `[Visually Verified]`
1. **Current visual experience:** Champagne bottle pops at bottom inside a large thin ring (`t=0.82s`), clinking flutes appear (`🥂`), golden fizz bubbles rise, while **12 giant golden soap bubbles (`bokeh`)** float behind them.
2. **Intended experience:** Effervescent celebratory champagne toast — crisp cork pop, fine rising streams of tiny golden micro-bubbles, and clinking flutes.
3. **Problems:** The 12 giant `bokeh` circles look like oversized brown-gold soap bubbles competing with the delicate champagne effervescence; the initial ring around the bottle is generic.
4. **Root cause:** `Celebrate.swift` (`champagne`) spawns 12 `.bokeh` + `.ring`.
5. **Visual direction:** Remove the 12 giant bokeh circles and bottle ring; emphasize **fine, dense vertical streams of tiny sparkling gold micro-bubbles** accelerating upward with a warm champagne-gold corner glow.
6. **Refinement instructions:** Delete `.bokeh` and bottle `.ring` in `Celebrate.swift` & `express.ts`; increase tiny rising `.bubble` + gold `.spark` fizz streams.
7. **Sensory refinement:** `corkPop` + `fizz` + `clink` + crisp pop haptic is excellent! Preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 13. `golden_rain` (🪙 Celebrate) `[Code-Audited]`
1. **Current visual experience:** Dark backdrop (`0.48`), overhead light `beam`s, **14 `bokeh` bubbles**, gold `drop`s, spinning `confetti:coin` discs, and `confetti:diamond` glints.
2. **Intended experience:** Luxurious, shimmering cascade of metallic gold coins and sun-caught golden rain streaks.
3. **Problems:** 14 hollow-rimmed `bokeh` bubbles clutter the luxury metallic aesthetic; `rain` + `notePluck` + `crystalChoir` sounds like weather/magic rather than metallic gold clinking.
4. **Root cause:** `Celebrate.swift` (`goldenRain`) adds 14 `.bokeh` and uses `rain` + `notePluck` cues.
5. **Visual direction:** Remove the 14 `bokeh` bubbles; let spinning specular `confetti:coin` discs, faceted gold `shard` glints, and soft warm overhead rays carry the luxury feel.
6. **Refinement instructions:** Remove `.bokeh` from `Celebrate.swift` & `express.ts` (`goldenRain`); soften `beam` edges.
7. **Sensory refinement:** Replace `rain`/`notePluck` with metallic `clink` + `sparklePing` + soft `shimmer`.
8. **Priority:** Medium
9. **Platform impact:** Both

### 14. `victory` (🏆 Celebrate) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🏆` trophy emoji in center with `beam`s, `ray`s, `ring`, `flash`, `shard`s, and multicolor paper `confetti`.
2. **Intended experience:** Triumphant stadium victory — gleaming golden trophy reveal with energetic confetti cannon shower.
3. **Problems:** Overlaps heavily with `first_place` (`🥇`), `crown_royalty` (`👑`), and `gold_star` (`⭐️`); zero backdrop weakens the 28 additive light rays/shards on light mode; `ring` stamp is generic.
4. **Root cause:** `Celebrate.swift` (`victory`) uses the standard "sunburst + ring + confetti + center emoji" template.
5. **Visual direction:** Stadium celebration identity — remove the neon `ring`, keep crisp golden confetti cannons firing from both lower corners + warm celebratory `ray` fan behind the rising trophy.
6. **Refinement instructions:** Remove `.ring` from `Celebrate.swift` & `express.ts` (`victory`); add subtle warm gold scrim (`backdrop: 0.14`) so rays/shards read on light mode.
7. **Sensory refinement:** `fanfare` + `cannon` + `applause` + triumphant haptic thuds fit well; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both (emoji rendering differs on Web)

### 15. `heartbeat` (💓 Love) `[Code-Audited]`
1. **Current visual experience:** Soft dark backdrop (`0.28`), pulsing center drawn `heart`, expanding `ring`s, `star`s, and 19 `front:heart` particles.
2. **Intended experience:** Intimate, unmistakable racing heartbeat — tactile lub-dub pulse rippling across the screen.
3. **Problems:** Visually overlaps with `heart` and `hug` (center heart + expanding rings + floating hearts).
4. **Root cause:** `Love.swift` (`heartbeat`) reuses the same center-heart + ring + heart-particle vocabulary as `heart`.
5. **Visual direction:** Give `heartbeat` a signature **luminous crimson ECG pulse line (`drawStroke`)** racing horizontally across the middle with two sharp lub-dub peaks, driving a deep soft radial crimson vignette pulse (no floating heart clutter).
6. **Refinement instructions:** Replace floating `front:heart` clutter in `Love.swift` & `express.ts` (`heartbeat`) with a sweeping ECG `.stroke` + subtle pulsing heart silhouette at the peak + deep crimson vignette.
7. **Sensory refinement:** `heartbeat` + `padSwell` + double-thump CoreHaptics is already strong; synchronize ECG peaks exactly to the `heartbeat` cue timestamps.
8. **Priority:** Medium
9. **Platform impact:** Both

### 16. `rose_petals` (🌹 Love) `[Visually Verified]`
1. **Current visual experience:** **1.00 visual / 0.96 audio clone of `cherry_blossom`!** Zero backdrop, **14 giant red/orange soap bubbles (`bokeh`)** dominating the screen while tiny red `confetti:petal` chips fall.
2. **Intended experience:** Lush, romantic velvet crimson rose petals drifting slowly in sensual spirals across the screen.
3. **Problems:** (a) Indistinguishable from `cherry_blossom` except hue; (b) 14 giant hollow-rimmed soap bubbles completely ruin the romantic mood; (c) petals are tiny flat slivers instead of broad velvety cupped rose petals.
4. **Root cause:** `Love.swift` (`rosePetals`) copies `CherryBlossom.swift`'s exact structure (14 `.bokeh` + `petal()` + `breeze`/`notePluck`).
5. **Visual direction:** Zero bokeh bubbles. Larger, broader, cupped velvet-crimson rose petals (deep burgundy-to-velvet-red gradient) drifting **slowly in wide languid spirals** with a subtle warm candlelight vignette (distinct from `cherry_blossom`'s brisk diagonal spring gust).
6. **Refinement instructions:** Remove all 14 `.bokeh` particles from `Love.swift` & `express.ts` (`rosePetals`); add a broad cupped rose-petal silhouette (2× larger than sakura) with slower fall velocity and wider sway/spiral phase.
7. **Sensory refinement:** Replace `notePluck` + `breeze` (identical to `cherry_blossom`) with warm `padSwell` + gentle `harp` chords; keep haptics absent or ultra-soft.
8. **Priority:** Critical (Exact clone + Soap-bubble pollution)
9. **Platform impact:** Both

### 17. `love_bubbles` (🫧 Love) `[Visually Verified]`
1. **Current visual experience:** Iridescent soap bubbles (`drawBubble`) with little pink hearts inside float upward and pop into droplets; 10 extra `bokeh` circles sit behind them.
2. **Intended experience:** Playful, dreamy floating soap bubbles carrying tiny hearts that gently pop.
3. **Problems:** Actually **works well (Tier A)** because soap bubbles ARE the intended subject! Only minor clutter: the 10 background `.bokeh` circles are redundant next to the real `.bubble` primitives.
4. **Root cause:** `Love.swift` (`loveBubbles`) adds 10 `.bokeh` behind 72 `.bubble`/`.heart` particles.
5. **Visual direction:** **Preserve core design;** simply remove the 10 redundant `.bokeh` circles so the real iridescent bubbles shine cleanly.
6. **Refinement instructions:** Delete the 10 `.bokeh` particles in `Love.swift` & `express.ts` (`loveBubbles`).
7. **Sensory refinement:** `bubblePop` + light `sparklePing` + crisp light taps fit naturally; preserve.
8. **Priority:** Low
9. **Platform impact:** Both

### 18. `lol` (😂 Fun) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, **35 tumbling `😂🤣😆😹` emojis** pile/bounce across the center-bottom with a big yellow 12-spike comic `burst` star at `t=1.69s`.
2. **Intended experience:** Contagious, playful burst of laughter — bouncy, kinetic, and lighthearted without looking like an emoji dump.
3. **Problems:** 35 overlapping OS emojis look cluttered and messy ("emoji pile-up"); shares the exact same yellow comic `burst` as `silly_honk`, `pinata`, `pizza_party`, and `drumroll`.
4. **Root cause:** `Fun.swift` (`lol`) spawns 35 `.glyph` particles + generic `.burst`.
5. **Visual direction:** Tighter, cleaner kinetic comedy — fewer, larger, well-spaced expressive bouncing emojis (8–12 max) with crisp comic motion-arc lines (`stroke`) and bouncy squash-and-stretch arcs (`bounce` motion), removing the generic comic `burst` blob.
6. **Refinement instructions:** Reduce glyph count from 35 to ~12 with staggered `bounce` arcs from left/right; remove the cluttered center `.burst`.
7. **Sensory refinement:** `laughChime` + `boing` + playful flutter haptics work well; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both (heavy OS emoji dependency)

### 19. `boom` (💥 Fun) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `💥` emoji + comic 12-spike `burst` + `smoke` + `ring` + flying `drop`/debris `confetti:rect` + screen shake.
2. **Intended experience:** Punchy comic-book explosion with heavy shockwave impact, flying debris, and lingering smoke cloud.
3. **Problems:** Overlaps visually with `slap`, `fist_bump`, and `silly_honk`; zero backdrop weakens the additive impact ring on light mode.
4. **Root cause:** `Fun.swift` (`boom`) relies on the shared `burst` + `ring` + `💥` template.
5. **Visual direction:** Bold graphic-novel impact: brief high-contrast dark flash frame (`0.08s`) -> jagged comic blast silhouette -> radial speed-line streaks (`drop`) + billowing dark-charcoal smoke puffs + crisp screen shake (remove `💥` emoji clutter if drawn blast carries it).
6. **Refinement instructions:** In `Fun.swift` & `express.ts` (`boom`), add brief `0.12s` contrast flash, emphasize radial speed-lines and billowing multi-lobe smoke, and differentiate debris from `fist_bump`.
7. **Sensory refinement:** `bang` + `bassDrop` + heavy `thud` haptic is strong; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 20. `slap` (🖐️ Fun) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🖐️` swings across with a `stroke` trail, impacts into a `ring` + comic `burst` + orbiting `💫` stars + screen shake.
2. **Intended experience:** Snappy cartoon slapstick impact with crisp wind-up swing, comic impact stars, and funny recoil.
3. **Problems:** Zero backdrop washes out the additive `stroke`, `ring`, and `star`s on light mode; impact ring duplicates `boom` and `high_five`.
4. **Root cause:** `Fun.swift` (`slap`) places `stroke`, `ring`, `star` in additive `light` with `backdrop = 0`.
5. **Visual direction:** Move the comic impact star-burst and swooping motion-arc lines to `front` with bold warm-orange/crimson contrast so they pop crisply on white chat backgrounds; keep the snappy 2.3s comedic timing.
6. **Refinement instructions:** Move swipe `.stroke` and impact `.star`s to `front` (with bold cartoon color) in `Fun.swift` & `express.ts` (`slap`); remove generic `.ring`.
7. **Sensory refinement:** `swoosh` -> `clap` -> `boing` + sharp impact haptic is spot-on comedic timing; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 21. `sunshine` (☀️ Mood) `[Visually Verified — Light Mode]`
1. **Current visual experience:** On Light mode (`07_bokeh_and_light_bg.png`), washes the entire screen into a **blinding pale-yellow whiteout haze** where the sun core, rays, and 14 bokeh bubbles almost completely vanish into the white chat UI!
2. **Intended experience:** Uplifting, crisp morning golden sunlight streaming diagonally from the upper corner with warm floating golden dust motes.
3. **Problems:** (a) **Severe Light-Mode Whiteout:** `backdrop=0.18` pale yellow + additive `ray`s + `orb:sunCore` + 14 pale `bokeh` bubbles create an unreadable pale-yellow veil over light chat messages; (b) 14 soap-bubble bokeh circles look artificial on dark mode.
4. **Root cause:** `Mood.swift` (`sunshine`) stacks full-screen pale yellow wash + 14 `.bokeh` + additive pale-yellow `ray`s.
5. **Visual direction:** Keep the top-right corner warm golden-amber sun core, replace full-screen whiteout wash with **crisp, rich golden-amber volumetric god-rays** (softened `drawBeam` with warm honey-gold contrast that reads on white) + delicate tiny warm golden dust motes drifting lazily (zero soap-bubble bokeh).
6. **Refinement instructions:** Remove all 14 `.bokeh` particles from `Mood.swift` & `express.ts` (`sunshine`); deepen ray color from pale yellow to warm honey-amber (`rgb(1.0, 0.72, 0.18)`) and reduce backdrop wash to `0.06` warm top-corner glow only.
7. **Sensory refinement:** Replace `notePluck` with warm `harp` + `padSwell` + soft `breeze`; keep haptics absent or single gentle warm swell.
8. **Priority:** Critical (Light-mode whiteout)
9. **Platform impact:** Both

### 22. `rain` (🌧️ Mood) `[Visually Verified]`
1. **Current visual experience:** Cool dark-slate veil (`backdrop=0.36`), clean vertical silver-blue raindrop streaks (`drop`) falling steadily and creating elliptical puddle ripples (`ring` with `flip` squash) along the bottom edge.
2. **Intended experience:** Calm, moody, meditative rainfall with delicate streaks and realistic puddle ripples.
3. **Problems:** Actually **one of the cleanest, most honest effects (Tier A)**! Minor polish only: streaks are slightly uniform in length/speed and could use a subtle 2-depth parallax (fine mist streaks in back + crisp angled foreground drops).
4. **Root cause:** `Mood.swift` (`rainyMood`) uses restrained, theme-accurate primitives (`drop` + squashed floor `ring`, zero bokeh, zero emoji).
5. **Visual direction:** **Preserve as Benchmark (Tier A).** Optional subtle wind-slant (`dx: -12`) and 2-layer depth variation.
6. **Refinement instructions:** Keep `Mood.swift` (`rainyMood`) & `express.ts` (`rain`) intact; optionally add slight diagonal angle and varying drop opacity for depth.
7. **Sensory refinement:** `rain` + `splash` + `outdoor` space is authentic; keep haptics absent/subtle.
8. **Priority:** Low (Preserve)
9. **Platform impact:** Both

### 23. `good_night` (🌙 Mood) `[Visually Verified]`
1. **Current visual experience:** Deep midnight-blue veil (`backdrop=0.66`), luminous full moon (`orb:moon`) in upper-right with a glowing yellow `arc` around it, gentle twinkling starfield, and small rising `💤` + musical eighth notes (`note`).
2. **Intended experience:** Serene, soothing bedtime lullaby — glowing moon, quiet stars, soft drifting sleep notes.
3. **Problems:** Very close to Tier A! Two small blemishes: (a) the partial circular `arc` hugging the bottom-right of the moon looks like a UI loading spinner; (b) blue `💤` emojis clash slightly with the refined drawn moon and delicate white notes.
4. **Root cause:** `Mood.swift` (`goodNight`) adds a `.arc` around the moon and mixes `.glyph` (`💤`) with drawn `.note`s.
5. **Visual direction:** Remove the spinner-like `.arc` around the moon (let the moon's own soft radial halo breathe); keep the serene starfield and soft floating drawn notes/crescent glints.
6. **Refinement instructions:** Remove `.arc` from `Mood.swift` & `express.ts` (`goodNight`); soften moon halo and fade `💤` gracefully (or replace with tiny glowing drawn `Z` strokes).
7. **Sensory refinement:** `lullaby` + `padSwell` + `intimate` space is lovely; keep haptics intentionally absent.
8. **Priority:** Low–Medium
9. **Platform impact:** Both

### 24. `fired_up` (🔥 Mood) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, isolated symmetric yellow-white **candle teardrops (`drawFlame`)** with white dots floating upward from the bottom, plus random curving neon strings (`drawStroke`) shooting up (`t=1.73s`).
2. **Intended experience:** Intense, visceral surging fire — licking turbulent flames rising from the bottom edge with flying glowing embers and heat shimmer.
3. **Problems:** **Wrong visual language:** `drawFlame` looks like floating candle drops/lightbulbs, and the thin curving `stroke` lines look like neon spaghetti/wires! Also washes out on light mode (`backdrop=0`, 119 additive light particles).
4. **Root cause:** `EffectRenderer.swift` L706 `drawFlame` is a symmetric teardrop + static white dot; `Mood.swift` (`firedUp`) adds floating `.stroke` worms and `backdrop = 0`.
5. **Visual direction:** Rewrite `drawFlame` into an organic, asymmetric, tapering turbulent fire tongue; anchor a dense, overlapping layered flame wall along the bottom edge (deep crimson outer -> blazing orange mid -> incandescent gold core), launching fast swirling ember sparks upward with a warm smoky-amber bottom vignette.
6. **Refinement instructions:** Rewrite `drawFlame` in `EffectRenderer.swift` & `effectRenderer.ts`; in `Mood.swift` & `express.ts` (`firedUp`), delete the `.stroke` worms, add a bottom-anchored warm dark-amber scrim (`backdrop: 0.24`), and cluster overlapping flame tongues along `y = height * 0.85..1.05`.
7. **Sensory refinement:** `fire` + `crackle` + `bassDrop` + energetic low rumble haptic is strong; preserve.
8. **Priority:** Critical (Wrong material for fire)
9. **Platform impact:** Both

### 25. `mind_blown` (🤯 Mood) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🤯` emoji in center exploding into `ring`, `flash`, `spark`, `shard`, `smoke`, and `shake`.
2. **Intended experience:** Explosive psychedelic/cosmic realization — skull-popping burst of neon ideas, stars, and shockwave energy.
3. **Problems:** Zero backdrop weakens 93 additive light particles on light mode; visually overlaps with `boom` and `fist_bump` (center emoji + ring + spark burst).
4. **Root cause:** `Mood.swift` (`mindBlown`) uses `backdrop = 0` with additive `light` burst.
5. **Visual direction:** Add a brief cosmic dark-violet veil (`backdrop: 0.45`) during the explosion climax so the psychedelic spiral of glowing sparks, shooting stars, and expanding nebula smoke genuinely pops!
6. **Refinement instructions:** Add `backdrop = 0.45` (deep indigo-violet) synced to the blast moment in `Mood.swift` & `express.ts` (`mindBlown`); add spiral orbital spark trails radiating from the crown of the head.
7. **Sensory refinement:** `boom` + `vortex` + `shimmer` + heavy impact haptic fits well; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 26. `autumn_leaves` (🍂 Nature) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, warm golden-amber top glow, drawn veined autumn leaves (`confetti:leaf`) tumbling gracefully downward — interrupted by **two bright white glowing curved `stroke` worms** floating in mid-air (`t=0.89s, 2.08s`).
2. **Intended experience:** Crisp, nostalgic golden-hour autumn breeze carrying tumbling maple/oak leaves in warm amber light.
3. **Problems:** Very close to Tier A! The only jarring flaw is the 2 opaque bright white `.stroke` arcs that read like glowing neon worms instead of wind gusts.
4. **Root cause:** `Nature.swift` (`autumnLeaves`) draws 2 high-opacity white `.stroke` curves in the additive `light` layer.
5. **Visual direction:** Remove or drastically soften the two white `.stroke` arcs (if kept as wind trails, make them gossamer-thin `width: 1.2`, warm gold, low opacity `0.22`, sweeping horizontally across the full width). Add slight leaf-size parallax so foreground leaves feel closer.
6. **Refinement instructions:** In `Nature.swift` & `express.ts` (`autumnLeaves`), replace the 2 thick white `.stroke` arcs with faint, graceful golden breeze wisps or remove them entirely; expand leaf size variance (`0.6x–1.5x`).
7. **Sensory refinement:** `breeze` + `flutter` + warm `notePluck` is pleasant; keep haptics absent/feather-light.
8. **Priority:** Low–Medium
9. **Platform impact:** Both

### 27. `butterflies` (🦋 Nature) `[Visually Verified]`
1. **Current visual experience:** Crude flat cartoon **bowtie/peanut butterflies (`drawButterfly`)** with black outlines rise almost vertically from bottom to top (`t=0.82–3.89s`) through **12 giant purple/yellow soap bubbles (`bokeh`)**.
2. **Intended experience:** Enchanting, weightless flutter of delicate, sunlit butterflies weaving gracefully along meandering curved paths across the screen.
3. **Problems:** (a) **Wrong silhouette:** `drawButterfly` (4 flat ellipses with black `lineWidth: 1` stroke) looks like cartoon bowties/peanuts; (b) **wrong motion:** they float straight up like helium balloons instead of fluttering/weaving horizontally and diagonally; (c) 12 giant soap bubbles (`bokeh`) clutter the background.
4. **Root cause:** `EffectRenderer.swift` L582–597 (`drawButterfly` ellipses + black stroke); `Nature.swift` (`butterflies`) uses upward ballistic velocity + 12 `.bokeh`.
5. **Visual direction:** Upgrade `drawButterfly` to organic tapered Bezier forewings + scalloped hindwings with translucent gradient color and soft wingtip accents (no harsh black `1pt` outline). Remove all 12 `.bokeh` bubbles. Drive butterflies with `bezier` / `figureEight` / `wave` meandering flight paths with `orientToPath = true` and natural irregular wing-beat cadence.
6. **Refinement instructions:** Rewrite `drawButterfly` default case in `EffectRenderer.swift` & `effectRenderer.ts`; in `Nature.swift` & `express.ts` (`butterflies`), delete `.bokeh`, switch motion to sweeping diagonal `bezier` / `wave` paths with `orientToPath = true`, and add tiny sunlit pollen motes.
7. **Sensory refinement:** `flutter` + `windChime` + whisper-light haptic flutter fits beautifully; remove `notePluck` if redundant.
8. **Priority:** Critical (Wrong silhouette + wrong motion + soap-bubble clutter)
9. **Platform impact:** Both

### 28. `fireflies` (🌟 Nature) `[Visually Verified]`
1. **Current visual experience:** Deep forest-night veil (`backdrop=0.62`), lovely soft glowing warm-yellow fireflies drifting gently — **ruined by 8 giant hollow-rimmed green soap bubbles (`bokeh`)** mixed right among them!
2. **Intended experience:** Magical summer-evening meadow filled with softly blinking, meandering bioluminescent fireflies.
3. **Problems:** The 8 giant `.bokeh` circles look like green-tinted soap bubbles floating in the forest; otherwise the dark forest veil and pulsing warm firefly glows are already strong!
4. **Root cause:** `Nature.swift` (`fireflies`) spawns 8 `.bokeh` particles.
5. **Visual direction:** Delete all 8 `.bokeh` bubbles; let the soft warm yellow-green firefly glows meander along slow `figureEight` / `bob` paths with asynchronous slow breathing pulses.
6. **Refinement instructions:** Remove the 8 `.bokeh` particles from `Nature.swift` & `express.ts` (`fireflies`); give 6–8 hero fireflies gentle `figureEight` drift.
7. **Sensory refinement:** `breeze` + `windChime` + `outdoor` space is serene; keep haptics absent.
8. **Priority:** High (1-line deletion elevates to Tier A!)
9. **Platform impact:** Both

### 29. `lightning` (⚡ Magic) `[Visually Verified]`
1. **Current visual experience:** Stormy dark backdrop (`backdrop=0.62`), sharp flickering electric-blue jagged `bolt` strikes downward into a ground `ring` + sparks + rain (`t=0.75–1.76s`), followed by **1.5+ seconds of nearly empty dark screen** (`t=2.73–3.56s`).
2. **Intended experience:** Dramatic, visceral thunderstorm lightning strike with branching fork bolts, brief blinding sky flash, and rumbling thunder.
3. **Problems:** Strong strike frames (`t=0.75–1.76s`), but (a) leaves 1.5s of dead empty dark screen at the end; (b) bolts lack secondary branching forks; (c) the ground `ring` looks slightly flat/geometric.
4. **Root cause:** `Magic.swift` (`lightning`) sets long total duration (`4.19s`) for thunder decay while bolts finish by `2.0s`.
5. **Visual direction:** Add 2–3 thinner secondary fork branches splitting off the main bolt, add a distant sheet-lightning follow-up flicker at `t=2.3s` so the second half stays alive, and tighten total duration to `3.2s`.
6. **Refinement instructions:** In `Magic.swift` & `express.ts` (`lightning`), add branching sub-`.bolt` paths + secondary distant flash at `t=2.3s`, soften ground `.ring`, and trim dead tail to `3.2s`.
7. **Sensory refinement:** `zap` + `thunder` + heavy rumble haptic is excellent; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 30. `aurora` (🌌 Magic) `[Visually Verified]`
1. **Current visual experience:** Deep Arctic night veil (`backdrop=0.75`), undulating green-cyan-violet `ribbon` bands across the top — **marred by 5–6 razor-sharp geometric triangular spotlight cones (`drawBeam`)** pointing straight up like carnival searchlights!
2. **Intended experience:** Ethereal, awe-inspiring northern lights — tall, silky, vertical curtains of emerald, teal, and violet light rippling silently across a starry polar sky.
3. **Problems:** The hard-edged geometric `drawBeam` triangles look like stage spotlights or neon pyramids, completely destroying the organic silk-curtain magic of an aurora!
4. **Root cause:** `Magic.swift` (`aurora`) spawns vertical `.beam` cones over `.ribbon` bands; `drawBeam` has razor-sharp triangle edges.
5. **Visual direction:** Delete the triangular `.beam` cones! Stack 5–6 tall, overlapping, semi-transparent `.ribbon` curtains at staggered vertical offsets with slow opposite wave phases and rich emerald → cyan → violet vertical gradients over a crisp twinkling starfield.
6. **Refinement instructions:** Remove `.beam` particles from `Magic.swift` & `express.ts` (`aurora`); increase `.ribbon` curtain height (`size`) and layer 5–6 undulating curtains with phase-shifted shimmer.
7. **Sensory refinement:** `crystalChoir` + `padSwell` + `cathedral` space is gorgeous; keep haptics intentionally absent.
8. **Priority:** Critical (Hard spotlight triangles ruin flagship magic effect)
9. **Platform impact:** Both

### 31. `high_five` (🙌 Support) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🫸` and `🫷` sweep inward with `stroke` trails, collide into `🙌` + `ring` + `star` + paper `confetti` + `shake`.
2. **Intended experience:** Crisp, celebratory slap-hands moment with energetic burst of golden sparks and joy.
3. **Problems:** Zero backdrop weakens 42 additive light particles on light mode; impact `ring` + `confetti` mirrors `fist_bump` and `slap`.
4. **Root cause:** `Support.swift` (`highFive`) places `stroke`, `ring`, `star` in additive `light` with `backdrop = 0`.
5. **Visual direction:** Crisp comic-warm energy rays radiating from the palm slap in `front` (warm gold/coral contrast for light mode), clean palm-meet moment, and a brief burst of celebratory golden stars (reduce confetti overlap with `celebration`).
6. **Refinement instructions:** Move impact rays/stars to `front` with warm amber-gold contrast in `Support.swift` & `express.ts` (`highFive`); tighten confetti count so it reads as an energetic slap rather than a party popper.
7. **Sensory refinement:** `swoosh` -> `clap` -> `applause` + crisp single clap haptic fits well; remove redundant `notePluck`.
8. **Priority:** Medium
9. **Platform impact:** Both (heavy OS emoji dependency)

### 32. `thank_you` (🙏 Support) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🙏` emoji in center, warm `glow`, **14 `bokeh` bubbles**, `ring`, `star`s, and falling `confetti:petal`s.
2. **Intended experience:** Sincere, warm gratitude — gentle golden radiance and soft floating petals surrounding a heartfelt gesture.
3. **Problems:** Generic "center emoji + 14 soap-bubble bokeh + neon ring + petals" clone (overlaps heavily with `flower_bouquet`, `wedding_bells`, `get_well_soon`, `housewarming`).
4. **Root cause:** `Support.swift` (`thankYou`) uses the standard bokeh + ring + petal template.
5. **Visual direction:** Warm, understated golden-hour gratitude: remove all 14 soap-bubble bokeh and the neon `ring`; frame `🙏` with a soft warm golden radial glow + delicate rising warm-gold firefly dust + a few slow drifting petals.
6. **Refinement instructions:** Delete `.bokeh` and `.ring` from `Support.swift` & `express.ts` (`thankYou`); warm the glow palette to honey-peach so it reads gently on light mode.
7. **Sensory refinement:** `padSwell` + `squeeze` is warm and sincere; remove `notePluck` to reduce catalog monotony.
8. **Priority:** Medium
9. **Platform impact:** Both

### 33. `you_got_this` (💪 Support) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `💪` emoji + `ray` + `ring` + upward `pixel:chevron` + `flame` teardrops + `star`s (68/70 particles in additive `light`!).
2. **Intended experience:** Empowering, punchy hype boost — rising energy chevrons and warm golden determination.
3. **Problems:** (a) **68 of 70 particles are in additive `light` with `backdrop = 0`** -> nearly invisible on Light mode except the floating `💪` emoji! (b) Mixing 8-bit `pixel:chevron` with candle `flame` teardrops is visually incoherent.
4. **Root cause:** `Support.swift` (`youGotThis`) puts almost all visuals in additive `light` with zero backdrop and mixes pixel + flame primitives.
5. **Visual direction:** Cohesive bold motivational energy: drop the candle `flame` teardrops; use bold golden-amber upward chevrons + subtle dark-navy/gold contrast aura (`backdrop: 0.25`) + punchy shock-pulse.
6. **Refinement instructions:** Add `backdrop = 0.25` (or move chevrons/stars to `front` with rich amber-orange fill) in `Support.swift` & `express.ts` (`youGotThis`); remove `.flame` teardrops.
7. **Sensory refinement:** `bassDrop` + `applause` + firm motivational pulse haptics fit well; remove `notePluck`.
8. **Priority:** High (Light-mode washout + mixed primitives)
9. **Platform impact:** Both

---

## Part 3: 86 Expanded Express Effects — Pack 1 (34–63)

### 34. `birthday_cake` (🎂 Celebrate) `[Visually Verified]`
1. **Current visual experience:** Soft dark backdrop (`0.42`), `🎂` cake emoji glows with tiny candle `flame` teardrops, then puffs `smoke` (blown-out candles!) and bursts into celebratory `confetti`.
2. **Intended experience:** Charming birthday-wish moment: glowing candles -> blow out with puff of smoke -> joyful confetti burst.
3. **Problems:** Actually a **sweet, coherent 3-act narrative (Tier B)**! Only minor issues: candle flames use the crude teardrop `drawFlame`, and the final third (`t=3.5–4.93s`) lingers slightly long with sparse confetti.
4. **Root cause:** `ExpandedA.swift` / `expandedA.ts` (`birthdayCake`) relies on `drawFlame` and `4.93s` tail.
5. **Visual direction:** Keep the exact 3-act birthday narrative; benefit automatically from Phase 0's upgraded `drawFlame` and trim tail by ~0.7s.
6. **Refinement instructions:** Trim confetti life in `ExpandedA.swift` & `expandedA.ts` (`birthdayCake`) so total duration lands around `4.1s`; align candle flame tips precisely to the cake emoji's candles.
7. **Sensory refinement:** `breeze` (blow-out) + `cannon` + `notePluck` birthday motif fits genuinely here! Preserve.
8. **Priority:** Low–Medium
9. **Platform impact:** Both (cake candle positions vary slightly by OS emoji font on Web).

### 35. `sky_lanterns` (🏮 Celebrate) `[Visually Verified]`
1. **Current visual experience:** Deep night sky (`backdrop=0.66`), warm glowing golden Kongming paper lanterns (`orb:lantern`) rising steadily with flickering inner flames and tiny embers — **slightly cluttered by 12 hollow-rimmed `bokeh` soap bubbles**.
2. **Intended experience:** Breathtaking lantern-festival sky filled with warm drifting paper lanterns ascending into the night.
3. **Problems:** Already **near-masterpiece (Tier B+)** — the custom `orb:lantern` primitive is gorgeous! The ONLY flaw is the 12 hollow-rimmed `bokeh` circles floating behind them.
4. **Root cause:** `ExpandedA.swift` (`skyLanterns`) spawns 12 `.bokeh` particles.
5. **Visual direction:** Delete the 12 `.bokeh` circles (or replace with tiny distant out-of-focus warm lantern points) and add subtle depth-size scaling so distant lanterns look smaller and dimmer.
6. **Refinement instructions:** Remove `.bokeh` from `ExpandedA.swift` & `expandedA.ts` (`skyLanterns`); add 6–8 tiny distant slow-rising lanterns (`size: 0.45x`, low opacity) for deep sky parallax.
7. **Sensory refinement:** `breeze` + `padSwell` + `windChime` + `cathedral` space is magical; keep haptics absent/ultra-soft.
8. **Priority:** Medium (1-minute fix -> Tier A!)
9. **Platform impact:** Both

### 36. `red_envelopes` (🧧 Celebrate) `[Visually Verified]`
1. **Current visual experience:** Warm crimson-dark backdrop (`0.32`), center `🧧` emoji inside a **large yellow neon `ring`**, then a shower of `🧧` + `🪙` emojis, `confetti:bill`, and `confetti:coin`.
2. **Intended experience:** Festive Lunar New Year lucky red-packet cascade with shimmering gold foil accents and crisp spinning coins.
3. **Problems:** (a) Large yellow neon `ring` at `t=0.88s` is the generic ring stamp; (b) `🪙` emoji renders as a grey/silver coin on macOS/Web (`11_more_love_celebrate.png`), clashing with the warm red-and-gold palette!
4. **Root cause:** `ExpandedA.swift` (`redEnvelopes`) stamps `.ring` and uses `🪙` `.glyph` alongside drawn `confetti:coin`.
5. **Visual direction:** Remove the neon `ring` and the grey `🪙` emoji; use exclusively crisp drawn gold `confetti:coin` discs + sleek red-and-gold fluttering `confetti:bill` envelopes (keeping only 1–3 hero `🧧` or drawn sealed packets).
6. **Refinement instructions:** Delete `.ring` and remove `🪙` from `glyphs` in `ExpandedA.swift` & `expandedA.ts` (`redEnvelopes`); boost drawn gold `confetti:coin` and red-gold `confetti:bill`.
7. **Sensory refinement:** `clink` + `flutter` + `applause` fits well; keep crisp light coin-tap haptics.
8. **Priority:** Medium
9. **Platform impact:** Both (Web `🪙` emoji is silver/grey instead of gold!).

### 37. `disco_ball` (🪩 Celebrate) `[Visually Verified]`
1. **Current visual experience:** Deep club backdrop (`0.68`), custom faceted rotating mirror ball (`orb:discoBall`) suspended on a ceiling cord, sweeping colorful prismatic rays (`beam`/`ray`) and glittering floor flecks.
2. **Intended experience:** Electric, joyful retro disco dancefloor lighting up the whole screen.
3. **Problems:** **Benchmark Tier A!** Instant silhouette, custom animated mirror tiles, cohesive rhythm, zero bokeh clutter.
4. **Root cause:** `ExpandedA.swift` (`discoBall`) uses bespoke `orb:discoBall` + synchronized `discoBeat` pulses.
5. **Visual direction:** **Preserve as Benchmark (Tier A).** Phase 0's softened `drawBeam` edges will make the sweeping light beams look even more atmospheric.
6. **Refinement instructions:** No choreography changes needed.
7. **Sensory refinement:** `discoBeat` + rhythmic pulse haptics are spot-on; preserve.
8. **Priority:** Low (Preserve)
9. **Platform impact:** Both

### 38. `flying_kisses` (💋 Love) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, 12 `💋` lip-print emojis drift upward in a loose cloud with pink `heart`s and `spark`s (`t=0.87–3.5s`).
2. **Intended experience:** Playful, flirty volley of blown kisses drifting across the screen with warm rosy sparkle trails.
3. **Problems:** Looks like a generic upward emoji float; zero backdrop weakens 36 additive light sparks on light mode; lacks a clear "blown kiss" origin/arc trajectory.
4. **Root cause:** `ExpandedA.swift` (`flyingKisses`) uses vertical drift of 12 `💋` emojis with `backdrop = 0`.
5. **Visual direction:** Launch kisses in a playful curved diagonal arc (as if blown from one side of the chat toward the recipient) with rosy-gold sparkle trails in `front` and fluttering mini hearts.
6. **Refinement instructions:** Switch trajectories in `ExpandedA.swift` & `expandedA.ts` (`flyingKisses`) to sweeping `bezier` / `wave` diagonal arcs across screen; move rose-gold sparkle glints to `front` for light-mode contrast.
7. **Sensory refinement:** `kissPop` + `sparklePing` + playful light taps fit well; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both (OS emoji dependent)

### 39. `love_letter` (💌 Love) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, `💌` envelope slides in with a pale `stroke` trail, flashes a tiny pink `ring`, and releases a vertical fountain of pink/gold `heart`s and sparks.
2. **Intended experience:** Tender, romantic unfolding of a sealed love note releasing a gentle swirl of warm hearts and parchment-gold dust.
3. **Problems:** Overlaps visually with `cupid_arrow` and `love_lock` (center emoji + pink ring + pink heart burst); zero backdrop washes out additive sparks on light mode.
4. **Root cause:** `ExpandedA.swift` (`loveLetter`) reuses the standard center-emoji + heart-fountain template.
5. **Visual direction:** Give it a graceful **wax-seal open** moment: `💌` glides in smoothly on a curved `bezier` arc, gently tilts open, and releases a delicate ascending ribbon of rose-gold hearts + warm cream-rose vignette (no harsh neon ring).
6. **Refinement instructions:** Remove the center `.ring` in `ExpandedA.swift` & `expandedA.ts` (`loveLetter`); add a gentle warm rose-cream edge `vignette` and narrow the heart stream into an elegant S-curve plume rising from the envelope's top flap.
7. **Sensory refinement:** `flutter` (paper) + `harp` + soft `padSwell` (replace generic `notePluck`); gentle single tap on open.
8. **Priority:** Medium
9. **Platform impact:** Both

### 40. `ring_sparkle` (💍 Love) `[Visually Verified]`
1. **Current visual experience:** Dark backdrop (`0.62`), `💍` ring emoji in center inside a **thick white-blue neon `ring`**, with rays and **floating `hex` hexagons**!
2. **Intended experience:** Dazzling, precious engagement/proposal diamond glint — sharp prismatic star-flares refracting off a diamond ring.
3. **Problems:** (a) Floating `hex`agons make it look like `crystal_aura` / `shield_up` (sci-fi!) instead of jewelry; (b) thick neon `ring` competes with the ring emoji itself!
4. **Root cause:** `ExpandedA.swift` (`ringSparkle`) uses `.ring` and `.hex` primitives around `💍`.
5. **Visual direction:** Remove the thick neon `ring` and all `hex`agons! Focus on crisp **prismatic diamond lens-flares** (razor-sharp 4-point and 6-point white/cyan/gold `star` glints + tiny faceted `shard` refractions) pulsing right off the diamond crown of `💍`.
6. **Refinement instructions:** Delete `.hex` and the thick outer `.ring` from `ExpandedA.swift` & `expandedA.ts` (`ringSparkle`); concentrate crisp multi-angle `.star` diamond glints + subtle velvet-indigo radial glow around the gem.
7. **Sensory refinement:** `sparklePing` + `crystalChoir` + delicate crisp tap on the main glint fits beautifully; preserve.
8. **Priority:** High (Sci-fi hexes + ring-on-ring clutter)
9. **Platform impact:** Both

### 41. `ghost_boo` (👻 Fun) `[Visually Verified]`
1. **Current visual experience:** Spooky dark-purple backdrop (`0.52`), misty drifting `smoke`, and 11 `👻` emojis popping up and zooming playfully (`t=2.01s`) with glowing sparks.
2. **Intended experience:** Cheeky, fun Halloween jump-scare — misty buildup -> sudden playful ghost pop-out -> spooky giggling drift.
3. **Problems:** Actually quite clear and fun (**Tier B**)! Only minor polish: the 10 smaller background `👻` emojis look a bit uniform; a stronger eerie ectoplasm-cyan edge vignette during the "BOO!" jump moment would punch up the climax.
4. **Root cause:** `ExpandedA.swift` (`ghostBoo`) uses clean 3-act mist → jump → fade structure.
5. **Visual direction:** Keep the 3-act jump-scare; reduce background mini-ghost count from 10 to 5–6 drifting ghosts so the hero pop-out ghost owns the climax, and add a brief pale-cyan spooky vignette flash on the jump.
6. **Refinement instructions:** Trim secondary `.glyph` count and add a brief `vignette` flash at the jump timestamp in `ExpandedA.swift` & `expandedA.ts` (`ghostBoo`).
7. **Sensory refinement:** `swoosh` + `boing` + `laughChime` + crisp jump-scare tap fits well; preserve.
8. **Priority:** Low–Medium
9. **Platform impact:** Both

### 42. `popcorn_pop` (🍿 Fun) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, **22 whole striped movie-theater popcorn buckets (`🍿`)** fly and bounce across the screen (`t=0.70–2.52s`)!
2. **Intended experience:** Playful, mouthwatering "grab the popcorn" burst — puffy golden-cream **popcorn kernels** popping rapidly upward and tumbling with buttery crumbs.
3. **Problems:** **Wrong visual language:** Flying 22 cardboard popcorn boxes (`🍿`) looks absurd and cluttered — you expect popped *kernels*, not 22 flying tubs!
4. **Root cause:** `ExpandedA.swift` (`popcornPop`) spawns 22 `.glyph` (`🍿`) particles instead of drawn kernel shapes.
5. **Visual direction:** Keep at most **1 hero `🍿` tub** anchored/tilting at bottom-center (or none), and launch **40–50 custom-drawn puffy cream/butter popcorn kernels** (a simple 3-lobe organic cloud silhouette in cream `#FFF8DC` with warm butter-gold crevice shading `#F4C44E`) popping upward with crisp `bounce` physics!
6. **Refinement instructions:** Add a `confetti` subtype (or small custom draw helper) for a 3-lobe buttered popcorn kernel in `EffectRenderer.swift` & `effectRenderer.ts`; rewrite `ExpandedA.swift` & `expandedA.ts` (`popcornPop`) to pop kernels out of bottom-center with staggered `pop` cues.
7. **Sensory refinement:** Staggered `pop` cues + crisp irregular micro-tap haptics are ideal for popping kernels! Preserve rhythm.
8. **Priority:** Critical (22 flying boxes instead of popcorn kernels)
9. **Platform impact:** Both

### 43. `make_it_rain` (💸 Fun) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, **22 `💸`/`💵` emojis** plus 82 drawn fluttering green `confetti:bill` banknotes + 32 additive `star` glints.
2. **Intended experience:** Flashy, cheeky cascade of crisp fluttering banknotes raining down with subtle metallic glints.
3. **Problems:** Mixing 22 bulky `💸💵` emojis with 82 clean drawn `confetti:bill` notes looks visually inconsistent (two competing art styles); zero backdrop washes out the 32 light-layer stars on light mode.
4. **Root cause:** `ExpandedA.swift` (`makeItRain`) stacks 22 `.glyph` bills on top of 82 drawn `confetti:bill` particles.
5. **Visual direction:** Trust the clean drawn `confetti:bill` banknotes! Cut `.glyph` count from 22 to 0–3 hero bills, enrich `confetti:bill` with varied emerald/sage shades and a subtle center seal circle, and move gold glints to `front`.
6. **Refinement instructions:** Replace the 22 `.glyph` loop with richer drawn `confetti:bill` parallax layers in `ExpandedA.swift` & `expandedA.ts` (`makeItRain`); move `.star` glints to `front`.
7. **Sensory refinement:** `flutter` + `bassDrop` + `clink` fits well; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 44. `silly_honk` (🤡 Fun) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, `🤡` clown emoji stamped over a giant yellow 12-spike comic `burst` star, showering tiny `🤡` emojis and multicolor paper confetti.
2. **Intended experience:** Goofy, slapstick cartoon clown-horn gag — punchy, bouncy, and unmistakably silly.
3. **Problems:** Structurally near-identical to `lol` and `pinata` (center yellow 12-spike `burst` + emoji shower + paper confetti).
4. **Root cause:** `ExpandedA.swift` (`sillyHonk`) reuses the generic `burst` + `confetti` + emoji shower formula.
5. **Visual direction:** Give `silly_honk` its own slapstick motion: 2–3 large `🤡`/horn pops with **elastic `spring` wobble** + colorful polka-dot puffs + twin cartoon honk-wave arcs (`arc`) radiating sideways instead of a generic star burst.
6. **Refinement instructions:** Replace the generic `.burst` in `ExpandedA.swift` & `expandedA.ts` (`sillyHonk`) with sideways comic sound-wave `.arc`s + `spring`-bouncing clown/confetti pops.
7. **Sensory refinement:** `honk` + `boing` + bouncy haptic pulses fit well; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 45. `freeze` (🧊 Fun) `[Visually Verified]`
1. **Current visual experience:** Dark icy backdrop (`0.48`), **giant glowing cyan `hex`agon force-field tiles** + white radial light blobs + tiny snow crystals (`t=0.73–2.64s`).
2. **Intended experience:** Sudden deep-freeze chill — organic branching crystalline frost creeping inward across the glass edges with brittle ice shards and freezing mist.
3. **Problems:** **Wrong visual language:** `drawHex` makes `freeze` look like a **sci-fi honeycomb force-field / cyber-shield** (nearly identical to `shield_up` and `portal`!) rather than natural ice/frost! Also white additive blobs blow out into bright white clumps at top-right (`t=1.71s`).
4. **Root cause:** `ExpandedA.swift` (`freeze`) relies heavily on `.hex` tiles and bright additive `.glow`/`.flash` blobs.
5. **Visual direction:** Remove **all** `.hex` tiles! Grow delicate **branching dendritic frost vines (`drawStroke`)** creeping inward from all 4 screen corners + crisp icy-blue edge `vignette` + scattered sharp faceted `shard` ice crystals + subtle drifting cold mist.
6. **Refinement instructions:** Replace `.hex` particles in `ExpandedA.swift` & `expandedA.ts` (`freeze`) with corner-anchored branching frost `.stroke` trees + crisp `.shard` ice glints + cool frosted edge `vignette`.
7. **Sensory refinement:** `ice` + `breeze` + crisp brittle micro-crack haptics fit great; preserve.
8. **Priority:** Critical (Sci-fi hex grid instead of natural frost)
9. **Platform impact:** Both

### 46. `wind_gust` (💨 Fun) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, **4 thick wavy grey-blue horizontal `ribbon` stripes** undulating across the screen (`t=0.66–2.38s`) with white jagged `stroke`s and tiny green leaves.
2. **Intended experience:** Brisk, sweeping gust of wind blowing horizontally across the chat — airy, weightless, and kinetic.
3. **Problems:** **Wrong visual language:** Thick `drawRibbon` bands (originally built for `aurora`) look like **heavy opaque grey-blue curtains / underwater waves**, completely missing the airy, translucent feel of wind! Near-identical clone of `alpine_gust` (`vis=0.96`).
4. **Root cause:** `ExpandedA.swift` (`windGust`) misuses `kind: .ribbon` for wind streaks.
5. **Visual direction:** Delete all `.ribbon` bands! Draw **6–8 slender, fast, looping calligraphic wind-curl streamlines (`drawStroke` with `segment: 0.35`, tapered pale silver-teal)** whipping rapidly left-to-right across the screen, carrying tumbling veined leaves (`confetti:leaf`) and dust streaks.
6. **Refinement instructions:** Remove `.ribbon` from `ExpandedA.swift` & `expandedA.ts` (`windGust`); replace with 6–8 sweeping curly wind `.stroke` paths (loop-de-loop gusts) + fast horizontal `confetti:leaf` bursts.
7. **Sensory refinement:** `breeze` + `swoosh` + `flutter` + sweeping haptic `swell` fits well; preserve.
8. **Priority:** Critical (Wavy ribbon stripes instead of wind + clone of `alpine_gust`)
9. **Platform impact:** Both

### 47. `rainbow` (🌈 Mood) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, vibrant 7-band rainbow sweeps cleanly across the upper arch (`drawStroke`/`arc`), **marred by 12 hollow-rimmed colorful soap bubbles (`bokeh`)** floating underneath!
2. **Intended experience:** Uplifting, luminous post-rain rainbow arching gracefully across the sky with delicate sun-caught mist.
3. **Problems:** (a) The rainbow arch itself is actually lovely, but the 12 soap-bubble `bokeh` circles look tacky and unrelated; (b) `backdrop = 0` with 93 additive `light` particles causes the rainbow bands to wash out on Light mode!
4. **Root cause:** `ExpandedA.swift` (`rainbow`) puts 12 `.bokeh` below the arch and renders all 7 rainbow bands in additive `light` with `backdrop = 0`.
5. **Visual direction:** Delete all 12 `.bokeh` bubbles; render the 7 rainbow arch bands in `front` (soft semi-transparent saturated spectrum, ~`0.75` opacity) so the rainbow reads vividly on **both** Light and Dark mode, with a few tiny crisp sun-glints near the arc crest.
6. **Refinement instructions:** Delete `.bokeh` and move rainbow `.stroke`/`.arc` bands from `light` to `front` in `ExpandedA.swift` & `expandedA.ts` (`rainbow`).
7. **Sensory refinement:** `harp` + `windChime` + `padSwell` fits well; keep haptics absent/ultra-soft.
8. **Priority:** High (Light-mode washout + soap-bubble clutter)
9. **Platform impact:** Both

### 48. `cozy_steam` (☕️ Mood) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, `☕️` coffee cup with **lovely wavy rising calligraphic steam curls (`drawStroke`)** and soft mist — **cluttered by 10 brown soap bubbles (`bokeh`)** around the saucer!
2. **Intended experience:** Comforting, aromatic hot coffee/tea moment — delicate curling steam wisps rising gently in warm amber light.
3. **Problems:** Already **very close to Tier A** (the wavy white steam strokes look great!); the ONLY flaw is the 10 brown hollow-rimmed `bokeh` bubbles hovering around the cup.
4. **Root cause:** `ExpandedA.swift` (`cozySteam`) spawns 10 `.bokeh` circles.
5. **Visual direction:** Delete all 10 `.bokeh` bubbles; keep the warm amber glow, soft rising smoke wisps, and curling calligraphic steam lines (tint steam slightly warm-cream/taupe so it also reads on Light mode!).
6. **Refinement instructions:** Delete `.bokeh` from `ExpandedA.swift` & `expandedA.ts` (`cozySteam`); add a subtle warm-roast contrast shadow under the steam curls for Light-mode legibility.
7. **Sensory refinement:** `breeze` + `padSwell` + `intimate` space is cozy; drop `notePluck` if present; keep haptics absent or single warm pulse.
8. **Priority:** Medium (Quick win -> Tier A!)
9. **Platform impact:** Both

### 49. `sleepy_zzz` (😴 Mood) `[Code-Audited]`
1. **Current visual experience:** Dark backdrop (`0.58`), **12 `bokeh` bubbles**, drifting `smoke`, `spark`s, and 13 rising `😴`/`💤` emojis.
2. **Intended experience:** Drowsy, cozy drifted-off vibe — slow dreamy rising Z's and soft twilight hush.
3. **Problems:** 12 hollow-rimmed `bokeh` bubbles clutter the night sky; 13 overlapping `😴💤` emojis look busy; overlaps with `good_night` in audio (`breeze` + `padSwell` + `notePluck`).
4. **Root cause:** `ExpandedA.swift` (`sleepyZzz`) uses 12 `.bokeh` + 13 `.glyph` + `notePluck`.
5. **Visual direction:** Remove `.bokeh`; keep 1 calm `😴` (or none) with 5–6 staggered, slowly enlarging and fading `💤` drifting upward on a lazy `wave` curve through soft lavender-indigo twilight mist.
6. **Refinement instructions:** Delete `.bokeh` from `ExpandedA.swift` & `expandedA.ts` (`sleepyZzz`); reduce `.glyph` clutter to a clean ascending Z-trail.
7. **Sensory refinement:** Use soft `lullaby` + `padSwell` (remove `notePluck`); keep haptics intentionally absent.
8. **Priority:** Medium
9. **Platform impact:** Both

### 50. `steam_puff` (😤 Mood) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `😤` angry-huff emoji surrounded by 85 `smoke` puffs, **candle `flame` teardrops**, and additive `spark`s.
2. **Intended experience:** Expressive cartoon "letting off steam" — twin pressurized white steam jets blasting out left and right from the center with comical hiss!
3. **Problems:** Mixing fire `flame` teardrops into a steam-puff effect muddles the visual metaphor (looks like `fired_up` + smoke); white smoke + additive sparks wash out on Light mode.
4. **Root cause:** `ExpandedA.swift` (`steamPuff`) adds `.flame` teardrops and `fire` audio cue to a steam effect.
5. **Visual direction:** Pure pressurized cartoon steam: remove `.flame` teardrops; blast two crisp directional **twin horizontal steam jets** (dense cool-grey/white billowing `smoke` puffs with crisp contrast shading) shooting left and right with a brief red anger-flush `vignette` + `shake`.
6. **Refinement instructions:** Remove `.flame` from `ExpandedA.swift` & `expandedA.ts` (`steamPuff`); aim billowing cool-grey `smoke` plumes symmetrically left/right from center + brief crimson edge `vignette`.
7. **Sensory refinement:** `steamHiss` + `bassDrop` + pressurized haptic `swell` fits great; remove `fire` cue.
8. **Priority:** Medium
9. **Platform impact:** Both

### 51. `ocean_wave` (🌊 Nature) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, layered translucent deep-teal/turquoise `ribbon` waves rolling smoothly across the screen (`t=0.72–2.61s`) with white foam crest `stroke`s and rising sea-spray `bubble`s!
2. **Intended experience:** Refreshing, fluid ocean surf rolling across the screen with sea-foam crests and bubbles.
3. **Problems:** **Benchmark Tier A!** One of the rare effects where `drawRibbon` and `drawBubble` are 100% theme-accurate and cohesive! Only tiny nitpick: the two bright white horizontal `stroke` crests could taper slightly more organically.
4. **Root cause:** `ExpandedA.swift` (`oceanWave`) aligns primitives (`ribbon`, `bubble`, `stroke`) directly with ocean physics.
5. **Visual direction:** **Preserve as Benchmark (Tier A).**
6. **Refinement instructions:** Keep `ExpandedA.swift` & `expandedA.ts` (`oceanWave`) intact.
7. **Sensory refinement:** `splash` + `breeze` + rolling haptic `swell` fits wonderfully; preserve.
8. **Priority:** Low (Preserve)
9. **Platform impact:** Both

### 52. `dandelion_wishes` (🌻 Nature) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, **lovely custom-drawn delicate dandelion parachute seeds (`butterfly:dandelion`)** drifting gracefully up-and-right on the wind — **ruined by 12 giant grey soap bubbles (`bokeh`)** floating behind them!
2. **Intended experience:** Poetic, wistful summer-wish moment — delicate white dandelion seeds floating weightlessly on a warm breeze.
3. **Problems:** The custom `butterfly:dandelion` primitive is **genuinely charming**, but the 12 giant hollow-rimmed `bokeh` bubbles completely break the delicate botanical mood! Also white seeds lose contrast on Light mode (`backdrop = 0`).
4. **Root cause:** `ExpandedA.swift` (`dandelionWishes`) spawns 12 `.bokeh` particles with `backdrop = 0`.
5. **Visual direction:** Delete all 12 `.bokeh` bubbles! Give the seeds a subtle warm-meadow sunlit vignette (`backdrop: 0.12` warm soft sage-amber or subtle warm golden shadow on the pappus filaments) so the delicate seeds read cleanly on Light mode too.
6. **Refinement instructions:** Delete `.bokeh` from `ExpandedA.swift` & `expandedA.ts` (`dandelionWishes`); slightly warm-tint the pappus filaments (`rgb(0.95, 0.92, 0.84)`) with subtle contrast backdrop so they stay legible on white.
7. **Sensory refinement:** `breeze` + `windChime` is dreamy; keep haptics intentionally absent.
8. **Priority:** High (1-minute fix -> Tier A!)
9. **Platform impact:** Both

### 53. `lucky_clovers` (🍀 Nature) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, **a thick glowing yellow neon `ring`** in the center (`t=0.90s`) surrounded by green `confetti:clover` four-leaf clovers, gold coins, and green sparks.
2. **Intended experience:** Fresh, joyful shower of lucky emerald four-leaf clovers and warm Irish-gold glints.
3. **Problems:** The thick glowing yellow neon `ring` at `t=0.90s` looks like a sci-fi target/portal stamped over clovers! Otherwise the custom `confetti:clover` shape is cute and distinct.
4. **Root cause:** `ExpandedA.swift` (`luckyClovers`) stamps a large `.ring` at center.
5. **Visual direction:** Delete the neon `.ring`; let crisp tumbling emerald `confetti:clover` leaves (with varied sizes) swirl in a gentle figure-8 lucky breeze with warm gold `confetti:coin` glints.
6. **Refinement instructions:** Remove `.ring` from `ExpandedA.swift` & `expandedA.ts` (`luckyClovers`); enlarge hero clovers by 1.3× so the 4-leaf silhouette reads clearly.
7. **Sensory refinement:** `flutter` + `harp` (replace generic `notePluck`); light playful taps.
8. **Priority:** Medium
9. **Platform impact:** Both

### 54. `spooky_bats` (🎃 Nature) `[Visually Verified]`
1. **Current visual experience:** Deep Halloween purple night (`backdrop=0.68`), glowing harvest moon (`orb:moon`), `🎃` jack-o'-lantern at bottom, and **custom flapping gothic bats (`butterfly:bat`)** silhouetted with subtle orange rim light!
2. **Intended experience:** Fun, atmospheric Halloween night — bats taking flight past a glowing moon above a jack-o'-lantern.
3. **Problems:** Actually **quite strong (Tier B+)**! Only minor craft note: the bats' body fill is very dark against the dark purple backdrop, so they read mostly as thin orange outlines — slightly brighter indigo-violet silhouette fill or positioning them crossing the moon disc would boost readability!
4. **Root cause:** `ExpandedA.swift` (`spookyBats`) uses dark bat fill on dark purple `backdrop=0.68`.
5. **Visual direction:** Keep the entire scene; route 6–8 bats specifically across the bright moon disc for dramatic cinema silhouette contrast and slightly brighten the bat rim glow.
6. **Refinement instructions:** Adjust bat flight origins/angles in `ExpandedA.swift` & `expandedA.ts` (`spookyBats`) so a wave passes right across the moon; add subtle warm pumpkin glow beneath `🎃`.
7. **Sensory refinement:** `flutter` + `breeze` + `roar`/eerie tone fits well; preserve.
8. **Priority:** Low
9. **Platform impact:** Both

### 55. `holiday_lights` (🎄 Nature) `[Visually Verified]`
1. **Current visual experience:** Dark festive night (`backdrop=0.60`), 3 curved catenary strings of glowing multicolored fairy bulbs + gently falling snowflakes — **marred by 12 giant hollow-rimmed soap bubbles (`bokeh`)** behind the wires!
2. **Intended experience:** Warm, nostalgic winter fairy-light strings glowing softly in the night with gentle snowfall.
3. **Problems:** The curved glowing light strings are **genuinely delightful (Tier B+)**! The ONLY blemish is the 12 soap-bubble `bokeh` circles floating behind them.
4. **Root cause:** `ExpandedA.swift` (`holidayLights`) spawns 12 `.bokeh` particles.
5. **Visual direction:** Delete the 12 soap-bubble `.bokeh` circles (or replace with tiny soft warm-white out-of-focus fairy-light halos once Phase 0 fixes `drawBokeh`) and add gentle alternating twinkle on the bulbs.
6. **Refinement instructions:** Remove or soften `.bokeh` in `ExpandedA.swift` & `expandedA.ts` (`holidayLights`); benefit automatically from Phase 0's upgraded `.flake` and `.bokeh`.
7. **Sensory refinement:** `bell` + `crystalChoir` + `cathedral` space is festive and warm; keep haptics absent/delicate.
8. **Priority:** Medium (Quick win -> Tier A!)
9. **Platform impact:** Both

### 56. `crystal_aura` (🔮 Magic) `[Visually Verified]`
1. **Current visual experience:** Dark purple backdrop (`0.66`), `🔮` crystal ball emoji inside **3 thick alternating neon `ring`s** (purple, cyan, white) surrounded by **floating `hex`agons** (`t=0.69–2.50s`).
2. **Intended experience:** Mystical, ethereal fortune-teller crystal radiance — shimmering amethyst light refractions and swirling nebula mist.
3. **Problems:** **1.00 visual clone of `spellbook` and 0.99 clone of `portal` / `shield_up`!** Floating sci-fi `hex`agons + thick neon target `ring`s look like a sci-fi HUD scanner, not a mystical crystal aura!
4. **Root cause:** `ExpandedA.swift` (`crystalAura`) stacks `.ring` + `.hex` + `.spark` in cyan/purple around `🔮`.
5. **Visual direction:** Remove **all** `.hex`agons and hard neon `.ring`s! Surround `🔮` with soft, layered **amethyst-indigo nebula mist (`smoke` + `glow`)**, orbiting faceted **amethyst `shard` prisms**, and delicate rising starlight wisps.
6. **Refinement instructions:** Delete `.hex` and thick `.ring` from `ExpandedA.swift` & `expandedA.ts` (`crystalAura`); replace with soft swirling amethyst/lavender `.glow` + orbiting `.shard` facets + subtle soft veil.
7. **Sensory refinement:** `crystalChoir` + `padSwell` + `vortex` fits well; keep haptics as one gentle mysterious `swell`.
8. **Priority:** High (Magic cluster clone + sci-fi hex misuse)
9. **Platform impact:** Both

### 57. `magic_wand` (🪄 Magic) `[Visually Verified]`
1. **Current visual experience:** Dark backdrop (`0.50`), glowing golden calligraphic `stroke` sweeps smoothly across screen trailing gold/violet stardust (`t=0.49s`), then stamps a **giant purple neon `ring`** at `t=1.15s`!
2. **Intended experience:** Enchanting fairy-tale wand flourish — graceful sweeping trail of glittering pixie dust culminating in a crisp starburst flourish.
3. **Problems:** The sweeping calligraphic golden wand trail (`t=0.49s`) is **gorgeous**! The giant thin purple neon `ring` at `t=1.15s` feels tacked-on and sci-fi.
4. **Root cause:** `ExpandedA.swift` (`magicWand`) ends the wand flourish with a large purple `.ring`.
5. **Visual direction:** Delete the giant purple `.ring`! End the wand's S-curve sweep with a **luminous golden-white starburst cascade** (6-point crisp `star`s + cascading warm pixie sparks drifting gently downward).
6. **Refinement instructions:** Remove the finale `.ring` from `ExpandedA.swift` & `expandedA.ts` (`magicWand`); add a crisp golden starburst cascade at the final wand-tip point.
7. **Sensory refinement:** `swoosh` + `harp` + `sparklePing` + delicate flutter haptic is magical; preserve.
8. **Priority:** Medium (Quick win -> Tier A!)
9. **Platform impact:** Both

### 58. `ufo_beam` (🛸 Magic) `[Visually Verified]`
1. **Current visual experience:** Dark night sky (`backdrop=0.62`), `🛸` saucer hovers at top, projects an eerie emerald tractor `beam` downward with descending concentric green tractor `ring`s and levitating particles, then zips away (`t=2.90s`).
2. **Intended experience:** Playful, cinematic sci-fi UFO abduction beam with clear hover → beam-down → zip-off narrative.
3. **Problems:** **Benchmark Tier A!** Clear 3-act story, iconic silhouette, theme-accurate green tractor beam + rings. Phase 0's softened `drawBeam` edges will polish it even further.
4. **Root cause:** `ExpandedA.swift` (`ufoBeam`) uses cohesive sci-fi choreography and timing.
5. **Visual direction:** **Preserve as Benchmark (Tier A).**
6. **Refinement instructions:** No structural changes needed.
7. **Sensory refinement:** `vortex` + `swoosh` + subtle continuous hum haptic fits great; preserve.
8. **Priority:** Low (Preserve)
9. **Platform impact:** Both

### 59. `comet` (☄️ Magic) `[Visually Verified]`
1. **Current visual experience:** Deep space backdrop (`0.70`), blazing icy-blue/white comet tears diagonally across the screen leaving a glittering debris wake of 151 sparks/stars (`t=0.72–2.88s`).
2. **Intended experience:** Dramatic, high-velocity celestial comet streaking across the night sky with a lingering luminous tail.
3. **Problems:** **Benchmark Tier A!** Clean, focused, unmistakable silhouette, zero bokeh/ring clutter.
4. **Root cause:** `ExpandedA.swift` (`comet`) commits to one bold diagonal celestial event.
5. **Visual direction:** **Preserve as Benchmark (Tier A).**
6. **Refinement instructions:** No structural changes needed.
7. **Sensory refinement:** `swoosh` + `shimmer` + `crystalChoir` fits well; preserve.
8. **Priority:** Low (Preserve)
9. **Platform impact:** Both

### 60. `standing_ovation` (👏 Support) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, **16 `👏` emojis**, **12 `bokeh` bubbles**, additive `beam`, `ring`, `spark`, `star` (95/123 particles in additive `light`!).
2. **Intended experience:** Warm theater standing ovation — enthusiastic applause with golden stage warmth and celebratory energy.
3. **Problems:** (a) 95 additive light particles with `backdrop = 0` vanish on Light mode; (b) 12 soap-bubble `bokeh` circles + `ring` clutter the stage; (c) 16 floating `👏` emojis look repetitive.
4. **Root cause:** `ExpandedA.swift` (`standingOvation`) uses `backdrop = 0`, 12 `.bokeh`, `.ring`, and 16 `.glyph`s.
5. **Visual direction:** Add a subtle warm theater-curtain dark scrim (`backdrop: 0.28`), remove `.bokeh` and `.ring`, keep 6–8 staggered bouncing `👏` along the lower third with warm rising golden confetti glints and gentle overhead stage-light wash.
6. **Refinement instructions:** Delete `.bokeh` and `.ring`, add `backdrop = 0.28`, and anchor `👏` wave along the lower third in `ExpandedA.swift` & `expandedA.ts` (`standingOvation`).
7. **Sensory refinement:** `clap` + `applause` + rhythmic applause haptic flutter fits great; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 61. `flower_bouquet` (💐 Support) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, `💐` emoji inside a **thick glowing pink neon `ring`** (`t=0.70s`), bursting into a clump of `🌷🌼` emojis + **12 giant soap bubbles (`bokeh`)**!
2. **Intended experience:** Fresh, heartfelt floral gift — lush blooming botanical petals fanning gracefully outward in pastel warmth.
3. **Problems:** **Wrong visual language:** Thick neon pink sci-fi `ring` + 12 soap bubbles + static emoji clump looks cheap and generic (overlaps heavily with `thank_you`, `wedding_bells`, `cherry_blossom`).
4. **Root cause:** `ExpandedA.swift` (`flowerBouquet`) stamps a neon `.ring` + 12 `.bokeh` + 13 `.glyph` emojis.
5. **Visual direction:** Remove the neon `.ring` and all 12 `.bokeh` bubbles! Let `💐` rise gently from bottom-center with an organic **blooming radial fan of multi-colored botanical petals** (soft coral, blush, buttercup, lavender `confetti:petal` + veined green `confetti:leaf`) unfurling outward without any neon ring.
6. **Refinement instructions:** Delete `.ring` and `.bokeh` from `ExpandedA.swift` & `expandedA.ts` (`flowerBouquet`); replace emoji clump with radial blooming `.petal` + `.leaf` waves emerging from 1 hero `💐`.
7. **Sensory refinement:** `flutter` + `harp` (replace generic `notePluck`); gentle single warm tap.
8. **Priority:** Critical (Neon ring + soap bubbles + emoji clump)
9. **Platform impact:** Both

### 62. `get_well_soon` (🩹 Support) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🩹` bandage emoji, `glow`, **14 `bokeh` bubbles**, `ring`, 57 additive `spark`s, and `heart`s.
2. **Intended experience:** Gentle, caring comfort — soothing mint-peach warmth and tender floating hearts.
3. **Problems:** Generic bokeh + neon ring + emoji clone (overlaps with `thank_you`, `cuddle_bear`, `warm_bowl`); 57 additive light sparks wash out on Light mode.
4. **Root cause:** `ExpandedA.swift` (`getWellSoon`) uses 14 `.bokeh` + `.ring` + additive sparks with `backdrop = 0`.
5. **Visual direction:** Remove `.bokeh` and `.ring`; use a soft soothing mint-and-peach edge `vignette` + gentle rising warm pastel hearts (`front:heart`) cradling `🩹`.
6. **Refinement instructions:** Delete `.bokeh` and `.ring` from `ExpandedA.swift` & `expandedA.ts` (`getWellSoon`); move soft warm glints to `front`.
7. **Sensory refinement:** `padSwell` + soft `harp` (replace `notePluck`); gentle comforting pulse haptic.
8. **Priority:** Medium
9. **Platform impact:** Both

### 63. `graduation_caps` (🎓 Support) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, **18 `🎓` mortarboard emojis** tossed upward with `stroke` arcs, `star`s, and multicolor `confetti`.
2. **Intended experience:** Iconic graduation toss — mortarboards soaring upward against a celebratory sky with tumbling gold/navy tassels and confetti.
3. **Problems:** Clean concept, but 18 identical `🎓` emojis feel slightly dense and additive `stroke`/`star`s wash out on Light mode.
4. **Root cause:** `ExpandedA.swift` (`graduationCaps`) spawns 18 `.glyph`s + additive light trails with `backdrop = 0`.
5. **Visual direction:** Trim to 10–12 varied-depth spinning `🎓` caps arcing crisply upward (`gravity` parabola) with metallic gold/royal-blue `confetti:streamer` tassels and crisp celebratory confetti.
6. **Refinement instructions:** Trim `.glyph` count from 18 to 11 with depth-varied sizes in `ExpandedA.swift` & `expandedA.ts` (`graduationCaps`); move gold glints to `front`.
7. **Sensory refinement:** `flutter` + `cannon` + `applause` + triumphant cap-toss haptic fits well; remove redundant `notePluck`.
8. **Priority:** Low–Medium
9. **Platform impact:** Both

---

## Part 4: 86 Expanded Express Effects — Pack 2 (64–91)

### 64. `cheers` (🍻 Celebrate) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🍻`/`🍺` emojis clink in center with `flash`, `ring`, 10 `bokeh` bubbles, 46 additive `spark`s, and `bubble` foam.
2. **Intended experience:** Warm pub-toast clink — two mugs meeting with lively golden-amber foam splash and rising fizz bubbles.
3. **Problems:** 10 hollow-rimmed `bokeh` circles + neon `ring` + zero backdrop washing out 46 additive sparks on Light mode; overlaps with `champagne`.
4. **Root cause:** `ExpandedC.swift` (`cheers`) uses 10 `.bokeh`, `.ring`, and additive sparks with `backdrop = 0`.
5. **Visual direction:** Remove `.bokeh` and `.ring`; focus on two mugs sweeping in from left/right, clinking with a crisp golden foam-droplet splash (`front:bubble` + warm amber droplets) and lively rising carbonation.
6. **Refinement instructions:** Delete `.bokeh` and `.ring` from `ExpandedC.swift` & `expandedC.ts` (`cheers`); move golden splash droplets to `front`.
7. **Sensory refinement:** `swoosh` -> `clink` -> `fizz` + `laughChime` + crisp clink haptic fits great; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 65. `pinata` (🪅 Celebrate) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, giant yellow 12-spike comic `burst` + pink `ring` (`t=0.76s`) exploding into `🪅🍬🍭` emojis, custom wrapped `confetti:candy`, and multicolor paper confetti.
2. **Intended experience:** Joyful fiesta piñata smash — swinging impact -> colorful explosion of wrapped candies and fiesta paper streamers.
3. **Problems:** Opening yellow 12-spike `burst` + pink `ring` is visually identical to `silly_honk` and `lol`! Custom `confetti:candy` is actually cute, but buried under 19 `🪅🍬🍭` emojis.
4. **Root cause:** `ExpandedC.swift` (`pinata`) stamps `.burst` + `.ring` + 19 `.glyph`s.
5. **Visual direction:** Show `🪅` swinging at top-center (`sway`) -> crisp impact strike -> burst of **custom drawn wrapped `confetti:candy`** (enlarged 1.4×) + vibrant fiesta-color `confetti:streamer`s (remove the generic comic `.burst` and `.ring`, and cut emoji clutter to just 1 hero `🪅`).
6. **Refinement instructions:** Remove `.burst`, `.ring`, and `🍬`/`🍭` emojis in `ExpandedC.swift` & `expandedC.ts` (`pinata`); double drawn `confetti:candy` size & count.
7. **Sensory refinement:** `clap`/`bang` + `pop` + `applause` + crisp strike haptic fits well; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 66. `diwali_lamps` (🪔 Celebrate) `[Visually Verified]`
1. **Current visual experience:** Dark backdrop (`0.60`), **15 `🪔` lamp emojis arranged in a rigid 3-row grid**, each stamped with a **bright yellow neon `ring`** (`t=0.77s`), surrounded by **12 soap bubbles (`bokeh`)**!
2. **Intended experience:** Warm, luminous Festival of Lights — flickering golden terracotta diyas glowing softly in organic depth with rising warm sparks.
3. **Problems:** **Wrong visual language:** Stamping 15 identical yellow neon `ring`s over a rigid grid of emojis looks like a game UI tutorial highlight, plus 12 soap-bubble `bokeh` circles ruin the sacred warm lantern mood!
4. **Root cause:** `ExpandedC.swift` (`diwaliLamps`) places 15 `.glyph` (`🪔`) in a grid, emits a `.ring` per lamp, and spawns 12 `.bokeh`.
5. **Visual direction:** Delete all 15 neon `.ring`s and all 12 `.bokeh` bubbles! Arrange 7–9 `🪔` lamps in a gentle curved foreground-to-background perspective arc along the lower half, each topped with a warm, softly flickering radial golden halo + upgraded organic `.flame` tongue and delicate rising gold ember dust.
6. **Refinement instructions:** Remove per-lamp `.ring`s and `.bokeh` from `ExpandedC.swift` & `expandedC.ts` (`diwaliLamps`); stagger lamp positions in an organic perspective arc with warm `.glow` halos.
7. **Sensory refinement:** `bell` + `fire` + `padSwell` + `cathedral` space is lovely; keep haptics absent/ultra-soft.
8. **Priority:** Critical (15 neon rings + grid + soap bubbles)
9. **Platform impact:** Both

### 67. `full_moon` (🌕 Celebrate) `[Visually Verified — CRITICAL RENDERING BUG]`
1. **Current visual experience:** Deep night sky (`backdrop=0.68`), glowing harvest moon (`orb:moon`) with golden rays and a thin top arc — **COMPLETELY OBSCURED BY 16 GIANT SPINNING OPAQUE PALE-BLUE SQUARES** drifting right across the moon (`t=0.82–3.27s`)!!
2. **Intended experience:** Serene, poetic Mid-Autumn harvest moon glowing peacefully through gossamer silver clouds and soft starlight.
3. **Problems:** **CRITICAL RENDERING BUG (BOTH iOS AND WEB):** `fullMoon` places 16 `.smoke` particles in the `front` layer (`front(.init(kind: .smoke, ...))`). Neither `EffectRenderer.swift` (`drawFront`) nor `effectRenderer.ts` (`drawFront`) has a `case .smoke:` branch, so all 16 clouds fall through to `default:` (**confetti rectangle!**) and render as giant spinning opaque blue-white blocks!
4. **Root cause:** `ExpandedC.swift` (`fullMoon`) & `expandedC.ts` (`fullMoon`) call `front()` instead of `back()` for `.smoke` cloud particles, and `drawFront` lacks a `.smoke` case (silently falling through to confetti rectangle).
5. **Visual direction:** Move the 16 cloud `.smoke` particles to `back` (or add `.smoke` support to `drawFront` so clouds can drift softly *in front of* the moon as translucent multi-lobe mist!) and soften the thin top `.arc` into a subtle natural lunar halo ring.
6. **Refinement instructions:** (a) Add `case .smoke:` to `drawFront` in `EffectRenderer.swift` & `effectRenderer.ts` (so foreground mist clouds render as soft multi-lobe radial puffs, never rectangles); (b) add a unit test in `EffectScriptTests.swift` & `effectsEngine.test.ts` verifying every particle kind is explicitly handled in its layer; (c) soften the top `.arc` in `ExpandedC.swift` & `expandedC.ts` (`fullMoon`).
7. **Sensory refinement:** `breeze` + `padSwell` + `windChime` (replace generic `notePluck`) + `cathedral` space; keep haptics absent.
8. **Priority:** **CRITICAL (P0 Visual Bug — Giant White Squares)**
9. **Platform impact:** Both (100% identical bug on iOS and Web)

### 68. `cupid_arrow` (💘 Love) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, `💘` emoji pops inside a thick pink neon `ring` (`t=0.60s`), then bursts into pink/yellow `heart`s and sparks.
2. **Intended experience:** Charming, unmistakable Cupid shot — a gleaming golden feathered arrow zipping diagonally across the screen and striking a glowing heart!
3. **Problems:** **1.00 visual-primitive clone of `love_lock`** and visually indistinguishable from `love_letter`! No actual flying arrow is visible — just a static `💘` emoji inside a pink ring!
4. **Root cause:** `ExpandedC.swift` (`cupidArrow`) relies on `💘` emoji + `.ring` + `.heart` burst instead of animating an arrow flight.
5. **Visual direction:** Animate a crisp **golden calligraphic arrow (`drawStroke` shaft + triangular head/fletching)** flying rapidly from bottom-left to center (`t=0.1–0.55s`), piercing a drawn ruby `.heart` with a golden sparkle burst (no thick neon ring, no static `💘` sticker).
6. **Refinement instructions:** Rewrite `ExpandedC.swift` & `expandedC.ts` (`cupidArrow`) with a diagonal golden `.stroke` arrow piercing a drawn `.heart`, followed by warm rose-gold sparks and a subtle heartbeat pulse.
7. **Sensory refinement:** `swoosh` -> `kissPop`/`sparklePing` + crisp single arrow-hit tap haptic; preserve.
8. **Priority:** High (1.00 clone + missing hero arrow motion)
9. **Platform impact:** Both

### 69. `blush` (😊 Love) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `😊` emoji, `glow`, **10 `bokeh` bubbles**, 36 additive `star`s, and `heart`s.
2. **Intended experience:** Shy, warm rosy-cheeked blush — soft twin rosy glows blooming gently along the left and right edges of the screen.
3. **Problems:** Generic "center emoji + 10 soap-bubble bokeh + hearts + stars" template; 36 additive stars wash out on Light mode.
4. **Root cause:** `ExpandedC.swift` (`blush`) spawns 10 `.bokeh` + additive `.star`s with `backdrop = 0`.
5. **Visual direction:** Remove `.bokeh`; compose **two soft, warm rose-peach cheek-blush `.glow`s** blooming symmetrically on the left and right edges of the screen (with a delicate blush `vignette`), cradling a subtle `😊` and 5–6 tiny shy fluttering hearts.
6. **Refinement instructions:** Delete `.bokeh` from `ExpandedC.swift` & `expandedC.ts` (`blush`); position two large warm rose `.glow` ovals at `x=0.18w` and `x=0.82w` that bloom warmly and fade softly.
7. **Sensory refinement:** Warm `padSwell` + soft `shimmer` (remove `notePluck`); gentle single warm haptic pulse.
8. **Priority:** Medium
9. **Platform impact:** Both

### 70. `red_thread` (🪢 Love) `[Visually Verified]`
1. **Current visual experience:** Dark burgundy-black backdrop (`0.42`), two luminous crimson calligraphic sine-wave threads (`drawStroke`) weave smoothly from left and right edges, meeting at center to form a glowing heart + crimson `ring`.
2. **Intended experience:** Poetic East Asian "Red Thread of Fate" — two crimson threads weaving across distance to tie two hearts together.
3. **Problems:** **Benchmark Tier A!** Iconic, instantly readable visual storytelling with clear 3-act choreography. Minor optional polish: soften the outer crimson `ring` at `t=1.35s` so the thread knot itself stays the star.
4. **Root cause:** `ExpandedC.swift` (`redThread`) uses custom calligraphic `.stroke` wave choreography with strong dark-veil contrast.
5. **Visual direction:** **Preserve as Benchmark (Tier A).**
6. **Refinement instructions:** Keep intact; optionally reduce the center `.ring` stroke opacity by 40%.
7. **Sensory refinement:** `padSwell` + `harp` (differentiate slightly from `forever_infinity`'s `notePluck` + `crystalChoir`).
8. **Priority:** Low (Preserve)
9. **Platform impact:** Both

### 71. `slow_dance` (💃 Love) `[Code-Audited]`
1. **Current visual experience:** Dark backdrop (`0.64`), `💃`/`🕺` emojis swaying under `beam` spotlights with **12 `bokeh` bubbles**, `glow`, `note`s, and `star`s.
2. **Intended experience:** Romantic candlelit ballroom slow dance — warm spotlight glow, softly swaying couple, and drifting musical notes.
3. **Problems:** 12 hollow-rimmed `bokeh` circles read as soap bubbles on the dancefloor; hard-edged `beam` triangles look geometric.
4. **Root cause:** `ExpandedC.swift` (`slowDance`) spawns 12 `.bokeh` + hard-edged `.beam`.
5. **Visual direction:** Delete the 12 soap-bubble `.bokeh` circles (or benefit from Phase 0's soft photographic `drawBokeh` at low opacity/warm gold) and Phase 0's softened `drawBeam`; keep gentle swaying drawn `.note`s and warm romantic vignette.
6. **Refinement instructions:** Reduce/remove `.bokeh` in `ExpandedC.swift` & `expandedC.ts` (`slowDance`); gently sway the overhead warm spotlight cone.
7. **Sensory refinement:** `padSwell` + gentle waltz-tempo `notePluck` (one of the few effects where a melodic motif actually makes sense!). Keep haptics subtle/absent.
8. **Priority:** Medium
9. **Platform impact:** Both

### 72. `mic_drop` (🎤 Fun) `[Visually Verified]`
1. **Current visual experience:** Dark stage backdrop (`0.50`), cool blue spotlight `beam`, `🎤` drops onto the floor triggering an elliptical cyan floor `ring` + sparks + bounce + screen shake (`t=0.56–2.24s`).
2. **Intended experience:** Dramatic stage mic-drop — spotlight beam, heavy vertical drop, crisp floor impact with acoustic feedback ripple and swagger.
3. **Problems:** Actually **clear and punchy (Tier B+)**! Minor polish only: Phase 0's softened `drawBeam` edges will remove the harsh triangular cutout look of the spotlight, and adding 2 concentric muted sound-ripple rings at the floor would read even more clearly as acoustic impact.
4. **Root cause:** `ExpandedC.swift` (`micDrop`) uses clean vertical `bounce` physics + `shake`.
5. **Visual direction:** Keep the exact choreography; benefit from softened `drawBeam` edges and add a subtle second floor ripple ring.
6. **Refinement instructions:** Add a soft secondary floor `.ring` delayed by `0.12s` in `ExpandedC.swift` & `expandedC.ts` (`micDrop`).
7. **Sensory refinement:** `bassDrop` + `clap`/`applause` + heavy impact `thud` haptic is great; preserve.
8. **Priority:** Low
9. **Platform impact:** Both

### 73. `chefs_kiss` (🤌 Fun) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🤌` emoji, `glow`, `ring`, 47 additive `star`/`shard` particles, and `heart`s.
2. **Intended experience:** Exquisite, cheeky culinary perfection — crisp kiss-pop followed by gleaming golden Michelin-star sparkles.
3. **Problems:** Zero backdrop washes out all 47 additive `star`/`shard`/`ring` particles on Light mode; `ring` + `heart` + `star` overlaps with `cupid_arrow` and `love_lock`.
4. **Root cause:** `ExpandedC.swift` (`chefsKiss`) places all sparkles/rings in additive `light` with `backdrop = 0`.
5. **Visual direction:** Remove the generic `.ring`; move crisp warm-gold 4-point `.star` glints and tiny ruby micro-hearts to `front` radiating cleanly from the fingertips of `🤌` in an upward kiss-flourish arc.
6. **Refinement instructions:** Delete `.ring` and move gold `.star` glints to `front` in `ExpandedC.swift` & `expandedC.ts` (`chefsKiss`).
7. **Sensory refinement:** `kissPop` + `sparklePing` + crisp light tap fits perfectly; remove `notePluck`.
8. **Priority:** Medium
9. **Platform impact:** Both

### 74. `ninja_vanish` (🥷 Fun) `[Visually Verified]`
1. **Current visual experience:** Dark backdrop (`0.42`), crisp white slash `stroke` + shuriken flash (`t=0.54s`), erupting into a big billowing grey `smoke` cloud (`t=1.34s`) that clears to reveal an empty stage!
2. **Intended experience:** Snappy ninja smoke-bomb disappearance — swift blade glint -> sudden dense smoke-bomb poof -> vanished into thin air!
3. **Problems:** Actually **clever and effective (Tier B+)**! Only minor craft note: the smoke cloud at `t=1.34s` is slightly sparse/blurry (a few large grey blobs); adding 2–3 tiny crisp spinning metallic shuriken/leaf flakes lingering after the smoke clears would sell the classic ninja gag even better!
4. **Root cause:** `ExpandedC.swift` (`ninjaVanish`) has strong 3-act timing (slash → smoke bomb → vanish).
5. **Visual direction:** Keep the 3-act vanish; add 3–4 crisp fluttering leaves (`confetti:leaf`) drifting down through the clearing smoke cloud.
6. **Refinement instructions:** Add 4 slow-falling `confetti:leaf` particles delayed at `t=0.9s` in `ExpandedC.swift` & `expandedC.ts` (`ninjaVanish`).
7. **Sensory refinement:** `swoosh` + `bang` + `breeze` + crisp smoke-bomb thud haptic fits great; preserve.
8. **Priority:** Low
9. **Platform impact:** Both

### 75. `red_alert` (🚨 Fun) `[Visually Verified]`
1. **Current visual experience:** Dark crimson-tinted backdrop (`0.56`), `🚨` rotating siren beacon in center sweeping twin crimson/amber alarm `beam`s with pulsing red perimeter `ring`s (`t=0.57–2.26s`).
2. **Intended experience:** Urgent, fun emergency-alarm gag — sweeping red beacon beams and flashing crimson alert aura.
3. **Problems:** **Benchmark Tier A!** Instantly recognizable, dramatic contrast on both Light and Dark mode, zero unrelated clutter. Phase 0's softened `drawBeam` edges will polish it even further.
4. **Root cause:** `ExpandedC.swift` (`redAlert`) pairs rotating `.beam`s + pulsing red `.ring` + `siren` cue cleanly.
5. **Visual direction:** **Preserve as Benchmark (Tier A).**
6. **Refinement instructions:** No structural changes needed.
7. **Sensory refinement:** `siren` + pulsing urgent haptic beats fit perfectly; preserve.
8. **Priority:** Low (Preserve)
9. **Platform impact:** Both

### 76. `music_vibe` (🎵 Mood) `[Code-Audited]`
1. **Current visual experience:** Dark backdrop (`0.50`), **10 `bokeh` bubbles**, pulsing `ring`s, drawn `note`s, `spark`s, and **14 `🎵`/`🎶` emojis**.
2. **Intended experience:** Infectious musical groove — rhythmic bass-pulse waves and floating drawn musical notes dancing to a beat.
3. **Problems:** (a) Mixing 14 OS `🎵🎶` emojis with clean drawn `drawNote` particles creates clashing art styles; (b) 10 soap-bubble `bokeh` circles clutter the beat; (c) neon rings overlap with `portal`/`crystal_aura`.
4. **Root cause:** `ExpandedC.swift` (`musicVibe`) combines 10 `.bokeh`, 14 `.glyph` (`🎵🎶`), and drawn `.note`s.
5. **Visual direction:** Delete `.bokeh` and the 14 `🎵🎶` emojis; trust the clean drawn `drawNote` primitive (in vibrant electric coral/cyan/gold) dancing along a rhythmic sinusoidal equalizer wave (`wave` motion) synchronized to `discoBeat` bass pulses!
6. **Refinement instructions:** Delete `.bokeh` and `.glyph`s in `ExpandedC.swift` & `expandedC.ts` (`musicVibe`); amplify drawn `.note` count and pulse their scale/glow on the `discoBeat` timestamps.
7. **Sensory refinement:** `discoBeat` + `notePluck` + rhythmic beat haptics fit genuinely here; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 77. `zen_lotus` (🪷 Mood) `[Visually Verified — Light Mode]`
1. **Current visual experience:** Muted sage-dark backdrop (`0.48`), `🪷` lotus emoji floating over **3 bright neon cyan/violet/pink concentric elliptical `ring`s** (`t=0.71–2.57s`) surrounded by **10 soap bubbles (`bokeh`)**!
2. **Intended experience:** Tranquil, meditative zen pond — gentle translucent water ripples expanding calmly from a serene floating lotus.
3. **Problems:** The 3 neon cyan/magenta/purple `ring`s look like a **sci-fi hologram / UI target pad** rather than calm pond water ripples, and the 10 soap-bubble `bokeh` circles clutter the stillness!
4. **Root cause:** `ExpandedC.swift` (`zenLotus`) renders squashed `.ring`s in additive `light` with saturated neon colors + 10 `.bokeh`.
5. **Visual direction:** Delete all 10 `.bokeh` bubbles; change the concentric pond ripples to **soft, gossamer-thin pale celadon/pearl-white water rings** (low opacity `0.35`, `front` layer, gentle expansion) with 3–4 delicate drifting lotus petals and a calm breathing vignette.
6. **Refinement instructions:** Delete `.bokeh` and move/desaturate the elliptical `.ring`s to soft pearl-sage water ripples in `ExpandedC.swift` & `expandedC.ts` (`zenLotus`).
7. **Sensory refinement:** `gong` + `windChime` + `cathedral` space is deeply meditative; keep haptics absent or one slow breathing `swell`.
8. **Priority:** High (Neon hologram rings + bokeh ruin zen mood)
9. **Platform impact:** Both

### 78. `recharge` (🔋 Mood) `[Code-Audited]`
1. **Current visual experience:** Dark backdrop (`0.46`), `🔋` battery emoji, green `glow`, rising `pixel:cube` energy cells, `spark`s, `flash`, and `ring`.
2. **Intended experience:** Satisfying power-up recharge — emerald energy cells charging upward into a full-charge flash.
3. **Problems:** Visually clean concept (distinct emerald palette + `pixel:cube` cells), though slightly overlaps with `level_up` (`pixel:cube` + `arcade` + `sparklePing`).
4. **Root cause:** `ExpandedC.swift` (`recharge`) shares `pixel:cube` + `arcade` cue with `level_up`.
5. **Visual direction:** Emphasize vertical emerald charge-bar progression (staggered horizontal glowing bars/cubes filling bottom-to-top -> crisp full-charge `lockClick` emerald pulse), keeping it distinct from `level_up`'s upward chevrons.
6. **Refinement instructions:** Arrange rising `pixel:cube` energy particles into clean vertical charging columns converging into `🔋` in `ExpandedC.swift` & `expandedC.ts` (`recharge`).
7. **Sensory refinement:** `zap` + `lockClick` + `sparklePing` (drop `arcade` so `level_up` owns retro arcade audio); ascending haptic `swell` -> crisp full-charge `tap`.
8. **Priority:** Low–Medium
9. **Platform impact:** Both

### 79. `sunset_glow` (🌅 Mood) `[Visually Verified — Light Mode]`
1. **Current visual experience:** Warm plum-amber backdrop (`0.56`), blazing sun orb (`orb:sunCore`), radiating `ray`s, a **thick orange circular `arc`** framing the top, wavy `ribbon` horizon bands, and **12 soap bubbles (`bokeh`)**.
2. **Intended experience:** Breathtaking golden-hour sunset — warm amber-coral-violet sky gradient with a low sun sinking peacefully toward the horizon.
3. **Problems:** (a) **1.00 visual / 0.89 audio similarity with `spotlight`**, and visually busy with 5 competing primitives (`ray` + thick `arc` + wavy `ribbon` + `orb` + 12 `bokeh` bubbles); (b) the thick circular orange `arc` looks like a glowing halo/UI gauge, not a sunset!
4. **Root cause:** `ExpandedC.swift` (`sunsetGlow`) piles `arc` + `ray` + `ribbon` + 12 `.bokeh` on top of `orb:sunCore`.
5. **Visual direction:** Strip away the 12 `.bokeh` bubbles and the thick circular `.arc`! Let a **low, warm setting sun (`orb:sunCore`)** descend gently behind 2–3 soft coral-rose-gold horizon cloud bands (`ribbon`) with a warm amber-to-plum sunset vignette.
6. **Refinement instructions:** Delete `.bokeh` and `.arc` from `ExpandedC.swift` & `expandedC.ts` (`sunsetGlow`); lower the sun's vertical position (`y: 0.52 -> 0.64`) as it gently sets behind warm coral cloud ribbons.
7. **Sensory refinement:** `padSwell` + `breeze` (remove `notePluck` to differentiate from `spotlight`); keep haptics absent.
8. **Priority:** High (Cluttered + 1.00 clone of `spotlight`)
9. **Platform impact:** Both

### 80. `jellyfish` (🪼 Nature) `[Visually Verified]`
1. **Current visual experience:** Deep ocean-blue backdrop (`0.68`), 12 `🪼` bioluminescent jellyfish emojis pulsing gently upward with cyan `bubble`s — **cluttered by 14 giant purple soap bubbles (`bokeh`)**!
2. **Intended experience:** Hypnotic, serene deep-sea bioluminescence — glowing translucent jellyfish drifting lazily through dark abyssal water with tiny rising micro-bubbles.
3. **Problems:** The 14 giant purple `bokeh` circles look like oversized purple soap bubbles competing with the jellyfish and real bubbles! Otherwise the deep-sea indigo/cyan palette is lovely.
4. **Root cause:** `ExpandedC.swift` (`jellyfish`) spawns 14 `.bokeh` circles on top of real `.bubble`s.
5. **Visual direction:** Delete all 14 `.bokeh` circles; reduce `🪼` count from 12 to 6–7 varied-depth jellyfish with soft pulsing cyan/violet radial `.glow` halos underneath each bell and delicate tiny rising sea bubbles.
6. **Refinement instructions:** Delete `.bokeh` from `ExpandedC.swift` & `expandedC.ts` (`jellyfish`); pair each jellyfish with a soft trailing bioluminescent `.glow`.
7. **Sensory refinement:** `splash` + `padSwell` + `cathedral` space is immersive; keep haptics as subtle rhythmic water-pulse swells.
8. **Priority:** Medium (Quick win -> Tier A!)
9. **Platform impact:** Both

### 81. `tropical_bloom` (🌺 Nature) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, **a harsh flat yellow geometric triangle spotlight cone (`drawBeam`)** pointing down from top-right (`t=0.75–2.72s`), while 15 `🌺`/`🌴` emojis and **cyan soap bubbles (`drawBubble`)** float across!
2. **Intended experience:** Lush, sun-drenched island paradise — vibrant hibiscus petals and tropical palm fronds drifting on a warm sunlit breeze.
3. **Problems:** **Wrong visual language:** Why is there a hard-edged stage spotlight triangle AND cyan soap bubbles in a tropical flower effect?! Looks completely incoherent!
4. **Root cause:** `ExpandedC.swift` (`tropicalBloom`) spawns a sharp `.beam` + `.bubble`s + 15 `.glyph`s.
5. **Visual direction:** Delete the cyan `.bubble`s and the sharp spotlight `.beam`! Compose lush drifting **coral-hibiscus `confetti:petal`s + emerald `confetti:leaf` fronds** swirling on a warm sunlit diagonal breeze with a soft golden-sun top-corner `.glow` and 2–3 accent `🌺` blossoms.
6. **Refinement instructions:** Delete `.bubble` and sharp `.beam` from `ExpandedC.swift` & `expandedC.ts` (`tropicalBloom`); replace with coral/magenta `.petal` + lush green `.leaf` cascade + warm golden top-corner `.glow`.
7. **Sensory refinement:** `breeze` + `windChime` + `flutter` fits naturally; keep haptics absent/light.
8. **Priority:** Critical (Spotlight cone + soap bubbles in a floral effect)
9. **Platform impact:** Both

### 82. `spring_sprout` (🌱 Nature) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, overhead `beam`, rain `drop`s, 30 additive `star`s, and 13 `🌱`/`🌷` emojis.
2. **Intended experience:** Fresh, hopeful springtime renewal — gentle spring shower watering tender green sprouts that bloom into tulips.
3. **Problems:** Good 2-act story (rain -> sprouts), but 30 additive light stars + overhead beam wash out on Light mode (`backdrop = 0`), and 13 emojis feel slightly crowded.
4. **Root cause:** `ExpandedC.swift` (`springSprout`) uses `backdrop = 0` with additive light stars and 13 `.glyph`s.
5. **Visual direction:** Keep the rain -> bloom 2-act story; line 5–7 staggered `🌱` -> `🌷` sprouts cleanly along the bottom edge, soften the sunlit beam into a warm spring-morning glow, and move fresh dewdrop glints to `front`.
6. **Refinement instructions:** Anchor sprouts cleanly along bottom third and move dew `.star` glints to `front` in `ExpandedC.swift` & `expandedC.ts` (`springSprout`).
7. **Sensory refinement:** `rain` -> `splash` -> `windChime` is fresh and lovely; remove `notePluck`.
8. **Priority:** Medium
9. **Platform impact:** Both

### 83. `volcano` (🌋 Nature) `[Visually Verified]`
1. **Current visual experience:** Dark volcanic backdrop (`0.62`), `🌋` emoji at bottom-center erupting **symmetric candle `flame` teardrops** + sparks (`t=1.40s`), followed by a big blurry grey `smoke` puff (`t=2.17s`).
2. **Intended experience:** Primal, seismic volcanic eruption — rumbling quake, incandescent molten lava arcs streaking with gravity trails, and billowing dark ash plume.
3. **Problems:** `drawFlame` teardrops look like floating candle drops shooting out of a small emoji; overlaps heavily (`vis=1.00`) with `campfire` and `rocket_launch`.
4. **Root cause:** `ExpandedC.swift` (`volcano`) uses `drawFlame` teardrops + single centered `smoke` plume.
5. **Visual direction:** Upgrade fire via Phase 0's `drawFlame`, and make `volcano`'s signature **ballistic molten magma bombs** (bright orange-red `comet`s with long glowing gravity-curved lava trails arching high and raining down as embers) + dramatic red-charcoal billowing ash cloud + strong screen shake!
6. **Refinement instructions:** In `ExpandedC.swift` & `expandedC.ts` (`volcano`), replace most teardrop `.flame`s with high-arcing gravity-drooping molten `.comet` lava bombs + multi-point billowing dark ash `.smoke` plume.
7. **Sensory refinement:** `boom` + `fire` + `roar` + heavy earthquake rumble haptic is great; preserve.
8. **Priority:** Medium–High
9. **Platform impact:** Both

### 84. `portal` (🌀 Magic) `[Visually Verified]`
1. **Current visual experience:** Dark violet-black backdrop (`0.66`), concentric rotating glowing neon magenta/cyan `hex`agons + outer cyan `ring` (`t=0.57–2.70s`) with swirling sparks.
2. **Intended experience:** Electrifying interdimensional rift opening in center screen with vortex pull and geometric energy.
3. **Problems:** Actually **visually striking (Tier B+)**! Its only issue is **catalog overlap**: `crystal_aura`, `spellbook`, `shield_up`, and `freeze` all stole its exact `hex` + cyan/magenta `ring` vocabulary! Once Phase 1–2 strips `hex` from those other effects, `portal` owns the dimensional vortex identity cleanly.
4. **Root cause:** `ExpandedC.swift` (`portal`) is well-composed; overlap comes from other effects copying its palette/shapes.
5. **Visual direction:** **Preserve core design;** shift palette slightly toward deep electric violet-gold-cyan spiral streaks (`orbital` sparks spiraling inward) so it reads distinctly from `shield_up`'s pure cyan armor grid.
6. **Refinement instructions:** Add inward-spiraling `orbital` spark streaks to `ExpandedC.swift` & `expandedC.ts` (`portal`); keep nested `hex` vortex.
7. **Sensory refinement:** `vortex` + `zap` + `cathedral` space + spinning haptic `swell` fits great; preserve.
8. **Priority:** Low–Medium
9. **Platform impact:** Both

### 85. `phoenix` (🐦‍🔥 Magic) `[Visually Verified]`
1. **Current visual experience:** Warm amber-dark backdrop (`0.62`), `🐦‍🔥` emoji hovers in center over a **wavy horizontal aurora `ribbon`**, erupting into teardrop `flame`s and falling custom fiery feathers (`butterfly:feather`).
2. **Intended experience:** Mythic, awe-inspiring rebirth in fire — sweeping fiery wing-arcs igniting across the screen and leaving luminous golden-crimson phoenix plumes drifting slowly down.
3. **Problems:** (a) The horizontal wavy `ribbon` looks like an aurora band slapped behind a floating emoji (same flaw as `dragon_flight`); (b) `🐦‍🔥` is a newer Unicode 15.1 ZWJ emoji that breaks into two separate glyphs (`🐦` + `🔥`) on older Web OS fonts! (c) teardrop `flame`s look clip-art.
4. **Root cause:** `ExpandedC.swift` (`phoenix`) puts a horizontal `.ribbon` behind `🐦‍🔥` + teardrop `.flame`s.
5. **Visual direction:** Delete the horizontal `.ribbon`! Draw **twin sweeping symmetrical fiery wing-strokes (`drawStroke` spreading wide from center-outward like rising wings)** using upgraded organic `.flame`s, culminating in a dramatic golden flash and 18–24 luminous custom `butterfly:feather` plumes drifting gently down!
6. **Refinement instructions:** Replace `.ribbon` in `ExpandedC.swift` & `expandedC.ts` (`phoenix`) with twin wide sweeping fiery wing `.stroke`s; rely on the gorgeous custom `butterfly:feather` plumes rather than the fragile `🐦‍🔥` ZWJ emoji.
7. **Sensory refinement:** `roar` + `fire` + `crystalChoir` + rising majestic haptic `swell` fits well; preserve.
8. **Priority:** High (Horizontal ribbon misuse + ZWJ emoji compatibility risk on Web)
9. **Platform impact:** Both (ZWJ emoji breakage risk on Web Windows/Linux)

### 86. `time_warp` (⏳ Magic) `[Visually Verified]`
1. **Current visual experience:** Dark backdrop (`0.58`), `⏳` hourglass emoji spinning in center inside **concentric cyan-white neon `ring`s** with orbital curved `stroke` arcs (`t=0.65–2.61s`).
2. **Intended experience:** Surreal chronomancy — clock hands spinning backward, golden hourglass sand reversing upward, and temporal ripples bending space.
3. **Problems:** Overlaps visually (`vis=0.99–1.00`) with `portal`, `black_hole`, and `crystal_aura` because of the same concentric cyan-white neon `ring`s!
4. **Root cause:** `ExpandedC.swift` (`timeWarp`) frames `⏳` inside thick cyan-white neon `.ring`s.
5. **Visual direction:** Give `time_warp` a **distinct warm brass-gold & sepia-indigo temporal palette** (zero cyan sci-fi rings!): draw **two luminous golden clock hands (`drawStroke`)** whipping rapidly counter-clockwise around `⏳`, with golden sand grains (`spark`) first falling down and then **reversing upward**!
6. **Refinement instructions:** Replace cyan `.ring`s in `ExpandedC.swift` & `expandedC.ts` (`timeWarp`) with warm gold clock-tick arcs, counter-clockwise sweeping clock-hand `.stroke`s, and reversing golden sand particles.
7. **Sensory refinement:** `vortex` + rhythmic ticking `lockClick` reversing tempo + crisp tick haptics fits the time theme brilliantly!
8. **Priority:** Medium–High
9. **Platform impact:** Both

### 87. `glitch_rain` (👾 Magic) `[Visually Verified]`
1. **Current visual experience:** Deep matrix-green dark backdrop (`0.70`), crisp vertical falling emerald/cyan digital code streams (`drop` + `pixel:cube`) with a retro `👾` space-invader flashing in center (`t=0.58–2.08s`).
2. **Intended experience:** Cyber-retro Matrix digital rain with crisp glitch flickers.
3. **Problems:** Actually **very distinctive and cohesive (Tier B+)**! Zero bokeh, zero generic neon rings, unmistakable visual identity. Minor polish: add brief horizontal glitch-jitter offset on 2–3 pixel rows to heighten the "glitch" feel.
4. **Root cause:** `ExpandedC.swift` (`glitchRain`) commits cleanly to vertical emerald streams + pixel cubes.
5. **Visual direction:** **Preserve core design;** optionally add 2–3 brief horizontal cyan/magenta scanline glitch flashes.
6. **Refinement instructions:** Add 3 short horizontal scanline `.stroke` glitch flickers in `ExpandedC.swift` & `expandedC.ts` (`glitchRain`).
7. **Sensory refinement:** `glitch` + `arcade` + crisp erratic high-sharpness micro-taps fit perfectly; preserve.
8. **Priority:** Low
9. **Platform impact:** Both

### 88. `fist_bump` (👊 Support) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🤜` and `🤛` collide into `👊` + `ring` + 54 additive `spark`s + comic `burst` + `shake`.
2. **Intended experience:** Weighty, bro-nod impact — twin fists meeting with a crisp shockwave and spark burst.
3. **Problems:** Zero backdrop washes out all 54 additive `ring`/`spark` particles on Light mode; visually collides (`vis=1.00`) with `high_five`, `boom`, and `mic_drop`.
4. **Root cause:** `ExpandedC.swift` (`fistBump`) puts all impact visuals in additive `light` with `backdrop = 0`.
5. **Visual direction:** Keep the snappy 2.4s knuckle-meet timing; render crisp graphic impact speed-lines and warm amber-orange shock-burst in `front` (so it reads punchily on Light mode) without the generic pink/white neon ring.
6. **Refinement instructions:** Move impact sparks/burst rays to `front` with bold warm-amber/crimson contrast in `ExpandedC.swift` & `expandedC.ts` (`fistBump`).
7. **Sensory refinement:** `swoosh` -> `bassDrop` + `clap` + single weighty `thud` haptic is spot-on; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 89. `rocket_launch` (🚀 Support) `[Visually Verified]`
1. **Current visual experience:** Deep space backdrop (`0.60`), `🚀` launches from bottom on a bright exhaust trail with grey launch `smoke`, climbs cleanly, and bursts into colorful sparks + cyan `ring` at top (`t=0.56–2.01s`).
2. **Intended experience:** Exhilarating liftoff — rumbling launchpad ignition, soaring exhaust plume, and triumphant orbital burst.
3. **Problems:** Actually **clear, readable, and fun (Tier B+)**! Minor polish only: the launchpad smoke at bottom (`t=1.30s, 2.01s`) lingers as a single flat grey circle; splitting it into two billowing side exhaust plumes (left & right of the pad) + trimming the thin outer cyan `ring` at `t=2.01s` will make it look truly cinematic.
4. **Root cause:** `ExpandedC.swift` (`rocketLaunch`) places smoke at one center point and adds a thin `.ring` at apex.
5. **Visual direction:** Keep the launch arc; billow launchpad smoke outward left/right along the bottom edge and warm the exhaust glow.
6. **Refinement instructions:** Give launch `.smoke` particles outward horizontal velocities (`dx: ±60`) in `ExpandedC.swift` & `expandedC.ts` (`rocketLaunch`); soften apex `.ring`.
7. **Sensory refinement:** `launch` + `fire` + `boom` + rising liftoff haptic `swell` -> `thud` fits great; preserve.
8. **Priority:** Low
9. **Platform impact:** Both

### 90. `warm_bowl` (🍜 Support) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🍜` ramen bowl emoji, `glow`, **12 `bokeh` bubbles**, rising `smoke`, and floating `heart`s.
2. **Intended experience:** Comforting, nourishing hot meal — aromatic curling steam rising from a warm bowl with cozy amber glow.
3. **Problems:** **0.96 visual / 0.94 audio clone of `cuddle_bear`!** Both are `glow` + 12 `bokeh` + `smoke` + `heart` + `squeeze` + `notePluck`!
4. **Root cause:** `ExpandedC.swift` (`warmBowl`) reuses the exact same cozy-recipe template as `cuddle_bear` and `cozy_steam`.
5. **Visual direction:** Delete `.bokeh` and `.heart`s; replace generic smoke blobs with delicate **warm golden-cream rising aromatic steam curls (`drawStroke`, like `cozy_steam` but wider/fuller)** + soft warm-amber culinary glow around `🍜`.
6. **Refinement instructions:** Delete `.bokeh` and `.heart`s from `ExpandedC.swift` & `expandedC.ts` (`warmBowl`); add 3–4 gentle wavy rising steam `.stroke`s + warm amber glow.
7. **Sensory refinement:** Gentle `breeze` (steam) + warm `padSwell` (remove `squeeze` & `notePluck` so it doesn't sound identical to `cuddle_bear`); keep haptics subtle/absent.
8. **Priority:** Medium (Clone of `cuddle_bear`)
9. **Platform impact:** Both

### 91. `gold_star` (⭐️ Support) `[Visually Verified — Light Mode]`
1. **Current visual experience:** Muted dark backdrop (`0.42`), **a thick glowing yellow neon `ring`** (`t=0.53s`), then a generic 4-point diamond `.star` with `ray`s and small yellow glints (`t=1.23–1.91s`).
2. **Intended experience:** Iconic "you earned a gold star!" reward — a gleaming, crisp **5-point metallic gold star** stamping in with playful shine.
3. **Problems:** (a) **1.00 visual / 0.91 audio clone of `crown_royalty`!** (b) Uses the generic 4-point sparkle `.star` instead of an unmistakable **5-point gold reward star**; (c) thick neon `ring` at `t=0.53s` is the generic ring stamp.
4. **Root cause:** `ExpandedC.swift` (`goldStar`) uses `.ring` + 4-point `.star` + `.ray`.
5. **Visual direction:** Delete the thick neon `.ring`; draw a bold, beveled **5-point metallic gold star** (pop-in with `spring` overshoot + diagonal specular gleam sweep) surrounded by 8–10 crisp tiny sparkle glints (no full-screen sunburst rays, leaving rays to `victory`).
6. **Refinement instructions:** Delete `.ring` and full-screen `.ray` in `ExpandedC.swift` & `expandedC.ts` (`goldStar`); render a crisp 5-point gold star with `spring` pop-in + tight sparkle glints.
7. **Sensory refinement:** `sparklePing` + crisp celebratory `bell` (drop generic `notePluck` clone of `crown_royalty`); single crisp star-stamp `tap` haptic.
8. **Priority:** High (1.00 clone of `crown_royalty` + wrong star shape)
9. **Platform impact:** Both

---

## Part 5: 86 Expanded Express Effects — Pack 3 (92–119)

### 92. `wedding_bells` (🔔 Celebrate) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🔔` bells emoji, `arc`, **12 `bokeh` bubbles**, `glow`, `ring`, `star`s, and falling `confetti:petal`s.
2. **Intended experience:** Joyous, luminous wedding celebration — chiming golden bells sending soft acoustic rings and delicate ivory/blush petals floating down.
3. **Problems:** 12 soap-bubble `bokeh` circles + generic center emoji/petal clone (overlaps with `thank_you`, `flower_bouquet`, `housewarming`); additive light stars/rings wash out on Light mode (`backdrop = 0`).
4. **Root cause:** `ExpandedE.swift` (`weddingBells`) spawns 12 `.bokeh` + `.ring` + `.petal` with `backdrop = 0`.
5. **Visual direction:** Delete `.bokeh`; swing two `🔔` bells gently in opposite phases (`sway`) near the top-center, emitting delicate golden sound-wave `.arc`s and a refined cascade of ivory-pearl & champagne `confetti:petal`s.
6. **Refinement instructions:** Delete `.bokeh` and `.ring` from `ExpandedE.swift` & `expandedE.ts` (`weddingBells`); position swaying bells in upper third with delicate champagne `.arc` chimes and ivory petals.
7. **Sensory refinement:** `bell` + `cathedral` space is gorgeous; replace generic `notePluck` with `harp` chords; gentle bell-strike haptic taps.
8. **Priority:** Medium
9. **Platform impact:** Both

### 93. `ribbon_cut` (🎀 Celebrate) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, horizontal `ribbon` across center, `✂️` scissors sweep across with `stroke`, `flash`, `ring`, and burst of `confetti` (`rect`, `circle`, `streamer`).
2. **Intended experience:** Crisp grand-opening ceremony — taut red silk ribbon stretched across screen -> sharp metallic snip -> two halves flutter away as celebratory confetti erupts!
3. **Problems:** Concept is genuinely clever! Minor flaws: (a) `ribbon` is a wavy aurora curtain instead of a taut straight satin ribbon; (b) `ring` stamp is unnecessary clutter; (c) `vis=0.99` overlap with `drumroll` after the cut because both rely on identical paper confetti bursts.
4. **Root cause:** `ExpandedE.swift` (`ribbonCut`) uses wavy `.ribbon` + `.ring` + standard `confetti()`.
5. **Visual direction:** Draw the grand-opening ribbon as a **crisp crimson calligraphic `stroke` band** stretched taut horizontally, visibly parting into two fluttering halves when `✂️` snips the center (`snip` cue), releasing celebratory gold/crimson streamers (delete `.ring` and wavy `.ribbon`).
6. **Refinement instructions:** Replace wavy `.ribbon` and `.ring` in `ExpandedE.swift` & `expandedE.ts` (`ribbonCut`) with two parting crimson `.stroke` halves + crisp gold streamer burst.
7. **Sensory refinement:** `swoosh` -> `snip` -> `cannon` + `applause` + sharp metallic scissor-snip haptic is brilliant! Preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 94. `pizza_party` (🍕 Celebrate) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, **14 `🍕` pizza slice emojis**, yellow comic `burst`, `ring`, and multicolor `confetti`.
2. **Intended experience:** Fun, cheeky pizza-night celebration — playful tumbling pizza slices with warm party streamers.
3. **Problems:** Structurally near-identical to `lol`, `silly_honk`, `pinata`, and `drumroll` (comic `burst` + `ring` + paper confetti + 14 emojis).
4. **Root cause:** `ExpandedE.swift` (`pizzaParty`) reuses the standard `burst` + `ring` + `confetti` + emoji shower template.
5. **Visual direction:** Remove the generic comic `.burst` and `.ring`; launch 8–10 spinning `🍕` slices radially outward like a **whole pizza pie slicing apart** from center, paired with warm red/gold/basil-green confetti!
6. **Refinement instructions:** Replace random emoji dump, `.burst`, and `.ring` in `ExpandedE.swift` & `expandedE.ts` (`pizzaParty`) with an 8-slice radial pizza-pie expansion (`orbital`/radial burst from center) + Italian-flag/warm-gold confetti.
7. **Sensory refinement:** `pop` + `discoBeat` + `laughChime` is fun; remove `notePluck`.
8. **Priority:** Medium
9. **Platform impact:** Both

### 95. `crown_royalty` (👑 Celebrate) `[Visually Verified — Light Mode]`
1. **Current visual experience:** Dark purple backdrop (`0.62`), `👑` crown emoji framed by **two harsh geometric yellow triangle cones (`drawBeam`)** from top corners + golden `ray`s + `star`s (`t=0.57–2.70s`).
2. **Intended experience:** Regal, majestic coronation — gleaming royal crown descending gracefully into velvet-purple warmth with subtle jeweled diamond glints.
3. **Problems:** **1.00 visual / 0.91 audio clone of `gold_star`!** The two hard-edged yellow triangle spotlight cones look identical to `spotlight` and `tropical_bloom`.
4. **Root cause:** `ExpandedE.swift` (`crownRoyalty`) uses sharp `.beam` cones + `.ray` + `.star` + `notePluck`.
5. **Visual direction:** Delete the two sharp `.beam` triangles! Give `crown_royalty` a rich **royal velvet-amethyst radial vignette**, gently descend `👑` into center with a soft regal halo, and sparkle crisp **faceted emerald/ruby/diamond `shard` jewel glints** directly off the crown points!
6. **Refinement instructions:** Remove `.beam` triangles from `ExpandedE.swift` & `expandedE.ts` (`crownRoyalty`); add royal-purple edge `vignette` and jewel-toned `.shard` glints around the crown.
7. **Sensory refinement:** `fanfare` (brief brass flourish) + `sparklePing` (replace generic `notePluck` clone of `gold_star`); dignified single coronation `thud` haptic.
8. **Priority:** High (1.00 clone of `gold_star` + harsh spotlight triangles)
9. **Platform impact:** Both

### 96. `love_lock` (🔒 Love) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🔓` -> `🔒` padlock emoji swap, `glow`, `flash`, `ring`, 36 additive `spark`s, and `heart`s.
2. **Intended experience:** Committed, tactile "locked forever" moment — golden padlock snapping shut with crisp metallic gleam and warm heart pulse.
3. **Problems:** **1.00 visual-primitive clone of `cupid_arrow`**; 36 additive light sparks/ring wash out on Light mode (`backdrop = 0`).
4. **Root cause:** `ExpandedE.swift` (`loveLock`) uses the generic center-emoji + `.ring` + `.spark` + `.heart` template.
5. **Visual direction:** Emphasize the **mechanical gold lock-snap**: crisp `🔓` → `🔒` transition with a brief golden metallic glint sweep (`front:star` + gold `shard` sparks), warm rose-gold vignette, and 6–8 subtle orbiting mini hearts (delete the generic pink neon `.ring`).
6. **Refinement instructions:** Delete `.ring` and move golden metallic glint `.star`s to `front` in `ExpandedE.swift` & `expandedE.ts` (`loveLock`); add brief subtle metallic flash on the exact `lockClick` frame.
7. **Sensory refinement:** `lockClick` + `sparklePing` + `heartbeat` + crisp metallic click haptic is awesome! Preserve.
8. **Priority:** Medium (Clone of `cupid_arrow`)
9. **Platform impact:** Both

### 97. `cuddle_bear` (🧸 Love) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🧸` teddy bear emoji, `glow`, **12 `bokeh` bubbles**, `smoke` puffs, and `heart`s.
2. **Intended experience:** Soft, cozy teddy-bear hug — warm honey-peach comfort pulse and gentle floating hearts.
3. **Problems:** (a) **0.96 visual / 0.94 audio clone of `warm_bowl`!** (b) Why is a teddy bear emitting **`smoke` puffs**?! (c) 12 soap-bubble `bokeh` circles clutter the tenderness.
4. **Root cause:** `ExpandedE.swift` (`cuddleBear`) copies the exact `glow` + 12 `.bokeh` + `.smoke` + `.heart` + `squeeze` + `notePluck` template.
5. **Visual direction:** Delete `.smoke` (bears don't smoke!) and all 12 `.bokeh` bubbles; give `🧸` a gentle rhythmic `spring` squeeze-bounce surrounded by a warm honey-peach breathing `.glow` and soft pastel floating `.heart`s.
6. **Refinement instructions:** Delete `.smoke` and `.bokeh` from `ExpandedE.swift` & `expandedE.ts` (`cuddleBear`); add gentle `beats` squeeze pulse on `🧸`.
7. **Sensory refinement:** `squeeze` + warm `padSwell` + soft continuous CoreHaptics `.swell` (remove `notePluck`); preserve tender feel.
8. **Priority:** Medium (Clone of `warm_bowl` + nonsensical smoke)
9. **Platform impact:** Both

### 98. `starry_kiss` (😘 Love) `[Code-Audited]`
1. **Current visual experience:** Dark night backdrop (`0.62`), `😘` emoji, `stroke` arc, `flash`, `ring`, 53 additive `star`s, and `heart`s.
2. **Intended experience:** Dreamy starlit kiss blown across a midnight sky — glowing star-dust trail carrying a kiss across the dark sky.
3. **Problems:** Overlaps visually with `flying_kisses` and `magic_wand`; neon `ring` stamp is unnecessary clutter.
4. **Root cause:** `ExpandedE.swift` (`starryKiss`) stamps `.ring` on top of a starry kiss arc.
5. **Visual direction:** Delete the `.ring`; let a single luminous shooting-star `.stroke` carry a sparkling rose-gold heart-kiss across the deep midnight sky, trailing delicate 4-point `.star`s.
6. **Refinement instructions:** Delete `.ring` from `ExpandedE.swift` & `expandedE.ts` (`starryKiss`); refine the sweeping stardust `.stroke` arc.
7. **Sensory refinement:** `kissPop` + `swoosh` + `crystalChoir` is lovely; preserve.
8. **Priority:** Low–Medium
9. **Platform impact:** Both

### 99. `forever_infinity` (♾️ Love) `[Visually Verified]`
1. **Current visual experience:** Deep plum-black backdrop (`0.60`), a luminous rose-gold calligraphic infinity loop (`∞`) smoothly traced by `drawStroke` with sparkling trailing stardust (`t=0.63–2.98s`).
2. **Intended experience:** Timeless, elegant infinite bond — glowing rose-gold ribbon continuously tracing an infinity symbol.
3. **Problems:** **Benchmark Tier A!** Clean, focused, iconic, zero bokeh/ring/emoji clutter.
4. **Root cause:** `ExpandedE.swift` (`foreverInfinity`) commits cleanly to calligraphic `.stroke` geometry.
5. **Visual direction:** **Preserve as Benchmark (Tier A).**
6. **Refinement instructions:** No visual changes needed.
7. **Sensory refinement:** `crystalChoir` + `padSwell` fits beautifully (keep `notePluck` subtle or let `red_thread` use `harp` so they sound distinct).
8. **Priority:** Low (Preserve)
9. **Platform impact:** Both

### 100. `drumroll` (🥁 Fun) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🥁` drum emoji, `ring`, comic `burst`, and multicolor `confetti` (`circle`, `streamer`, `rect`).
2. **Intended experience:** Suspenseful snare drumroll building tension -> dramatic cymbal-crash reveal!
3. **Problems:** Visually near-identical (`vis=0.99`) to `ribbon_cut` and `pizza_party` (center emoji + `burst` + `ring` + paper confetti); lacks visual anticipation during the drumroll buildup!
4. **Root cause:** `ExpandedE.swift` (`drumroll`) uses the generic `burst` + `confetti` reveal without a buildup visual.
5. **Visual direction:** Build real 2-act visual tension: during `t=0–1.4s` (`drumroll` audio), pulse `🥁` with accelerating rhythmic micro-vibrations + tight escalating golden rim-sparks; at `t=1.5s` (`gong`/crash), snap to a crisp gold-white stage spotlight flash + celebratory confetti burst (remove generic yellow comic `.burst`).
6. **Refinement instructions:** Add accelerating `beats` + escalating micro-sparks during `0..1.4s` and replace comic `.burst` with a crisp cymbal-crash flash at `1.5s` in `ExpandedE.swift` & `expandedE.ts` (`drumroll`).
7. **Sensory refinement:** `drumroll` -> `gong` + `applause` + accelerating flutter haptic buildup -> single finale `thud` is awesome! Preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 101. `level_up` (🎮 Fun) `[Code-Audited]`
1. **Current visual experience:** Dark arcade backdrop (`0.56`), `🎮` controller emoji, `glow`, `ring`, rising `pixel:chevron`s, `pixel:cube`s, and `spark`s.
2. **Intended experience:** Nostalgic, punchy RPG/arcade "LEVEL UP!" surge — glowing 8-bit upward chevrons and pixel sparks ascending rapidly.
3. **Problems:** Actually a **clean, theme-accurate retro visual identity (Tier B)**! Only minor overlap with `recharge` (both use `pixel:cube` + `arcade`). Keeping `arcade` exclusively on `level_up` and emphasizing stacked upward neon-gold `pixel:chevron`s makes it unmistakable.
4. **Root cause:** `ExpandedE.swift` (`levelUp`) uses bespoke `pixel:chevron` and `pixel:cube` primitives on a dark backdrop.
5. **Visual direction:** **Preserve core design;** soften/remove the generic circular `.ring` so the crisp 8-bit pixel geometry stays 100% pure.
6. **Refinement instructions:** Replace smooth `.ring` with a brief expanding square pixel-pulse or remove `.ring` in `ExpandedE.swift` & `expandedE.ts` (`levelUp`).
7. **Sensory refinement:** `arcade` + `sparklePing` + crisp ascending 8-bit tap haptics fit great; preserve.
8. **Priority:** Low
9. **Platform impact:** Both

### 102. `facepalm` (🤦 Fun) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🤦` and `💧` emojis, 18 additive `star`s, and falling `drop`s.
2. **Intended experience:** Relatable, dry comedic sigh — classic anime sweatdrop sliding down with a deadpan comedic beat.
3. **Problems:** 18 additive `star`s look celebratory/sparkly (wrong tone for a facepalm!) and wash out on Light mode.
4. **Root cause:** `ExpandedE.swift` (`facepalm`) adds 18 `.star` sparkles to a deadpan comedy effect.
5. **Visual direction:** Keep it deadpan and witty! Remove the 18 celebratory `.star`s; lean into a crisp exaggerated falling cartoon sweatdrop (`💧` + clean blue `drop` streaks) + gentle downward slump motion on `🤦` + brief subtle grey-blue "sigh" vignette.
6. **Refinement instructions:** Delete `.star` sparkles in `ExpandedE.swift` & `expandedE.ts` (`facepalm`); emphasize slow comedic slump + crisp falling sweatdrop.
7. **Sensory refinement:** `swoosh` -> `honk` (trombone-style comedic sigh) + single dull low-sharpness `thud` haptic fits well; preserve.
8. **Priority:** Medium
9. **Platform impact:** Both

### 103. `duck_parade` (🦆 Fun) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🦆` duck emojis waddling across with `ring` water ripples and `bubble`s.
2. **Intended experience:** Adorable, cheerful line of ducks waddling across a pond leaving gentle water ripples behind them.
3. **Problems:** Concept is genuinely charming and distinct! Minor polish: additive `ring` ripples wash out on Light mode (`backdrop = 0`).
4. **Root cause:** `ExpandedE.swift` (`duckParade`) places water ripple `.ring`s in additive `light` with `backdrop = 0`.
5. **Visual direction:** Move the elliptical pond ripple `.ring`s to `front` in soft sky-blue (`opacity: 0.45`) so they read cleanly on Light mode as the ducks waddle across in a neat staggered parade line!
6. **Refinement instructions:** Move squashed pond `.ring`s from `light` to `front` with cool sky-blue tint in `ExpandedE.swift` & `expandedE.ts` (`duckParade`).
7. **Sensory refinement:** `honk` (quack!) + `bubblePop` + `splash` + playful waddle micro-taps is super cute; preserve.
8. **Priority:** Low
9. **Platform impact:** Both

### 104. `brain_freeze` (🥶 Mood) `[Code-Audited]`
1. **Current visual experience:** Icy dark backdrop (`0.56`), `🥶` freezing-face emoji, electric `bolt`s, crystalline `shard`s, and `flake:crystal` snowflakes.
2. **Intended experience:** Hilarious, sudden ice-cream brain-freeze zap — crisp icy lightning zaps firing around a shivering face with flying ice shards!
3. **Problems:** Actually **distinct and clever (Tier B)** — combining icy blue `bolt`s with `shard`s and `flake:crystal` differentiates it nicely from `freeze` and `snow`! Just keep `🥶` shivering tightly (`shake` + fast horizontal jitter).
4. **Root cause:** `ExpandedE.swift` (`brainFreeze`) pairs icy `.bolt` + `.shard` + `flake:crystal` well.
5. **Visual direction:** **Preserve core design;** benefit automatically from Phase 0's upgraded crystal `.flake` variants.
6. **Refinement instructions:** Keep `ExpandedE.swift` & `expandedE.ts` (`brainFreeze`) intact.
7. **Sensory refinement:** `ice` + `zap` + `breeze` + crisp shivering flutter haptics fit great; preserve.
8. **Priority:** Low
9. **Platform impact:** Both

### 105. `spotlight` (🎭 Mood) `[Visually Verified — Light Mode]`
1. **Current visual experience:** Dark stage backdrop (`0.72`), `🎭` theater-mask emoji inside a **thick yellow neon `ring`** (`t=0.62s`), two **razor-sharp geometric triangle cones (`drawBeam`)** crossing from top corners, and **12 giant soap bubbles (`bokeh`)**!
2. **Intended experience:** Classic Broadway/theater moment — two crisp volumetric stage spotlights sweeping across a darkened stage and locking onto center with tiny warm floating dust motes.
3. **Problems:** **1.00 visual / 0.89 audio clone of `sunset_glow`!** The 12 soap-bubble `bokeh` circles + thick neon `ring` around `🎭` make it look cheap and cluttered; hard-edged triangle beams look flat.
4. **Root cause:** `ExpandedE.swift` (`spotlight`) adds 12 `.bokeh` + `.ring` + hard-edged `.beam`s.
5. **Visual direction:** Delete all 12 `.bokeh` bubbles and the thick neon `.ring`! Rely on Phase 0's softened volumetric `drawBeam` cones sweeping smoothly from top-left and top-right to lock onto center, illuminating tiny delicate warm-gold dust motes (`spark`s, `size: 1.5–2.5pt`) drifting inside the cone!
6. **Refinement instructions:** Delete `.bokeh` and `.ring` from `ExpandedE.swift` & `expandedE.ts` (`spotlight`); spawn tiny dust motes constrained inside the beam intersection.
7. **Sensory refinement:** `cameraSnap` / stage-switch click + warm `applause` + `padSwell` (remove `notePluck` clone of `sunset_glow`).
8. **Priority:** High (1.00 clone of `sunset_glow` + soap bubbles + ring clutter)
9. **Platform impact:** Both

### 106. `bubble_tea` (🧋 Mood) `[Visually Verified]`
1. **Current visual experience:** Zero backdrop, `🧋` cup in center with warm milk-tea glow, **custom glossy dark-brown tapioca pearls (`orb:boba`)** bouncing along the bottom with translucent `bubble`s (`t=0.72–2.90s`).
2. **Intended experience:** Playful, indulgent boba-tea treat — bouncy glossy brown tapioca pearls and frothy tea bubbles.
3. **Problems:** Actually **very charming and distinct (Tier B+)**! The custom `orb:boba` primitive reads immediately as chewy tapioca pearls! Only minor note: white specular bubbles lose slight contrast on Light mode; tinting bubble rims warm caramel-brown will make them pop on Light mode too.
4. **Root cause:** `ExpandedE.swift` (`bubbleTea`) uses bespoke `orb:boba` + `bounce` physics.
5. **Visual direction:** **Preserve core design;** tint bubble rims warm caramel-amber for Light-mode legibility.
6. **Refinement instructions:** Warm-tint `.bubble` color to caramel-milk (`rgb(0.76, 0.56, 0.36)`) in `ExpandedE.swift` & `expandedE.ts` (`bubbleTea`).
7. **Sensory refinement:** `bubblePop` + `pop` + playful chewy bounce taps fit great; preserve.
8. **Priority:** Low
9. **Platform impact:** Both

### 107. `campfire` (🏕️ Nature) `[Visually Verified — CRITICAL WRONG VISUAL]`
1. **Current visual experience:** Dark night backdrop (`0.68`), **A CAMPING TENT EMOJI (`🏕️`) WITH CANDLE TEARDROP FLAMES AND SPARKS SHOOTING STRAIGHT OUT OF THE ROOF OF THE TENT (`t=0.66–2.40s`) — IT LITERALLY LOOKS LIKE THE TENT IS ON FIRE!!**
2. **Intended experience:** Warm, nostalgic nighttime campfire — glowing crossed firewood logs crackling gently with layered organic hearth flames, rising embers, and cozy amber night glow.
3. **Problems:** **Wrong visual language (Critical):** (a) Using `🏕️` (a tent!) as the fire source makes it look like an arson/camping disaster instead of a cozy campfire; (b) `drawFlame` renders isolated candle teardrops; (c) `vis=1.00` overlap with `volcano` and `rocket_launch`.
4. **Root cause:** `ExpandedE.swift` (`campfire`) sets `glyphs = ["🏕️"]` and spawns `drawFlame` teardrops directly on top of the tent!
5. **Visual direction:** **Remove the `🏕️` tent emoji completely!** Draw a simple, iconic **crossed firewood log hearth** (2–3 dark-umber rounded bars with warm glowing ember-red underside) at lower-center, topped with Phase 0's upgraded multi-layered organic `.flame` tongues (warm amber core + flickering crimson-orange tips) and lazy spiraling campfire embers rising into a starry dark night!
6. **Refinement instructions:** Remove `🏕️` from `ExpandedE.swift` & `expandedE.ts` (`campfire`); draw simple crossed hearth logs (or `🪵` logs below the fire, never a tent!) + layered organic `.flame` tongues + lazy rising amber embers + subtle warm woodsmoke wisps.
7. **Sensory refinement:** `fire` + `crackle` + `outdoor` space is super cozy; replace generic `notePluck` with gentle warm acoustic `harp` or let pure crackling fire breathe; soft gentle crackle micro-taps or absent haptics.
8. **Priority:** **CRITICAL (P0 — Tent is on fire!)**
9. **Platform impact:** Both

### 108. `solar_eclipse` (🌘 Nature) `[Visually Verified]`
1. **Current visual experience:** Deep dark totality backdrop (`0.80`), dramatic black occulting disc (`orb:eclipse`) with glowing golden corona, radiating `ray`s, twinkling stars, and a **thick glowing curved `arc`** hovering above it (`t=1.62–2.51s`).
2. **Intended experience:** Awe-inspiring total solar eclipse — sudden twilight totality, blazing golden solar corona, and the iconic "diamond ring" flare on the rim.
3. **Problems:** Already **near-masterpiece (Tier B+)**! The ONLY minor blemish is the thick uniform curved `.arc` above the moon at `t=1.62s`, which looks slightly like a glowing UI progress gauge/bracket rather than natural corona plasma.
4. **Root cause:** `ExpandedE.swift` (`solarEclipse`) adds a thick upper `.arc` around `orb:eclipse`.
5. **Visual direction:** Replace the thick bracket-like `.arc` with a **crisp, asymmetrical "diamond ring" lens-flare burst** (one dazzling white-gold 4-point `.star` + tiny radial `.flash` right on the upper-right rim of totality)!
6. **Refinement instructions:** Replace the thick `.arc` in `ExpandedE.swift` & `expandedE.ts` (`solarEclipse`) with a sharp diamond-ring rim `.star` + `.flash` at `x = cx + r*0.72, y = cy - r*0.72`.
7. **Sensory refinement:** `padSwell` + `crystalChoir` + `cathedral` space + deep eerie totality haptic `swell` is breathtaking; preserve.
8. **Priority:** Low–Medium (1-minute polish -> Tier A!)
9. **Platform impact:** Both

### 109. `sakura_night` (🌸 Nature) `[Visually Verified]`
1. **Current visual experience:** Deep indigo night sky (`backdrop=0.66`), soft glowing pink-cream harvest moon (`orb:moon`) in upper-right, falling pink `confetti:petal`s — **cluttered by 14 giant hollow-rimmed soap bubbles (`bokeh`)**!
2. **Intended experience:** Romantic moonlit Japanese *yozakura* (night cherry blossoms) — pale luminous sakura petals drifting quietly across a dark indigo sky beneath a glowing moon.
3. **Problems:** The moonlit palette is **genuinely lovely**, but the 14 soap-bubble `bokeh` circles ruin the serenity and make it collide (`vis=0.91`) with `cherry_blossom` and `rose_petals`.
4. **Root cause:** `ExpandedE.swift` (`sakuraNight`) spawns 14 `.bokeh` particles.
5. **Visual direction:** Delete all 14 `.bokeh` bubbles! Let luminous silver-blush notched sakura petals drift lazily across the moonlit indigo sky with tiny subtle starlight glints.
6. **Refinement instructions:** Delete `.bokeh` from `ExpandedE.swift` & `expandedE.ts` (`sakuraNight`); use the notched sakura petal variant with pale moonlit-blush tones.
7. **Sensory refinement:** `breeze` + `windChime` + `cathedral` space is dreamy; keep haptics absent.
8. **Priority:** Medium (Quick win -> Tier A!)
9. **Platform impact:** Both

### 110. `coral_reef` (🐠 Nature) `[Code-Audited]`
1. **Current visual experience:** Deep aquatic backdrop (`0.52`), overhead caustic `beam`s, **10 `bokeh` bubbles**, 14 `🐠`/`🐟` fish emojis, and rising `bubble`s.
2. **Intended experience:** Vibrant, serene tropical reef — sunlit underwater light shafts, darting colorful fish, and rising streams of air bubbles.
3. **Problems:** 10 hollow-rimmed `bokeh` bubbles are redundant and clunky next to 52 real `drawBubble` primitives; 14 fish emojis feel slightly crowded; hard-edged `beam` cones look geometric.
4. **Root cause:** `ExpandedE.swift` (`coralReef`) stacks 10 `.bokeh` on top of real `.bubble`s and 14 `.glyph` fish.
5. **Visual direction:** Delete all 10 `.bokeh` circles; benefit from Phase 0's softened underwater light shafts (`drawBeam`); swim 7–8 `🐠🐟` fish smoothly across in a coordinated school (`wave` motion) with crisp rising real `.bubble` streams.
6. **Refinement instructions:** Delete `.bokeh` and organize fish into a graceful horizontal schooling `wave` in `ExpandedE.swift` & `expandedE.ts` (`coralReef`).
7. **Sensory refinement:** `splash` + `fizz` + `cathedral` space is immersive; drop generic `notePluck`.
8. **Priority:** Medium
9. **Platform impact:** Both

### 111. `alpine_gust` (🏔️ Nature) `[Visually Verified]`
1. **Current visual experience:** Dark wintry backdrop (`0.56`), **3 thick wavy grey-blue horizontal `ribbon` stripes** (`t=0.66–2.40s`) with 3 white `stroke`s and falling snowflakes.
2. **Intended experience:** Exhilarating, crisp mountain blizzard gust — slashing diagonal spindrift snow streaks and sharp icy wind currents whipping across a high alpine peak.
3. **Problems:** **0.96 visual clone of `wind_gust`!** Thick wavy `drawRibbon` bands look like underwater currents or grey striped wallpaper, NOT a sharp alpine blizzard gust!
4. **Root cause:** `ExpandedE.swift` (`alpineGust`) misuses horizontal `.ribbon` bands identically to `wind_gust`.
5. **Visual direction:** Delete all `.ribbon` bands! Blast **high-velocity diagonal spindrift snow streaks** (`drop`-style elongated icy streaks + spinning crystalline `flake`s driven at a sharp 30° angle) with 4–5 razor-thin pale-cyan calligraphic gust curls (`drawStroke`) and a brisk icy edge `vignette`.
6. **Refinement instructions:** Delete `.ribbon` from `ExpandedE.swift` & `expandedE.ts` (`alpineGust`); switch snow particles to fast diagonal wind-driven trajectories (`dx: 240, dy: 90`) + slender icy wind `.stroke`s.
7. **Sensory refinement:** `breeze` (high-pitched) + `ice` + brisk wind-gust haptic `swell`; distinct from `wind_gust`'s leafy rustle.
8. **Priority:** Critical (Wavy ribbon stripes + clone of `wind_gust`)
9. **Platform impact:** Both

### 112. `dragon_flight` (🐉 Magic) `[Visually Verified]`
1. **Current visual experience:** Deep emerald-dark backdrop (`0.64`), `🐉` dragon emoji glides horizontally across a **wavy green horizontal aurora `ribbon`**, dropping isolated yellow candle-teardrop `flame`s (`t=0.55–2.62s`).
2. **Intended experience:** Mythic, kinetic dragon soaring across the night sky in an S-curve, breathing a dramatic sweeping plume of jade-and-gold dragonfire!
3. **Problems:** Looks like a **green palette-swap of `phoenix`** (emoji riding a horizontal aurora `ribbon` + dropping teardrop `flame`s)!
4. **Root cause:** `ExpandedE.swift` (`dragonFlight`) uses a static horizontal `.ribbon` + teardrop `.flame`s.
5. **Visual direction:** Delete the horizontal `.ribbon`! Fly `🐉` along a bold sweeping **diagonal S-curve `bezier` path** leaving a blazing **jade-gold calligraphic energy trail (`drawStroke` with `segment: 0.4`)** and a concentrated billowing burst of upgraded organic `.flame`s + emerald sparks at mid-flight!
6. **Refinement instructions:** Delete `.ribbon` from `ExpandedE.swift` & `expandedE.ts` (`dragonFlight`); replace with a sweeping calligraphic S-curve `.stroke` wake + clustered organic `.flame` breath burst.
7. **Sensory refinement:** `roar` + `fire` + `swoosh` + powerful flying-by haptic `swell` fits great; preserve.
8. **Priority:** High (Horizontal ribbon misuse + clone of `phoenix`)
9. **Platform impact:** Both

### 113. `prism_beam` (💎 Magic) `[Visually Verified]`
1. **Current visual experience:** Deep dark backdrop (`0.60`), crisp white light beam enters from the left, hits a faceted diamond (`💎` + crystal `hex` prism), and **refracts cleanly into 7 vivid spectral rainbow beams** fanning to the right with sparkling prismatic shards (`t=0.63–2.52s`)!
2. **Intended experience:** Iconic Pink Floyd / optical-physics prism refraction — pure white light splitting into a dazzling rainbow spectrum.
3. **Problems:** **Benchmark Tier A!** Unmistakable, instantly iconic silhouette, clever use of primitives, zero bokeh/ring clutter!
4. **Root cause:** `ExpandedE.swift` (`prismBeam`) executes a crystal-clear optical concept with disciplined restraint.
5. **Visual direction:** **Preserve as Benchmark (Tier A).**
6. **Refinement instructions:** No structural changes needed.
7. **Sensory refinement:** `sparklePing` + `crystalChoir` + `cathedral` space is sublime; preserve.
8. **Priority:** Low (Preserve)
9. **Platform impact:** Both

### 114. `spellbook` (📖 Magic) `[Visually Verified]`
1. **Current visual experience:** Dark purple backdrop (`0.64`), `📖` open book emoji floating inside **concentric purple/gold elliptical `ring`s** releasing **floating `hex`agons** and a single yellow `stroke` (`t=0.64–2.56s`).
2. **Intended experience:** Whimsical, enchanting arcane grimoire — an open spellbook releasing luminous golden-violet calligraphic runes and swirling pages of stardust.
3. **Problems:** **1.00 visual clone of `crystal_aura` and `shield_up`!** Floating sci-fi `hex`agons around a fantasy spellbook look completely wrong-genre (sci-fi HUD instead of fantasy magic!).
4. **Root cause:** `ExpandedE.swift` (`spellbook`) spawns `.hex` tiles + concentric neon `.ring`s.
5. **Visual direction:** Delete **all** `.hex`agons and the neon `.ring`s! Rise **4–5 glowing golden-violet calligraphic rune/sigil curves (`drawStroke`)** gracefully up out of the open pages of `📖`, accompanied by warm antique-gold 4-point `.star`s and swirling warm amber-violet dust!
6. **Refinement instructions:** Delete `.hex` and `.ring` from `ExpandedE.swift` & `expandedE.ts` (`spellbook`); replace with 5 ascending glowing calligraphic rune `.stroke` flourishes + warm gold-violet stardust.
7. **Sensory refinement:** `flutter` (pages turning) + `harp` + `sparklePing` (distinct from `crystal_aura`'s `vortex`/`crystalChoir`); delicate rising flutter haptic.
8. **Priority:** High (1.00 clone of `crystal_aura` + sci-fi hex misuse)
9. **Platform impact:** Both

### 115. `black_hole` (🕳️ Magic) `[Visually Verified]`
1. **Current visual experience:** Deep cosmic backdrop (`0.82`), crisp black event horizon (`orb:blackHole`) with swirling violet/cyan debris (`t=0.57s`), **marred at `t=1.32s` by two thick concentric bright cyan-blue neon `ring`s** that look like a sci-fi target/UI spinner!
2. **Intended experience:** Awe-inspiring relativistic singularity — pitch-black event horizon bending warm incandescent amber-white accretion light inward while pulling surrounding starlight into the void.
3. **Problems:** `t=0.57s` looks awesome, but `t=1.32s`'s thick neon cyan/blue `ring`s make it collide (`vis=0.99`) with `portal` and `crystal_aura` and break the astrophysical mood!
4. **Root cause:** `ExpandedE.swift` (`blackHole`) adds thick cyan/blue `.ring`s around `orb:blackHole`.
5. **Visual direction:** Delete the thick cyan neon `.ring`s! Replace with a **tilted, warm incandescent amber-gold/white elliptical accretion swirl** (slender glowing orbital `.stroke` arcs + inward-spiraling `orbital` starlight streaks being pulled into the black event horizon)!
6. **Refinement instructions:** Delete the thick cyan `.ring`s in `ExpandedE.swift` & `expandedE.ts` (`blackHole`); shift photon-ring and spiraling debris palette to relativistic incandescent gold-white/deep-amber (`rgb(1.0, 0.72, 0.32)`).
7. **Sensory refinement:** `vortex` + `bassDrop` + `cathedral` space + deep gravitational pull haptic `swell` is fantastic; preserve.
8. **Priority:** Medium–High (Quick fix -> Tier A!)
9. **Platform impact:** Both

### 116. `shield_up` (🛡️ Support) `[Visually Verified]`
1. **Current visual experience:** Cool dark-slate backdrop (`0.48`), `🛡️` shield emoji protected by a crisp cyan dome `arc` and **glowing cyan `hex`agon force-field honeycomb tiles** (`t=0.57–2.26s`).
2. **Intended experience:** Protective, empowering sci-fi energy barrier snapping into place with hexagonal force-field integrity.
3. **Problems:** Actually **100% theme-accurate for `drawHex` (Tier B+)**! Its only issue was that `freeze`, `crystal_aura`, `spellbook`, and `ring_sparkle` stole its hexagons. Once those drop `hex`, `shield_up` owns the hexagonal force-field identity cleanly!
4. **Root cause:** `ExpandedE.swift` (`shieldUp`) aligns `hex` + dome `arc` + `🛡️` cleanly.
5. **Visual direction:** **Preserve core design!** Slightly tighten the initial inner white `ring` so the hexagonal dome reads even cleaner.
6. **Refinement instructions:** Keep `ExpandedE.swift` & `expandedE.ts` (`shieldUp`) intact.
7. **Sensory refinement:** `lockClick` + `zap` + firm protective shield-lock haptic `thud` fits great; preserve.
8. **Priority:** Low (Preserve once other effects drop `hex`)
9. **Platform impact:** Both

### 117. `housewarming` (🏡 Support) `[Code-Audited]`
1. **Current visual experience:** Zero backdrop, `🏡` house emoji, `glow`, **10 `bokeh` bubbles**, rising chimney `smoke`, and falling `confetti:petal`s.
2. **Intended experience:** Warm, welcoming new-home blessing — cozy sunlit cottage with gentle chimney smoke curling up and warm golden-hour welcome.
3. **Problems:** 10 soap-bubble `bokeh` circles + generic falling petals make it overlap with `thank_you`, `wedding_bells`, and `flower_bouquet`.
4. **Root cause:** `ExpandedE.swift` (`housewarming`) spawns 10 `.bokeh` + generic `.petal`s.
5. **Visual direction:** Delete `.bokeh`; keep a gentle slender trail of cozy chimney `smoke` rising specifically from the upper-right roof of `🏡`, warm golden window-light `.glow` pulsing softly, and a few welcoming autumn/spring leaves or warm golden sparks.
6. **Refinement instructions:** Delete `.bokeh` from `ExpandedE.swift` & `expandedE.ts` (`housewarming`); align gentle chimney `.smoke` origin to upper-right of `🏡` + warm golden home-hearth `.glow`.
7. **Sensory refinement:** `bell` (doorbell/chime!) + `windChime` (remove generic `notePluck`); warm gentle welcome tap.
8. **Priority:** Medium
9. **Platform impact:** Both

### 118. `first_place` (🥇 Support) `[Code-Audited]`
1. **Current visual experience:** Dark backdrop (`0.46`), `🥇` gold medal emoji, `ray`, **12 `bokeh` bubbles**, `flash`, `ring`, `shard`, and `star`s.
2. **Intended experience:** Electrifying championship podium moment — camera-flash strobes popping around a gleaming gold medal!
3. **Problems:** Overlaps heavily (`vis=0.94`) with `gold_star`, `crown_royalty`, and `victory` because of `ray` + `ring` + `star` + 12 `bokeh` bubbles!
4. **Root cause:** `ExpandedE.swift` (`firstPlace`) uses the generic gold-showcase template (`ray` + `ring` + 12 `.bokeh`) despite already having the awesome `cameraSnap` audio cue!
5. **Visual direction:** Lean 100% into the **podium paparazzi camera-flash** identity! Delete all 12 `.bokeh` bubbles and the generic `.ring`; synchronize 5–6 crisp white-gold corner **camera-flash strobe bursts (`flash` + tight 4-point lens-flare `.star`s)** around the edges of the screen timed directly to `cameraSnap`, illuminating the rising `🥇` medal!
6. **Refinement instructions:** Delete `.bokeh`, `.ring`, and generic `.ray` from `ExpandedE.swift` & `expandedE.ts` (`firstPlace`); sync 5–6 edge camera-flash `.flash`es + crisp white lens-flares to `cameraSnap` cues.
7. **Sensory refinement:** `cameraSnap` + `applause` + crisp shutter-click haptics is a standout signature! Remove `notePluck`.
8. **Priority:** Medium–High (Easy differentiation from `gold_star`/`crown_royalty`/`victory`)
9. **Platform impact:** Both

### 119. `new_journey` (🧭 Support) `[Code-Audited]`
1. **Current visual experience:** Dark backdrop (`0.48`), `🧭` compass emoji, `arc`, `ribbon`, `stroke`, `ring`, and `star`s.
2. **Intended experience:** Inspiring, hopeful sense of adventure — compass needle locking onto North Star, unfolding a bright horizon path forward.
3. **Problems:** Mixes too many unrelated primitives (`arc` + wavy `ribbon` + `stroke` + `ring` -> `vis=1.00` primitive similarity with `solar_eclipse`!).
4. **Root cause:** `ExpandedE.swift` (`newJourney`) stacks `.ribbon` + `.arc` + `.ring` + `.stroke`.
5. **Visual direction:** Clean, inspiring celestial navigation: delete the wavy `.ribbon` and generic `.ring`; lock `🧭` onto a bright **North Star (`star` at top-center)** with a crisp golden compass-needle alignment glint (`lockClick`) and a sweeping dotted/calligraphic trail (`.stroke`) leading upward toward the star!
6. **Refinement instructions:** Delete `.ribbon` and `.ring` from `ExpandedE.swift` & `expandedE.ts` (`newJourney`); focus on `🧭` -> crisp golden `.stroke` path curving up toward a bright Polaris `.star` at top-center.
7. **Sensory refinement:** `swoosh` -> `lockClick` (compass lock!) -> `breeze` + uplifting `harp` chord (replace generic `notePluck`); crisp lock-on tap haptic.
8. **Priority:** Medium
9. **Platform impact:** Both
