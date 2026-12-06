#!/usr/bin/env bash
# Use the repository's versioned Git hooks (pre-push → fast mechanical checks).
set -euo pipefail
cd "$(dirname "$0")/.."
git config core.hooksPath scripts/hooks
echo "hooks installed: core.hooksPath = scripts/hooks"
