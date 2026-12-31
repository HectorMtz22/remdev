---
description: Brainstorm a new task, write a local spec, and file issue(s) in the tracker
argument-hint: [short description of the task]
---

# /task-init — start a new task

Turn an idea into a local spec and one or more issues in the configured tracker, ready for
`/task-implement`. This is the front half of the harness (see `HARNESS.md`):
`brainstorm → spec → issue(s)`. Issues live in the tracker; specs/plans stay
local and gitignored.

Task description (may be empty — ask if so): **$ARGUMENTS**

## Tracker

Read `.claude/tracker.md` (written by `/harness-setup`). If the file is missing,
tell the user to run `/harness-setup` first. Its `tracker:` value decides how
every tracker step below is carried out:

- **`obsidian-kanban`** (the default): plain Markdown files, no MCP server.
  Follow `.claude/tracker-format.md` (*Issue notes*, *The board*, *Done ← merged*)
  exactly. The tracker steps map to:
  - _find / list issues_: open the `<project_code>-<n>-*.md` notes in
    `project_id`; "issues in state X" = the cards in the board's X lane.
  - _create an issue_: write a note (next id = highest existing + 1, or
    `id_start`); project and type labels go in its `project` / `type`
    frontmatter; then add its card at the bottom of the **Todo** lane.
  - _move an issue to a state_: move its card to that lane.
  - _link dependencies_: `blocked_by: [...]` in the dependent note.
    _Group under an epic_: a `type: epic` note linking its children (no card);
    each child sets `epic:`.
  - _record the branch / PR_: the note's `branch:` / `pr:`.
  - If the issues folder or board is missing (e.g. not synced to this machine
    yet), offer to run `/harness-bootstrap`.
- **MCP trackers** (`plane`, `linear`, `github`, …): use the tools under
  `mcp_prefix`, with project = `project_code` (pass `project_id` to tools that
  need it).
  Resolve states and labels **by name at runtime** — don't hardcode UUIDs:
  - `<mcp_prefix>__list_states` → pick the state named **"Todo"**.
  - `<mcp_prefix>__list_labels` → map label names to IDs.

## Steps

1. **Brainstorm.** Invoke `superpowers:brainstorming` and design the change with
   the user. Do not skip this even if the task seems small — the spec can be
   short. The brainstorming skill writes the spec to
   `docs/superpowers/specs/YYYY-MM-DD-<topic>-design.md` (local, gitignored) and
   gets the user's approval. Let it run its full flow.

2. **Plan into PR-sized chunks.** If the spec is bigger than one PR, use
   `superpowers:writing-plans` and split it into independent, PR-sized chunks —
   one issue each (this is what lets `/task-implement` run them in parallel). A
   single-PR task is just one issue.

3. **Determine labels per issue:**
   - **Project label** = the sub-project the work touches. If the right project
     label does not exist yet (new sub-project), create it. If the work spans
     projects, ask the user which project the issue belongs to.
   - **Type label** = the conventional-commit type the chunk will land as
     (`feat`, `fix`, `refactor`, `test`, `docs`, `chore`).

4. **Create the issue(s):**
   - `project`: the configured project (`project_code`), MCP trackers only; on `obsidian-kanban` the note's `project:` is the project label.
   - `name`: imperative, conventional-commit-style summary, e.g.
     `feat(<project>): add page-range presets`.
   - `state`: **Todo**.
   - `labels`: `[project label, type label]` (MCP: their ids).
   - `obsidian-kanban`: this is a note plus a **Todo** card, per the Tracker
     section; `spec:` carries the local spec filename.
   - `description`: problem, chosen approach, code map (files to touch), test
     list, and the local spec filename (`docs/superpowers/specs/...`). Keep it
     tight — the spec is the contract.

5. **Report** each created issue's identifier (e.g. `project_code-12`) and tell
   the user they can run `/task-implement project_code-12 …` next.

## Guardrails

- Specs/plans are **local-only** (`docs/superpowers/` is gitignored). Never
  commit them and never put them anywhere but the issue description as a pointer.
- One issue ≈ one PR. Prefer several small independent issues over one large one
  so implementation can parallelize.
- Don't write production code here — `/task-init` only plans and files issues.
