#!/usr/bin/env bash
# notify.sh — Send Slack messages (webhook or bot mode)
set -euo pipefail

# Only source config if not already loaded
if [[ -z "${TOA_CONFIG:-}" ]]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  source "$SCRIPT_DIR/../utils/config.sh"
fi

# Send a Slack notification
# Usage: slack_notify <event_type> <message>
slack_notify() {
  local event_type="$1"
  local message="$2"

  # Check if Slack is enabled
  local enabled
  enabled="$(config_get_default '.slack.enabled' 'false')"
  if [[ "$enabled" != "true" ]]; then
    return 0
  fi

  # Check if this event type should trigger a notification
  local should_notify
  should_notify="$(jq -r --arg event "$event_type" \
    '.slack.notifyOn // [] | if (. | length) == 0 then "true" else (map(select(. == $event)) | length > 0 | tostring) end' \
    "$TOA_CONFIG" 2>/dev/null)" || should_notify="true"

  if [[ "$should_notify" != "true" ]]; then
    return 0
  fi

  local slack_mode
  slack_mode="$(config_get_default '.slack.mode' 'webhook')"

  case "$slack_mode" in
    webhook)
      _notify_webhook "$event_type" "$message"
      ;;
    bot)
      _notify_bot "$event_type" "$message"
      ;;
    *)
      echo "Warning: Unknown Slack mode '$slack_mode'" >&2
      return 1
      ;;
  esac
}

# Send via webhook
_notify_webhook() {
  local event_type="$1"
  local message="$2"

  local webhook_url
  webhook_url="$(config_get '.slack.webhookUrl' 2>/dev/null)" || true

  if [[ -z "$webhook_url" ]]; then
    echo "Warning: Slack webhook URL not configured" >&2
    return 1
  fi

  local icon
  case "$event_type" in
    taskComplete)   icon=":white_check_mark:" ;;
    taskFailed)     icon=":x:" ;;
    allComplete)    icon=":tada:" ;;
    questionAsked)  icon=":question:" ;;
    iterationStart) icon=":arrows_counterclockwise:" ;;
    taskReady)      icon=":hammer:" ;;
    *)              icon=":robot_face:" ;;
  esac

  local payload
  payload="$(jq -n --arg text "$icon *[ToA]* $message" '{"text": $text}')"

  curl -s -X POST \
    -H 'Content-type: application/json' \
    --data "$payload" \
    "$webhook_url" >/dev/null 2>&1 || {
      echo "Warning: Failed to send Slack webhook" >&2
      return 1
    }
}

# Send via Slack Bot API
_notify_bot() {
  local event_type="$1"
  local message="$2"

  local bot_token channel_id
  bot_token="$(config_get '.slack.botToken' 2>/dev/null)" || true
  channel_id="$(config_get '.slack.channelId' 2>/dev/null)" || true

  if [[ -z "$bot_token" || -z "$channel_id" ]]; then
    echo "Warning: Slack bot token or channel ID not configured" >&2
    return 1
  fi

  local icon
  case "$event_type" in
    taskComplete)   icon=":white_check_mark:" ;;
    taskFailed)     icon=":x:" ;;
    allComplete)    icon=":tada:" ;;
    questionAsked)  icon=":question:" ;;
    iterationStart) icon=":arrows_counterclockwise:" ;;
    taskReady)      icon=":hammer:" ;;
    *)              icon=":robot_face:" ;;
  esac

  curl -s -X POST \
    -H "Authorization: Bearer $bot_token" \
    -H 'Content-type: application/json' \
    --data "$(jq -n \
      --arg channel "$channel_id" \
      --arg text "$icon *[ToA]* $message" \
      '{"channel": $channel, "text": $text}')" \
    "https://slack.com/api/chat.postMessage" >/dev/null 2>&1 || {
      echo "Warning: Failed to send Slack bot message" >&2
      return 1
    }
}

# Run only if executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  event="${1:?event_type required (taskComplete|taskFailed|allComplete|iterationStart)}"
  message="${2:?message required}"
  slack_notify "$event" "$message"
fi
