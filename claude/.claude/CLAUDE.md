# CLAUDE.md

## Communication

* Be concise. No preamble.
* In commit messages and PR titles, emojis such as gitmoji are fine. Leave them out only where the repo has a rule against them.
* When in doubt, ask before making irreversible changes.

## Writing

* Always use the Oxford comma, in every project: chat, code comments, docs, commit messages, and PR text. When editing existing text, never remove one, and add it where it is missing in lines you touch.

## Git

* Git, signing, pull request, ticket, safety, and writing rules live in `~/.claude/rules/`.

## Environment

* GNU sed is first on the PATH, so use `sed -i` (no `''` argument), not the BSD/macOS form.
