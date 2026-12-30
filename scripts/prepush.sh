#!/usr/bin/env bash
# Local checks before pushing. Runs what this machine has and says
# plainly what it skipped — a skipped step is not a passed step.
set -uo pipefail
cd "$(dirname "$0")/.."
failed=0; skipped=()
step() { echo "== $1"; shift; "$@" || failed=1; }

step "docs" scripts/validate-docs.sh
step "docs validator unit tests" python3 -I scripts/test_validate_docs.py
step "doc size budget unit tests" python3 -I scripts/test_doc_budgets.py
step "boundaries" scripts/check-boundaries.sh
step "boundaries unit tests" python3 scripts/test_check_boundaries.py
step "design tokens" scripts/check-design-tokens.sh
step "localisation" python3 scripts/check_localisation.py
step "localisation unit tests" python3 scripts/test_check_localisation.py
step "scale gate budget unit tests" python3 scripts/test_scale_budgets.py
step "TLS bypass check (SECURITY §5)" scripts/check-tls.sh
step "TLS check unit tests" python3 scripts/test_check_tls.py
step "log scan unit tests (SECURITY §6)" python3 scripts/test_log_scan.py
step "advisory check unit tests (SECURITY §9)" python3 scripts/test_advisory_check.py
step "public-server test script unit tests" python3 scripts/test_public_test.py
step "UI fixture script unit tests" python3 scripts/test_ui_fixtures.py
step "dev account fixture unit tests" python3 scripts/test_dev_fixtures.py
step "perf thermal report unit tests" python3 scripts/test_perf_thermal.py
step "App Review account script unit tests (D146)" python3 scripts/test_review.py
step "sensitive-logging lint rule tests" python3 scripts/test_swiftlint_rules.py

if command -v swift >/dev/null; then
  step "swift test HaloCore" swift test --package-path ios/Packages/HaloCore -Xswiftc -warnings-as-errors
elif command -v docker >/dev/null && docker info >/dev/null 2>&1; then
  step "swift test HaloCore (docker swift:6.2-noble)" docker run --rm -v "$PWD/ios/Packages:/w" -w /w swift:6.2-noble \
    swift test --package-path HaloCore --scratch-path /tmp/build-HaloCore -Xswiftc -warnings-as-errors
else
  skipped+=("swift tests (no swift toolchain or docker)")
fi

# Apple-only package (not Linux-buildable). Built and tested for the iOS Simulator because the
# prebuilt MatrixRustSDK has no macOS slice; adapter contract tests are skipped unless HALO_DEV_*
# is exported as TEST_RUNNER_HALO_DEV_* (see infra/dev/README.md).
if [[ "$(uname)" == Darwin ]] && command -v xcodebuild >/dev/null; then
  sim="${HALO_SIM:-iPhone 17}"
  step "xcodebuild test HaloApple-Package (iOS Simulator)" bash -c \
    'cd ios/Packages/HaloApple && xcodebuild -scheme HaloApple-Package -destination "platform=iOS Simulator,name=$1" test -quiet' _ "$sim"
  # The Mac's keyboard counts as a hardware keyboard, so the simulator hides the software one and the keyboard UI tests skip.
  udid="$(xcrun simctl list devices available | grep -F "    $sim (" | tail -1 | grep -oE '[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}')"
  xcrun simctl bootstatus "$udid" -b >/dev/null 2>&1 &&
    xcrun simctl spawn "$udid" defaults write com.apple.keyboard.preferences AutomaticMinimizationEnabled -bool NO ||
    skipped+=("software keyboard on $sim (the keyboard UI tests may skip)")
  # HALO_UI_TESTS="testA testB" runs only those UI tests (the ones the change touches, founder 2026-11-30);
  # unset runs the whole target.
  ui_only=(-only-testing:HaloUITests)
  if [[ -n "${HALO_UI_TESTS:-}" ]]; then
    ui_only=()
    for t in $HALO_UI_TESTS; do
      # Each class has its own file, so the file that declares the test names its class.
      file="$(grep -lE "func $t\(\)" ios/UITests/*.swift | head -1)"
      if [[ -z "$file" ]]; then echo "prepush: no UI test is called $t" >&2; exit 2; fi
      ui_only+=("-only-testing:HaloUITests/$(basename "$file" .swift)/$t")
    done
    skipped+=("HaloUITests other than: $HALO_UI_TESTS")
  fi
  if [[ -f ios/Halo.xcodeproj/project.pbxproj ]]; then
    step "xcodebuild build Halo-Debug (iOS Simulator)" xcodebuild -project ios/Halo.xcodeproj -scheme Halo-Debug \
      -destination "platform=iOS Simulator,name=$sim" -quiet build
    step "xcodebuild test HaloUITests (iOS Simulator)" xcodebuild -project ios/Halo.xcodeproj -scheme Halo-Debug \
      -destination "platform=iOS Simulator,name=$sim" "${ui_only[@]}" test -quiet
  elif command -v xcodegen >/dev/null; then
    step "xcodegen + build Halo-Debug (iOS Simulator)" bash -c 'cd ios && xcodegen generate -q && xcodebuild -project Halo.xcodeproj -scheme Halo-Debug -destination "platform=iOS Simulator,name=$1" -quiet build' _ "$sim"
    step "xcodebuild test HaloUITests (iOS Simulator)" xcodebuild -project ios/Halo.xcodeproj -scheme Halo-Debug \
      -destination "platform=iOS Simulator,name=$sim" "${ui_only[@]}" test -quiet
  else skipped+=("app build and UI tests (no ios/Halo.xcodeproj; install xcodegen)"); fi
else skipped+=("HaloApple tests and app build (not macOS / no xcodebuild)"); fi

if command -v gitleaks >/dev/null; then step "gitleaks" gitleaks git --redact --no-banner .; else skipped+=("gitleaks (not installed)"); fi
if command -v swiftlint >/dev/null && [[ -f .swiftlint.yml ]]; then step "swiftlint" swiftlint --strict; else skipped+=("swiftlint (not installed or not configured yet)"); fi

if command -v npm >/dev/null && [[ -d web/node_modules ]]; then
  step "web typecheck" npm --prefix web run typecheck
  step "web lint" npm --prefix web run lint
  step "web test" npm --prefix web test
  step "web build" npm --prefix web run build
elif ! command -v npm >/dev/null; then
  skipped+=("web checks (npm not installed)")
else
  skipped+=("web checks (web/node_modules missing — run 'npm --prefix web ci')")
fi

for s in ${skipped[@]+"${skipped[@]}"}; do echo "SKIPPED: $s"; done
if (( failed )); then echo "prepush: FAILED"; exit 1; fi
echo "prepush: passed (see SKIPPED above for what didn't run)"
