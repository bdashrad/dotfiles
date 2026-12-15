#!/usr/bin/env bash

# Sync claude/.claude/settings.private.json (or a profile's settings.<profile>.private.json) with the
# 1Password document this clone points at. The secret reference lives only in this clone's git config, so
# vault and item names are never committed:
#   git config dotfiles.claudePrivateOpRef 'op://<vault>/<item>/<file>'                # default
#   git config dotfiles.<profile>.claudePrivateOpRef 'op://<vault>/<item>/<file>'      # profile
#
# Usage:
#   claude-private-sync.sh pull [profile]   # 1Password -> local file, then re-smudge settings.json (or
#                                           # re-render the profile's); if the local file differs, asks to
#                                           # vimdiff, overwrite, or keep it
#   claude-private-sync.sh push [profile]   # local file -> 1Password document (overwrites it)
#
# pull-local and push-local do the same for the gitignored local files, rules/local/ and hooks/local/, packed
# into one archive per config: claude/.claude/ for the default, ~/.claude-<profile>/ for a profile, so a
# profile never gets the default's local rules. Their reference is a separate key:
#   git config dotfiles.claudeLocalOpRef 'op://<vault>/<item>/<file>'                  # default
#   git config dotfiles.<profile>.claudeLocalOpRef 'op://<vault>/<item>/<file>'        # profile
#
#   claude-private-sync.sh pull-local [profile]   # 1Password -> local dirs; if they differ, shows the diff
#                                                 # and asks to overwrite or keep them
#   claude-private-sync.sh push-local [profile]   # local dirs -> 1Password document (overwrites it)

set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
settings=claude/.claude/settings.json
profile="${2:-}"
key_name=claudePrivateOpRef
[[ "${1:-}" == *-local ]] && key_name=claudeLocalOpRef
if [[ -z "${profile}" ]]; then
  private="${repo}/claude/.claude/settings.private.json"
  local_base="${repo}/claude/.claude"
  ref_key="dotfiles.${key_name}"
elif [[ "${profile}" =~ ^[a-z0-9-]+$ ]]; then
  private="${repo}/claude/.claude/settings.${profile}.private.json"
  local_base="${HOME}/.claude-${profile}"
  ref_key="dotfiles.${profile}.${key_name}"
else
  echo "Error: profile must be lowercase letters, digits, and hyphens." >&2
  exit 1
fi

local_dirs=(rules/local hooks/local)

for dep in op jq; do
  command -v "${dep}" > /dev/null || { echo "Error: \`${dep}\` not found in \$PATH." >&2; exit 1; }
done

setup_cmd="claude-setup.sh"
[[ -n "${profile}" ]] && setup_cmd="claude-profile.sh ${profile}"
ref="$(git -C "${repo}" config --get "${ref_key}" || true)"
if [[ "${ref}" != op://* ]]; then
  echo "Error: no 1Password reference set; run _setup/${setup_cmd} or:" >&2
  echo "  git -C ${repo} config ${ref_key} 'op://<vault>/<item>/<file>'" >&2
  exit 1
fi

case "${1:-}" in
  pull)
    tmpdir="$(mktemp -d)"
    trap 'rm -rf "${tmpdir}"' EXIT
    # named so it's recognizable in vimdiff
    remote="${tmpdir}/settings.private.1password.json"
    op read --force --out-file "${remote}" "${ref}" > /dev/null
    jq -e . "${remote}" > /dev/null || { echo "Error: ${ref} is not valid JSON." >&2; exit 1; }

    if [[ -f "${private}" ]] && cmp -s "${private}" "${remote}"; then
      echo "Already up to date: ${private}"
      exit 0
    fi

    if [[ -f "${private}" ]]; then
      # never overwrite local changes without asking
      [[ -t 0 ]] || { echo "Error: ${private} differs from 1Password; re-run interactively." >&2; exit 1; }
      echo "${private} differs from the 1Password copy."
      read -r -p "[v]imdiff and edit local, [o]verwrite local with 1Password, or [k]eep local? [v/o/K] " reply
      case "${reply}" in
        [Vv])
          # left: local file (editable); right: 1Password copy (read-only). ]c/[c jump between changes,
          # `do` copies the 1Password side's change into local; :wqa saves and quits
          vim -d "${private}" "${remote}" -c 'wincmd l' -c 'setlocal nomodifiable' -c 'wincmd h'
          jq -e . "${private}" > /dev/null || { echo "Error: ${private} is no longer valid JSON." >&2; exit 1; }
          ;;
        [Oo])
          cp "${remote}" "${private}"
          echo "Wrote ${private}"
          ;;
        *)
          echo "Kept ${private}."
          ;;
      esac
      if ! cmp -s "${private}" "${remote}" 2> /dev/null; then
        echo "Local and 1Password still differ. To make 1Password match local, run:"
        echo "  ${repo}/_tools/claude-private-sync.sh push${profile:+ ${profile}}"
      fi
    else
      cp "${remote}" "${private}"
      echo "Wrote ${private}"
    fi
    chmod 600 "${private}"

    # a profile's settings.json is generated, not smudged
    if [[ -n "${profile}" ]]; then
      "${repo}/_tools/claude-profile-render.sh" "${profile}"
    # re-smudge settings.json if the filter is set up and the file has no local edits
    elif git -C "${repo}" config --get filter.claude-settings.smudge > /dev/null &&
      git -C "${repo}" diff --quiet -- "${settings}"; then
      rm "${repo}/${settings}"
      git -C "${repo}" checkout -- "${settings}"
    fi
    ;;
  push)
    jq -e . "${private}" > /dev/null || { echo "Error: ${private} is not valid JSON." >&2; exit 1; }
    # op://<vault>/<item>/<file>; op document edit takes the item and vault separately
    path="${ref#op://}"
    vault="${path%%/*}"
    path="${path#*/}"
    item="${path%%/*}"
    op document edit "${item}" --vault "${vault}" "${private}"
    echo "Updated 1Password document from ${private}"
    ;;
  pull-local)
    tmpdir="$(mktemp -d)"
    trap 'rm -rf "${tmpdir}"' EXIT
    op read --force --out-file "${tmpdir}/local.tar.gz" "${ref}" > /dev/null
    # extract only the expected directories, never absolute paths or ..
    while IFS= read -r entry; do
      entry="${entry#./}"
      [[ -z "${entry}" ]] && continue
      if [[ "${entry}" == /* || "${entry}" == *..* ||
        ! "${entry}" =~ ^(rules|hooks)(/local(/|$)|/?$) ]]; then
        echo "Error: unexpected path in ${ref}: ${entry}" >&2
        exit 1
      fi
    done < <(tar -tzf "${tmpdir}/local.tar.gz")
    mkdir "${tmpdir}/remote" "${tmpdir}/empty"
    (umask 077 && tar -xzf "${tmpdir}/local.tar.gz" -C "${tmpdir}/remote")

    changed=""
    for d in "${local_dirs[@]}"; do
      a="${local_base}/${d}"
      b="${tmpdir}/remote/${d}"
      [[ -d "${a}" ]] || a="${tmpdir}/empty"
      [[ -d "${b}" ]] || b="${tmpdir}/empty"
      diff -r "${a}" "${b}" > /dev/null || changed+=" ${d}"
    done
    if [[ -z "${changed}" ]]; then
      echo "Already up to date: ${local_dirs[*]/#/${local_base}/}"
      exit 0
    fi

    has_local=""
    for d in "${local_dirs[@]}"; do
      [[ -n "$(ls -A "${local_base}/${d}" 2> /dev/null)" ]] && has_local=1
    done
    if [[ -n "${has_local}" ]]; then
      # never overwrite local changes without asking
      [[ -t 0 ]] ||
        { echo "Error: local files in ${local_base} differ from 1Password; re-run interactively." >&2; exit 1; }
      for d in ${changed}; do
        a="${local_base}/${d}"
        [[ -d "${a}" ]] || a="${tmpdir}/empty"
        b="${tmpdir}/remote/${d}"
        [[ -d "${b}" ]] || b="${tmpdir}/empty"
        diff -ru --label "local ${d}" --label "1Password ${d}" "${a}" "${b}" || true
      done
      read -r -p "[o]verwrite local with 1Password, or [k]eep local? [o/K] " reply
      if [[ ! "${reply}" =~ ^[Oo]$ ]]; then
        echo "Kept local files. To make 1Password match local, run:"
        echo "  ${repo}/_tools/claude-private-sync.sh push-local${profile:+ ${profile}}"
        exit 0
      fi
    fi
    for d in ${changed}; do
      rm -rf "${local_base:?}/${d}"
      if [[ -d "${tmpdir}/remote/${d}" ]]; then
        mkdir -p "$(dirname "${local_base}/${d}")"
        cp -R "${tmpdir}/remote/${d}" "${local_base}/${d}"
        chmod -R go-rwx "${local_base}/${d}"
      fi
      echo "Wrote ${local_base}/${d}"
    done
    ;;
  push-local)
    present=()
    for d in "${local_dirs[@]}"; do
      [[ -d "${local_base}/${d}" ]] && present+=("${d}")
    done
    if [[ ${#present[@]} -eq 0 ]]; then
      echo "Error: none of ${local_dirs[*]} exist in ${local_base}." >&2
      exit 1
    fi
    tmpdir="$(mktemp -d)"
    trap 'rm -rf "${tmpdir}"' EXIT
    archive="${tmpdir}/${ref##*/}"
    tar -czf "${archive}" -C "${local_base}" "${present[@]}"
    path="${ref#op://}"
    vault="${path%%/*}"
    path="${path#*/}"
    item="${path%%/*}"
    op document edit "${item}" --vault "${vault}" "${archive}"
    echo "Updated 1Password document from ${present[*]/#/${local_base}/}"
    ;;
  *)
    echo "usage: $0 pull|push|pull-local|push-local [profile]" >&2
    exit 1
    ;;
esac
