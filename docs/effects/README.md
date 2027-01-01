# Effects

The effects engine no longer lives in Halo. It is the Swift package `HaloFX` from
[evan1ee/halo-emoji](https://github.com/evan1ee/halo-emoji), pinned in `ios/Packages/HaloApple/Package.swift`.
Halo Web plays the same engine, vendored in `web/vendor/halo-emoji` at the same version
([ADR-0034 amendment](ADR-0034-effects-convergence.md#amendment-2027-01-01--halo-web-plays-the-halo-emoji-engine)).
Engine, recipes and their tests change there; Halo bumps the pin in its own change.

What stays in Halo: the wire format and catalog (`HaloDomain/Interactive/EffectModule.swift`, `EffectCatalog.swift`),
and the picker, names and playback queue (`FeatureTimeline`). Express offers `EffectCatalog.offered`, the Halo FX v1.0
catalogue; every effect in `EffectCatalog.all` still plays when it arrives.

The documents in this folder — including the archived pre-extraction
[HALO_EFFECTS_FINAL_RELEASE_ACCEPTANCE.md](HALO_EFFECTS_FINAL_RELEASE_ACCEPTANCE.md) — are dated audits and reports
from before the move. Paths in them under `HaloDesignSystem/Components/Effects` now correspond to
`packages/ios/Sources/HaloFX` in halo-emoji.
