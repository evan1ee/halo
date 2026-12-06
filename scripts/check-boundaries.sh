#!/usr/bin/env bash
# Module boundary checks. Runs in CI (boundaries.yml).
set -euo pipefail
exec python3 "$(dirname "$0")/check_boundaries.py" "$@"
