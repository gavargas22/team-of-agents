#!/usr/bin/env bash
# agent-worker.sh — Core worker: pick task -> run agent -> validate -> commit -> log
# Called by both loop.sh (sequential) and parallel.sh (parallel)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UTILS_DIR="$SCRIPT_DIR/../utils"
ADAPTERS_DIR="$SCRIPT_DIR/../adapters"
SLACK_DIR="$SCRIPT_DIR/../slack"

source "$UTILS_DIR/config.sh"
source "$UTILS_DIR/tasks.sh"
source "$UTILS_DIR/progress.sh"
source "$UTILS_DIR/lock.sh"

# Parse arguments
MODE="sequential"
AGENT_ID="agent-0"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode)       MODE="$2"; shift 2 ;;
    --agent-id)   AGENT_ID="$2"; shift 2 ;;
    *)            echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

# Load Slack notify if available
notify() {
  local event="$1"
  local message="$2"
  if [[ -f "$SLACK_DIR/notify.sh" ]]; then
    source "$SLACK_DIR/notify.sh"
    slack_notify "$event" "$message" || true
  fi
}

# Build the agent prompt from template + task details + context
build_prompt() {
  local task_json="$1"
  local template_path="$TOA_PROMPTS_PATH/agent-prompt.md"

  if [[ ! -f "$template_path" ]]; then
    echo "Error: Agent prompt template not found at $template_path" >&2
    return 1
  fi

  local template
  template="$(cat "$template_path")"

  # Extract task fields
  local project_name
  project_name="$(jq -r '.project // "project"' "$TOA_PRD_PATH")"

  local task_desc
  task_desc="$(echo "$task_json" | jq -r '"Title: \(.title)\nDescription: \(.description)"')"

  local criteria
  criteria="$(echo "$task_json" | jq -r '.acceptanceCriteria | map("- " + .) | join("\n")')"

  local agents_content=""
  [[ -f "$TOA_AGENTS_PATH" ]] && agents_content="$(cat "$TOA_AGENTS_PATH")"

  local recent_progress
  recent_progress="$(progress_summary 10 2>/dev/null)" || recent_progress="(none yet)"

  # Replace placeholders
  local prompt="$template"
  prompt="${prompt//\{\{PROJECT_NAME\}\}/$project_name}"
  prompt="${prompt//\{\{TASK_DESCRIPTION\}\}/$task_desc}"
  prompt="${prompt//\{\{ACCEPTANCE_CRITERIA\}\}/$criteria}"
  prompt="${prompt//\{\{AGENTS_MD_CONTENT\}\}/$agents_content}"
  prompt="${prompt//\{\{RECENT_PROGRESS\}\}/$recent_progress}"

  echo "$prompt"
}

# Run quality checks defined in config
run_quality_checks() {
  local checks
  checks="$(jq -r '.qualityChecks[]? // empty' "$TOA_CONFIG" 2>/dev/null)" || true

  if [[ -z "$checks" ]]; then
    echo "No quality checks configured, skipping..."
    return 0
  fi

  echo "Running quality checks..."
  while IFS= read -r check; do
    [[ -z "$check" ]] && continue
    echo "  Running: $check"
    if ! eval "$check" 2>&1; then
      echo "  FAILED: $check"
      return 1
    fi
    echo "  PASSED: $check"
  done <<< "$checks"

  echo "All quality checks passed"
  return 0
}

# Call the appropriate adapter
run_adapter() {
  local prompt="$1"
  local logfile="$2"
  local task_json="$3"

  case "$TOA_ADAPTER" in
    claude)
      source "$ADAPTERS_DIR/adapter-claude.sh"
      adapter_claude_run "$prompt" "$logfile"
      ;;
    copilot-cli)
      source "$ADAPTERS_DIR/adapter-copilot-cli.sh"
      adapter_copilot_cli_run "$prompt" "$logfile"
      ;;
    copilot-vscode)
      source "$ADAPTERS_DIR/adapter-copilot-vscode.sh"
      adapter_copilot_vscode_run "$prompt" "$logfile" "$task_json"
      ;;
    *)
      echo "Error: Unknown adapter '$TOA_ADAPTER'" >&2
      return 1
      ;;
  esac
}

# Main worker logic
main() {
  # 1. Pick next available task
  local task_json
  if ! task_json="$(task_next)"; then
    echo "[$AGENT_ID] No available tasks"
    return 1
  fi

  local task_id task_title
  task_id="$(echo "$task_json" | jq -r '.id')"
  task_title="$(echo "$task_json" | jq -r '.title')"

  echo "[$AGENT_ID] Picked task: $task_id — $task_title"

  # 2. Acquire lock (parallel mode)
  if [[ "$MODE" == "parallel" ]]; then
    if ! lock_acquire "$task_id" "$AGENT_ID"; then
      echo "[$AGENT_ID] Could not acquire lock for $task_id, skipping"
      return 1
    fi
    echo "[$AGENT_ID] Lock acquired for $task_id"
  fi

  # Set up cleanup trap for lock release
  cleanup() {
    if [[ "$MODE" == "parallel" ]]; then
      lock_release "$task_id" 2>/dev/null || true
    fi
  }
  trap cleanup EXIT

  # 3. Create/switch to feature branch
  local branch_name="${TOA_BRANCH_PREFIX}${task_id}"
  local current_branch
  current_branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "main")"

  if git rev-parse --verify "$branch_name" &>/dev/null; then
    git checkout "$branch_name" 2>/dev/null
  else
    git checkout -b "$branch_name" 2>/dev/null || true
  fi

  # 4. Build agent prompt
  local prompt
  prompt="$(build_prompt "$task_json")"

  # 5. Call adapter
  local logfile="$TOA_LOGS_PATH/${task_id}_${AGENT_ID}_$(date +%s).log"
  mkdir -p "$TOA_LOGS_PATH"

  progress_log "[$AGENT_ID] Starting task $task_id: $task_title"
  notify "iterationStart" "[$AGENT_ID] Starting: $task_title"

  if ! run_adapter "$prompt" "$logfile" "$task_json"; then
    echo "[$AGENT_ID] Adapter failed for $task_id"
    task_fail "$task_id" "Adapter execution failed"
    progress_log "[$AGENT_ID] Task $task_id failed: adapter error"
    notify "taskFailed" "[$AGENT_ID] Failed: $task_title — adapter error"
    return 1
  fi

  # 6. Run quality checks
  if run_quality_checks; then
    # 7. Checks passed — commit, mark complete, log, notify
    git add -A 2>/dev/null || true
    git commit -m "feat($task_id): $task_title

Implemented by $AGENT_ID via team-of-agents framework" 2>/dev/null || true

    task_complete "$task_id"
    progress_log "[$AGENT_ID] Task $task_id completed: $task_title"
    notify "taskComplete" "[$AGENT_ID] Completed: $task_title"
    echo "[$AGENT_ID] Task $task_id completed successfully"
  else
    # 8. Checks failed — log failure, notify
    task_fail "$task_id" "Quality checks failed"
    progress_log "[$AGENT_ID] Task $task_id failed quality checks"
    notify "taskFailed" "[$AGENT_ID] Quality check failure: $task_title"
    echo "[$AGENT_ID] Task $task_id failed quality checks"
  fi

  # 9. Update AGENTS.md with learnings
  local learnings=""
  case "$TOA_ADAPTER" in
    claude)
      source "$ADAPTERS_DIR/adapter-claude.sh"
      learnings="$(adapter_claude_extract_learnings "$logfile")"
      ;;
    copilot-cli)
      source "$ADAPTERS_DIR/adapter-copilot-cli.sh"
      learnings="$(adapter_copilot_cli_extract_learnings "$logfile")"
      ;;
  esac
  if [[ -n "$learnings" ]]; then
    progress_update_agents "$learnings"
  fi

  # 10. Release lock (parallel mode) — handled by trap
  # Switch back to original branch
  git checkout "$current_branch" 2>/dev/null || true

  return 0
}

main
