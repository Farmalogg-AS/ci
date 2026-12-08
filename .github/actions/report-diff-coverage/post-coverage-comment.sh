#!/usr/bin/env bash
set -euo pipefail

: "${PR_NUMBER:?A pull request number is required}"
: "${PR_HEAD_SHA:?A pull request head commit is required}"
comment_file=$(mktemp)
trap 'rm -f "$comment_file"' EXIT

export TESTED_SHA
TESTED_SHA=$(git rev-parse HEAD)
python3 "$GITHUB_ACTION_PATH/format-coverage-comment.py" > "$comment_file"
cat "$comment_file" >> "$GITHUB_STEP_SUMMARY"

if [[ "$CAN_COMMENT" != "true" ]]; then
    echo "::warning::Cannot post coverage on fork or Dependabot pull requests; see the job summary."
    exit 0
fi

current_head=$(gh api "repos/$GITHUB_REPOSITORY/pulls/$PR_NUMBER" --jq .head.sha)
if [[ "$current_head" != "$PR_HEAD_SHA" ]]; then
    echo "::warning::Pull request head has changed; not posting an outdated coverage report."
    exit 0
fi

comment_id=$(gh api --paginate --slurp "repos/$GITHUB_REPOSITORY/issues/$PR_NUMBER/comments?per_page=100" |
    jq -r '[.[][] | select(.user.login == "github-actions[bot]" and (.body | startswith("<!-- diff-coverage -->")))] | first | .id // empty')
if [[ -n "$comment_id" ]]; then
    gh api --method PATCH "repos/$GITHUB_REPOSITORY/issues/comments/$comment_id" -f "body=$(cat "$comment_file")" > /dev/null
else
    gh api --method POST "repos/$GITHUB_REPOSITORY/issues/$PR_NUMBER/comments" -f "body=$(cat "$comment_file")" > /dev/null
fi
