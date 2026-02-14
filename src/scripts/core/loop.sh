#!/usr/bin/env bash
# loop.sh — Sequential mode (Ralph-style loop)
# Iterates through tasks one at a time until all complete or max iterations reached.
# Usage: ./loop.sh [max_iterations]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../utils/config.sh"
source "$SCRIPT_DIR/../utils/tasks.sh"
source "$SCRIPT_DIR/../utils/progress.sh"

# Load Slack notify
notify() {
  local event="$1"
  local message="$2"
  if [[ -f "$SCRIPT_DIR/../slack/notify.sh" ]]; then
    source "$SCRIPT_DIR/../slack/notify.sh"
    slack_notify "$event" "$message" || true
  fi
}

MAX="${1:-$TOA_MAX_ITERATIONS}"

echo "=== Team of Agents — Sequential Mode ==="
echo "Max iterations: $MAX"
echo "Adapter: $TOA_ADAPTER"
echo "========================================="

progress_log "Sequential loop started (max: $MAX iterations)"

for ((i=1; i<=MAX; i++)); do
  REMAINING="$(task_count_remaining)"

  if [[ "$REMAINING" -eq 0 ]]; then
    echo "All tasks complete!"
    progress_log "All tasks completed after $((i-1)) iterations"
    notify "allComplete" "All tasks complete! Finished in $((i-1)) iterations."
    exit 0
  fi

  echo ""
  echo "--- Iteration $i/$MAX — $REMAINING tasks remaining ---"
  notify "iterationStart" "Iteration $i/$MAX — $REMAINING tasks remaining"

  "$SCRIPT_DIR/agent-worker.sh" --mode sequential || {
    echo "Worker returned non-zero, continuing to next iteration..."
  }
done

REMAINING="$(task_count_remaining)"
if [[ "$REMAINING" -gt 0 ]]; then
  echo "Max iterations reached. $REMAINING tasks still remaining."
  progress_log "Max iterations ($MAX) reached with $REMAINING tasks remaining"
  notify "allComplete" "Max iterations reached. $REMAINING tasks still incomplete."
fi
