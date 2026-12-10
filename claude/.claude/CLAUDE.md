# CLAUDE.md

## Communication

* Be concise. No preamble.
* In commit messages and PR titles, emojis such as gitmoji are fine. Leave them out only where the repo has a rule against them.
* When in doubt, ask before making irreversible changes.

## Writing

* Always use the Oxford comma, in every project: chat, code comments, docs, commit messages, and PR text. When editing existing text, never remove one, and add it where it is missing in lines you touch.

## Git commit signing

* Never push unsigned commits, in any project. Before any push, check with `git log --format='%h %G? %s' @{u}..HEAD` (or against the base branch if there is no upstream), and do not push if any commit shows `N`.
* Always try to sign first. If signing fails because 1Password is locked or unavailable, do not change my global git config. Instead:
  1. Make sure you are on a local branch, never the default branch. Create one if needed.
  2. Commit unsigned for that commit only: `git -c commit.gpgsign=false commit ...`.
  3. Keep working, but do not push that branch.
* When I return, or at the end of the task, tell me that unsigned commits are waiting, list them, and give me the re-sign command so I can run it once 1Password is unlocked:
  `git rebase --force-rebase --gpg-sign --committer-date-is-author-date <base>`
  Then check with `git log --format='%h %G? %s' <base>..HEAD` (every commit should show `G`) before pushing.

## Environment

* GNU sed is first on the PATH, so use `sed -i` (no `''` argument), not the BSD/macOS form.
