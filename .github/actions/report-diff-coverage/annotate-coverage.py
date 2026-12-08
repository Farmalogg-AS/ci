import html
import json
import os
from pathlib import Path
import subprocess
from urllib.parse import quote

report = json.loads((Path(os.environ["RUNNER_TEMP"]) / "diff-coverage.json").read_text())
total = report["total_num_lines"]
uncovered = report["total_num_violations"]
tested_sha = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
source_url = f'{os.environ["GITHUB_SERVER_URL"]}/{os.environ["GITHUB_REPOSITORY"]}/blob/{tested_sha}'
summary = ["## Coverage of changed lines", ""]

if total == 0:
    message = "No changed lines have coverage information."
    summary.append(message)
    print(f"::notice title=Coverage of changed lines::{message}")
elif uncovered == 0:
    message = f"All {total} changed lines with coverage information were covered."
    summary.append(message)
    print(f"::notice title=Coverage of changed lines::{message}")
else:
    summary.append(f"{uncovered} of {total} changed lines with coverage information were not covered:")
    summary.append("")
    shown = 0
    remaining_bytes = 50000
    limit_reached = False
    for path, stats in sorted(report["src_stats"].items()):
        label = path if len(path) <= 200 else "..." + path[-197:]
        label = html.escape(label.replace("\n", "\\n").replace("\r", "\\r"))
        label = label.replace("\\", "\\\\").replace("[", "\\[").replace("]", "\\]")
        for line in stats["violation_lines"]:
            if shown < 10:
                escaped_path = (
                    path.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
                    .replace(":", "%3A").replace(",", "%2C")
                )
                print(f"::notice file={escaped_path},line={line},title=Coverage::Changed line is not covered by tests.")
            row = f"- [{label}:{line}]({source_url}/{quote(path, safe='/')}#L{line})"
            if shown == 100 or len(row.encode()) + 1 > remaining_bytes:
                limit_reached = True
                break
            summary.append(row)
            remaining_bytes -= len(row.encode()) + 1
            shown += 1
        if limit_reached:
            break
    if uncovered > 10:
        summary.append("\nUp to 10 uncovered lines are annotated in the PR.")
    if shown < uncovered:
        summary.append(f"\n{uncovered - shown} more uncovered lines are omitted.")

summary.append(f'\n[Download the full HTML coverage report]({os.environ["ARTIFACT_URL"]})')
with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as summary_file:
    summary_file.write("\n".join(summary) + "\n")
