# Project Overview
This project was scaffolded using the `repo-init` skill. 

## Directory Layout
- `llm-context/`: Working memory for LLM agents and people: roadmap, specs, stories, issues, todos, research, hand-off, artifacts, done. See `llm-context/README.md`.

## Verification Steps
TBD

## Content Guidelines
TBD

## Workflow
Plan in `llm-context/` (roadmap, then epics, specs, stories), build stories with `/feature-factory`, then move finished work to `llm-context/done/`. Create a missing `llm-context/` folder with `mkdir -p` plus a short `README.md` when first needed. Only edit `llm-context/` before or after a `/feature-factory --batch` run, never during one.
