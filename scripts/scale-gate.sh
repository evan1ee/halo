#!/usr/bin/env bash
# The scale gate (ARCHITECTURE_AUDIT §6 item 12, D139): run before a release candidate, on the dev Mac, with the M17-3 fixture
# server up (`infra/dev/scale-fixtures.py up`). GitHub's macOS runners can't host that server, so this is not a CI job.
#   1. sync at scale: 300 and 1,000 rooms against the budgets of scripts/scale_budgets.py (NFR-12, NFR-14);
#   2. long history: scripts/perf.py on the 20,000-event room (scroll hitches, memory over 50 cycles), against its baseline.
# Exit status 1 when either misses. HALO_SIM picks the simulator of step 1.
set -uo pipefail
cd "$(dirname "$0")/.."
failed=0
echo "== scale gate 1/2: sync at scale (scale300, scale1000)"
python3 scripts/scale-measure.py --gate scale300 scale1000 || failed=1
echo "== scale gate 2/2: long-history timeline (scalebig)"
python3 scripts/perf.py --accounts scalebig || failed=1
if [ "$failed" -ne 0 ]; then echo "scale gate: FAILED"; exit 1; fi
echo "scale gate: passed"
