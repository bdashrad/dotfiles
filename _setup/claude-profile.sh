#!/usr/bin/env bash

# Create or update a Claude Code profile: another account with its own config directory, ~/.claude-<name>,
# run as `claude-<name>` (bash/.functions defines one for every profile that has an overlay). Safe to re-run.
#
#   _setup/claude-profile.sh <name> ['op://<vault>/<item>/<file>']
#
# 1. Links the shared files (CLAUDE.md, hooks, rules, statusline, ...) into ~/.claude-<name> with stow,
#    skipping settings*.json, automode.dotfiles.json, and the default config's rules/local/ and hooks/local/.
#    rules/ and hooks/ are real directories there, so the profile keeps its own local/ in them.
#    Re-run after adding a shared rule or hook, to link it.
# 2. Runs claude-setup.sh --profile <name>, which pulls the overlay (settings.<name>.private.json) and the
#    profile's local files from 1Password when there are references, and registers the GitHub servers and
#    the overlay's mcpServers.
# 3. Creates an empty overlay if there's still none.
# 4. Renders ~/.claude-<name>/settings.json with _tools/claude-profile-render.sh.

set -euo pipefail

name="${1:-}"
if [[ ! "${name}" =~ ^[a-z0-9-]+$ ]]; then
  echo "usage: $0 <name> ['op://<vault>/<item>/<file>']   (name: lowercase letters, digits, and hyphens)" >&2
  exit 1
fi
shift

for dep in stow jq; do
  command -v "${dep}" > /dev/null || { echo "Error: \`${dep}\` not found in \$PATH." >&2; exit 1; }
done

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
config_dir="${HOME}/.claude-${name}"
overlay="${repo}/claude/.claude/settings.${name}.private.json"

mkdir -p "${config_dir}"
# rules/ and hooks/ must be real directories, or stow folds each into one symlink to the repo's, which
# would share the default config's local/ with this profile; replace a folded link from an older setup
for d in rules hooks; do
  if [[ -L "${config_dir}/${d}" ]]; then
    [[ "$(cd "${config_dir}/${d}" && pwd -P)" == "$(cd "${repo}" && pwd -P)/claude/.claude/${d}" ]] ||
      { echo "Error: ${config_dir}/${d} is a symlink outside this repo; move it first." >&2; exit 1; }
    rm "${config_dir}/${d}"
  fi
  mkdir -p "${config_dir}/${d}"
done
# settings.json is rendered instead (below); --ignore matches basenames, and ^settings keeps
# remote-settings.json linked; stow matches (rules|hooks)/local against the
# end of each path, which skips the default config's local/ directories
stow -d "${repo}/claude" -t "${config_dir}" --ignore='^settings.*\.json' \
  --ignore='^automode\.dotfiles\.json' --ignore='(rules|hooks)/local' .claude

"${repo}/_setup/claude-setup.sh" --profile "${name}" "$@"

created=""
if [[ ! -f "${overlay}" ]]; then
  (umask 077 && jq -n '{model: "opus", autoMode: {environment: []}, mcpServers: {}, excludeHooks: []}' \
    > "${overlay}")
  created=1
fi

"${repo}/_tools/claude-profile-render.sh" "${name}"

echo
echo "Profile ${name} is ready in ${config_dir}."
echo "Open a new shell (or \`source ~/.functions\`), then run \`claude-${name}\` and log in."
if [[ -n "${created}" ]]; then
  echo "Created an empty overlay: ${overlay}"
  echo "Add this account's model, auto mode entries, MCP servers, and excludeHooks there, then re-run"
  echo "  $0 ${name}"
  echo "to register its MCP servers. To back it up, store it as a 1Password document and run"
  echo "  $0 ${name} 'op://<vault>/<item>/<file>'"
fi
