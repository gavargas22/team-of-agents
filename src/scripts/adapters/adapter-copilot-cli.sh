#!/usr/bin/env bash
# adapter-copilot-cli.sh — GitHub Copilot CLI adapter
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../utils/config.sh"

# Run GitHub Copilot CLI with the given prompt
# Usage: adapter_copilot_cli_run <prompt> <logfile>
adapter_copilot_cli_run() {
  local prompt="$1"
  local logfile="$2"

  if ! command -v gh &>/dev/null; then
    echo "Error: gh CLI not found. Install GitHub CLI first." >&2
    return 1
  fi

  # Check if copilot extension is installed
  if ! gh extension list 2>/dev/null | grep -q "copilot"; then
    echo "Error: GitHub Copilot CLI extension not installed." >&2
    echo "Install with: gh extension install github/gh-copilot" >&2
    return 1
  fi

  echo "Running GitHub Copilot CLI..."
  gh copilot suggest -t shell "$prompt" 2>&1 | tee "$logfile"

  local exit_code=${PIPESTATUS[0]}

  if [[ $exit_code -ne 0 ]]; then
    echo "Copilot CLI exited with code $exit_code" >&2
    return $exit_code
  fi

  echo "Copilot CLI completed successfully"
  return 0
}

# Extract learnings from the agent's output log
adapter_copilot_cli_extract_learnings() {
  local logfile="$1"
  grep -iE "(learned|discovered|note:|important:|codebase)" "$logfile" 2>/dev/null | head -5 || true
}

# Run only if executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  prompt="${1:?prompt required}"
  logfile="${2:?logfile required}"
  adapter_copilot_cli_run "$prompt" "$logfile"
fi
