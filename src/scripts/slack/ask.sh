#!/usr/bin/env bash
# ask.sh — Ask question via Slack, wait for reply (bot mode)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../utils/config.sh"

REPLY_DIR="$TOA_ROOT/slack-replies"
WAITING_FILE="$TOA_ROOT/waiting-for-reply.json"
DEFAULT_TIMEOUT=300  # 5 minutes

# Ask a question via Slack and wait for a reply
# Usage: slack_ask <question> [timeout_seconds] [default_answer]
slack_ask() {
  local question="$1"
  local timeout="${2:-$DEFAULT_TIMEOUT}"
  local default_answer="${3:-}"

  local slack_mode
  slack_mode="$(config_get_default '.slack.mode' 'webhook')"

  if [[ "$slack_mode" != "bot" ]]; then
    echo "Warning: Slack ask requires bot mode (current mode: $slack_mode)" >&2
    if [[ -n "$default_answer" ]]; then
      echo "$default_answer"
      return 0
    fi
    return 1
  fi

  local bot_token channel_id
  bot_token="$(config_get '.slack.botToken' 2>/dev/null)" || true
  channel_id="$(config_get '.slack.channelId' 2>/dev/null)" || true

  if [[ -z "$bot_token" || -z "$channel_id" ]]; then
    echo "Warning: Slack bot token or channel ID not configured" >&2
    if [[ -n "$default_answer" ]]; then
      echo "$default_answer"
      return 0
    fi
    return 1
  fi

  # Post the question to Slack
  local response
  response="$(curl -s -X POST \
    -H "Authorization: Bearer $bot_token" \
    -H 'Content-type: application/json' \
    --data "$(jq -n \
      --arg channel "$channel_id" \
      --arg text ":question: *[ToA Question]* $question" \
      '{"channel": $channel, "text": $text}')" \
    "https://slack.com/api/chat.postMessage")"

  local message_ts
  message_ts="$(echo "$response" | jq -r '.ts // empty')"

  if [[ -z "$message_ts" ]]; then
    echo "Warning: Failed to post question to Slack" >&2
    if [[ -n "$default_answer" ]]; then
      echo "$default_answer"
      return 0
    fi
    return 1
  fi

  # Write waiting context
  mkdir -p "$TOA_ROOT"
  jq -n \
    --arg question "$question" \
    --arg ts "$message_ts" \
    --arg channel "$channel_id" \
    --arg timeout "$timeout" \
    '{"question": $question, "message_ts": $ts, "channel": $channel, "timeout": ($timeout | tonumber)}' \
    > "$WAITING_FILE"

  echo "Question posted to Slack (ts: $message_ts). Waiting for reply..." >&2

  # Wait for reply file from bot-server.js
  mkdir -p "$REPLY_DIR"
  local reply_file="$REPLY_DIR/${message_ts}.txt"
  local elapsed=0

  while [[ ! -f "$reply_file" ]] && [[ $elapsed -lt $timeout ]]; do
    sleep 2
    elapsed=$((elapsed + 2))
  done

  # Clean up waiting file
  rm -f "$WAITING_FILE"

  if [[ -f "$reply_file" ]]; then
    local reply
    reply="$(cat "$reply_file")"
    rm -f "$reply_file"
    echo "$reply"
    return 0
  fi

  # Timeout
  echo "Warning: Timed out waiting for Slack reply after ${timeout}s" >&2
  if [[ -n "$default_answer" ]]; then
    echo "$default_answer"
    return 0
  fi
  return 1
}

# Run only if executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  question="${1:?question required}"
  timeout="${2:-$DEFAULT_TIMEOUT}"
  default="${3:-}"
  slack_ask "$question" "$timeout" "$default"
fi
