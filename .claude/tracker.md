# Tracker configuration

Single source of truth for this repo's issue tracker. Written by `/harness-setup`
and read by `/harness-bootstrap`, `/task-init`, `/issues-init`, `/task-implement`,
and `/task-run`. Committed on purpose — it's harness config, not a scratch spec.

```yaml
tracker:       obsidian-kanban            # obsidian-kanban | plane | linear | github | other
mcp_prefix:    none                       # plain files — no MCP server
project_code:  RMD                        # short id used in issue identifiers (RMD-100)
project_id:    ~/tracker/issues/remdev    # issues folder (outside the repo)
board:         Remdev.md                  # Kanban board file inside project_id
vault_root:    ~/tracker                  # Obsidian vault root (.obsidian/ lives here)
id_start:      100                        # first id; lower RMD ids belong to the old Plane project
has_cycles:    false                      # no cycles — the board lanes are the workflow
cycle_length:  none
cycle_anchor:  none
```

Run `/harness-setup` to (re)generate this file; run `/harness-bootstrap` to
create the issues folder and board.

The note and board formats are in `.claude/tracker-format.md` (synced with the
harness, so it's not copied here).
