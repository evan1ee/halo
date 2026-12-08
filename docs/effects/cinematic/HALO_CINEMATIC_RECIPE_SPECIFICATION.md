# Halo Effects: Cinematic Recipe Specification

Tags: **[V]** verified from code, **[R]** recommendation.

This document extends the existing recipe format (`EffectRecipe.swift`, `Resources/EffectRecipes.json` [V]); it does not replace it. A cinematic recipe is an ordinary recipe plus optional blocks.
- **Old recipes:** they never set the new keys, so they decode and play bit-identically. The `fields` key already follows this rule [V].
- **Platform independence:** the schema is the same on every platform. Only renderers and native extensions differ.

## 1. Principles

1. **Describe, don't compute.** JSON carries parameters, timing and composition, never an algorithm.
   - Fire, smoke, fluid and growth algorithms live in modules (Swift now, TypeScript later) or native extensions.
   - A recipe that needs more than parameters is a native extension (§7).
2. **One timeline.** Every time in a cinematic recipe can be a number (seconds, as today [V]) or a reference to a labelled act or beat.
3. **Deterministic by construction.** Fixed block order. Each block draws its random numbers in a documented order. Passes draw none (§8).
4. **Quality is declared, not inferred.** The recipe names its identity layers and its Tier-1 substitutes; the renderer degrades only along that path.

## 2. Top-level shape

| Key | Status | Meaning |
|---|---|---|
| `id`, `space`, `text`, `glyphs`, `backdrop`, `vignettes`, `flashes`, `shakes`, `layers`, `cues`, `motifs`, `haptics` | Exist [V] | Unchanged |
| `fields` | Exists in this branch [V] | Field & Flow blocks (`FlowFieldModule.Block`) |
| `schema` | New [R] | Integer, required for any recipe that uses a key below this row. The interpreter rejects unknown versions (Scalability Plan §4.2 item 3) |
| `timeline` | New [R] | Acts and beats (§3) |
| `shapes` | New [R] | Shape & Growth blocks (§4) |
| `environment` | New [R] | Environment blocks: accumulation, frost, sky ramp |
| `passes` | New [R] | Light & Surface passes (§5) |
| `quality` | New [R] | Identity, minimums, substitutes (§6) |
| `native` | New [R] | Native extension references (§7) |

## 3. Timeline and choreography

```json
"timeline": {
  "acts":  [{"id": "open", "start": 0.0, "end": 0.6},
            {"id": "hold", "start": 0.6, "end": 3.6},
            {"id": "close", "start": 3.6, "end": 4.4}],
  "beats": [{"id": "flare", "t": 0.55}, {"id": "snap", "t": 4.4}],
  "remap": [[0, 0], [2.0, 2.0], [2.6, 2.15], [4.4, 3.9]]
}
```

- **Time references.** Anywhere a recipe takes a time, it also accepts `{"at": "flare", "offset": 0.05}` or `{"act": "hold", "u": 0.5}` (fraction of the act).
  - This replaces literal-delay choreography (Multi-Engine §3.2).
  - Cues, haptics, flashes and pass curves can then follow an act when it moves.
- **Curves.** A curve is `[[time, value, "ease"?], …]` with times as above.
  - Eases: `linear`, `easeIn`, `easeOut`, `easeInOut`, `outBack`, `hold`.
  - Used for pass strengths, ring radii and density envelopes.
- **Remap (time remap).** Piecewise-linear `[showTime, scriptTime]` pairs, applied by the player before calling the renderer.
  - Slow motion, time freeze and reversal become data: script time can run backwards.
  - Possible because frames are `f(script, t)` [V].
  - Audio and haptics follow show time, not script time, so sync is authored, never accidental.

## 4. Shapes (Shape & Growth)

```json
"shapes": [
  {"shape": "ring", "at": [0.5, 0.45], "radius": {"curve": [[{"act":"open","u":0}, 0], [{"act":"open","u":1}, 120, "outBack"], [{"act":"close","u":1}, 0, "easeIn"]]},
   "thickness": 6, "colors": [[0.6, 0.4, 1]], "layer": "light", "edge": "plasma"},
  {"shape": "branch", "from": [0.2, 0.1], "to": [0.6, 0.7], "generations": 3, "spread": 0.5, "kinks": 9, "jitter": 38,
   "draw": "bolt", "delay": {"at": "flare"}, "life": 0.5},
  {"shape": "fragments", "source": "glyph", "cells": 48, "release": {"act": "hold", "u": 0.3},
   "then": {"field": {"wind": [60, -20], "curl": {"scale": 80, "strength": 40}}}}
]
```

- `ring` and `disc`: SDF shapes. Drawn as a shader at Tier ≥ 1 when a pass is available; otherwise as stroke stacks.
- `branch`: the generalised `boltPath` [V: `Library/Express/Magic.swift`]. Also used for vines, cracks, crystals and chain lightning.
- `fragments`: Voronoi cells of a source silhouette (`glyph`, `message`, or a point list), emitted as particles. With `then.field` they get baked tracks through Field & Flow, so disintegration and reconstruction are one block plus a timeline remap.
- `morph`: two point lists resampled to equal count, interpolated closed-form.

## 5. Passes (Light & Surface)

```json
"passes": [
  {"pass": "distort", "kind": "swirl", "at": [0.5, 0.45], "radius": {"ref": "shapes.0.radius", "scale": 1.6},
   "strength": {"curve": [[0, 0], [{"at": "flare"}, 1, "easeOut"], [{"act": "close", "u": 1}, 0]]},
   "target": "effect", "identity": true, "substitute": "rings"},
  {"pass": "glow", "intensity": 0.6, "target": "effect"}
]
```

- **Kinds:**
  - `distort`: swirl, lens, ripple, shockwave, shimmer, duplicate;
  - `threshold`: dissolve, metaball, melt, freeze;
  - `color`: grade, desaturate, tint, chromatic;
  - `glow`: bloom-lite;
  - `volume`: fog, nebula, plasma, caustics.
- **Parameters** are numbers or curves. A `ref` reuses another block's curve (the warp follows the ring).
- **`target`:**
  - `effect`: the effect layer (every tier);
  - `timeline`: through the host hook. Tier 2 and up; otherwise the pass falls back to `effect`.
- **Pass count per tier** is capped by the [rendering strategy §3](HALO_IOS_CINEMATIC_RENDERING_STRATEGY.md). The validator rejects a recipe that needs more passes at its declared minimum tier.

## 6. Quality

```json
"quality": {
  "minTier": 1,
  "identity": ["shapes.0", "passes.0", "layers.1"],
  "minimum": {"layers.1": 0.6, "fields.0": 0.5},
  "tier3": {"native": ["fluid.ink"]},
  "substitutes": {"passes.0": "rings", "native.fluid.ink": "fields.1"}
}
```

- `identity`: blocks that are never removed. Under degradation they keep at least `minimum` of their count (fraction of normal).
- `substitutes`: what a pass or native block becomes below its tier.
- The validator renders the recipe at each tier it supports and runs the census gate (Rendering Strategy §3.2).

## 7. Native extension boundary

Use a native extension when a behaviour:
- needs an algorithm that cannot be expressed with module parameters (grid fluids, space colonisation with many attractors); or
- needs Metal compute.

```json
"native": [{"id": "fluid.ink", "schema": 1, "params": {"grid": [64, 112], "viscosity": 0.002, "inject": [{"at": [0.5, 0.3], "color": [0.1, 0.2, 0.9]}]},
            "minTier": 3, "webFallback": "fields.1"}]
```

**Rules [R]:**
1. A native extension implements the same `EffectCapabilityModule` protocol (cost, then compose). It writes **baked data into the script**: tracks, or a density texture sequence capped by the track memory budget. It never renders on its own.
2. It declares `webFallback`: a block in the same recipe that the Web player uses instead. The recipe stays playable everywhere.
3. `params` is documented per extension in Swift doc comments, and validated by the extension's `cost`.

## 8. Determinism contract

| Step | Random draws |
|---|---|
| 1. `layers` in file order | 20 per particle (unchanged [V]) |
| 2. `fields` in file order | 1 seed per block, then the layer's 20 per particle [V: `FlowFieldModule.compose`] |
| 3. `shapes` in file order | 1 seed per block, then documented per shape (for example `branch`: kinks × 2 per generation) |
| 4. `environment` | 1 seed per block |
| 5. `native` | 1 seed per block; internal sim uses only that seed |
| 6. cues, motifs, haptics | As today [V] |
| `passes` | **None.** Noise seeds derive from `hash(seed, pass index)` without consuming the stream, so adding or removing a pass never changes particles |

**Adding a block** at the end of its list never shifts earlier draws. Goldens for existing effects are unaffected by any of these keys.

## 9. Complete example: `portal` as a cinematic recipe (illustrative)

```json
{
  "id": "portal_cinematic_example", "schema": 2, "space": "cathedral", "text": "portal",
  "backdrop": {"opacity": 0.66, "color": [0.04, 0.02, 0.14]},
  "timeline": {"acts": [{"id": "open", "start": 0, "end": 0.6}, {"id": "hold", "start": 0.6, "end": 3.6},
                        {"id": "close", "start": 3.6, "end": 4.4}], "beats": [{"id": "flare", "t": 0.55}]},
  "layers": [{"kind": "glow", "layer": "back", "count": 1, "fixed": true, "colors": [[0.5, 0.3, 1]], "at": [0.5, 0.45],
              "delay": 0.05, "life": 4.3, "size": 195}],
  "fields": [{"layer": {"kind": "spark", "layer": "light", "count": 120, "colors": [[0.7, 0.5, 1], [0.4, 0.8, 1]],
                        "x": [0.2, 0.8], "y": [0.2, 0.7], "delay": [0.1, 3.0], "life": [0.8, 1.4], "size": [1.4, 2.6]},
              "vortices": [{"at": [0.5, 0.45], "strength": 160, "radius": 90, "inflow": 0.35}], "curl": {"scale": 70, "strength": 30}}],
  "shapes": [{"shape": "ring", "at": [0.5, 0.45], "thickness": 6, "colors": [[0.7, 0.5, 1]], "layer": "light", "edge": "plasma",
              "radius": {"curve": [[{"act": "open", "u": 0}, 0], [{"act": "open", "u": 1}, 120, "outBack"],
                                   [{"act": "close", "u": 0}, 120], [{"act": "close", "u": 1}, 0, "easeIn"]]}}],
  "passes": [{"pass": "distort", "kind": "swirl", "at": [0.5, 0.45], "radius": {"ref": "shapes.0.radius", "scale": 1.6},
              "strength": {"curve": [[0, 0], [{"at": "flare"}, 1, "easeOut"], [{"act": "close", "u": 1}, 0]]},
              "target": "timeline", "identity": true, "substitute": "rings"}],
  "quality": {"minTier": 1, "identity": ["shapes.0", "passes.0"], "minimum": {"fields.0": 0.5}},
  "flashes": [{"t": 0.55, "color": [0.7, 0.5, 1], "strength": 0.36, "life": 0.24}],
  "cues": [{"t": 0.05, "kind": "vortex", "intensity": 0.5, "x": 0.5}], "haptics": [{"t": 0.55, "kind": "thud", "intensity": 0.6}]
}
```

**What runs where:**
- `layers` and `fields`: runnable today in this branch [V].
- `timeline`, `shapes`, `passes`, `quality`: specified here and built in the [Roadmap](HALO_CINEMATIC_VFX_ROADMAP.md) order.
