#!/usr/bin/env bash
# Runs HaloMatrixAdapter contract tests against infra/dev (see infra/dev/README.md).
#
#   scripts/contract-test.sh                  # the whole AdapterContractTests suite
#   scripts/contract-test.sh stickers createPack
#   scripts/contract-test.sh ClassicSyncEvidenceTests/encryptedNonMessageEvidence
#
# Settings come from $HALO_CONTRACT_ENV (default ~/.config/halo-dev/contract.env), a private file outside the repository
# with TEST_RUNNER_HALO_DEV_* lines. Values are never printed. Tests whose fixture variable is missing skip themselves.
# The run also fails if it leaves a room or a device on the shared accounts (infra/dev/leftovers.py).
set -euo pipefail

env_file="${HALO_CONTRACT_ENV:-$HOME/.config/halo-dev/contract.env}"
if [[ ! -f "$env_file" ]]; then
  echo "contract-test: $env_file not found (see infra/dev/README.md)" >&2
  exit 2
fi

load_settings() {
  set -a
  # shellcheck disable=SC1090
  source "$env_file"
  set +a
}
load_settings

if ! curl -sf -m 5 "${TEST_RUNNER_HALO_DEV_SERVER:-http://localhost:8008}/_matrix/client/versions" >/dev/null; then
  echo "contract-test: infra/dev is not reachable; start it with 'docker compose -f infra/dev/docker-compose.yml up -d'" >&2
  exit 2
fi

# A full run, or the encryption test, needs a fresh E2EE account (recovery can be set up once). Other runs repair the local accounts
# only if the server refuses them (a new database, e.g. after the container engine changed), so a stale account never looks like a bug.
fixtures="$(dirname "$0")/../infra/dev/create-fixtures.py"
if [[ $# -eq 0 || " $* " == *" encryption "* ]]; then
  "$fixtures" --new-e2ee >&2
elif [[ "${TEST_RUNNER_HALO_DEV_SERVER:-http://localhost:8008}" =~ ^http://(localhost|127\.0\.0\.1):8008/?$ ]]; then
  "$fixtures" --check >/dev/null || "$fixtures" >&2
fi
load_settings

only=()
if [[ $# -eq 0 ]]; then
  only=(-only-testing:HaloMatrixAdapterTests/AdapterContractTests -only-testing:HaloMatrixAdapterTests/ClassicSyncEvidenceTests -only-testing:HaloMatrixAdapterTests/ServerReadStateScenarioTests)
else
  # A bare name is an AdapterContractTests test; `Suite/test` names a test of another suite (e.g. ClassicSyncEvidenceTests).
  for name in "$@"; do
    if [[ "$name" == */* ]]; then only+=("-only-testing:HaloMatrixAdapterTests/${name%()}()")
    else only+=("-only-testing:HaloMatrixAdapterTests/AdapterContractTests/${name%()}()"); fi
  done
fi

cd "$(dirname "$0")/../ios/Packages/HaloApple"
leftovers="../../../infra/dev/leftovers.py"
log="$(mktemp -t halo-contract)"
before="$(mktemp -t halo-contract-before)"
trap 'rm -f "$before"' EXIT
"$leftovers" snapshot "$before"
status=0
xcodebuild -scheme HaloApple-Package -destination "platform=iOS Simulator,name=${HALO_SIM:-iPhone 17}" test "${only[@]}" >"$log" 2>&1 || status=$?
grep -E '^(✔|✘) (Test|Suite)|Test run with' "$log" || true
[[ $status -eq 0 ]] || echo "contract-test: failed (exit $status); full log: $log" >&2
if ! "$leftovers" check "$before" >&2; then
  echo "contract-test: the run left rooms or devices behind (or they could not be checked); see infra/dev/leftovers.py" >&2
  [[ $status -ne 0 ]] || status=1
fi
exit "$status"
