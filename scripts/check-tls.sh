#!/usr/bin/env bash
# TLS-bypass build check.
set -euo pipefail
exec python3 "$(dirname "$0")/check_tls.py" "$@"
