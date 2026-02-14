# CLAUDE.md — Instructions for Claude Code

## Context

This project uses the Team of Agents (ToA) framework for automated task execution.
You are operating as a coding agent within this framework.

## Workflow

1. You will receive a task with a description and acceptance criteria
2. Implement the task in a focused, minimal way
3. Run quality checks as specified in toa.config.json
4. Keep your changes atomic and well-committed

## Rules

- Read AGENTS.md before starting — it contains codebase knowledge from previous work
- Implement ONLY the task you are given, do not refactor unrelated code
- Run all quality checks before considering the task complete
- If you discover important codebase knowledge, note it so it can be added to AGENTS.md
- Write clear, atomic commit messages prefixed with the task ID
- Keep changes minimal and focused on the acceptance criteria

## Quality Checks

Run the quality checks defined in `toa.config.json` before finishing:
```bash
jq -r '.qualityChecks[]' toa.config.json
```

## File Structure

- `.toa/prd.json` — Task definitions and status
- `.toa/progress.txt` — Append-only log of work done
- `.toa/prompts/` — Prompt templates used by the framework
- `AGENTS.md` — Shared knowledge base (read and update this)
