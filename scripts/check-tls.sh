#!/usr/bin/env bash
# TLS-bypass build check (docs/security/SECURITY.md §5, AGENTS.md §14/§17, M18-12).
set -euo pipefail
exec python3 "$(dirname "$0")/check_tls.py" "$@"
