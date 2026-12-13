# llm-context

Working memory for people and AI assistants on this project. Plain Markdown, one folder per kind of document, readable by any assistant (Claude Code, Devin, Copilot, Gemini, Cursor).

## Flow

`brainstorm/` and `research/` feed `roadmap/`, which breaks into epics, then `specs/`, then `stories/`. Stories are built with `/feature-factory`. Finished work moves to `done/`.

## Core folders

| Folder | Holds |
|---|---|
| `roadmap/` | `ROADMAP.md`, `epics/`, generated `batches/`, `out-of-scope/` |
| `specs/` | One spec per epic: problem, solution, decisions, test seam |
| `stories/` | `<epic-slug>/NN-slug.md`: the unit handed to the factory |
| `issues/` | Raw intake: bugs, requests, problems found |
| `todos/` | Checklists and follow-ups, including accepted gaps owed after a run |
| `research/` | Cited findings from reading docs, APIs, competitors |
| `brainstorm/` | Early ideas and requirements |
| `hand-off/` | Session hand-off notes for the next session |
| `artifacts/` | Evidence and inputs: screenshots, UI check results, sample data |
| `done/` | Archived epics, specs and stories, by `done/<epic-slug>/` |

## Rules

1. Any other folder is created the first time it is needed (`mkdir -p`) with a short `README.md`. If it becomes a habit, add it to the table above.
2. Move finished work to `done/`; do not delete it.
3. Edit `llm-context/` only before or after a `/feature-factory --batch` run, never during one: batch mode needs a clean git tree.
4. Do not store secrets or real personal data here.
