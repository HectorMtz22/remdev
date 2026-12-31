# Obsidian Kanban tracker format

Harness-owned (synced): the note, board, and merge-sync formats for
`tracker: obsidian-kanban` in `.claude/tracker.md`. The commands follow them literally.
`PROJ` stands for the configured `project_code`; the folder is `project_id`.
They don't apply to MCP trackers (`plane`, `linear`, `github`).

Issues are plain Markdown in an [Obsidian Kanban](https://github.com/mgmeyers/obsidian-kanban)
board, typically synced between machines with Syncthing. Every worktree reaches
the folder by the same absolute path, so state changes are visible to all agents
at once.

## Issue notes

One note per issue: `<project_id>/PROJ-<n>-<slug>.md` (slug = short kebab-case
topic, e.g. `PROJ-100-range-presets.md`).

- **Next id** = highest `PROJ-<n>` among the folder's filenames + 1, or
  `id_start` if there are none. Never keep a counter file — two offline machines
  would both bump it and Syncthing would conflict.
- The note does **not** record state — the board does (below).

```markdown
---
id: PROJ-100
title: "feat(<project>): add page-range presets"
project: <project>           # the sub-project the work touches
type: feat                   # feat | fix | refactor | test | docs | chore | epic
epic: PROJ-99                # optional: parent epic note id
blocked_by: [PROJ-98]        # optional: ids that must be merged first
spec: docs/superpowers/specs/YYYY-MM-DD-<topic>-design.md
branch:                      # set by /task-implement
pr:                          # PR URL, set when opened
created: YYYY-MM-DD
---

## Problem
## Approach
## Code map
## Tests
```

An **epic** is a note with `type: epic` whose body links its children
(`[[PROJ-101-…]]`); it gets no card on the board.

## The board — `<project_id>/<board>`

**The lane a card sits in is the issue's state — the only place state lives.**
Dragging a card in Obsidian and an agent editing the file are the same operation.
Lanes, in order: `Todo`, `In Progress`, `In Review`, `Done`. Format (Kanban plugin
v2 serializer — keep it byte-compatible):

~~~~markdown
---

kanban-plugin: board

---

## Todo

- [ ] [[PROJ-101-range-presets]] #<project> #feat


## In Progress



## In Review

- [ ] [[PROJ-100-tounicode]] #<project> #fix


## Done

**Complete**
- [x] [[PROJ-98-docs]] #<project> #docs




%% kanban:settings
```
{"kanban-plugin":"board","new-note-folder":"issues/proj"}
```
%%
~~~~

- **Card** = `- [ ] [[<note filename without .md>]] #<project> #<type>`; cards in
  `Done` use `- [x]`. New cards go at the bottom of `Todo`.
- **Move a card** = delete its line from the current lane and append it to the
  end of the target lane's list (flip `[ ]`/`[x]` when entering/leaving `Done`).
  Change only that line; leave the frontmatter, headings, blank lines, and the
  `%% kanban:settings %%` block untouched.
- Cards under an `## Archive` heading (after a `***` line) count as `Done`.
- Re-read the board right before each edit — the user may have dragged cards in
  Obsidian, or Syncthing may have synced a change, since the last read.
- If a `<board name>.sync-conflict-*.md` file appears, stop and ask the user to
  merge it; don't guess.
- **Only the parent agent edits the board** — concurrent edits of one file would
  clobber each other.

## Done ← merged

Nothing closes issues on merge automatically. `/task-implement` and `/task-run`
start by syncing: for every `In Review` card whose note has a `pr:`, run
`gh pr view <pr> --json state -q .state`; `MERGED` → move the card to `Done`.
