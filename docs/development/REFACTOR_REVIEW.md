# Refactoring review

Working document for the `refactor/deep-review` branch, from commit `7059d5af`. Delete it once the items are done or declined.

**Method:** size and churn ranking, then close reading of the hotspots. Findings come from reading code; none was reproduced
in a running app. Levels are those of [FEATURE_WORKFLOW.md](FEATURE_WORKFLOW.md).

**Baseline:** HaloCore 431 tests, boundaries, SwiftLint, web `tsc -b`, ESLint (2 warnings) and 62 web tests all pass.
HaloApple and UI tests were not run.

**Not reviewed in depth:** effect renderers (iOS and web), Settings, Stickers, Onboarding, the extensions, and scripts.

## Overall

The iOS layering is sound: boundaries are enforced, there are no TODOs, and suppressions are justified. The debt is
concentrated in four places: the app's root view, the Timeline view model, copied adapter plumbing, and the web client, which
is well behind iOS in structure and in some guarantees.

## A. Defects found on the way (fix before refactoring)

All of them (A1 to A8) are fixed.

## B. Refactoring opportunities, ranked

### B2. One authenticated HTTP client in the adapter (small effort, medium risk)
`ClientServerGET` refreshes an expired token on a 401. Password, devices and keywords each build their own request, URL check,
transport and status mapping. The devices list and keywords go straight to `unauthorized` on a 401, with no refresh and retry.

- Extend `ClientServerGET` to a `ClientServerRequest` with method and body, and one status-to-`HaloError` mapping.
- Extract the two-step password authentication shared by change password and sign out devices. Its first 401 is a challenge,
  so it must bypass the refresh path.

### B6. Slim `TimelineViewModel` (large effort, medium risk)
The room lifecycle has its own model, and views use the child models directly. What is left:

- Extract `TimelineNavigationModel` (landing, jumping, focus, unread marker, detached count). It interacts with receipts, so do it alone.
- Pass a `TimelineDependencies` value to `init` in place of the optional closures set afterwards: a missed one silently hides a feature.

## C. Looked at and best left alone

- **Merging the Coin and Badge services.** They look parallel but have different write models: Coin settles a chain through one
  coordinator, Badge anchors in room state. They share the plumbing (`SDKTimelineMirror`), not the domain.
- **`MatrixSessionPort`.** Long, but the generation checks tie its parts together. Only the delegates and keychain types at the end
  are worth moving out.
- **The repeated `HaloError` rethrow** (28 places). A wrapper saves little and complicates typed throws.

## Suggested order

1. B2, then the rest of B6.
