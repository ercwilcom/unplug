#!/bin/bash
# The landing gate: zero lint findings, every test green.
set -euo pipefail
cd "$(dirname "$0")/.."
# One gate builds at a time on Claudette, whatever the project (the claudette toolbox's
# gate-lock.pl). A machine without the toolbox has no lock.
gate_lock="$HOME/.claude/skills/claudette/gate-lock.sh"
if [ -f "$gate_lock" ]; then
  # shellcheck source=/dev/null
  . "$gate_lock"
  trap gate_lock_drop EXIT
  gate_lock_take
fi

swiftlint lint --strict --quiet
shellcheck build.sh release.sh .land/gate.sh scripts/icon.sh
swift test
