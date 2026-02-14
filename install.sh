#!/usr/bin/env bash
# install.sh — Installs the Team of Agents framework into any repository
set -euo pipefail

FRAMEWORK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_DIR="${1:-.}"

# Resolve to absolute path
TARGET_DIR="$(cd "$TARGET_DIR" 2>/dev/null && pwd)" || {
  echo "Error: Target directory '$1' does not exist."
  echo "Usage: install.sh [target_directory]"
  exit 1
}

echo "=== Team of Agents — Installer ==="
echo "Framework: $FRAMEWORK_DIR"
echo "Target:    $TARGET_DIR"
echo "===================================="
echo ""

# Check prerequisites
for cmd in jq git curl; do
  if ! command -v "$cmd" &>/dev/null; then
    echo "Warning: '$cmd' is not installed. Some features may not work."
  fi
done

# Create .toa directory structure
echo "Creating .toa/ directory structure..."
mkdir -p "$TARGET_DIR/.toa/scripts"
mkdir -p "$TARGET_DIR/.toa/prompts"
mkdir -p "$TARGET_DIR/.toa/current_tasks"
mkdir -p "$TARGET_DIR/.toa/logs"
mkdir -p "$TARGET_DIR/.toa/slack-replies"

# Copy scripts
echo "Copying scripts..."
cp -r "$FRAMEWORK_DIR/src/scripts/"* "$TARGET_DIR/.toa/scripts/"

# Copy prompts
echo "Copying prompts..."
cp -r "$FRAMEWORK_DIR/src/prompts/"* "$TARGET_DIR/.toa/prompts/"

# Copy PRD template
echo "Copying PRD template..."
cp "$FRAMEWORK_DIR/src/templates/prd.json" "$TARGET_DIR/.toa/prd.json"

# Copy AGENTS.md template
echo "Copying AGENTS.md..."
if [[ -f "$TARGET_DIR/AGENTS.md" ]]; then
  echo "  AGENTS.md already exists, skipping (won't overwrite)"
else
  cp "$FRAMEWORK_DIR/src/templates/AGENTS.md" "$TARGET_DIR/AGENTS.md"
fi

# Interactive configuration
echo ""
echo "--- Configuration ---"

# Ask for adapter
ADAPTER="claude"
echo ""
echo "Which agent adapter would you like to use?"
echo "  1) claude       — Claude Code CLI (default)"
echo "  2) copilot-cli  — GitHub Copilot CLI"
echo "  3) copilot-vscode — VSCode + Copilot (human-driven)"
read -rp "Choice [1]: " adapter_choice
case "${adapter_choice:-1}" in
  1) ADAPTER="claude" ;;
  2) ADAPTER="copilot-cli" ;;
  3) ADAPTER="copilot-vscode" ;;
  *) ADAPTER="claude" ;;
esac

# Ask for mode
MODE="sequential"
echo ""
echo "Which coordination mode?"
echo "  1) sequential — One task at a time (default)"
echo "  2) parallel   — Multiple agents concurrently"
read -rp "Choice [1]: " mode_choice
case "${mode_choice:-1}" in
  1) MODE="sequential" ;;
  2) MODE="parallel" ;;
  *) MODE="sequential" ;;
esac

# Ask for agent count (parallel mode)
AGENT_COUNT=4
if [[ "$MODE" == "parallel" ]]; then
  read -rp "Number of parallel agents [4]: " agent_count
  AGENT_COUNT="${agent_count:-4}"
fi

# Ask for quality check commands
echo ""
echo "Enter quality check commands (comma-separated, or press Enter for none):"
echo "  Examples: npm test, npm run lint, pytest, go test ./..."
read -rp "Commands: " quality_input
IFS=',' read -ra QUALITY_CHECKS <<< "${quality_input:-}"

# Build quality checks JSON array
QUALITY_JSON="[]"
if [[ ${#QUALITY_CHECKS[@]} -gt 0 && -n "${QUALITY_CHECKS[0]}" ]]; then
  QUALITY_JSON="$(printf '%s\n' "${QUALITY_CHECKS[@]}" | sed 's/^ *//' | jq -R . | jq -s .)"
fi

# Ask for Slack configuration
SLACK_ENABLED="false"
SLACK_MODE="webhook"
SLACK_WEBHOOK=""
SLACK_BOT_TOKEN=""
SLACK_APP_TOKEN=""
SLACK_CHANNEL=""

echo ""
read -rp "Enable Slack notifications? [y/N]: " slack_yn
if [[ "${slack_yn,,}" == "y" ]]; then
  SLACK_ENABLED="true"
  echo ""
  echo "Slack mode:"
  echo "  1) webhook — Simple incoming webhook (default)"
  echo "  2) bot     — Full bot with bidirectional messaging"
  read -rp "Choice [1]: " slack_mode_choice
  case "${slack_mode_choice:-1}" in
    1) SLACK_MODE="webhook" ;;
    2) SLACK_MODE="bot" ;;
    *) SLACK_MODE="webhook" ;;
  esac

  if [[ "$SLACK_MODE" == "webhook" ]]; then
    read -rp "Slack Webhook URL: " SLACK_WEBHOOK
  else
    read -rp "Slack Bot Token (xoxb-...): " SLACK_BOT_TOKEN
    read -rp "Slack App Token (xapp-...): " SLACK_APP_TOKEN
    read -rp "Slack Channel ID: " SLACK_CHANNEL
  fi
fi

# Generate toa.config.json
echo ""
echo "Generating toa.config.json..."
cat > "$TARGET_DIR/toa.config.json" <<CONFIGEOF
{
  "adapter": "$ADAPTER",
  "model": "claude-opus-4-6",
  "mode": "$MODE",
  "maxIterations": 10,
  "branchPrefix": "toa/",
  "qualityChecks": $QUALITY_JSON,
  "slack": {
    "enabled": $SLACK_ENABLED,
    "mode": "$SLACK_MODE",
    "webhookUrl": "$SLACK_WEBHOOK",
    "botToken": "$SLACK_BOT_TOKEN",
    "appToken": "$SLACK_APP_TOKEN",
    "channelId": "$SLACK_CHANNEL",
    "notifyOn": ["taskComplete", "taskFailed", "allComplete", "questionAsked", "iterationStart"]
  },
  "parallel": {
    "agentCount": $AGENT_COUNT,
    "lockDir": ".toa/current_tasks",
    "syncInterval": 30
  },
  "paths": {
    "prd": ".toa/prd.json",
    "progress": ".toa/progress.txt",
    "agents": "AGENTS.md",
    "prompts": ".toa/prompts",
    "logs": ".toa/logs"
  }
}
CONFIGEOF

# Generate adapter-specific files
case "$ADAPTER" in
  claude)
    echo "Generating CLAUDE.md..."
    if [[ ! -f "$TARGET_DIR/CLAUDE.md" ]]; then
      cp "$FRAMEWORK_DIR/src/templates/CLAUDE.md" "$TARGET_DIR/CLAUDE.md"
    else
      echo "  CLAUDE.md already exists, skipping"
    fi
    ;;
  copilot-cli|copilot-vscode)
    echo "Generating .github/copilot-instructions.md..."
    mkdir -p "$TARGET_DIR/.github"
    if [[ ! -f "$TARGET_DIR/.github/copilot-instructions.md" ]]; then
      cp "$FRAMEWORK_DIR/src/templates/.github/copilot-instructions.md" "$TARGET_DIR/.github/copilot-instructions.md"
    else
      echo "  copilot-instructions.md already exists, skipping"
    fi
    ;;
esac

# Make all scripts executable
echo "Setting script permissions..."
find "$TARGET_DIR/.toa/scripts" -name "*.sh" -exec chmod +x {} \;

# Update .gitignore
echo "Updating .gitignore..."
GITIGNORE="$TARGET_DIR/.gitignore"
touch "$GITIGNORE"

entries=(".toa/logs/" ".toa/current_tasks/" ".toa/slack-replies/" ".toa/waiting-for-reply.json" ".toa/current-task.md" ".toa/task-complete.flag")
for entry in "${entries[@]}"; do
  if ! grep -qxF "$entry" "$GITIGNORE" 2>/dev/null; then
    echo "$entry" >> "$GITIGNORE"
  fi
done

echo ""
echo "=== Installation Complete ==="
echo ""
echo "Next steps:"
echo "  1. Edit AGENTS.md with your project's architecture info"
echo "  2. Create tasks in .toa/prd.json (or use the planning prompt)"
echo "  3. Run the framework:"
if [[ "$MODE" == "sequential" ]]; then
  echo "     .toa/scripts/core/loop.sh"
else
  echo "     .toa/scripts/core/parallel.sh"
fi
echo ""
echo "  Configuration: $TARGET_DIR/toa.config.json"
echo "  Tasks:         $TARGET_DIR/.toa/prd.json"
echo "  Knowledge:     $TARGET_DIR/AGENTS.md"
