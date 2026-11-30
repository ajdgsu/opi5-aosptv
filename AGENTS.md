# Orange Pi 5 Android TV build rules

- Build Android, the kernel, and related components with `-j26`.
- The hardware target is Orange Pi 5 v1.2 with 8 GB RAM.  The legacy upstream
  source directories named `opi5_pro` are not the product identity.
- Always package `rk3588s-orangepi-5.dtb`.
- With `CONFIG_MODVERSIONS`, package boot and vendor from the same kernel/module
  build and never deploy a rebuilt kernel with stale modules.
- Keep all build output and temporary files below this repository; do not use
  `/tmp` for large or compiler-generated data.
- For incremental work follow `docs/DEV-LOOP.md` and push the artifact instead
  of rebuilding the image. A full build is required only when the build graph
  changes (product configuration, `Android.bp`/`Android.mk`, added or removed
  modules, board/variant switch).
- OSS builds contain neither GApps nor Widevine. Custom builds require
  user-supplied GApps; Widevine L3 is required only when explicitly enabled.
- Flicky is an F-Droid store client designed for Android TV, not a media
  player. Keep that role accurate in product and release documentation.
- Derive user-visible device defaults from the canonical product model. Do not
  add tests whose only purpose is to lock the current display-name string.
- Keep user-specific customization manifests and defaults below the ignored
  `local/customization` directory. Public files must not assume how or where
  those inputs are hosted.
- Every build requires the ignored `config/adb/adbkey.pub`.  Never read, copy,
  commit, or package the corresponding private `adbkey`.
- On the Orange Pi 5, keep USB-C in host-capable mode and use Ethernet ADB. The
  Plus has a dedicated USB-C port and serves ADB over a USB gadget on it, so
  using that port as a host there costs adb until reboot.
- Do not add timing-based workarounds without explicit user approval.
- Do not flash physical media automatically.  Generate an exact guarded
  `pkexec` command and wait for the user to run it.
- Validate the first boot of a new product/profile identity with metadata and
  userdata cleared together.  The flasher must never silently preserve data
  partitions whose filesystems it cannot recognize.

<!-- BEGIN BEADS INTEGRATION v:1 profile:minimal hash:46cd31e7 -->
## Beads Issue Tracker

This project uses **bd (beads)** for issue tracking. Run `bd prime` to see full workflow context and commands.

### Quick Reference

```bash
bd ready              # Find available work
bd show <id>          # View issue details
bd update <id> --claim  # Claim work
bd close <id>         # Complete work
```

### Rules

- Use `bd` for ALL task tracking — do NOT use TodoWrite, TaskCreate, or markdown TODO lists
- Run `bd prime` for detailed command reference and session close protocol
- Use `bd remember` for persistent knowledge — do NOT use MEMORY.md files

**Architecture in one line:** issues live in a local Dolt DB; sync uses `refs/dolt/data` on your git remote; `.beads/issues.jsonl` is a passive export. See https://github.com/gastownhall/beads/blob/main/docs/core-concepts/sync-concepts.md for details and anti-patterns.

## Agent Context Profiles

The managed Beads block is task-tracking guidance, not permission to override repository, user, or orchestrator instructions.

- **Conservative (default)**: Use `bd` for task tracking. Do not run git commits, git pushes, or Dolt remote sync unless explicitly asked. At handoff, report changed files, validation, and suggested next commands.
- **Minimal**: Keep tool instruction files as pointers to `bd prime`; use the same conservative git policy unless active instructions say otherwise.
- **Team-maintainer**: Only when the repository explicitly opts in, agents may close beads, run quality gates, commit, and push as part of session close. A current "do not commit" or "do not push" instruction still wins.

## Session Completion

This protocol applies when ending a Beads implementation workflow. It is subordinate to explicit user, repository, and orchestrator instructions.

1. **File issues for remaining work** - Create beads for anything that needs follow-up
2. **Run quality gates** (if code changed) - Tests, linters, builds
3. **Update issue status** - Close finished work, update in-progress items
4. **Handle git/sync by active profile**:
   ```bash
   # Conservative/minimal/default: report status and proposed commands; wait for approval.
   git status

   # Team-maintainer opt-in only, unless current instructions forbid it:
   git pull --rebase
   bd dolt push
   git push
   git status
   ```
5. **Hand off** - Summarize changes, validation, issue status, and any blocked sync/commit/push step

**Critical rules:**
- Explicit user or orchestrator instructions override this Beads block.
- Do not commit or push without clear authority from the active profile or the current user request.
- If a required sync or push is blocked, stop and report the exact command and error.
<!-- END BEADS INTEGRATION -->

<!-- BEGIN BEADS CODEX SETUP: generated by bd setup codex -->
## Beads Issue Tracker

Use Beads (`bd`) for durable task tracking in repositories that include it. Use the `beads` skill at `.agents/skills/beads/SKILL.md` (project install) or `~/.agents/skills/beads/SKILL.md` (global install) for Beads workflow guidance, then use the `bd` CLI for issue operations.

### Quick Reference

```bash
bd ready                # Find available work
bd show <id>            # View issue details
bd update <id> --claim  # Claim work
bd close <id>           # Complete work
bd prime                # Refresh Beads context
```

### Rules

- Use `bd` for all task tracking; do not create markdown TODO lists.
- Run `bd prime` when Beads context is missing or stale. Codex 0.129.0+ can load Beads context automatically through native hooks; use `/hooks` to inspect or toggle them.
- Keep persistent project memory in Beads via `bd remember`; do not create ad hoc memory files.

**Architecture in one line:** issues live in a local Dolt DB; sync uses `refs/dolt/data` on your git remote; `.beads/issues.jsonl` is a passive export. See https://github.com/gastownhall/beads/blob/main/docs/core-concepts/sync-concepts.md for details and anti-patterns.
<!-- END BEADS CODEX SETUP -->
