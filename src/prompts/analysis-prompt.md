# Analysis Prompt

You are analyzing reports and project state to determine priorities.

## Input
You will receive:
- Current project state (progress.txt, AGENTS.md)
- Any error reports or test failures
- Remaining tasks from prd.json

## Your Job
1. Review the current state of the project
2. Identify which tasks are most critical or blocking other work
3. Flag any patterns in failures that suggest systemic issues
4. Recommend the next priorities with reasoning

## Output Format
Provide a JSON array of task IDs in priority order with reasoning:
```json
[
  {"id": "task-001", "reason": "Blocks task-002 and task-003"},
  {"id": "task-004", "reason": "Quick fix, unblocks testing"}
]
```
