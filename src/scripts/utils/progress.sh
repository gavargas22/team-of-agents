#!/usr/bin/env bash
# progress.sh — Append to progress.txt, update AGENTS.md
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/config.sh"

# Append timestamped entry to progress.txt
progress_log() {
  local message="$1"
  local timestamp
  timestamp="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"

  mkdir -p "$(dirname "$TOA_PROGRESS_PATH")"
  echo "[$timestamp] $message" >> "$TOA_PROGRESS_PATH"
}

# Append new learnings to AGENTS.md under "## Learnings" section
progress_update_agents() {
  local learnings="$1"
  local timestamp
  timestamp="$(date -u '+%Y-%m-%d %H:%M UTC')"

  if [[ ! -f "$TOA_AGENTS_PATH" ]]; then
    echo "Warning: AGENTS.md not found at $TOA_AGENTS_PATH" >&2
    return 1
  fi

  # Check if Learnings section exists
  if grep -q "^## Learnings" "$TOA_AGENTS_PATH" 2>/dev/null; then
    # Append under existing Learnings section
    local tmp
    tmp="$(mktemp)"
    awk -v entry="- [$timestamp] $learnings" '
      /^## Learnings/ { print; found=1; next }
      found && /^## / { print entry; print ""; found=0 }
      { print }
      END { if (found) print entry }
    ' "$TOA_AGENTS_PATH" > "$tmp" && mv "$tmp" "$TOA_AGENTS_PATH"
  else
    # Add Learnings section at the end
    printf "\n## Learnings\n\n- [%s] %s\n" "$timestamp" "$learnings" >> "$TOA_AGENTS_PATH"
  fi
}

# Return last N entries from progress.txt for context injection
progress_summary() {
  local count="${1:-10}"

  if [[ ! -f "$TOA_PROGRESS_PATH" ]]; then
    echo "(no progress entries yet)"
    return 0
  fi

  tail -n "$count" "$TOA_PROGRESS_PATH"
}

# Run only if executed directly (not sourced)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  case "${1:-}" in
    log)      progress_log "${2:?message required}" ;;
    update)   progress_update_agents "${2:?learnings required}" ;;
    summary)  progress_summary "${2:-10}" ;;
    *)
      echo "Usage: progress.sh {log|update|summary} [args...]"
      exit 1
      ;;
  esac
fi
