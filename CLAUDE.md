# CLAUDE.md

Guidance for Claude Code working in this repo. Read this first, then
[`HARNESS.md`](HARNESS.md) for the day-to-day TDD + agent workflow.

## What this is

`remdev` is a **multi-project repo** of macOS live-wallpaper tooling. Each
top-level directory is a self-contained project with its own build script.
There is no shared package — keep projects independent.

| Project | What | Stack | Tests |
|---|---|---|---|
| [`LiveWallpaper/`](LiveWallpaper/) | Menu-bar app that sets a live video as the desktop wallpaper | Swift (`swiftc`, shell build) | build + `swift test` |
| [`LiveLockscreen/`](LiveLockscreen/) | `.saver` bundle that plays a live video on the macOS lock screen | Swift (`swiftc`, shell build) | build only |
| `replace-wallpaper.sh` | Standalone helper script for wallpaper swapping | bash | none |

`LiveWallpaper/build.sh` embeds the `LiveLockscreen.saver` bundle (it calls
`LiveLockscreen/build.sh` first), so building `LiveWallpaper` also verifies
`LiveLockscreen`. When the saver changes, bump `CFBundleVersion` in
`LiveLockscreen/Resources/Info.plist`, or installed copies won't be upgraded.

## Core principles

1. **Simplest thing that works.** Prefer the smallest change that satisfies the
   test. No speculative abstraction, no new dependency without a reason.
2. **TDD, always.** Red → green → refactor. New behavior starts with a failing
   test. See [`HARNESS.md`](HARNESS.md).
3. **Verify before claiming done.** Run the tests (or the actual command) and
   report real output. Never say "done" on an unrun change.
4. **Keep projects isolated.** Don't reach across project boundaries or add a
   root-level dependency.
5. **Match the surrounding code** — naming, comment density, idioms.

## Per-project commands

```bash
# LiveWallpaper (also builds LiveLockscreen)
bash LiveWallpaper/build.sh            # build
(cd LiveWallpaper && swift test)       # test; needs Xcode, not just the Command Line Tools
open LiveWallpaper/build/LiveWallpaper.app   # run

# LiveLockscreen
bash LiveLockscreen/build.sh               # build the .saver bundle
bash LiveLockscreen/install.sh video.mp4   # build, embed the video, install into ~/Library/Screen Savers
```

The tests cover the source files listed in `LiveWallpaper/Package.swift`; add new
testable files there. `AppDelegate` is outside the test target.

## Conventions

- **Commits:** [Conventional Commits](https://www.conventionalcommits.org/),
  scoped per project: `feat(<project>): …`, `fix(<project>): …`,
  `test(<project>): …`, `chore: …`. One project per commit where possible.
- **PRs:** one feature per PR; opened once the branch is verified, green,
  committed, and clean (see [`HARNESS.md`](HARNESS.md)). Code-review *fixes* wait
  for the user.
- **Branch off the default branch first — never commit to it directly.** Commit
  at green points so the branch is PR-ready.

<!-- HARNESS:BEGIN -->
<!-- Managed by the harness; `harness sync pull` replaces this block. Keep your
     project-specific content above this marker. -->
## Workflow & agents

The full loop (brainstorm → spec → issue(s) → worktree → TDD → verify → review →
PR) lives in [`HARNESS.md`](HARNESS.md) and [`AGENTS.md`](AGENTS.md), wrapped by
four commands — a planning pair, **`/task-init`** (one task → issue(s)) and
**`/issues-init`** (one epic → many linked issues), and a building pair,
**`/task-implement`** (issues you name → PRs) and **`/task-run`** (the whole
backlog, auto-ordered → PRs). Key rules:

- **Always use superpowers.** Invoke the named skill at each stage
  (`brainstorming`, `using-git-worktrees`, `test-driven-development`,
  `dispatching-parallel-agents`, `verification-before-completion`,
  `requesting-code-review`). **Report findings, don't auto-fix.**
- **Specs and plans are local-only** under `docs/superpowers/` (gitignored).
  **Never commit them.** The committed record is the code + PR.
- **Issues live in the tracker** (configured in `.claude/tracker.md` — run `/harness-setup` to create it) — project
  `project_code`. Each issue gets a project label and a type label
  (`feat`/`fix`/`refactor`/`test`/`docs`/`chore`); states go
  `Todo → In Progress → In Review (PR open) → Done (merged)`. Not in the repo:
  by default an Obsidian Kanban board of notes in a folder outside it.
- **Always use worktrees** under `.worktrees/` (gitignored) for implementation;
  never work in the main checkout. Multiple issues run as parallel agents, one
  worktree each.
- **Conventional commits always**, scoped per sub-project.
<!-- HARNESS:END -->
