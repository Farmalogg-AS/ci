#!/usr/bin/env bash
set -euo pipefail

if [[ ! -s "$COVERAGE_REPORT" ]]; then
    echo "Coverage report is missing or empty: $COVERAGE_REPORT" >&2
    exit 1
fi

diff_file=$(mktemp)
summary_file=$(mktemp)
trap 'rm -f "$diff_file" "$summary_file"' EXIT

git diff --no-ext-diff --unified=0 "$BASE_REF" HEAD > "$diff_file"
args=("$COVERAGE_REPORT" --diff-file "$diff_file" --format "markdown:$summary_file")
if [[ -n "$SOURCE_ROOT" ]]; then
    args+=(--src-roots "$SOURCE_ROOT")
fi
"$RUNNER_TEMP/diff-cover/bin/diff-cover" "${args[@]}" > /dev/null

{
    echo '## Coverage of changed lines'
    sed '/^## Diff: /d' "$summary_file"
} >> "$GITHUB_STEP_SUMMARY"
