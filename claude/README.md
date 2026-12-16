# claude

Settings for claude code and claude desktop.

## Claude Code

### Language Servers

* Go

    ```shell
    go install golang.org/x/tools/gopls@latest
    claude plugin install gopls-lsp@claude-plugins-official
    ```

* Python

    ```shell
    npm install -g pyright
    claude plugin install pyright-lsp@claude-plugins-official
    ```

* Typescript

    ```shell
    npm install -g typescript-language-server typescript
    claude plugin install typescript-lsp@claude-plugins-official
    ```

### MCP Servers

* Context7

[Context7](https://context7.com/) live docs lookup.

  ```shell
  claude plugin install context7@claude-plugins-official
  ```

* GitHub, plus per-machine servers

  User-scoped MCP servers live in `~/.claude.json`, so they can't be stowed. Register them with:

  ```shell
  ./_setup/claude-setup.sh
  ```

  GitHub uses [`bin/github-mcp`](../bin/github-mcp), which runs the official
  [github-mcp-server](https://github.com/github/github-mcp-server) with the `gh auth token`. It's
  registered twice: `github` (read-write) and `github-read-only` (`--read-only`, which only hides
  write tools; the token keeps all of its scopes). Other servers come from the `mcpServers` key in
  `settings.private.json` (see below), e.g. Notion on machines without the claude.ai Notion connector.

* Terraform

  ```shell
  claude plugin install terraform@claude-plugins-official
  ```

## How settings are split

`~/.dotfiles` is a public repo, so machine-specific and work settings never get committed.

| File | In git | Holds |
| --- | --- | --- |
| `.claude/settings.json` | yes (filtered) | shared settings: hooks, permissions, plugins, status line |
| `.claude/automode.dotfiles.json` | yes | shared auto mode `environment` entries |
| `.claude/settings.private.json` | no (gitignored) | this machine's `model`, auto mode `environment` and `allow` entries, and `mcpServers` |
| `.claude/settings.<profile>.private.json` | no (gitignored) | the same for a [profile](#profiles), plus `excludeHooks` |
| `.claude/rules/local/`, `.claude/hooks/local/` | no (gitignored) | this machine's work and repository rules, and extra hook patterns (`<hook>.patterns`) |

* A git clean/smudge filter ([`_tools/claude-settings-filter.sh`](../_tools/claude-settings-filter.sh),
  wired up by `.gitattributes`) strips `model`, `autoMode.environment`, and `autoMode.allow` from
  `settings.json` on commit. On checkout it restores `model` and `allow` from `settings.private.json`,
  and rebuilds `environment` from `settings.private.json` plus `automode.dotfiles.json`.
  `mcpServers` is never copied into `settings.json`; `claude-setup.sh` registers those at user scope.
* The filter config lives in `.git/config`, which git never clones. `_setup/repo-setup.sh` sets it up
  (plus pre-commit) for each clone, and also repairs a clone whose filter points at an old path.
* A pre-commit hook ([`_tools/check-claude-settings.sh`](../_tools/check-claude-settings.sh)) fails if
  the staged `settings.json` still has `model`, `autoMode.environment`, or `autoMode.allow`.
* `.stow-local-ignore` keeps `settings.private.json` and `automode.dotfiles.json` out of `~/.claude`;
  only the filter reads them.
* Each machine's `settings.private.json` is backed up as a 1Password document. The `op://` reference
  is stored only in this clone's git config (`git config dotfiles.claudePrivateOpRef`), so vault and
  item names never reach the repo. Don't write them into any tracked file.
* `rules/local/` and `hooks/local/` are backed up together as one archive, a separate 1Password document
  referenced by `git config dotfiles.claudeLocalOpRef`: `_tools/claude-private-sync.sh push-local` and
  `pull-local`. To start, create the document once (for example with `tar -czf claude-local.tar.gz -C
  claude/.claude rules/local hooks/local` and `op document create`), then set the reference.
* claude.ai connectors (for example Notion and Linear on the work account) come from the account, not
  this repo. Don't also add them as local MCP servers: a connected local server with the same URL appears to hide the
  connector.

## Set up Claude Code on a machine

For a new machine, `_setup/setup-new-machine.sh` runs steps 1 and 2. For a machine that already has
the repo checked out and Claude Code using its own local config:

1. Pull and configure the clone:

    ```shell
    cd ~/.dotfiles && git pull && _setup/repo-setup.sh
    ```

1. Run `_setup/claude-setup.sh`. It registers the GitHub MCP servers, asks once for this machine's
   `settings.private.json` 1Password reference (blank skips it; or pass it as the first argument,
   which also works without a terminal, e.g. from Claude's `!`), pulls the file (asking first if a
   local copy differs), re-runs the filter on `settings.json`, and registers that file's `mcpServers`.
   When `dotfiles.claudeLocalOpRef` is set, it also pulls `rules/local/` and `hooks/local/`; otherwise
   it prints how to set it.
1. Preview the stow, which changes nothing: `stow -n -v claude`. Every existing real file or directory
   in `~/.claude` that the package links (`settings.json`, `CLAUDE.md`, `remote-settings.json`,
   `agents/`, `commands/`, `docs/`, `hooks/`, `output-styles/`, `prompts/`, `rules/`, `scripts/`,
   `skills/`, `statusline/`) shows up as a conflict.
1. Move each conflict aside instead of deleting it:

    ```shell
    mkdir -p ~/.claude.pre-dotfiles && mv ~/.claude/{settings.json,CLAUDE.md,remote-settings.json} ~/.claude.pre-dotfiles/
    ```

    Add any directories step 3 listed. Never use `stow --adopt`: it moves the machine's local files
    into this public repo.
1. `stow claude`, then restart Claude Code. The hooks and status line need `jq` and `node` (both in
   `_setup/Brewfile`).
1. Compare `~/.claude.pre-dotfiles/settings.json` with the stowed one. Put machine-specific values
   (`model`, auto mode rules, MCP servers) in `settings.private.json` and upload them with
   `_tools/claude-private-sync.sh push`. Put general preferences in the shared `settings.json`.

### Notes for Claude

Claude Code's auto mode blocks Claude from changing its own configuration: `settings.json`,
`settings.private.json`, `automode.dotfiles.json`, MCP server config, and stowing over `~/.claude`.
When a step does that, give the user the command to run with a `!` prefix instead of running it or
working around the block.

## Profiles

A profile is another Claude Code account that runs from its own config directory, `~/.claude-<profile>`,
through `CLAUDE_CONFIG_DIR`. It has its own login, history, `.claude.json`, and MCP servers.

### Create a profile

```shell
_setup/claude-profile.sh <profile> ['op://<vault>/<item>/<file>']
```

[`_setup/claude-profile.sh`](../_setup/claude-profile.sh) is safe to re-run. It:

1. Stows the shared files (`CLAUDE.md`, `hooks`, `rules`, `statusline`, ...) into `~/.claude-<profile>`,
   skipping `settings*.json`, `automode.dotfiles.json`, and the default config's `rules/local/` and
   `hooks/local/`. `rules/` and `hooks/` are real directories there, so the profile keeps its own
   `local/` in each. Re-run it after adding a shared rule or hook, to link the new file.
1. Runs `claude-setup.sh --profile <profile>`, which pulls the overlay, `settings.<profile>.private.json`,
   from 1Password when there's a reference (kept in `git config dotfiles.<profile>.claudePrivateOpRef`),
   pulls the profile's own local archive when there's a `dotfiles.<profile>.claudeLocalOpRef`, and
   registers the GitHub servers and the overlay's `mcpServers` in that profile.
1. Creates an empty overlay if there's still none.
1. Renders the profile's `settings.json`.

Then open a new shell and run `claude-<profile>` to log in. Plugins, claude.ai connectors, and
`skills/synced` are per account.

### How it works

* **Overlay:** `settings.<profile>.private.json` is gitignored and holds the profile's `model`, auto mode
  `environment` and `allow` entries, `mcpServers`, and `excludeHooks`. Back it up with
  `_tools/claude-private-sync.sh push <profile>`.

    ```json
    {
      "model": "opus",
      "autoMode": { "environment": ["..."] },
      "mcpServers": { "terraform": { "...": "..." } },
      "excludeHooks": ["$HOME/.claude/hooks/doppler-ask.sh"]
    }
    ```

* **Settings:** the filter can smudge only one `settings.json` per clone, so a profile's `settings.json`
  is a generated real file, not a stowed link.
  [`_tools/claude-profile-render.sh`](../_tools/claude-profile-render.sh) builds it from the cleaned shared
  `settings.json`, smudged with the overlay instead of `settings.private.json`, drops every hook whose
  `command` is listed in `excludeHooks`, and points the rest at `~/.claude-<profile>/hooks/`, so they read
  the profile's `hooks/local/`, not the default's.
* **Local files:** the profile's `rules/local/` and `hooks/local/` live in `~/.claude-<profile>`, outside
  the repo. Back them up with `_tools/claude-private-sync.sh push-local <profile>`.
* **Command:** [`bash/.functions`](../bash/.functions) defines `claude-profile <profile> [args]`, plus a
  `claude-<profile>` shortcut for each overlay it finds, so profile names never appear in this repo. Both
  re-render on each launch, so `/model` or `/config` changes made in a profile don't last. Put lasting
  ones in the overlay.

## Maintenance

* After editing `settings.private.json`, run `_tools/claude-private-sync.sh push`, which overwrites the
  1Password copy. On other machines using the same document, run `_tools/claude-private-sync.sh pull`
  (`claude-setup.sh` runs it too). If the local file differs from 1Password, `pull` asks whether to
  open both in vimdiff and edit the local one (the 1Password side is read-only), overwrite local, or
  keep local. If they still differ afterwards, it prints the `push` command to make 1Password match.
* After editing `rules/local/` or `hooks/local/`, run `_tools/claude-private-sync.sh push-local [profile]`.
  `pull-local` shows a diff and asks before it overwrites local files, and refuses without a terminal.
* `/model` writes `model` into the live `settings.json`, which the filter strips on commit and the next
  checkout replaces. To keep a model on a machine, set it in that machine's `settings.private.json`.
* `_tools/claude-settings-filter.sh` runs on every checkout, `git add`, and `git status` that touches
  `settings.json`. If it moves, update `_setup/repo-setup.sh` and re-run it in every clone.
