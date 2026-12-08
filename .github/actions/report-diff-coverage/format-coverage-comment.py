import html
import json
import os
from pathlib import Path
from urllib.parse import quote

report = json.loads((Path(os.environ["RUNNER_TEMP"]) / "diff-coverage.json").read_text())
total = report["total_num_lines"]
uncovered = report["total_num_violations"]
source_url = (
    f'{os.environ["GITHUB_SERVER_URL"]}/{os.environ["GITHUB_REPOSITORY"]}'
    f'/blob/{os.environ["TESTED_SHA"]}'
)

print("<!-- diff-coverage -->")
print("## Coverage of changed lines\n")
print(f'PR head: `{os.environ["PR_HEAD_SHA"][:7]}`\n')
if total == 0:
    print("No changed lines have coverage information.")
elif uncovered == 0:
    print(f"All {total} changed lines with coverage information were covered.")
else:
    print(f"{uncovered} of {total} changed lines with coverage information were not covered:\n")
    shown = 0
    remaining_bytes = 50000
    limit_reached = False
    for path, stats in sorted(report["src_stats"].items()):
        label = path if len(path) <= 200 else "..." + path[-197:]
        label = html.escape(label.replace("\n", "\\n").replace("\r", "\\r"))
        label = label.replace("\\", "\\\\").replace("[", "\\[").replace("]", "\\]")
        for line in stats["violation_lines"]:
            row = f"- [{label}:{line}]({source_url}/{quote(path, safe='/')}#L{line})"
            if shown == 100 or len(row.encode()) + 1 > remaining_bytes:
                limit_reached = True
                break
            print(row)
            remaining_bytes -= len(row.encode()) + 1
            shown += 1
        if limit_reached:
            break
    if shown < uncovered:
        print(f"\n{uncovered - shown} more uncovered lines are omitted.")

print(f'\n[Download the full HTML coverage report]({os.environ["ARTIFACT_URL"]})')
