#!/usr/bin/env bash
# Reports the detekt and ktlint findings that the changes since a git ref add to the Kotlin files of the git
# repository in the current directory, including uncommitted and untracked files. For detekt, findings a file already
# had at the ref aren't reported, even if their lines moved. For ktlint, every finding in a changed file is reported.
#
# Usage: report-new-findings.sh [--github] <ref>
#   <ref>     e.g. origin/release/v2.4. The changes are taken from where HEAD branched off it, if git can find that.
#   --github  print GitHub Actions warning annotations and write the job summary, instead of plain text
#
# Runs `detekt` and `ktlint` from PATH, or the commands in $DETEKT and $KTLINT. Needs git and jq.
# Exits 0 when there are no new findings, 1 when there are, and 2 on errors.
set -euo pipefail

github=false
if [[ "${1:-}" == "--github" ]]; then
    github=true
    shift
fi
if [[ $# -ne 1 ]]; then
    echo "Usage: $0 [--github] <ref>" >&2
    exit 2
fi

config="$(cd "$(dirname "$0")" && pwd -P)/detekt.yml"
read -r -a detekt <<< "${DETEKT:-detekt}"
read -r -a ktlint <<< "${KTLINT:-ktlint}"

cd "$(git rev-parse --show-toplevel)"
root="$(pwd -P)"
base="$(git merge-base "$1" HEAD 2>/dev/null || git rev-parse --verify --quiet "$1^{commit}")" || {
    echo "Unknown git ref: $1" >&2
    exit 2
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# Changed files as "<path>\t<path at base, or empty if new>"
{
    git diff --name-status -M --diff-filter=AMR "$base" -- '*.kt' | awk -F '\t' '
        /^R/ { print $3 "\t" $2; next }
        /^A/ { print $2 "\t"; next }
        { print $2 "\t" $2 }'
    git ls-files --others --exclude-standard -- '*.kt' | awk '{ print $0 "\t" }'
} > "$tmp/changed"

files=()
while IFS=$'\t' read -r path old_path; do
    files+=("$path")
    # detekt matches baseline entries by file name and declaration, so the old version gets the new path.
    if [[ -n "$old_path" ]]; then
        mkdir -p "$tmp/old/$(dirname "$path")"
        git show "$base:$old_path" > "$tmp/old/$path"
    fi
done < "$tmp/changed"

if [[ ${#files[@]} -eq 0 ]]; then
    if $github; then
        echo "No changed Kotlin files." >> "$GITHUB_STEP_SUMMARY"
    else
        echo "No changed Kotlin files."
    fi
    exit 0
fi

# detekt exits 2 when it has findings, and 1 or 3 on errors.
run_detekt() {
    local status=0
    "${detekt[@]}" --config "$config" --build-upon-default-config "$@" > "$tmp/detekt.log" 2>&1 || status=$?
    if [[ $status -ne 0 && $status -ne 2 ]]; then
        cat "$tmp/detekt.log" >&2
        exit 2
    fi
}

baseline=()
if [[ -d "$tmp/old" ]]; then
    run_detekt --input "$tmp/old" --create-baseline --baseline "$tmp/baseline.xml"
    if [[ -f "$tmp/baseline.xml" ]]; then
        baseline=(--baseline "$tmp/baseline.xml")
    fi
fi
input="$(IFS=,; echo "${files[*]}")"
run_detekt --input "$input" --base-path "$root" --report "sarif:$tmp/detekt.sarif" ${baseline[@]+"${baseline[@]}"}

# ktlint exits 1 when it has findings.
status=0
"${ktlint[@]}" --relative "--reporter=json,output=$tmp/ktlint.json" "${files[@]}" > "$tmp/ktlint.log" 2>&1 || status=$?
if [[ $status -gt 1 ]] || ! jq -e 'type == "array"' "$tmp/ktlint.json" > /dev/null 2>&1; then
    cat "$tmp/ktlint.log" >&2
    exit 2
fi

# Findings as "<file>\t<line>\t<column>\t<tool> <rule>\t<message>", sorted by file and line.
{
    jq -r '.runs[0].results[] | [
        .locations[0].physicalLocation.artifactLocation.uri,
        .locations[0].physicalLocation.region.startLine,
        (.locations[0].physicalLocation.region.startColumn // 1),
        "detekt " + (.ruleId | split(".") | last),
        .message.text
    ] | @tsv' "$tmp/detekt.sarif"
    jq -r '.[] | .file as $file | .errors[] | [$file, .line, .column, "ktlint " + .rule, .message] | @tsv' \
        "$tmp/ktlint.json"
} > "$tmp/all"
# Both tools limit lines to 140 characters, so drop ktlint's finding for a line detekt already reports.
awk -F '\t' '
    NR == FNR { if ($4 == "detekt MaxLineLength") long[$1 FS $2] = 1; next }
    !($4 == "ktlint standard:max-line-length" && ($1 FS $2) in long)
' "$tmp/all" "$tmp/all" | sort -t $'\t' -k1,1 -k2,2n > "$tmp/findings"

count=$(wc -l < "$tmp/findings" | tr -d ' ')

if $github; then
    # GitHub shows at most 10 warning annotations per step, so the summary lists them all.
    escape_data() { sed -e 's/%/%25/g'; }
    escape_property() { escape_data | sed -e 's/:/%3A/g' -e 's/,/%2C/g'; }
    head -n 10 "$tmp/findings" | while IFS=$'\t' read -r file line column rule message; do
        properties="file=$(escape_property <<< "$file"),line=$line,col=$column,title=$(escape_property <<< "$rule")"
        echo "::warning $properties::$(escape_data <<< "$message")"
    done

    files_changed="${#files[@]} changed Kotlin files"
    [[ ${#files[@]} -eq 1 ]] && files_changed="1 changed Kotlin file"
    {
        echo "### New detekt and ktlint findings"
        echo
        if [[ $count -eq 0 ]]; then
            echo "None in the $files_changed."
        else
            echo "$count in the $files_changed. Fix the ones in code you added or changed."
            echo
            echo "| File | Line | Rule | Message |"
            echo "|---|---|---|---|"
            awk -F '\t' '{ gsub(/\|/, "\\|", $5); print "| `" $1 "` | " $2 " | " $4 " | " $5 " |" }' "$tmp/findings"
        fi
    } >> "$GITHUB_STEP_SUMMARY"
else
    awk -F '\t' '{ print $1 ":" $2 ":" $3 ": " $5 " (" $4 ")" }' "$tmp/findings"
    if [[ $count -eq 0 ]]; then
        files_changed="${#files[@]} changed Kotlin files"
        [[ ${#files[@]} -eq 1 ]] && files_changed="1 changed Kotlin file"
        echo "No new findings in the $files_changed."
    fi
fi

if [[ $count -gt 0 ]]; then
    exit 1
fi
