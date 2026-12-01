#!/usr/bin/env bash
# Checks pinned dependencies against public GitHub security advisories (SECURITY §8/§9, M18-12).
# Needs `gh` and network; exits 1 when an advisory affects a pinned version, 2 when it could not run.
set -euo pipefail
command -v gh >/dev/null || { echo "advisory-check: COULD NOT RUN: gh is not installed" >&2; exit 2; }
exec python3 "$(dirname "$0")/advisory_check.py" "$@"
