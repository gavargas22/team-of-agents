#!/usr/bin/env bash
# parallel.sh — Parallel mode (Anthropic-style)
# Spawns N agent-worker processes that pick unclaimed tasks concurrently.
# Usage: ./parallel.sh [agent_count]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../utils/config.sh"
source "$SCRIPT_DIR/../utils/tasks.sh"
source "$SCRIPT_DIR/../utils/progress.sh"
source "$SCRIPT_DIR/../utils/lock.sh"

# Load Slack notify
notify() {
  local event="$1"
  local message="$2"
  if [[ -f "$SCRIPT_DIR/../slack/notify.sh" ]]; then
    source "$SCRIPT_DIR/../slack/notify.sh"
    slack_notify "$event" "$message" || true
  fi
}

AGENT_COUNT="${1:-$(config_get_default '.parallel.agentCount' '4')}"
SYNC_INTERVAL="$(config_get_default '.parallel.syncInterval' '30')"
WORKER_PIDS=()

echo "=== Team of Agents — Parallel Mode ==="
echo "Agent count: $AGENT_COUNT"
echo "Adapter: $TOA_ADAPTER"
echo "Sync interval: ${SYNC_INTERVAL}s"
echo "======================================="

progress_log "Parallel mode started with $AGENT_COUNT agents"

# Cleanup on exit — kill all worker processes
cleanup() {
  echo ""
  echo "Shutting down agents..."
  for pid in "${WORKER_PIDS[@]}"; do
    kill "$pid" 2>/dev/null || true
  done
  # Clean up any remaining locks
  lock_clean_stale 0
  progress_log "Parallel mode stopped"
  notify "allComplete" "Parallel agents stopped."
  exit 0
}
trap cleanup SIGTERM SIGINT EXIT

# Worker loop for a single agent
run_agent_loop() {
  local agent_id="$1"

  echo "[$agent_id] Started"
  progress_log "[$agent_id] Agent started"

  while true; do
    local remaining
    remaining="$(task_count_remaining)"

    if [[ "$remaining" -eq 0 ]]; then
      echo "[$agent_id] No more tasks, exiting"
      break
    fi

    "$SCRIPT_DIR/agent-worker.sh" --mode parallel --agent-id "$agent_id" || {
      echo "[$agent_id] Worker returned non-zero, retrying after pause..."
      sleep 5
    }

    # Brief pause between tasks
    sleep 2
  done

  echo "[$agent_id] Finished"
  progress_log "[$agent_id] Agent finished"
}

# Periodic sync: pull/push changes
run_sync_loop() {
  while true; do
    sleep "$SYNC_INTERVAL"
    echo "[sync] Pulling latest changes..."
    git pull --rebase 2>/dev/null || true
    git push 2>/dev/null || true
    # Clean stale locks (older than 30 minutes)
    lock_clean_stale 30
  done
}

# Spawn agents
for ((n=1; n<=AGENT_COUNT; n++)); do
  agent_id="agent-$n"
  run_agent_loop "$agent_id" &
  WORKER_PIDS+=($!)
  echo "Spawned $agent_id (PID: ${WORKER_PIDS[-1]})"
  # Stagger agent starts slightly to reduce lock contention
  sleep 1
done

# Start sync loop in background
run_sync_loop &
SYNC_PID=$!
WORKER_PIDS+=($SYNC_PID)

notify "iterationStart" "Parallel mode started with $AGENT_COUNT agents"

# Wait for all workers to finish
for pid in "${WORKER_PIDS[@]}"; do
  wait "$pid" 2>/dev/null || true
done

REMAINING="$(task_count_remaining)"
if [[ "$REMAINING" -eq 0 ]]; then
  echo "All tasks complete!"
  progress_log "All tasks completed in parallel mode"
  notify "allComplete" "All tasks complete! (parallel mode)"
else
  echo "$REMAINING tasks remaining after all agents stopped"
fi
