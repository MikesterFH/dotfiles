---
name: branch-hygiene
description: Branch inventory and cleanup for a git repo on GitHub or Azure DevOps. Use when the user asks which branches are current, merged or stale, wants branches or worktrees cleaned up, or wants a repo set up for short-lived branches and squash merges.
---

# Branch hygiene

Three branches of work: **audit** (read-only), **clean up** (starts from an audit), **set up a repo** ([SETUP.md](SETUP.md)). Run only what was asked; a question about branches gets an audit.

## Audit

1. `git fetch --prune origin`. If it fails, stop and say so: a verdict on old refs is a guess.
2. Collect branches, worktrees and PRs:

   ```sh
   git for-each-ref --format='%(refname) %(objectname) %(committerdate:short) %(upstream:short) %(upstream:track)' refs/heads refs/remotes/origin
   git worktree list --porcelain
   # GitHub
   gh pr list --state all --limit 1000 --json number,state,isDraft,isCrossRepository,headRefName,headRefOid,baseRefName,mergedAt
   # Azure DevOps
   az repos pr list --status all --top 1000 --query '[].{id:pullRequestId,status:status,draft:isDraft,head:sourceRefName,tip:lastMergeSourceCommit.commitId,base:targetRefName}'
   ```

   If the PR list is unavailable, or comes back as long as its limit, say so and give no `merged` verdict that rests on a missing PR.
3. Give every local and remote branch exactly one verdict, the first that fits:

   | Verdict | Condition |
   |---|---|
   | **permanent** | The default branch, the base of any open or merged PR, a protected branch, or one the repo's docs, CI or deployment name |
   | **active** | Has an open PR |
   | **merged** | The tip is an ancestor of `origin/<default>`, or is contained in the head commit of a merged PR |
   | **reused** | Its PR was merged, but the tip has commits beyond that PR's head commit |
   | **abandoned** | Its PR was closed unmerged |
   | **unclear** | Anything else, such as a branch that never had a PR |

   "Contained" means `git merge-base --is-ancestor <tip> <PR head commit>`. If the PR head commit is missing locally, fetch `refs/pull/<n>/head` (GitHub) or compare the commit IDs. Match PRs by commit, never by name alone: names get reused.

   A branch with no commits of its own may be work that just started. If it is checked out in a worktree and has no merged PR, it is **unclear**.
4. Report a table: branch, where it exists (local, remote, worktree), last commit date, PR, verdict, next step. For a merged PR, name the base it went into: merged into `dev` is not yet in `main`. For **reused** and **unclear**, list the commits that exist nowhere else. The audit is done when every ref from step 2 is in the table.

## Clean up

1. Run the audit. Propose deleting **merged** branches only. The other verdicts are the user's call, branch by branch.
2. Show the exact list, local, remote and worktrees apart, and wait for the user's yes. Remote deletions affect everyone with access, so name them as such.
3. For each confirmed branch, in this order:
   - Worktree: `git worktree remove <path>`. Git refuses when files are modified or untracked; then keep the worktree and its branch and report it. Check ignored files first (`git -C <path> status --short --ignored`): git deletes those without asking. Anything beyond rebuildable output, such as a `.env`, needs the user's yes.
   - Local: `git update-ref -d refs/heads/<branch> <audited commit>`, only when no worktree has it checked out. `git branch -d` refuses squash-merged branches; this deletes only if the tip is still the audited one.
   - Remote: `git push --force-with-lease=refs/heads/<branch>:<audited commit> origin :refs/heads/<branch>`, which fails if someone pushed since the audit.
4. Report what was deleted, each with its commit ID (`git branch <name> <commit>` brings it back), and what was kept and why.
