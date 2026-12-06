#!/usr/bin/env bash
# Validate the documentation tree. Usage: scripts/validate-docs.sh
set -euo pipefail
exec python3 -I "$(dirname "$0")/validate_docs.py"
