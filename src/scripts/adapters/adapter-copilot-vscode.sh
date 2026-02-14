#!/usr/bin/env bash
# adapter-copilot-vscode.sh — VSCode + Copilot (human-driven workflow)
# This adapter turns the framework into a guided workflow for human+Copilot.
# It writes the task to a file, notifies the user, and waits for completion.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../utils/config.sh"
source "$SCRIPT_DIR/../utils/progress.sh"

CURRENT_TASK_FILE="$TOA_ROOT/current-task.md"
TASK_COMPLETE_FLAG="$TOA_ROOT/task-complete.flag"
COPILOT_INSTRUCTIONS="$PROJECT_ROOT/.github/copilot-instructions.md"
POLL_INTERVAL=10

# Write current task context for human to work on in VSCode
_write_task_context() {
  local task_json="$1"
  local agents_content=""
  [[ -f "$TOA_AGENTS_PATH" ]] && agents_content="$(cat "$TOA_AGENTS_PATH")"

  local recent_progress=""
  recent_progress="$(progress_summary 5 2>/dev/null)" || true

  local title description criteria
  title="$(echo "$task_json" | jq -r '.title')"
  description="$(echo "$task_json" | jq -r '.description')"
  criteria="$(echo "$task_json" | jq -r '.acceptanceCriteria | join("\n- ")')"

  cat > "$CURRENT_TASK_FILE" <<EOF
# Current Task: $title

## Description
$description

## Acceptance Criteria
- $criteria

## Codebase Knowledge
$agents_content

## Recent Progress
$recent_progress

## Instructions
1. Open this project in VSCode with GitHub Copilot enabled
2. Use Copilot to help implement the task described above
3. Run quality checks when done
4. When complete, create the flag file:
   touch $TASK_COMPLETE_FLAG
EOF
}

# Run the VSCode Copilot adapter
# Usage: adapter_copilot_vscode_run <prompt> <logfile>
adapter_copilot_vscode_run() {
  local prompt="$1"
  local logfile="$2"
  local task_json="$3"

  # Remove any previous completion flag
  rm -f "$TASK_COMPLETE_FLAG"

  # Write task context
  _write_task_context "$task_json"

  local title
  title="$(echo "$task_json" | jq -r '.title')"

  echo "Task written to $CURRENT_TASK_FILE" | tee "$logfile"
  echo "Waiting for human to complete task: $title" | tee -a "$logfile"

  # Try to notify via Slack
  local notify_script="$SCRIPT_DIR/../slack/notify.sh"
  if [[ -x "$notify_script" ]]; then
    source "$notify_script"
    notify "taskReady" "Task ready for you in VSCode: $title — See .toa/current-task.md"
  fi

  # Poll for completion flag
  echo "Polling for $TASK_COMPLETE_FLAG (every ${POLL_INTERVAL}s)..."
  while [[ ! -f "$TASK_COMPLETE_FLAG" ]]; do
    sleep "$POLL_INTERVAL"
  done

  # Clean up
  rm -f "$TASK_COMPLETE_FLAG"
  echo "Task marked as complete by human" | tee -a "$logfile"
  return 0
}

# Extract learnings (human may have added to AGENTS.md directly)
adapter_copilot_vscode_extract_learnings() {
  local logfile="$1"
  echo "(human-driven — check AGENTS.md for manual additions)"
}

# Run only if executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  prompt="${1:?prompt required}"
  logfile="${2:?logfile required}"
  task_json="${3:?task_json required}"
  adapter_copilot_vscode_run "$prompt" "$logfile" "$task_json"
fi
