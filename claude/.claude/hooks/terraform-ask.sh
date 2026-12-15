#!/usr/bin/env bash

# PreToolUse (Bash) hook: always prompt before a local Terraform / OpenTofu command that changes
# infrastructure or state.

set -euo pipefail

cmd=$(jq -r '.tool_input.command // empty')

# terraform|tofu|tf-wrapper.sh [flags] apply|destroy|import|force-unlock, state changes,
# and init -migrate-state
tf='(terraform|tofu|tf-wrapper\.sh)([[:space:]]+[^|;&]*)?[[:space:]]'
patterns=(
  "${tf}(apply|destroy|import|force-unlock)([[:space:]]|$)"
  "${tf}state[[:space:]]+(rm|mv|push|replace-provider)([[:space:]]|$)"
  "${tf}init([[:space:]]+[^|;&]*)?[[:space:]]-migrate-state"
)

# extra patterns for this machine, one regex per line (# comments), from the gitignored local/ directory
local_patterns="$(dirname "$0")/local/$(basename "$0" .sh).patterns"
if [[ -f "$local_patterns" ]]; then
  while IFS= read -r line; do
    [[ -z "$line" || "$line" == \#* ]] || patterns+=("$line")
  done <"$local_patterns"
fi

for re in "${patterns[@]}"; do
  if [[ "$cmd" =~ $re ]]; then
    jq -n --arg m "${BASH_REMATCH[0]}" '{
      hookSpecificOutput: {
        hookEventName: "PreToolUse",
        permissionDecision: "ask",
        permissionDecisionReason: ("Changes infrastructure or Terraform state (matched: " + $m + "); always confirm")
      }
    }'
    exit 0
  fi
done
