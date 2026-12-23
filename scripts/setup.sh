#!/bin/bash
# One-time setup for a fresh clone.
set -euo pipefail
cd "$(dirname "$0")/.."
command -v xcodegen >/dev/null || brew install xcodegen
command -v swiftlint >/dev/null || brew install swiftlint
git config core.hooksPath .githooks
git config blame.ignoreRevsFile .git-blame-ignore-revs
echo "✓ Tools installed, pre-commit hook on. Run scripts/check.sh to check everything."
