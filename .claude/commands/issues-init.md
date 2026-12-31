---
description: Decompose an epic into many linked tracker issues, ready for /task-run
argument-hint: [short description of the epic / broad goal]
---

# /issues-init — decompose an epic into issues

Take a broad goal and fan it out into several **PR-sized issues** in the
configured tracker, linked by dependency, ready for `/task-run`. This is
`/task-init` at _epic_ scale: where `/task-init` brainstorms one task,
`/issues-init` brainstorms the whole thing and files the batch. Specs stay local
and gitignored; issues (and their links) live in the tracker.

Epic description (may be empty — ask if so): **$ARGUMENTS**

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
  Resolve states, labels, and the relation type **by name at runtime** — don't
  hardcode UUIDs (`<mcp_prefix>__list_states` → **"Todo"**;
  `<mcp_prefix>__list_labels` → label IDs). **Grouping + dependency links** are
  tracker-specific — use what yours supports:
  - _Grouping:_ a parent **epic** (Plane `<mcp_prefix>__create_epic`), a parent
    issue or project (Linear), or a **milestone** (GitHub). Skip if none exists.
  - _Dependency links:_ **blocks / blocked-by** relations (Plane
    `<mcp_prefix>__create_work_item_relation`; Linear issue relations). If the
    tracker has no relation type (e.g. GitHub Issues), record each chunk's
    blockers **in its description** instead — `/task-run` still orders by
    file-overlap.

## Steps

1. **Brainstorm at epic altitude.** Invoke `superpowers:brainstorming`, but aim
   one level up: agree on scope (in / out), then **decompose** the epic into
   independent, PR-sized chunks and their dependency order. For each chunk pin
   down: an imperative name, the **type** (`feat`/`fix`/`refactor`/`test`/`docs`/
   `chore`), the **project** it touches, a **code map** (files to touch), a test
   list, and **which sibling chunks block it**. Prefer more small independent
   chunks — disjoint code maps are what let `/task-run` parallelize them.

2. **Write one epic spec** to
   `docs/superpowers/specs/YYYY-MM-DD-<epic>-design.md` (local, gitignored), with
   a section per chunk. Get the user's approval on it (the brainstorming skill's
   normal gate). Each chunk section holds its own code map + test list — those get
   copied into the issue so `/task-run` can read them without opening the spec.

3. **Draft the issue bodies.** For **3+ chunks**, dispatch one drafting agent per
   chunk (`superpowers:dispatching-parallel-agents`, single message) to write that
   chunk's issue description (problem, approach, code map, test list) from the epic
   spec, and **report the text back**. Agents draft only — they do **not** touch
   the tracker. For **≤2 chunks**, draft inline; don't spin up agents for that.

4. **File the batch (you, the parent, do every tracker write):**
   - `obsidian-kanban`: allocate consecutive ids for the epic and every chunk
     up front, so `blocked_by` and epic links can reference them; append the
     chunks' **Todo** cards (not the epic's) in a single edit of the re-read
     board, in dependency order.
   - Create the parent grouping (epic / parent / milestone) named for the goal,
     if the tracker supports one.
   - One work item per chunk: `project` = `project_code` (MCP trackers; on `obsidian-kanban` the note's `project:` is the project label); `state` = **Todo**;
     `labels` = `[project label, type label]`; `name` =
     conventional-commit-style summary; `description` = the drafted body plus a
     pointer to the epic spec section. Link each to the parent grouping.
   - Set **blocks / blocked-by** relations between chunks per the decomposition's
     dependency order (or, on a tracker without relations, leave the in-body
     blocker notes from the Tracker section).

5. **Report** the parent grouping and every issue identifier (e.g.
   `project_code-31 …`), the dependency graph (what blocks what, what's parallel),
   and tell the user to run **`/task-run`** next (or `/task-implement <ids>` to
   hand-pick).

## Guardrails

- **Specs/plans are local-only** (`docs/superpowers/` is gitignored). Never commit
  them; the issue description carries a pointer, nothing more.
- **One chunk ≈ one PR.** Bias toward several small, disjoint issues over one big
  one — that's what makes `/task-run`'s parallel batches possible.
- **The parent centralizes tracker writes.** Drafting agents return text only; you
  create the grouping, issues, and relations.
- **Don't write production code here** — `/issues-init` only plans and files.
- **If the tracker is unreachable** (MCP server down, or the `obsidian-kanban`
  folder not synced to this machine), say so and offer to run
  `/harness-bootstrap` or proceed untracked: write the epic spec now and file the
  issues later.
