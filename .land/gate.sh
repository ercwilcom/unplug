#!/bin/bash
# The landing gate: zero lint findings, every test green.
set -euo pipefail
cd "$(dirname "$0")/.."
swiftlint lint --strict --quiet
shellcheck build.sh release.sh .land/gate.sh scripts/icon.sh
swift test
