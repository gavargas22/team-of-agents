#!/usr/bin/env bash
# config.sh — Read toa.config.json and export helpers
set -euo pipefail

# Find project root by walking up until we find toa.config.json
_find_project_root() {
  local dir="$PWD"
  while [[ "$dir" != "/" ]]; do
    if [[ -f "$dir/toa.config.json" ]]; then
      echo "$dir"
      return 0
    fi
    dir="$(dirname "$dir")"
  done
  echo "Error: toa.config.json not found in any parent directory" >&2
  return 1
}

# Ensure jq is available
if ! command -v jq &>/dev/null; then
  echo "Error: jq is required but not installed. Install it with: sudo apt install jq" >&2
  exit 1
fi

export PROJECT_ROOT
PROJECT_ROOT="$(_find_project_root)"

export TOA_ROOT="$PROJECT_ROOT/.toa"
export TOA_CONFIG="$PROJECT_ROOT/toa.config.json"

# Validate config exists
if [[ ! -f "$TOA_CONFIG" ]]; then
  echo "Error: Config file not found at $TOA_CONFIG" >&2
  exit 1
fi

# Read a value from the config file
# Usage: config_get '.adapter' or config_get '.slack.enabled'
config_get() {
  local path="$1"
  local result
  result="$(jq -r "$path // empty" "$TOA_CONFIG" 2>/dev/null)"
  if [[ -z "$result" ]]; then
    echo ""
    return 1
  fi
  echo "$result"
}

# Read a value with a default fallback
# Usage: config_get_default '.mode' 'sequential'
config_get_default() {
  local path="$1"
  local default="$2"
  local result
  result="$(config_get "$path" 2>/dev/null)" || true
  if [[ -z "$result" ]]; then
    echo "$default"
  else
    echo "$result"
  fi
}

# Validate required config fields
config_validate() {
  local missing=()

  if [[ -z "$(config_get '.adapter' 2>/dev/null)" ]]; then
    missing+=("adapter")
  fi

  if [[ ${#missing[@]} -gt 0 ]]; then
    echo "Error: Missing required config fields: ${missing[*]}" >&2
    return 1
  fi

  return 0
}

# Export commonly used config values
export TOA_ADAPTER
TOA_ADAPTER="$(config_get_default '.adapter' 'claude')"

export TOA_MODEL
TOA_MODEL="$(config_get_default '.model' 'claude-opus-4-6')"

export TOA_MODE
TOA_MODE="$(config_get_default '.mode' 'sequential')"

export TOA_MAX_ITERATIONS
TOA_MAX_ITERATIONS="$(config_get_default '.maxIterations' '10')"

export TOA_BRANCH_PREFIX
TOA_BRANCH_PREFIX="$(config_get_default '.branchPrefix' 'toa/')"

export TOA_PRD_PATH
TOA_PRD_PATH="$PROJECT_ROOT/$(config_get_default '.paths.prd' '.toa/prd.json')"

export TOA_PROGRESS_PATH
TOA_PROGRESS_PATH="$PROJECT_ROOT/$(config_get_default '.paths.progress' '.toa/progress.txt')"

export TOA_AGENTS_PATH
TOA_AGENTS_PATH="$PROJECT_ROOT/$(config_get_default '.paths.agents' 'AGENTS.md')"

export TOA_PROMPTS_PATH
TOA_PROMPTS_PATH="$PROJECT_ROOT/$(config_get_default '.paths.prompts' '.toa/prompts')"

export TOA_LOGS_PATH
TOA_LOGS_PATH="$PROJECT_ROOT/$(config_get_default '.paths.logs' '.toa/logs')"
