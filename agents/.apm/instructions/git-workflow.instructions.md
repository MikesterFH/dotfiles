---
description: One task, one short-lived branch, one worktree, one PR
---

# Git workflow

A repo's own `AGENTS.md`/`CLAUDE.md` overrides these rules.

- **Base branch**: the one the repo's docs name, otherwise the one its latest merged PRs targeted, otherwise the remote's default branch.
- **Start**: `git fetch`, read the open PRs, then branch from `origin/<base>` in a new worktree. If an open PR already covers or touches the same area, tell the user before you start.
- **One task, one branch, one PR.** A follow-up after the merge gets a new branch; a merged branch is finished.
- **Pushing**: when the user wants the work pushed, open a draft PR with the first push, so every remote branch has a PR that states its purpose.
- **Is it merged?** The PR state answers that. After a squash merge `git branch --merged` still lists the branch as unmerged.
- Cleaning up branches, or setting up a repo for this workflow: use the `branch-hygiene` skill.
