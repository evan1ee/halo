# Pinned Matrix SDK

The machine-readable lines below are read by `.github/workflows/licenses.yml`; keep the `key: value` format.

package: evan1ee/matrix-rust-components-swift
package_version: 26.12.17-halo.2
base_package: element-hq/matrix-rust-components-swift
base_package_version: 26.12.17
package_checksum: e127c613a6401482a58456f690177277d2205a3ed4e1d8c989e96617889cc3fa
sdk_patch: ios/SDKPatches/0001-ffi-include-custom-filter-and-queued-raw-send.patch
sdk_patch_sha256: 54337c340a3257a4086332cb27530af775c51a49139e5d66c6034c703eb25c7f
sdk_crypto_patch: ios/SDKPatches/0002-crypto-keep-verification-requests-of-unknown-own-devices.patch
sdk_crypto_patch_sha256: 1511a7c234cb34d6f9e18c1798c1199a955755428145a11401056b3b046a2e46
sdk_request_patch: ios/SDKPatches/0003-ffi-tell-the-app-about-requests-that-waited.patch
sdk_request_patch_sha256: 013f4ef14e94a8ea98ed17d00fe80777459775f0182ae62da1f254a0207dd19d
sdk_targets: aarch64-apple-ios aarch64-apple-ios-sim
sdk_repository: https://github.com/matrix-org/matrix-rust-sdk
sdk_commit: 997dd25af8db25ae7464a55f9bef20052bfb8185
sdk_features: sentry
sdk_profile: small-release-stripped

## How the mapping is known (V-SDK-1)
Each release commit of `matrix-rust-components-swift` names the SDK commit it was built from; for `26.12.17` it is
`Bump to version 26.12.17 (matrix-rust-sdk/main 997dd25af8db25ae7464a55f9bef20052bfb8185)`. The release script
(`Tools/Release/Sources/Release.swift`) builds with `cargo xtask swift build-framework --release`, which uses
`FFI_FEATURES = "sentry"` and the `small-release-stripped` profile at that commit (`xtask/src/swift.rs`).

## Halo's build (D152, ADR-0027, ADR-0050)
Since 2026-12-02 the app uses Halo's own build of the same SDK commit, features and profile, plus the patches above
(`sdk_patch` for the bindings, `sdk_crypto_patch` for one fix in `matrix-sdk-crypto`, `sdk_request_patch` for telling the app about it;
all re-applied at each bump). It is built with
`cargo xtask swift build-framework --release --target aarch64-apple-ios --target aarch64-apple-ios-sim` from a clean checkout
of `sdk_commit` with the patches applied, and published as tag `package_version` of the private repository
`evan1ee/matrix-rust-components-swift` (Q-SDK-HOST). The XCFramework is committed there (GitHub serves private release
assets only through its API, which SwiftPM can't use); SwiftPM clones it over SSH with the developer's own GitHub access.
`package_checksum` is the SwiftPM checksum of the XCFramework in tag `package_version`, zipped with fixed file times so that
anyone can repeat it from a clone of that repository:
```bash
TZ=UTC git archive --format=zip --mtime=2000-01-01T00:00:00Z -o f.zip '<package_version>^{tree}' MatrixSDKFFI.xcframework && swift package compute-checksum f.zip
```
`^{tree}` keeps the commit ID out of the zip. The `checksum` in the `Package.swift` of tag `26.12.17-halo.1` is the older form,
computed before this was added; SwiftPM doesn't use that value, because the target is a local path.
`base_package_version` is the Element release the build corresponds to (used by the advisory check).

## Why this version
`26.12.17` is the first Element release with the fixes for the six advisories of 2026-12-17: GHSA-45gv-27rj-p9hg,
GHSA-847h-2gmw-xp5h, GHSA-5wm5-prvm-whmh, GHSA-88h7-52fr-r3r8, GHSA-f7mj-mq4w-h54w and GHSA-pmx6-3xfv-mh87. Its SDK commit is
the `matrix-sdk` 0.21.0 release plus one lock-file commit, and contains the 0.20.1 release (`055c87000`), whose changelogs name all six.

What it does to existing stores, the first time each one is opened:
- The event cache gets one new index (schema 20 → 21). Its messages stay; the other stores keep their schema.
- Each database file is rewritten once for incremental auto-vacuum, by whichever process opens it first and alone. The SDK
  leaves a file alone when another process has it open and tries again at a later launch.
  - The notification extension never does this (`systemIsMemoryConstrained`).
  - The share extension can. That setting also turns off the event cache, which sending through a timeline needs. Measured in
    the simulator with a 1 GB store: 3.2 s and 5 MB more memory, so the size of the store doesn't matter for memory.
  - A file with too little free space for the copy (its size, 5% and 50 MB) is left as it is and still opens.

## Upgrade checklist
1. **Branch:** create `chore/sdk-<version>`.
2. **Apply Halo's patches (`matrix-rust-sdk`, outside this repo):**
   - Check out the new `sdk_commit` named by Element's release commit on branch `halo/<short-sha>-patch`.
   - Run `git am <halo>/ios/SDKPatches/*.patch`. Resolve conflicts of `0001` **only inside `bindings/matrix-sdk-ffi/`** (drop it if upstream ships equivalent `TimelineFilter::IncludeCustom` and `Timeline::send_raw_queued`).
   - Drop `0002` and `0003` once upstream closed [issue 5007](https://github.com/matrix-org/matrix-rust-sdk/issues/5007); `infra/test/run.sh redecryption requestWithFirstNewsOfDevice` tells whether it is still needed. Otherwise read what upstream changed in `verification/machine.rs` and `update_verification_state` since, and re-check ADR-0050.
   - Verify with `cargo test -p matrix-sdk-ffi`, `cargo clippy`, and `cargo fmt --check`.
   - **Run the tests of `0002` and `0003` at every upgrade (ADR-0050):** `cargo test -p matrix-sdk-crypto --features qrcode`,
     `cargo test -p matrix-sdk-ffi`, and after the build `infra/test/run.sh redecryption`, whose `requestWithFirstNewsOfDevice`
     fails without either patch.
   - Re-export with `git format-patch -3` into `ios/SDKPatches/` and record each `shasum -a 256` in the matching `sdk_*patch_sha256` line.
3. **Build the XCFramework (~20 min, ~40 GB free):**
   ```bash
   unset SDKROOT
   cargo xtask swift build-framework --release --target aarch64-apple-ios --target aarch64-apple-ios-sim
   ```
   (`unset SDKROOT` prevents Xcode's iOS SDK environment from breaking host Rust build scripts.)
4. **Sync & publish `evan1ee/matrix-rust-components-swift` (branch `halo`):**
   - Merge Element's matching release commit.
   - Sync generated Swift bindings: `rsync -a --delete <sdk>/bindings/apple/generated/swift/ Sources/MatrixRustSDK/`.
   - Replace `MatrixSDKFFI.xcframework`, commit it, and compute its checksum as shown above.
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
