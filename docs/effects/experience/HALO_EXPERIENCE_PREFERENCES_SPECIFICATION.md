# Halo Effects: Experience Preferences Specification

Tags: [V] verified from code, [P] planned. Code: `Experience/ExperiencePreferences.swift`.

## 1. Settings [V]

`EffectSensoryPreferences` is the reader's global choice. Each modality is independent: turning one off never turns another off.

| Field | Default | Settings UI (Appearance and Effects) | Persisted key (`UserDefaultsPreferencesStore`) |
|---|---|---|---|
| `sound` | true | Effect sounds (toggle) | `halo.effects.sound` |
| `volume` | 1 | Sound volume, slider 0.1 to 1, shown when sound is on | `halo.effects.volume` |
| `haptics` | true | Effect haptics (toggle) | `halo.effects.haptics` |
| `hapticIntensity` | 1 | Haptic strength, slider 0.2 to 1, shown when haptics is on | `halo.effects.hapticIntensity` |
| `visual` | `.full` | Effect detail: Subtle, Balanced, Full | `halo.effects.visualLevel` |
| `reduceMotion` | false | Reduce effect motion | `halo.effects.reduceMotion` |
| `efficientQuality` | false | Save battery | `halo.effects.efficientQuality` |

The UI is `AppearanceAndEffectsSettingsView` in `FeatureSettings/SettingsSubpages.swift`. The model is `PreferencesSnapshot` (HaloCore `PreferencesPort`, `PreferencesStore`). The engine only reads preferences; the app persists them.

## 2. System state [V]

`ExperienceSystemState`, gathered by the host so resolution is a pure function: `reduceMotion`, `otherAudioPlaying`, `hapticsSupported`, `lowPower`, `thermal` (0 to 3), `gpuFamily`.

## 3. Resolution [V]

`ExperiencePreferenceResolver.resolve(preferences, system:, restrictions:, defaults:)`. Priority, highest first: **system > user global > per-experience > recipe defaults**. A lower level can lower or turn off; it can never turn back on what a higher level turned off. (`ExperienceRestrictions` is the per-experience level: a sender's or host's limits. The call site in this branch passes none.)

| Level | Sound | Haptics | Picture |
|---|---|---|---|
| 1. System | Off if other audio plays | Off if no haptic hardware or thermal 2+; ceiling × 0.7 in Low Power | Thermal 3: nothing plays at all. Low Power: density × 0.55. Reduce Motion (system or Halo): still poster |
| 2. Reader | Off if `sound` false; gain = `volume` | Off if `haptics` false; ceiling × `hapticIntensity` | Density × 0.45 / 0.75 / 1 for Subtle / Balanced / Full. `efficientQuality` picks the efficient tier without thinning |
| 3. Experience | Can turn off, scale gain | Can turn off, scale ceiling | Can scale density |
| 4. Recipe | Gain × `audio.gain` | Ceiling × `haptic.gain` | none |

Results (`ResolvedModalities`): `visual` is nil (nothing), `.reduced`, or `.full(tier:density:)` (density at least 0.1; tier from `EffectQuality`); `audio` carries a gain; `haptics` a scale. A modality that resolves nil, or with gain or scale at or below 0.001, **is never prepared**: no audio render, no haptic engine.

Identity never changes with the settings: timing, sound and the message stay; only the share of small particles and each modality's strength do.

## 4. Reduce Motion [V]

The picture becomes a still of the experience's identity moment (the recipe's `quality.poster`, else the moment a message has formed, else the moment with most particles alive), drawn without flashes or shakes, dissolving in over up to 0.45 s and out over up to 0.7 s. Sound and haptics continue as resolved.

## 5. Live changes [V]

`update(preferences:system:)` re-resolves with the recipe's defaults while playing or paused.

| Change | Effect |
|---|---|
| Sound off or volume to zero | Audio engine stops at once |
| Volume changed | Applied live to the mixer |
| Haptics off, or strength lowered by more than 0.25 | Haptic engine stops at once |
| Smaller strength changes | Not applied until the next show (the pattern is prebuilt) |
| Sound or haptics turned on | From the next show; starting halfway would land off the beat |
| Reduce Motion toggled | Picture switches mode; sound and touch unchanged |
| Visual level, efficient quality | Next show (the script is already built) |

## 6. Tests [V]

`ExperienceEngineTests`: `independentModalities`, `priority`, `systemFirst`, `reducedMotion`, `sessionLifecycle`.

## 7. Not built [P]

- Per-effect or per-sender restrictions from the app: the type exists, no host fills it.
- A strength-per-modality override per effect in Settings.
