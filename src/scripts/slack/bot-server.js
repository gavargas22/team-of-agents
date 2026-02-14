#!/usr/bin/env node
/**
 * bot-server.js — Lightweight Slack bot server for bidirectional comms
 * Uses @slack/bolt with Socket Mode (no public URL needed).
 * Listens for thread replies to agent questions and writes them to disk
 * so ask.sh can read them.
 *
 * Usage: node bot-server.js
 * Requires: SLACK_BOT_TOKEN, SLACK_APP_TOKEN environment variables
 *           (or reads from toa.config.json)
 */

const fs = require("fs");
const path = require("path");

// Find project root by walking up
function findProjectRoot() {
  let dir = process.cwd();
  while (dir !== "/") {
    if (fs.existsSync(path.join(dir, "toa.config.json"))) {
      return dir;
    }
    dir = path.dirname(dir);
  }
  throw new Error("toa.config.json not found");
}

const PROJECT_ROOT = findProjectRoot();
const CONFIG_PATH = path.join(PROJECT_ROOT, "toa.config.json");
const TOA_ROOT = path.join(PROJECT_ROOT, ".toa");
const REPLY_DIR = path.join(TOA_ROOT, "slack-replies");

// Load config
const config = JSON.parse(fs.readFileSync(CONFIG_PATH, "utf8"));
const slackConfig = config.slack || {};

const BOT_TOKEN = process.env.SLACK_BOT_TOKEN || slackConfig.botToken || "";
const APP_TOKEN = process.env.SLACK_APP_TOKEN || slackConfig.appToken || "";

if (!BOT_TOKEN || !APP_TOKEN) {
  console.error(
    "Error: SLACK_BOT_TOKEN and SLACK_APP_TOKEN are required.\n" +
      "Set them as environment variables or in toa.config.json (slack.botToken, slack.appToken)"
  );
  process.exit(1);
}

async function main() {
  // Dynamic import for @slack/bolt
  let App;
  try {
    ({ App } = require("@slack/bolt"));
  } catch {
    console.error(
      "Error: @slack/bolt not installed. Run: npm install @slack/bolt"
    );
    process.exit(1);
  }

  const app = new App({
    token: BOT_TOKEN,
    appToken: APP_TOKEN,
    socketMode: true,
  });

  // Ensure reply directory exists
  fs.mkdirSync(REPLY_DIR, { recursive: true });

  // Listen for messages in threads (replies to agent questions)
  app.message(async ({ message }) => {
    // Only care about thread replies
    if (!message.thread_ts || message.thread_ts === message.ts) {
      return;
    }

    // Ignore bot messages
    if (message.bot_id || message.subtype === "bot_message") {
      return;
    }

    const replyFile = path.join(REPLY_DIR, `${message.thread_ts}.txt`);
    const replyText = message.text || "";

    console.log(
      `[${new Date().toISOString()}] Reply received for thread ${message.thread_ts}: ${replyText}`
    );

    // Write reply to file for ask.sh to pick up
    fs.writeFileSync(replyFile, replyText, "utf8");
  });

  // Start the app
  await app.start();
  console.log(
    `[${new Date().toISOString()}] ToA Slack bot server is running (Socket Mode)`
  );
  console.log(`Reply directory: ${REPLY_DIR}`);
  console.log("Listening for thread replies...");
}

main().catch((err) => {
  console.error("Fatal error:", err);
  process.exit(1);
});
