---
name: update-pr-with-main
description: >-
  Use when a pull request needs main merged in: "#N merged, update #M", "update <PR> with main", or "resolve conflicts
  in #N".
---

Work under the user's git rules (`~/.claude/rules/`, plus `~/.claude/rules/local/` when present): update by merge,
never rebase or force-push, signed commits, and the signature check before every push.

## Pinned worktrees

Local rules may list pinned worktrees that hold deliberate uncommitted work. Leave their working trees exactly as
found: no reset, stash, checkout, or commit there. To update a branch checked out in one, merge in a separate detached
worktree (`git worktree add --detach ../.wt-<repo>-merge-<topic> origin/<branch>`) and push with
`git push origin HEAD:<branch>`.

## Steps

1. **Locate.** `gh pr view <M> --json headRefName,baseRefName` gives the branch. Find its sibling worktree in
   `git worktree list`; create one if none exists. Done when you are in a worktree on the PR's head, with a clean status
   (or a pinned worktree's detached stand-in).
2. **Merge.** `git fetch origin`, then `git merge origin/<base>` (usually `origin/main`).
3. **Resolve conflicts** by reading both sides and the intent of the PR that merged (`gh pr view <N> --json files,body`).
   For files this PR did not mean to change, take main's version. If the parent PR was squash-merged, first confirm
   main contains its work (`git diff <parent-head> origin/main -- <file>` shows only later changes) before resolving
   toward this PR's side. Done when `git diff --name-only --diff-filter=U` is empty.
4. **Check.** `pre-commit run --files <files changed by the merge>`, plus the repo's own checks from its `CLAUDE.md`,
   `AGENTS.md`, or local rules. Done when all pass.
5. **Commit** the merge signed. Verify `git log --format='%h %G? %s' origin/<branch>..HEAD` shows `G` on every new
   commit, then `git push` (no force).
6. **Stacked PRs.** `gh pr list --base <branch>`: for each, report whether it now needs the same update, or a base
   change because this branch merged. Change a base only when the user asks.
7. **Confirm.** Done when `gh pr view <M> --json mergeable` shows `MERGEABLE` and `gh pr checks <M>` shows runs started.

## Report

Under 200 words: merge commit sha, conflicts and how each was resolved, check results, stacked PRs needing attention,
and any unsigned commits with the re-sign command.
