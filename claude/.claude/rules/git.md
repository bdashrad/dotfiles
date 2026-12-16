# Git

* Do all work in a sibling worktree, `../.wt-<repo>-<topic>`, created from the base branch, in every project, even for
  small changes. Unless the user explicitly asks for work in the main checkout, never touch it: no branch switches, file
  edits, staging, commits, stashes, or resets. Reading files, running read-only commands, and pulling a main clone are
  fine.
* Leave any worktree that local rules list as pinned exactly as found: no reset, stash, checkout, or commit there.
* Stage explicit paths only. Run `export PATH="/opt/homebrew/bin:$PATH"` before `git commit`.
* Commit trailers name the model that actually ran, for example `Claude Sonnet` when Sonnet ran, not `Claude Opus`.
* Nothing pushes to the default branch unless the user or the repository's docs allow it. Never force-push. Update a
  branch by merging its base branch in.
* When you rebase, pass `--no-update-refs`, and back up as a branch, not a tag, because `fetch.pruneTags` deletes local
  tags.

## Signing

* Never push unsigned commits, in any project. Before any push, check with `git log --format='%h %G? %s' @{u}..HEAD`
  (or against the base branch if there is no upstream), and do not push if any commit shows `N`.
* Always try to sign first. If signing fails because 1Password is locked or unavailable, do not change the user's global
  git config. Instead:
  1. Make sure you are on a local branch, never the default branch. Create one if needed.
  2. Commit unsigned for that commit only: `git -c commit.gpgsign=false commit ...`.
  3. Keep working, but do not push that branch.
* When the user returns, or at the end of the task, say that unsigned commits are waiting, list them, and give the
  re-sign command to run once 1Password is unlocked:
  `git rebase --force-rebase --gpg-sign --committer-date-is-author-date <base>`
  Then check with `git log --format='%h %G? %s' <base>..HEAD` (every commit should show `G`) before pushing.
