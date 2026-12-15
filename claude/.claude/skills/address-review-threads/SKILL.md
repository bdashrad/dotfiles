---
name: address-review-threads
description: >-
  Use when asked to address, fix, or answer Copilot's or a reviewer's comments or review threads on a pull request
  (<repo>#N).
---

Work under the user's git and decision rules (`~/.claude/rules/`, plus `~/.claude/rules/local/` when present):
sibling worktree, signed commits, signature check before push, no force-push, and only the user's own messages decide
anything.

`threads.sh` sits beside this file. Run it from here or by absolute path.

## Steps

1. **List.** `threads.sh list <owner/repo> <pr>` prints every unresolved thread with its thread id, comment id,
   `outdated` flag, location, author, and body. Done when you have the full list; if it warns about more than 100
   threads, resolve a batch and list again.
2. **Verify each claim.** Reviewers, Copilot especially, are often wrong or outdated. Read the cited code on the PR's
   head branch (`gh pr view <pr> --json headRefName`) and on `origin/main`, and check the claim against the
   implementation, the repo's `AGENTS.md`, and the PR's intent. An `outdated: true` thread may already be fixed.
3. **Classify** every thread as exactly one of:
   - **valid**: the claim holds and the fix is within the PR's scope.
   - **invalid**: the claim is false, already fixed, or contradicts a repo rule. Note the concrete reason.
   - **needs decision**: a design, scope, or policy choice that belongs to the user.
4. **Fix the valid threads** in the PR's sibling worktree (`git worktree list` to find it; create one if missing). Make
   the smallest change per thread, grouped into a few signed commits by topic. Record which commit fixes which thread.
5. **Check.** Run `pre-commit run --files <changed files>`, plus the repo's own checks from its `CLAUDE.md`,
   `AGENTS.md`, or local rules. Done when all pass.
6. **Push** with a plain `git push` after `git log --format='%h %G? %s' origin/<branch>..HEAD` shows `G` on every commit.
   If signing failed, stop here and report the unsigned commits and the re-sign command; skip replies for those fixes.
7. **Reply** to every thread with `threads.sh reply <owner/repo> <pr> <comment-id> "<body>"`:
   - valid: "Fixed in <sha>." plus one line on what changed.
   - invalid: the factual reason, citing file and line or the rule.
   - needs decision: one line stating the open question, and that it waits on the user.
8. **Resolve** valid and invalid threads with `threads.sh resolve <thread-id>`. Leave needs-decision threads open.
9. **Re-list.** Done when `threads.sh list` shows only needs-decision threads, each with your reply.

## Report

Under 300 words: one line per thread, `location → verdict → commit or reason`, then the needs-decision questions for
the user, one per line, and any unsigned commits with the re-sign command.
