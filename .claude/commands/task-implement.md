---
description: Implement tracker issue(s) in worktrees with parallel agents, TDD, review, and PR
argument-hint: [project_code-12 project_code-13 …] (optional; lists Todo issues if omitted)
---

# /task-implement — implement issue(s)

Take one or more issues from the configured tracker and drive them through the back half of
the harness (see `HARNESS.md`): `worktree → TDD → verify → review → PR`. Always
use worktrees, always use superpowers, always conventional commits. Multiple
issues run as **parallel agents**, one worktree each.

Requested issues (may be empty): **$ARGUMENTS**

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
  **"Todo"**, **"In Progress"**, **"In Review"**, **"Done"**. If your tracker
  lacks one (e.g. Plane has no **"In Review"**), create it once before running
  this command.

## Steps

0. **Sync merged PRs** (`obsidian-kanban` only). Per `.claude/tracker-format.md`
   ("Done ← merged"), move every **In Review** card whose PR has merged to
   **Done**.

1. **Resolve the work list.**
   - If issue identifiers were passed, fetch each by identifier.
   - If none were passed, list work items filtered to the **Todo** state, show
     them, and ask the user which to implement.
   - For each issue read the description and open the linked local spec under
     `docs/superpowers/` — that's the contract.

2. **Move each issue to In Progress** (MCP: `state` = the In Progress id; `obsidian-kanban`: move the card to the **In Progress** lane).

3. **One worktree per issue.** Use `superpowers:using-git-worktrees`. Branch
   name = `<type>/<scope>-<topic>` from the issue's type + project labels, e.g.
   `feat/<project>-range-presets`; record it on the issue. Worktrees go under
   `.worktrees/` (gitignored).

4. **Dispatch implementation agents.**
   - Use `superpowers:subagent-driven-development`; each subagent follows
     `superpowers:test-driven-development` (red → green → refactor, full suite).
   - **More than one issue → `superpowers:dispatching-parallel-agents`**: dispatch
     all agents in a **single message** so they run concurrently, one per
     worktree. Only parallelize issues that touch **disjoint files**; if two
     issues overlap a module, sequence them instead.
   - Give each agent: its issue + spec, its worktree path, the code map, "do not
     touch the main checkout or sibling worktrees", and "report back briefly".

5. **Verify (parent).** For each branch run
   `superpowers:verification-before-completion`: inspect the diff and run the
   full project suite. Confirm real green output before continuing.

6. **Code review (parent).** Run `superpowers:requesting-code-review` per branch.
   **Report findings to the user grouped by severity (Critical / Important /
   Minor) and ask which to fix — do NOT auto-fix.** Apply only what the user
   approves, then re-review.

7. **PR + close out — automatic.** As soon as a branch is **verified, green,
   committed, and clean** (no Important+ findings outstanding, full suite
   passing, working tree clean), **open its PR without waiting to be asked**:
   - Push the branch and open a PR with a conventional-commit title
     (`<type>(<scope>): …`), one feature per PR.
   - Record the PR URL on the issue and move it to **In Review** (the PR is
     open, not merged). It moves to **Done** when the PR merges (on
     `obsidian-kanban`, via the step-0 sync on the next run, or by hand).
   - The auto-open gate is the *only* thing that's hands-off: you still
     **report review findings and wait for the user to choose fixes** (step 6)
     before a branch counts as verified.

## Guardrails

- **Branch off the default branch; never commit to it.** Commit at green points
  so the branch is PR-ready, then **open the PR automatically** once it's
  verified, green, committed, and clean (step 7) — no need to ask. (Fix decisions
  in step 6 still wait for the user.)
- **Worktrees always** — implementation never happens in the main checkout.
- `.worktrees/` and `docs/superpowers/` are gitignored; never `git add` them.
- Keep parallel agents on disjoint files; sequence anything that overlaps.
- **The parent does every tracker write.** Agents never edit the tracker (on
  `obsidian-kanban`, concurrent edits of the board file would clobber each other).
