#!/usr/bin/env bash
# threads.sh: list, reply to, and resolve GitHub pull request review threads.
#
#   threads.sh list    <owner/repo> <pr>
#   threads.sh reply   <owner/repo> <pr> <comment-databaseId> <body>
#   threads.sh resolve <threadId>
#
# list prints unresolved threads only. It reads the first 100 threads and the
# first comment of each; a PR with more than 100 threads prints a warning.
# GraphQL and jq variables ($owner, $id) are literal in single quotes.
# shellcheck disable=SC2016
set -euo pipefail

usage() {
  sed -n '4,6p' "$0" | sed 's/^#   //' >&2
  exit 2
}

split_repo() {
  owner=${1%%/*}
  name=${1#*/}
  if [[ -z $owner || -z $name || $owner == "$1" ]]; then
    echo "repo must be owner/name: $1" >&2
    exit 2
  fi
}

cmd_list() {
  [[ $# -eq 2 ]] || usage
  split_repo "$1"
  local query
  query='query($owner: String!, $name: String!, $pr: Int!) {
    repository(owner: $owner, name: $name) {
      pullRequest(number: $pr) {
        reviewThreads(first: 100) {
          totalCount
          pageInfo { hasNextPage }
          nodes {
            id
            isResolved
            isOutdated
            path
            line
            originalLine
            comments(first: 1) {
              nodes { databaseId author { login } body }
            }
          }
        }
      }
    }
  }'
  gh api graphql -f query="$query" -F owner="$owner" -F name="$name" -F pr="$2" --jq '
    .data.repository.pullRequest.reviewThreads as $t
    | (if $t.pageInfo.hasNextPage
        then "WARNING: more than 100 threads; only the first 100 were read\n"
        else "" end)
    + ([$t.nodes[] | select(.isResolved | not)] as $open
       | "unresolved: \($open | length) of \($t.totalCount)\n"
       + ($open | map(
           "---\nthread:    \(.id)\n"
           + "comment:   \(.comments.nodes[0].databaseId)\n"
           + "outdated:  \(.isOutdated)\n"
           + "location:  \(.path):\(.line // .originalLine // "?")\n"
           + "author:    \(.comments.nodes[0].author.login // "ghost")\n"
           + "body:\n\(.comments.nodes[0].body)\n"
         ) | join("")))
  '
}

cmd_reply() {
  [[ $# -eq 4 ]] || usage
  split_repo "$1"
  gh api --method POST "repos/$owner/$name/pulls/$2/comments/$3/replies" \
    -f body="$4" --jq '.html_url'
}

cmd_resolve() {
  [[ $# -eq 1 ]] || usage
  gh api graphql \
    -f query='mutation($id: ID!) { resolveReviewThread(input: {threadId: $id}) { thread { id isResolved } } }' \
    -F id="$1" --jq '.data.resolveReviewThread.thread | "\(.id) resolved=\(.isResolved)"'
}

[[ $# -ge 1 ]] || usage
sub=$1
shift
case $sub in
  list) cmd_list "$@" ;;
  reply) cmd_reply "$@" ;;
  resolve) cmd_resolve "$@" ;;
  *) usage ;;
esac
