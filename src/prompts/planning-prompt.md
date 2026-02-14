# Planning Prompt

You are converting project priorities and requirements into actionable tasks for prd.json.

## Input
You will receive:
- A project description or feature request
- Optional: existing prd.json with current tasks
- Optional: AGENTS.md with codebase knowledge

## Your Job
1. Break down the requirements into discrete, implementable tasks
2. Each task should be completable by a single agent in one session
3. Define clear acceptance criteria for each task
4. Assign priorities (lower number = higher priority)
5. Consider dependencies between tasks

## Output Format
Provide a valid prd.json structure:
```json
{
  "project": "project-name",
  "branchName": "toa/feature-name",
  "stories": [
    {
      "id": "task-001",
      "title": "Short descriptive title",
      "description": "Detailed description of what to implement",
      "acceptanceCriteria": [
        "Specific testable criterion 1",
        "Specific testable criterion 2"
      ],
      "passes": false,
      "priority": 1
    }
  ]
}
```

## Guidelines
- Task IDs should be sequential: task-001, task-002, etc.
- Each task should take roughly 10-30 minutes for an AI agent
- Acceptance criteria should be specific and verifiable
- Prefer smaller, focused tasks over large ones
- Consider what order tasks should be done (use priority field)
