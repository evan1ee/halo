# Pinned Matrix SDK

The machine-readable lines below are read by `.github/workflows/licenses.yml`; keep the `key: value` format.

package: evan1ee/matrix-rust-components-swift
package_version: 26.11.17-halo.3
base_package: element-hq/matrix-rust-components-swift
base_package_version: 26.11.17
package_checksum: b297f6f1bf325544c91584732a2df1e7542f91fb6f86a73711faf24ef306e03f
sdk_patch: ios/SDKPatches/0001-ffi-include-custom-filter-and-queued-raw-send.patch
sdk_patch_sha256: d00e6cf0e4d4af092c5c25c4be18598e2541d11ac1bb8c8db70e2cfaa34801f9
sdk_crypto_patch: ios/SDKPatches/0002-crypto-keep-verification-requests-of-unknown-own-devices.patch
sdk_crypto_patch_sha256: fb3c13dd551c3796f897d61db7838c02468bab1e23c4c53c27a6ddcd869d7117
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

## Halo's build (D152, ADR-0027, ADR-0050)
Since 2026-12-02 the app uses Halo's own build of the same SDK commit, features and profile, plus the patches above
(`sdk_patch` for the bindings, `sdk_crypto_patch` for one fix in `matrix-sdk-crypto`; both re-applied at each bump). It is built with
`cargo xtask swift build-framework --release --target aarch64-apple-ios --target aarch64-apple-ios-sim` from a clean checkout
of `sdk_commit` with the patches applied, and published as tag `package_version` of the private repository
`evan1ee/matrix-rust-components-swift` (Q-SDK-HOST). The XCFramework is committed there (GitHub serves private release
assets only through its API, which SwiftPM can't use); SwiftPM clones it over SSH with the developer's own GitHub access.
`package_checksum` is the SwiftPM checksum of the zipped XCFramework for `package_version`.
`base_package_version` is the Element release the build corresponds to (used by the advisory check).

## Upgrade checklist
1. **Branch:** create `chore/sdk-<version>`.
2. **Apply Halo's patches (`matrix-rust-sdk`, outside this repo):**
   - Check out the new `sdk_commit` named by Element's release commit on branch `halo/<short-sha>-patch`.
   - Run `git am <halo>/ios/SDKPatches/*.patch`. Resolve conflicts of `0001` **only inside `bindings/matrix-sdk-ffi/`** (drop it if upstream ships equivalent `TimelineFilter::IncludeCustom` and `Timeline::send_raw_queued`).
   - Drop `0002` once upstream closed [issue 5007](https://github.com/matrix-org/matrix-rust-sdk/issues/5007); `infra/test/run.sh redecryption requestWithFirstNewsOfDevice` tells whether it is still needed. Otherwise read what upstream changed in `verification/machine.rs` since, and re-check ADR-0050.
   - Verify with `cargo test -p matrix-sdk-ffi`, `cargo test -p matrix-sdk-crypto --lib verification`, `cargo clippy`, and `cargo fmt --check`.
   - Re-export with `git format-patch -2` into `ios/SDKPatches/` and record each `shasum -a 256` in `sdk_patch_sha256` and `sdk_crypto_patch_sha256`.
3. **Build the XCFramework (~20 min, ~40 GB free):**
   ```bash
   unset SDKROOT
   cargo xtask swift build-framework --release --target aarch64-apple-ios --target aarch64-apple-ios-sim
   ```
   (`unset SDKROOT` prevents Xcode's iOS SDK environment from breaking host Rust build scripts.)
4. **Sync & publish `evan1ee/matrix-rust-components-swift` (branch `halo`):**
   - Merge Element's matching release commit.
   - Sync generated Swift bindings: `rsync -a --delete <sdk>/bindings/apple/generated/swift/ Sources/MatrixRustSDK/`.
   - Replace `MatrixSDKFFI.xcframework`, zip it, and compute `swift package compute-checksum <zip>`.
   - Update `version` and `checksum` in `Package.swift`.
   - Diff `Sources/MatrixRustSDK/` against Element's release tag: **only Halo's patch API may differ**.
   - Commit, tag `<element-version>-halo.<n>`, and push branch and tag.
5. **Pin & resolve in Halo:**
   - Update the tag in `ios/Packages/HaloApple/Package.swift` and all metadata lines at the top of `ios/SDKVERSION.md`.
   - Run `swift package --package-path ios/Packages/HaloApple resolve` and `xcodebuild -project ios/Halo.xcodeproj -resolvePackageDependencies`.
6. **Licences, changelogs & security advisories:**
   - Regenerate and review the transitive Rust licence CSV:
     ```bash
     scripts/rust-license-inventory.py --sdk <checkout at sdk_commit> --write docs/security/inventory/rust-deps-matrix-sdk-ffi.csv
     ```
   - Run `scripts/advisory-check.sh` against the new `base_package_version` and inspect upstream changelogs for `matrix-sdk-ffi`, `matrix-sdk-ui`, and `matrix-sdk-crypto` (breaking changes and security fixes).
7. **Adapt & verify:**
   - Fix any compile changes **only inside `HaloMatrixAdapter`**.
   - Run `scripts/prepush.sh`, `scripts/contract-test.sh`, `infra/test/run.sh interop`, `infra/test/run.sh faults`, `infra/test/run.sh scenarios`, and re-verify NSE memory footprint on a physical device.
8. **Rollback note:** SDK stores are forward-only; never roll back an app build to an older `matrix-rust-sdk` version over an existing user store (ship a fix-forward build instead).
