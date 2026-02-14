# GitHub Copilot Instructions — Team of Agents Framework

## Context

This project uses the Team of Agents (ToA) framework for task-based development.
Check `.toa/current-task.md` for the current task you should be working on.

## Workflow

1. Read `.toa/current-task.md` for task description and acceptance criteria
2. Read `AGENTS.md` for codebase knowledge and conventions
3. Implement the task in a focused, minimal way
4. Run quality checks as specified in `toa.config.json`
5. When done, create the completion flag: `touch .toa/task-complete.flag`

## Rules

- Implement ONLY the current task, do not refactor unrelated code
- Follow conventions documented in AGENTS.md
- Keep changes minimal and focused on the acceptance criteria
- Run all quality checks before marking complete

## Quality Checks

Run these before marking the task complete:
```bash
jq -r '.qualityChecks[]' toa.config.json
```
