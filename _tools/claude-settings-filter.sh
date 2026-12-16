#!/usr/bin/env bash

# git clean/smudge filter for claude/.claude/settings.json (see .gitattributes)
# clean: strip autoMode.environment, autoMode.allow, and model so machine-specific values are never committed
# smudge: rebuild environment from settings.private.json (per machine) + automode.dotfiles.json (shared),
#         and restore allow and model from settings.private.json

set -euo pipefail

# CLAUDE_SETTINGS_PRIVATE lets _tools/claude-profile-render.sh smudge with a profile's private file
private="${CLAUDE_SETTINGS_PRIVATE:-claude/.claude/settings.private.json}"
shared=claude/.claude/automode.dotfiles.json

# print a file's autoMode.<key> as a JSON array, or [] if missing/invalid
list_of() {
  if [[ -f "$2" ]]; then
    jq -c --arg k "$1" '.autoMode[$k] // [] | if type == "array" then . else [] end' "$2"
  else
    echo '[]'
  fi
}

# print a file's model as a JSON string, or null if missing/invalid
model_of() {
  if [[ -f "$1" ]]; then
    jq -c '.model // null | if type == "string" then . else null end' "$1"
  else
    echo null
  fi
}

case "${1:-}" in
  clean)
    jq 'del(.autoMode.environment, .autoMode.allow) | if .autoMode == {} then del(.autoMode) else . end | del(.model)'
    ;;
  smudge)
    # keep the built-in list if an autoMode list doesn't include $defaults
    # shellcheck disable=SC2016 # $defaults is a literal jq string
    with_defaults='if (. | length) == 0 or any(.[]; . == "$defaults") then . else ["$defaults"] + . end'
    # environment: machine entries first, then shared; allow: machine entries only
    entries=$(jq -cn --argjson p "$(list_of environment "$private")" --argjson s "$(list_of environment "$shared")" \
      "\$p + \$s | ${with_defaults}")
    allow=$(list_of allow "$private" | jq -c "${with_defaults}")
    jq --argjson e "$entries" --argjson a "$allow" --argjson m "$(model_of "$private")" \
      '(if ($e | length) > 0 then .autoMode.environment = $e else . end)
      | (if ($a | length) > 0 then .autoMode.allow = $a else . end)
      | if $m then .model = $m else . end'
    ;;
  *)
    echo "usage: $0 clean|smudge" >&2
    exit 1
    ;;
esac
