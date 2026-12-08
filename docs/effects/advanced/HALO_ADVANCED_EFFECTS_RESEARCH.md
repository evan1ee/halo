# Halo Advanced Effects — Research

Scope: techniques for the six areas in the [Roadmap](HALO_ADVANCED_EFFECTS_INNOVATION_ROADMAP.md), filtered by one hard constraint — a frame must stay a pure function of `(script, t)` (seeded, O(1) per particle, scrubbable, identical in Swift and TypeScript). **Outcome: zero new dependencies; no external code copied.** All adopted techniques are re-derived closed forms written for Halo.

## External sources inspected

| Source | What was inspected | License | Architectural assumption | Halo verdict |
|---|---|---|---|---|
| tsParticles `@tsparticles/path-curl-noise` 4.3.2 (`esm/CurlNoiseGenerator.js`) | Full generator source: samples 2D simplex noise at the particle's *current position*, finite-difference curl (ε = 0.001), writes it into the particle's velocity every frame | MIT (© Matteo Bruni; LICENSE read) | Stateful Euler advection — position at *t* depends on every previous frame | **Rejected as code.** Cannot evaluate at arbitrary *t*, breaks scrubbing and iOS/Web lockstep. Adapted the *idea* only: a divergence-free swirl evaluated along a closed-form path (smoke roll = curl of ψ = r², Research §3). |
| Bridson, Hourihan, Nordenstam, "Curl-Noise for Procedural Fluid Flow", ACM TOG 26(3) 2007 | Method: velocity = curl of a potential ⇒ incompressible by construction | Paper | Velocity field + integration | Adopted the divergence-free principle; replaced integration by an analytic displacement so no state is needed. |
| Andersen, Pesavento & Wang, "Unsteady aerodynamics of fluttering and tumbling plates", J. Fluid Mech. 541 (2005) | Regimes of freely falling plates: *flutter* (side-to-side glide, near-stall at turning points) vs *tumble* (end-over-end rotation with drift) | Paper | ODE simulation of lift/drag | Adopted the qualitative signature as a closed form (Research §4); mixed regimes per effect. |
| Black-body / incandescence colour (Planck locus, as used by common "temperature → RGB" approximations) | Ordering white → yellow → orange → red as temperature falls; radiative loss ∝ T⁴ | Physics | — | Adopted as a 5-stop piecewise-linear ramp + `(1-p)^1.6` cooling curve (Research §1). |
| Volumetric light scattering (single-scattering "airlight" in homogeneous media; GPU-Gems-style light shafts) | Scattered radiance ∝ density × in-cone illumination × attenuation | Literature | Ray-marching / post-process blur | Ray-marching rejected (cost, no Canvas 2D/SwiftUI path). Adopted the *visibility rule*: a mote is visible ∝ the light reaching it — analytic Gaussian cone (Research §5). |

## 1. Fire & smoke
- **Problem:** separate hard-edged teardrops with white cores; sparks never cool.
- **Adopted:** three nested Bézier tongues sharing one root (envelope / mid / base-anchored core), each feathered to α = 0 at its tip; flicker = 3 incommensurate harmonics (11.3, 17.9, 29.1 rad/s) — no noise texture, no state; late-life *necking* sheds a flamelet. Embers: `heat = (1-p)^1.6` → black-body ramp, radius × `0.5+0.5·heat`.
- **Smoke:** five seeded lobes (golden-angle placement), √t expansion (entrainment slows growth), upward shear of upper lobes, solid-body roll; theme-aware tone. Opacity normalised so five lobes ≈ the old three-disc peak.
- **Heat distortion: rejected.** Canvas 2D has no per-pixel displacement short of `getImageData` round-trips (~ms per frame); SwiftUI would need a `layerEffect` Metal shader with no Web twin. A local shimmer was not worth breaking parity.

## 2. Snow & weather
- **Adopted:** (a) aerial perspective — far layer at 62 % opacity; (b) a near-lens layer of large, edge-less defocus blurs (no rim, so they never read as bubbles — the first prototype *with* a rim did, and was rejected); (c) a shared gust front `u(t,x) = S·sin²(ω t − k x)` integrated analytically, `X(t) = S·[t/2 − (sin 2(ωt+φ) − sin 2φ)/(4ω)]`, one-sided (wind never pushes back) with parallax by layer; (d) 3D tumble of crystal plates (foreshortening by `|cos 2π f t|`).
- **Not changed:** rain (already strong), fog/mist (no candidate effect shows a deficiency), freeze/brain_freeze/alpine_gust (reviewed, not modified).

## 3. Fluid & organic motion
- Divergence-free swirl (smoke roll) as above. A general curl-noise displacement for fireflies/butterflies was considered and **not adopted**: butterflies already use Bézier/figure-eight paths and fireflies dual-harmonic wander; renders showed no deficiency worth the risk to protected effects.

## 4. Falling plates (leaves, petals)
- Closed form on top of ballistic drift: `x += A(sin θ − sin φ)`, `y += L/(2ω)·(sin 2θ − sin 2φ)`, θ = ωt + φ ⇒ `vy = v₀ + L cos 2θ` — fastest through the bottom of the swing, near-stall (or a slight climb) at each end; bank angle `0.85 cos θ`; foreshortening `|sin θ|`.
- **Leaf vs petal:** leaf = heavier (A ×1.35, ω ×0.65, deep stalls), petal = light (A ×0.8, ω ×1.0, shallow hovering). Regimes mixed: autumn leaves 50 % flutter / 50 % tumble, blossoms 67 % flutter.

## 5. Volumetric light
- Illumination of a point: `exp(−1.6·(Δθ/spread)²) · (1 − 0.55·d/reach) · sin(πτ)^0.5`, Δθ measured from the beam's *current* angle (beams sweep). Dust α × `0.08 + 0.92·lit`, size × `0.75 + 0.45·lit`. The beam drawing itself is unchanged (already good).

## 6. Materials
- One optional descriptor per particle (`material`), seven values; no material engine. Foil: diffuse `0.5+0.5|cos φ|` + specular `|cos φ|^18` toward white; paper: `0.62+0.38|cos φ|`. Applied by colour (gold/silver → foil) to flat sheet shapes only.

## 7. Sensory choreography
- Audit of every flash ≥ 0.2 and shake ≥ 5 pt against the cue timeline across 119 effects (see [Sensory Report](HALO_ADVANCED_EFFECTS_SENSORY_REPORT.md)). No new timing system: the existing shared script timeline is already the single source of truth.
