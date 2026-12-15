#!/usr/bin/env bash

# Configure Claude Code pieces that can't be stowed.
# User-scoped MCP servers live in ~/.claude.json (per-machine state), so register them here.
# Safe to re-run: existing servers are left alone.
#
#   _setup/claude-setup.sh ['op://<vault>/<item>/<file>']
#   _setup/claude-setup.sh --profile <name> ['op://<vault>/<item>/<file>']
#
# --profile does the same for a profile's config directory, ~/.claude-<name>, and its
# settings.<name>.private.json. Set up profiles with _setup/claude-profile.sh, which runs this.
# Both also pull the gitignored local files (rules/local/, hooks/local/) when this clone has a reference
# for them in dotfiles[.<name>].claudeLocalOpRef.

set -euo pipefail

profile=""
if [[ "${1:-}" == "--profile" ]]; then
  profile="${2:-}"
  if [[ ! "${profile}" =~ ^[a-z0-9-]+$ ]]; then
    echo "Error: --profile needs a name of lowercase letters, digits, and hyphens." >&2
    exit 1
  fi
  shift 2
fi

for dep in claude gh jq; do
  command -v "${dep}" > /dev/null || { echo "Error: \`${dep}\` not found in \$PATH." >&2; exit 1; }
done

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -z "${profile}" ]]; then
  private="${repo}/claude/.claude/settings.private.json"
  ref_key=dotfiles.claudePrivateOpRef
else
  private="${repo}/claude/.claude/settings.${profile}.private.json"
  ref_key="dotfiles.${profile}.claudePrivateOpRef"
  # every claude command below (mcp add, mcp list) acts on this profile
  export CLAUDE_CONFIG_DIR="${HOME}/.claude-${profile}"
  mkdir -p "${CLAUDE_CONFIG_DIR}"
fi

# bin/github-mcp runs the official github-mcp-server with the gh login token
gh auth status &> /dev/null || gh auth login

claude mcp get github &> /dev/null ||
  claude mcp add github -s user -- "${HOME}/bin/github-mcp"
claude mcp get github-read-only &> /dev/null ||
  claude mcp add github-read-only -s user -- "${HOME}/bin/github-mcp" --read-only

# The private settings file (machine- or profile-specific auto mode rules, model, MCP servers) is
# gitignored. Take the 1Password reference to pull it from as $1, or ask once, and keep it in this clone's
# git config, so vault and item names are never committed. _tools/claude-private-sync.sh pull|push uses the
# same reference later.
stored_ref="$(git -C "${repo}" config --get "${ref_key}" || true)"
op_ref="${1:-${stored_ref}}"
if [[ -z "${op_ref}" ]] && command -v op > /dev/null; then
  if [[ -t 0 ]]; then
    read -r -p "1Password reference for $(basename "${private}") (op://<vault>/<item>/<file>), blank to skip: " op_ref
  else
    echo "No 1Password reference for $(basename "${private}") and no terminal to ask; pass it as an argument." >&2
  fi
fi
# accept a reference wrapped in quotes; spaces inside it are fine unquoted
op_ref="${op_ref#[\"\']}"
op_ref="${op_ref%[\"\']}"
if [[ -n "${op_ref}" && "${op_ref}" != op://* ]]; then
  echo "Not an op:// reference; skipping." >&2
  op_ref=""
elif [[ -n "${op_ref}" && "${op_ref}" != "${stored_ref}" ]]; then
  git -C "${repo}" config "${ref_key}" "${op_ref}"
fi
# pull also checks an existing file against 1Password and asks before changing it
if [[ -n "${op_ref}" ]]; then
  "${repo}/_tools/claude-private-sync.sh" pull ${profile:+"${profile}"} ||
    echo "Could not pull $(basename "${private}"); skipping." >&2
fi

# The local rules and hook patterns (rules/local/, hooks/local/) are gitignored too, and backed up as an
# archive per config, from a separate reference: pull them when there is one, otherwise say how to add it
local_ref_key="dotfiles.${profile:+${profile}.}claudeLocalOpRef"
if git -C "${repo}" config --get "${local_ref_key}" > /dev/null; then
  "${repo}/_tools/claude-private-sync.sh" pull-local ${profile:+"${profile}"} ||
    echo "Could not pull the local files; skipping." >&2
else
  echo "No 1Password reference for the local files. To back them up, store the archive as a" >&2
  echo "1Password document (see claude/README.md), then run:" >&2
  echo "  git -C ${repo} config ${local_ref_key} 'op://<vault>/<item>/<file>'" >&2
  echo "  ${repo}/_tools/claude-private-sync.sh push-local${profile:+ ${profile}}" >&2
fi

# user-scoped MCP servers, from the private file's mcpServers (same shape as ~/.claude.json); the settings
# filter and the profile render ignore this key, so it never reaches settings.json
if [[ -f "${private}" ]]; then
  while IFS=$'\t' read -r name config; do
    claude mcp get "${name}" &> /dev/null || claude mcp add-json -s user "${name}" "${config}"
  done < <(jq -r '.mcpServers // {} | to_entries[] | "\(.key)\t\(.value | tojson)"' "${private}")
fi

claude mcp list
