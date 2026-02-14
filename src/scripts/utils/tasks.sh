#!/usr/bin/env bash
# tasks.sh — Read/update prd.json (pick next task, mark complete)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/config.sh"

# Get the next available task (first with passes: false and not locked)
# Outputs task JSON object
task_next() {
  local lock_dir
  lock_dir="$(config_get_default '.parallel.lockDir' '.toa/current_tasks')"
  lock_dir="$PROJECT_ROOT/$lock_dir"

  # Get all incomplete tasks sorted by priority
  local tasks
  tasks="$(jq -c '.stories[] | select(.passes == false)' "$TOA_PRD_PATH" 2>/dev/null | sort -t'"' -k2 -n)"

  while IFS= read -r task; do
    [[ -z "$task" ]] && continue
    local task_id
    task_id="$(echo "$task" | jq -r '.id')"

    # Check if task is locked (parallel mode)
    if [[ -d "$lock_dir/${task_id}.lock" ]]; then
      continue
    fi

    echo "$task"
    return 0
  done <<< "$tasks"

  # No available tasks
  return 1
}

# Mark a task as complete
task_complete() {
  local task_id="$1"
  local tmp
  tmp="$(mktemp)"

  jq --arg id "$task_id" \
    '(.stories[] | select(.id == $id)).passes = true' \
    "$TOA_PRD_PATH" > "$tmp" && mv "$tmp" "$TOA_PRD_PATH"

  echo "Task $task_id marked as complete"
}

# Record a task failure
task_fail() {
  local task_id="$1"
  local reason="${2:-unknown}"
  local tmp
  tmp="$(mktemp)"

  jq --arg id "$task_id" --arg reason "$reason" \
    '(.stories[] | select(.id == $id)).lastFailure = $reason' \
    "$TOA_PRD_PATH" > "$tmp" && mv "$tmp" "$TOA_PRD_PATH"

  echo "Task $task_id failed: $reason"
}

# List all tasks with status
task_list() {
  jq -r '.stories[] | "\(.id)\t\(if .passes then "DONE" else "TODO" end)\t\(.title)"' "$TOA_PRD_PATH"
}

# Count remaining (incomplete) tasks
task_count_remaining() {
  jq '[.stories[] | select(.passes == false)] | length' "$TOA_PRD_PATH"
}

# Get a specific task by ID
task_get() {
  local task_id="$1"
  jq -c --arg id "$task_id" '.stories[] | select(.id == $id)' "$TOA_PRD_PATH"
}

# Get the project branch name
task_branch_name() {
  jq -r '.branchName // empty' "$TOA_PRD_PATH"
}

# Run only if executed directly (not sourced)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  case "${1:-}" in
    next)     task_next ;;
    complete) task_complete "${2:?task_id required}" ;;
    fail)     task_fail "${2:?task_id required}" "${3:-}" ;;
    list)     task_list ;;
    count)    task_count_remaining ;;
    get)      task_get "${2:?task_id required}" ;;
    branch)   task_branch_name ;;
    *)
      echo "Usage: tasks.sh {next|complete|fail|list|count|get|branch} [args...]"
      exit 1
      ;;
  esac
fi
