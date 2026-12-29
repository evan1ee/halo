#!/usr/bin/env bash
# The throwaway test server (infra/test): starts it, runs something against it, removes it.
#
#   infra/test/run.sh scenarios [S04 F02 …]   # the scenario driver, with the fault cases (Linux CI and local)
#   infra/test/run.sh faults [test …]         # the adapter's fault tests in a simulator (Mac)
#   infra/test/run.sh interop [test …]        # the wire-level interoperability matrix in a simulator (Mac)
#   infra/test/run.sh search [test …]         # message search against a real server (Mac)
#   infra/test/run.sh identity [test …]       # a contact's changed identity against a real server (Mac)
#   infra/test/run.sh redecryption [test …]   # older messages on a second device, before and after recovery (Mac)
#   infra/test/run.sh store [test …]          # a damaged SDK store against a real server (Mac)
#   infra/test/run.sh devices [test …]        # signing other sessions out against a real server (Mac)
#   infra/test/run.sh scheduled [test …]      # Scheduled Send against a real server (Mac)
#   infra/test/run.sh federation [test …]     # two homeservers that federate, with outages (Mac)
#   HALO_TEST_KEEP=1 …                        # leave it running; `infra/test/run.sh down` removes it
set -euo pipefail
cd "$(dirname "$0")/../.."
compose=(docker compose -f infra/test/docker-compose.yml)
export HALO_TEST_SERVER="http://localhost:${HALO_TEST_PORT:-8208}"
export HALO_TEST_PROXY="http://localhost:${HALO_TEST_PROXY_PORT:-8218}"
export HALO_TEST_CONTROL="http://localhost:${HALO_TEST_CONTROL_PORT:-8219}"
command="${1:-}"; shift || true

case "$command" in
  down) "${compose[@]}" down -v; exec docker compose -f infra/test/docker-compose.fed.yml down -v ;;
  scenarios|faults|interop|search|identity|redecryption|store|devices|scheduled|federation) ;;
  *) sed -n '2,14p' "$0"; exit 2 ;;
esac

if [[ "$command" == federation ]]; then
  fed=(docker compose -f infra/test/docker-compose.fed.yml)
  trap '[[ "${HALO_TEST_KEEP:-}" == 1 ]] || "${fed[@]}" down -v >/dev/null 2>&1' EXIT
  "${fed[@]}" up -d --wait --quiet-pull >/dev/null 2>&1 || { "${fed[@]}" logs --tail 40; exit 1; }
  password="$(openssl rand -hex 12)"
  user="fed$(openssl rand -hex 3)"
  for n in 1 2; do
    printf %s "$password" | docker exec -i "halo-fed-synapse$n-1" register_new_matrix_user -c /data/homeserver.yaml -u "$user" --password-file /dev/stdin --no-admin http://localhost:8008 >/dev/null
  done
  export TEST_RUNNER_HALO_FED_SERVER1="http://localhost:${HALO_FED_PORT1:-8228}" TEST_RUNNER_HALO_FED_SERVER2="http://localhost:${HALO_FED_PORT2:-8229}"
  export TEST_RUNNER_HALO_FED_GATE1="http://localhost:${HALO_FED_CONTROL1:-8238}" TEST_RUNNER_HALO_FED_GATE2="http://localhost:${HALO_FED_CONTROL2:-8239}"
  export TEST_RUNNER_HALO_FED_USER="$user" TEST_RUNNER_HALO_FED_PASSWORD="$password"
  only=("-only-testing:HaloMatrixAdapterTests/FederationContractTests")
  if (( $# )); then only=(); for name in "$@"; do only+=("-only-testing:HaloMatrixAdapterTests/FederationContractTests/${name%()}()"); done; fi
  log="$(mktemp -t halo-fed)"
  status=0
  (cd ios/Packages/HaloApple && xcodebuild -scheme HaloApple-Package -destination "platform=iOS Simulator,name=${HALO_SIM:-iPhone 17}" test "${only[@]}") >"$log" 2>&1 || status=$?
  grep -E '^(✔|✘) (Test|Suite)|Test run with|recorded an issue' "$log" || true
  (( status == 0 )) || echo "federation: failed (exit $status); full log: $log"
  exit "$status"
fi

cleanup() { [[ "${HALO_TEST_KEEP:-}" == 1 ]] || "${compose[@]}" down -v >/dev/null 2>&1; }
trap cleanup EXIT
"${compose[@]}" up -d --wait --quiet-pull >/dev/null 2>&1 || { "${compose[@]}" logs --tail 40; exit 1; }
curl -fsS -X DELETE "$HALO_TEST_CONTROL/rules" >/dev/null

if [[ "$command" == scenarios ]]; then
  # Devices talk through the proxy (the fault cases break it); accounts are made in the container.
  HALO_DEV_SERVER="$HALO_TEST_PROXY" HALO_DEV_SYNAPSE_CONTAINER=halo-test-synapse-1 python3 tools/scenario-driver/run_scenarios.py "$@"
  exit
fi

password="$(openssl rand -hex 12)"
user="fault$(openssl rand -hex 3)"
# h1…h21: fresh accounts whose first device signs itself (nothing counts in a points ledger from a device that isn't verified).
for name in "$user" "${user}peer" "${user}third" "${user}"h{1..21}; do
  printf %s "$password" | docker exec -i halo-test-synapse-1 register_new_matrix_user -c /data/homeserver.yaml -u "$name" --password-file /dev/stdin --no-admin http://localhost:8008 >/dev/null
done
export TEST_RUNNER_HALO_FAULT_SERVER="$HALO_TEST_PROXY" TEST_RUNNER_HALO_FAULT_DIRECT="$HALO_TEST_SERVER" TEST_RUNNER_HALO_FAULT_CONTROL="$HALO_TEST_CONTROL"
export TEST_RUNNER_HALO_FAULT_USER="$user" TEST_RUNNER_HALO_FAULT_PASSWORD="$password"
suite=FaultTests; [[ "$command" == interop ]] && suite=InteropTests; [[ "$command" == search ]] && suite=SearchContractTests; [[ "$command" == identity ]] && suite=IdentityContractTests; [[ "$command" == redecryption ]] && suite=RedecryptionContractTests; [[ "$command" == store ]] && suite=StoreRecoveryContractTests; [[ "$command" == devices ]] && suite=DevicesContractTests; [[ "$command" == scheduled ]] && suite=ScheduledSendContractTests
only=("-only-testing:HaloMatrixAdapterTests/$suite")
# A parameterised test is named with its labels, like `coinLateJoiner(sharesHistory:)`.
if (( $# )); then only=(); for name in "$@"; do [[ "$name" == *"("* ]] || name="$name()"; only+=("-only-testing:HaloMatrixAdapterTests/$suite/$name"); done; fi
log="$(mktemp -t halo-faults)"
status=0
(cd ios/Packages/HaloApple && xcodebuild -scheme HaloApple-Package -destination "platform=iOS Simulator,name=${HALO_SIM:-iPhone 17}" test "${only[@]}") >"$log" 2>&1 || status=$?
grep -E '^(✔|✘) (Test|Suite)|Test run with|^FAULT |^SEARCH |^COIN ' "$log" || true
[[ $status -eq 0 ]] || echo "faults: failed (exit $status); full log: $log" >&2
exit "$status"
