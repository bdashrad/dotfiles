#!/usr/bin/env bash

# Render settings.json for a second Claude Code profile (its own CLAUDE_CONFIG_DIR, e.g. ~/.claude-work).
# The git filter can only smudge one settings.json per clone, so a profile gets a generated real file
# instead of a stowed symlink:
#   shared settings.json -> filter clean -> filter smudge with settings.<profile>.private.json
#   -> drop hooks listed in that file's excludeHooks -> ~/.claude-<profile>/settings.json
# The file is overwritten on every render, so /model or /config changes made in that profile don't stick;
# put lasting ones in settings.<profile>.private.json. Writes only when the output changes.
#
# Usage: claude-profile-render.sh <profile>

set -euo pipefail

profile="${1:-}"
if [[ ! "${profile}" =~ ^[a-z0-9-]+$ ]]; then
  echo "usage: $0 <profile>   (lowercase letters, digits, and hyphens)" >&2
  exit 1
fi

command -v jq > /dev/null || { echo "Error: \`jq\` not found in \$PATH." >&2; exit 1; }

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
private="claude/.claude/settings.${profile}.private.json"
target_dir="${HOME}/.claude-${profile}"
target="${target_dir}/settings.json"

cd "${repo}"
if [[ ! -f "${private}" ]]; then
  echo "Error: ${repo}/${private} not found; run _setup/claude-setup.sh --profile ${profile}" >&2
  exit 1
fi
excluded="$(jq -c '.excludeHooks // [] | if type == "array" then . else [] end' "${private}")"

tmp="$(mktemp)"
trap 'rm -f "${tmp}"' EXIT

_tools/claude-settings-filter.sh clean < claude/.claude/settings.json |
  CLAUDE_SETTINGS_PRIVATE="${private}" _tools/claude-settings-filter.sh smudge |
  jq --argjson x "${excluded}" '
    if .hooks then
      .hooks |= (
        map_values(
          map(.hooks |= map(select(.command as $c | $x | index($c) | not)))
          | map(select(.hooks | length > 0))
        )
        | with_entries(select(.value | length > 0))
      )
    else . end' > "${tmp}"

mkdir -p "${target_dir}"
# replace a stray symlink (e.g. from stowing without --ignore) rather than writing through it
[[ -L "${target}" ]] && rm "${target}"
if [[ -f "${target}" ]] && cmp -s "${tmp}" "${target}"; then
  exit 0
fi
cp "${tmp}" "${target}"
echo "Rendered ${target}" >&2
