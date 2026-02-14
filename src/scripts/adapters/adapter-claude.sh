#!/usr/bin/env bash
# adapter-claude.sh — Claude Code CLI adapter
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../utils/config.sh"

# Run Claude Code with the given prompt
# Usage: adapter_claude_run <prompt> <logfile>
adapter_claude_run() {
  local prompt="$1"
  local logfile="$2"
  local model
  model="$(config_get_default '.model' 'claude-opus-4-6')"

  if ! command -v claude &>/dev/null; then
    echo "Error: claude CLI not found. Install Claude Code first." >&2
    return 1
  fi

  echo "Running Claude Code (model: $model)..."
  claude --dangerously-skip-permissions \
    -p "$prompt" \
    --model "$model" \
    &> "$logfile"

  local exit_code=$?

  if [[ $exit_code -ne 0 ]]; then
    echo "Claude Code exited with code $exit_code" >&2
    return $exit_code
  fi

  echo "Claude Code completed successfully"
  return 0
}

# Extract learnings from the agent's output log
adapter_claude_extract_learnings() {
  local logfile="$1"

  # Look for lines that mention learnings or notes about the codebase
  grep -iE "(learned|discovered|note:|important:|codebase)" "$logfile" 2>/dev/null | head -5 || true
}

# Run only if executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  prompt="${1:?prompt required}"
  logfile="${2:?logfile required}"
  adapter_claude_run "$prompt" "$logfile"
fi
