#!/usr/bin/env bash
# Runs the PublicServerContractTests against the real public server (matrix.org) with two real test accounts.
# By hand only: prepush and CI never run it (docs/development/AUTONOMOUS_LOOP.md §6).
#
#   scripts/public-test.sh                       # the whole suite
#   scripts/public-test.sh signInSyncSignOut     # named tests of PublicServerContractTests
#
# Settings come from $HALO_CONTRACT_ENV (default ~/.config/halo-dev/contract.env), a private file outside the repository with
# TEST_RUNNER_HALO_PUBLIC_SERVER / _USER / _PASSWORD / _PEER_USER / _PEER_PASSWORD lines. Values are never printed; only the
# pass/fail lines of the run are. The tests skip unless TEST_RUNNER_HALO_RUN_PUBLIC=1, which this script sets.
set -euo pipefail

env_file="${HALO_CONTRACT_ENV:-$HOME/.config/halo-dev/contract.env}"
if [[ ! -f "$env_file" ]]; then
  echo "public-test: $env_file not found (see docs/development/AUTONOMOUS_LOOP.md §6)" >&2
  exit 2
fi
set -a
# shellcheck disable=SC1090
source "$env_file"
set +a

missing=()
for name in SERVER USER PASSWORD PEER_USER PEER_PASSWORD; do
  var="TEST_RUNNER_HALO_PUBLIC_$name"
  [[ -n "${!var:-}" ]] || missing+=("$var")
done
if [[ ${#missing[@]} -gt 0 ]]; then
  echo "public-test: missing in $env_file: ${missing[*]}" >&2
  exit 2
fi
export TEST_RUNNER_HALO_RUN_PUBLIC=1

only=()
if [[ $# -eq 0 ]]; then
  only=(-only-testing:HaloMatrixAdapterTests/PublicServerContractTests)
else
  for name in "$@"; do only+=("-only-testing:HaloMatrixAdapterTests/PublicServerContractTests/${name%()}()"); done
fi

cd "$(dirname "$0")/../ios/Packages/HaloApple"
log="$(mktemp -t halo-public)"
status=0
xcodebuild -scheme HaloApple-Package -destination "platform=iOS Simulator,name=${HALO_SIM:-iPhone Air}" test "${only[@]}" >"$log" 2>&1 || status=$?
grep -E '^(✔|✘) (Test|Suite)|Test run with' "$log" || true
[[ $status -eq 0 ]] || echo "public-test: failed (exit $status); full log: $log" >&2
exit "$status"
