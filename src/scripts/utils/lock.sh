#!/usr/bin/env bash
# lock.sh — File-based lock/unlock for parallel coordination
# Uses mkdir for atomic lock creation (race-condition safe)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/config.sh"

_lock_dir() {
  local dir
  dir="$(config_get_default '.parallel.lockDir' '.toa/current_tasks')"
  echo "$PROJECT_ROOT/$dir"
}

# Acquire a lock for a task
# Usage: lock_acquire <task_id> <agent_id>
lock_acquire() {
  local task_id="$1"
  local agent_id="$2"
  local lock_path
  lock_path="$(_lock_dir)/${task_id}.lock"

  # mkdir is atomic — if it succeeds, we have the lock
  if mkdir "$lock_path" 2>/dev/null; then
    echo "$agent_id" > "$lock_path/owner"
    echo "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" > "$lock_path/acquired"
    return 0
  else
    return 1
  fi
}

# Release a lock for a task
# Usage: lock_release <task_id>
lock_release() {
  local task_id="$1"
  local lock_path
  lock_path="$(_lock_dir)/${task_id}.lock"

  if [[ -d "$lock_path" ]]; then
    rm -rf "$lock_path"
    return 0
  else
    echo "Warning: Lock not found for task $task_id" >&2
    return 1
  fi
}

# Check if a task is locked
# Returns 0 if locked, 1 if free
lock_check() {
  local task_id="$1"
  local lock_path
  lock_path="$(_lock_dir)/${task_id}.lock"

  [[ -d "$lock_path" ]]
}

# List all current locks
lock_list() {
  local lock_base
  lock_base="$(_lock_dir)"

  if [[ ! -d "$lock_base" ]]; then
    return 0
  fi

  for lock_path in "$lock_base"/*.lock; do
    [[ -d "$lock_path" ]] || continue
    local task_id
    task_id="$(basename "$lock_path" .lock)"
    local owner="unknown"
    local acquired="unknown"
    [[ -f "$lock_path/owner" ]] && owner="$(cat "$lock_path/owner")"
    [[ -f "$lock_path/acquired" ]] && acquired="$(cat "$lock_path/acquired")"
    echo "$task_id	$owner	$acquired"
  done
}

# Clean stale locks (older than N minutes)
lock_clean_stale() {
  local max_age_minutes="${1:-60}"
  local lock_base
  lock_base="$(_lock_dir)"

  [[ -d "$lock_base" ]] || return 0

  local now
  now="$(date +%s)"

  for lock_path in "$lock_base"/*.lock; do
    [[ -d "$lock_path" ]] || continue
    if [[ -f "$lock_path/acquired" ]]; then
      local acquired_str
      acquired_str="$(cat "$lock_path/acquired")"
      local acquired_ts
      acquired_ts="$(date -d "$acquired_str" +%s 2>/dev/null || echo 0)"
      local age=$(( (now - acquired_ts) / 60 ))
      if [[ $age -gt $max_age_minutes ]]; then
        local task_id
        task_id="$(basename "$lock_path" .lock)"
        echo "Cleaning stale lock: $task_id (age: ${age}m)"
        rm -rf "$lock_path"
      fi
    fi
  done
}

# Ensure lock directory exists
mkdir -p "$(_lock_dir)" 2>/dev/null || true

# Run only if executed directly (not sourced)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  case "${1:-}" in
    acquire)    lock_acquire "${2:?task_id required}" "${3:?agent_id required}" ;;
    release)    lock_release "${2:?task_id required}" ;;
    check)      lock_check "${2:?task_id required}" ;;
    list)       lock_list ;;
    clean)      lock_clean_stale "${2:-60}" ;;
    *)
      echo "Usage: lock.sh {acquire|release|check|list|clean} [args...]"
      exit 1
      ;;
  esac
fi
