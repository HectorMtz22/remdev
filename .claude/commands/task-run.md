---
description: Read the tracker backlog, plan a parallel/sequential order, and drive it through /task-implement
argument-hint: [project_code-12 …] or a label (optional; defaults to all Todo issues)
---

# /task-run — run the backlog, auto-ordered

`/task-implement` scaled to the whole backlog. Where `/task-implement` builds the
issues **you** name in the order you give, `/task-run` reads the tracker board,
works out which issues can build **in parallel** and which must go **in
sequence**, shows you that plan, then runs the same worktree → TDD → verify →
review → PR machinery batch by batch. Same engine, plus an ordering layer.

Requested scope (may be empty): **$ARGUMENTS**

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
  Resolve states **by name at runtime** via `<mcp_prefix>__list_states`:
  **"Todo"**, **"In Progress"**, **"In Review"**, **"Done"**. Read dependency
  links via the tracker's relation tool (Plane
  `<mcp_prefix>__list_work_item_relations`; **blocks / blocked-by**). If the
  tracker has no relations, skip that signal and order by file-overlap alone.

## Steps

0. **Sync merged PRs** (`obsidian-kanban` only). Per `.claude/tracker-format.md`
   ("Done ← merged"), move every **In Review** card whose PR has merged to
   **Done** — this is what unblocks dependents.

1. **Resolve the work list.**
   - No args → list work items in the **Todo** state.
   - Args that look like identifiers (`project_code-…`) → fetch those.
   - An arg that names a label → filter Todo issues to it.
   - For each issue, read the description and open the linked local spec under
     `docs/superpowers/` to extract its **code map** (the files it touches).

2. **Build the execution plan from two signals.**
   - **Dependency links** — if A **blocks** B (`obsidian-kanban`: B's
     `blocked_by` lists A), B waits for A. A blocker already **Done** is
     satisfied.
   - **File-overlap** — if two issues' code maps share any file, they can't run
     concurrently.
   - Sequence a pair if **either** signal says they collide; otherwise they can
     share a batch. Topologically sort into ordered **batches**: a batch is a set
     of issues with no unmet blocker and no pairwise file-overlap. Batches run in
     order; issues **within** a batch run in parallel.

3. **Show the plan and get approval.** Lay out the batches, what runs in parallel,
   and **why** each sequenced pair is sequenced (dependency link vs. file-overlap).
   Wait for the user to approve or adjust before dispatching anything.

4. **Execute batch by batch** — reuse `/task-implement`'s mechanics per issue:
   - Move each issue in the batch to **In Progress**; create one worktree each
     (`superpowers:using-git-worktrees`, `<type>/<scope>-<topic>` under
     `.worktrees/`).
   - Dispatch the batch's implementation agents in a **single message**
     (`superpowers:dispatching-parallel-agents` + `subagent-driven-development`),
     each following TDD (red → green → refactor, full suite). Give each its issue +
     spec, worktree path, code map, and "don't touch the main checkout or sibling
     worktrees".
   - **Verify (parent):** inspect each diff and run the full project suite
     (`superpowers:verification-before-completion`).
   - **Code review (parent):** run `superpowers:requesting-code-review` per branch.
     **Report findings grouped by severity (Critical / Important / Minor) and ask
     which to fix — do NOT auto-fix.** Apply only what the user approves, re-review.
   - **Commit + PR (parent):** worktree agents run from the main checkout, so the
     **parent** commits at green points, pushes, and **opens the PR automatically**
     once a branch is verified, green, committed, and clean (no Important+
     findings). Conventional-commit title; record the PR on the issue and move it
     to **In Review** (→ **Done** when the PR merges; on `obsidian-kanban`,
     re-run the step-0 sync before each batch).
   - Start the **next batch** only once the current batch's issues are **Done**
     (merged; on `obsidian-kanban`, the step-0 sync moves them there).

5. **Report a run summary** — issues built, PRs opened, and anything left blocked
   or skipped.

## Guardrails

- **Report review findings; don't auto-fix.** The auto-open-PR gate is the only
  hands-off step; the fix decision always waits for the user.
- **The parent does all commits/PRs and tracker writes** — worktree agents only
  implement and report back.
- **Worktrees always; never commit to the default branch.** Keep a batch's
  parallel agents on **disjoint files** — that's exactly what the plan guarantees.
- **If the tracker is unreachable** (MCP server down, or the `obsidian-kanban`
  folder not synced to this machine), say so and offer to proceed with issue IDs
  the user names (file-overlap-only ordering), run `/harness-bootstrap`, or stop.
