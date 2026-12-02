# Pinned Matrix SDK

The machine-readable lines below are read by `.github/workflows/licenses.yml`; keep the `key: value` format.

package: evan1ee/matrix-rust-components-swift
package_version: 26.11.17-halo.2
base_package: element-hq/matrix-rust-components-swift
base_package_version: 26.11.17
package_checksum: a67c715431119424762397bf7e113465d4869c7d200c5bcea41c9c88bd2b96b3
sdk_patch: ios/SDKPatches/0001-ffi-include-custom-filter-and-queued-raw-send.patch
sdk_patch_sha256: d00e6cf0e4d4af092c5c25c4be18598e2541d11ac1bb8c8db70e2cfaa34801f9
sdk_targets: aarch64-apple-ios aarch64-apple-ios-sim
sdk_repository: https://github.com/matrix-org/matrix-rust-sdk
sdk_commit: b93751e93da6949a6a8ef8ff0b2c1c8faacaf677
sdk_features: sentry
sdk_profile: small-release-stripped

## How the mapping is known (V-SDK-1)
Each release commit of `matrix-rust-components-swift` names the SDK commit it was built from; for `26.11.17` it is
`Bump to version 26.11.17 (matrix-rust-sdk/main b93751e93da6949a6a8ef8ff0b2c1c8faacaf677)`. The release script
(`Tools/Release/Sources/Release.swift`) builds with `cargo xtask swift build-framework --release`, which uses
`FFI_FEATURES = "sentry"` and the `small-release-stripped` profile at that commit (`xtask/src/swift.rs`).

## Halo's build (D152, ADR-0027)
Since 2026-12-02 the app uses Halo's own build of the same SDK commit, features and profile, plus the bindings patch above
(`sdk_patch`, re-applied at each bump). It is built with
`cargo xtask swift build-framework --release --target aarch64-apple-ios --target aarch64-apple-ios-sim` from a clean checkout
of `sdk_commit` with the patch applied, and published as tag `package_version` of the private repository
`evan1ee/matrix-rust-components-swift` (Q-SDK-HOST). The XCFramework is committed there (GitHub serves private release
assets only through its API, which SwiftPM can't use); SwiftPM clones it over SSH with the developer's own GitHub access.
`package_checksum` is the SwiftPM checksum of the zipped XCFramework, also attached to release `26.11.17-halo.1`.
`base_package_version` is the Element release the build corresponds to (used by the advisory check).

## Bump checklist
Follow docs/development/BUILD_AND_RELEASE.md §3: update all lines above from the new release commit, then run
`scripts/rust-license-inventory.py --sdk <checkout at sdk_commit> --write docs/security/inventory/rust-deps-matrix-sdk-ffi.csv`
and review the diff.
