# Set up a repo

Goal: one permanent branch, short-lived branches, squash merges, and a host that deletes merged branches and enforces all of it. These settings affect everyone who uses the repo: read the current state, show the changes, and apply them after the user's yes.

## 1. Dissolve a second permanent branch first

If a branch such as `dev` lives beside the default branch:

1. Find everything that depends on it: CI triggers, deployments, flake inputs, submodules, docs, other repos, open PRs.
2. Merge it into the default branch with a **merge commit**. A squash would leave every branch cut from it in conflict with the default branch.
3. Move the dependents and the open PRs (`gh pr edit <n> --base <default>`) over, then delete the branch after the user's yes.

Automatic deletion stays off until this is done: the host would delete `dev` when its PR merges. If the user keeps the branch, protect it against deletion and keep merge commits allowed for its PRs.

## 2. Host settings

**GitHub**

```sh
gh repo edit --enable-squash-merge --enable-merge-commit=false --enable-rebase-merge=false --delete-branch-on-merge
gh api 'repos/{owner}/{repo}/rulesets'   # existing rules, before adding one
```

Add a ruleset for the default branch: no deletion, no force push, PR required, and the CI checks that run on every PR as required checks. Required approvals stay at 0 in a one-person repo, since nobody can approve their own PR. Private repos on the Free plan have no rulesets; say so if the API answers 403.

**Azure DevOps**

```sh
az repos policy merge-strategy create --repository-id <id> --branch <default> --blocking true --enabled true --allow-squash true
az repos policy build create --help      # CI as a required check
```

Azure DevOps has no repo-wide automatic deletion: set it per PR with `az repos pr update --id <n> --squash true --delete-source-branch true`.

## 3. Repo docs

Write into the repo's `AGENTS.md` only what differs from the global git workflow instruction, such as another base branch or how a release is cut.

Done when the settings, read back from the host, match what the user approved.
