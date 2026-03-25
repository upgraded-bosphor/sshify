#!/usr/bin/env bash
# Run all sshify bats tests
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "Running sshify test suite..."
echo "=============================="
echo

bats "$SCRIPT_DIR"/test_*.bats

echo
echo "All tests passed."
