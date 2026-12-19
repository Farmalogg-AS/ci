# Changelog

Notable changes to the shared actions/scripts here, per version tag. Consuming repos pin to a tag (e.g.
`@v0.1`) rather than `@main`; bump the pinned ref deliberately after checking what changed.

## v0.31

- `scan-image` — a `report_file` input writes every HIGH and CRITICAL finding, fixed or not, to a JSON file and doesn't
  fail on findings. Without it the action behaves as before.
- `scheduled-scan.yml` — a new reusable workflow that scans `main` and every `release/v*` and `longtest/*` branch of the
  calling repo's image and uploads each branch's HIGH and CRITICAL findings as a `vulnerability-scan-*` artifact. It
  fails only when a branch can't be scanned.

Consumers need no change. To scan daily, call `scheduled-scan.yml` on a schedule, and run `maven-scan.yml` on push to
`main` only.

## v0.30

- `sync-release-branches` — merges `main` into the `longtest/*` branches before the release sync, so the release
  branch's push is the last and its QA build already contains them. The release sync now runs even when a longtest
  merge conflicts.

Consumers need no change, but should skip the QA deploy for the sync's own longtest merges (a `longtest/*` push whose
head commit is authored by `github-actions`), so one `main` push starts one QA build:
`github.event.head_commit.author.name != 'github-actions'` in `qa.push.yml`.

## v0.29

- `sync-release-branches` — a push to `main` also merges `main` into every `longtest/*` branch and pushes it. A
  conflict fails the job for that branch only; rework that branch's own commits so it merges cleanly.

Consumers need no change. Each `longtest/*` push triggers its QA deploy, and `push_token` must be allowed to push to
`longtest/*` branches.

## v0.28

- `merge-longtest-branches` — the conflict error now says to rework the `longtest/*` branch's own commits until it
  merges cleanly into QA, and no longer suggests merging the QA base into it.

Consumers need no change.

## v0.27

- Remove `report-diff-coverage` and the `coverage` input from `maven-verify.yml`.

Before upgrading, consumers must remove calls to `report-diff-coverage` and the `coverage` input from Maven workflow
calls. Existing version tags retain the coverage reporting code.

## v0.26

- `report-diff-coverage` — annotate uncovered changed lines instead of posting pull request comments.
- `maven-verify.yml` — restore read-only token permissions.

Consumers no longer need to grant `pull-requests: write` for coverage.

## v0.25

- `report-diff-coverage` — fix the comment lookup when listing pull request comments.

Consumers need no change.

## v0.24

- `report-diff-coverage` — post or update a pull request comment with links to uncovered changed lines.
- `maven-verify.yml` — inherit the caller's token permissions so coverage reporting can post that comment.

Callers that enable coverage must grant `pull-requests: write` as well as `contents: read`. Other Maven workflow
callers should grant `contents: read`.

## v0.23

- `report-diff-coverage` — report uncovered changed lines in the job summary and upload the full report.
- `maven-verify.yml` — add an opt-in `coverage` input for projects that generate a JaCoCo report.

Consumers must generate a JaCoCo report and set `coverage: true` to use the Maven workflow's report.

## v0.22

- `kotlin-static-analysis` — local runs now print `No changed Kotlin files.` or
  `No new findings in the N changed Kotlin files.` when there are no findings. GitHub's step summary output is
  unchanged.

Consuming repos need no change.

## v0.21

- `scan-image` — no longer caches Trivy's databases. The cache was nearly always out of date, so Trivy downloaded them
  again anyway, and restoring and saving it took about a minute. A Kotlin repo's `scan` job now takes about 85 s
  instead of 150 s.

Consuming repos don't need to change anything.

## v0.20

- `maven-verify.yml` — new `test_images` input: the Docker images the tests start, e.g. with Testcontainers. The
  `verify` job pulls them in the background while Maven compiles, so the tests don't wait for the pull.

Consuming repos don't need to change anything. A repo whose tests start a container passes its image in
`test_images` to save the pull's time.

## v0.19

- `kotlin-static-analysis` — detekt's `ReturnCount` rule is off, so functions with several early returns, such as
  validators that return on each failed check, are no longer reported.

Consuming repos don't need to change anything.

## v0.18

- `maven-verify.yml` — with `scan_image`, the scan now runs in its own `scan` job, after `verify` and on the jar it
  tested, so a newly published vulnerability fails the scan's check rather than the tests'.
- `maven-scan.yml` — new reusable workflow, which builds the jar without running the tests, then builds the Docker
  image and scans it with `scan-image`. For scanning code that's already been tested, e.g. `main` every week.

Consuming repos don't need to change anything. A required status check on the scan would now be named
`<job> / scan` instead of `<job> / verify`. To scan `main` without running its tests, call `maven-scan.yml` instead of
`maven-verify.yml` with `scan_image` (see [README.md](README.md#usage)).

## v0.17

- `scan-image` — new. Builds the Docker image from the checkout, without pushing it, and scans it with Trivy. It
  fails on HIGH and CRITICAL vulnerabilities that have a fixed version, unless the repo's `.trivyignore` lists them.
- `maven-verify.yml` — new `scan_image` input, which runs `scan-image` after the tests.
- `maven-dependency-submission.yml` — new reusable workflow, which submits the repo's full Maven dependency tree to
  GitHub's dependency graph, so Dependabot alerts cover transitive dependencies too.

Consuming repos don't need to change anything. To scan the image on pull requests, pass `scan_image: true` to
`maven-verify.yml`, or call `scan-image` from a job that doesn't use it. To get Dependabot alerts for transitive
dependencies, call `maven-dependency-submission.yml` on pushes to `main` (see [README.md](README.md#usage)).

## v0.16

- `maven-verify.yml` — new reusable workflow, which checks out the calling repo and runs `mvn verify`, so a
  repo can run its tests on pull requests without its own copy of the job. It skips Dependabot's pull requests.

Consuming repos don't need to change anything. To run the tests on pull requests, add a job that calls it to
`check.pr.yml` (see [README.md](README.md#usage)).

## v0.15

- `compute-release-tag` — new `version` input, which tags that version (e.g. `2.3.1`) instead of bumping, so
  several repos can get the same one. It must be higher than the latest prod tag, and can't be combined with `bump`.
  New `dry_run` input, which only computes and checks the tag, so a workflow can fail on a bad `version` before it
  deploys.

Consuming repos don't need to change anything. To use `version`, add it as a `workflow_dispatch` input, pass it
to `compute-release-tag`, and add a `dry_run` step before the deploy (see [README.md](README.md#usage)).

## v0.14

- `kotlin-static-analysis` — new. Runs detekt and ktlint on the Kotlin files a pull request changes, and reports the
  findings it adds as warning annotations and in the job summary, without failing the check. Holds the shared detekt
  config and the script that developers and AI agents run locally.
- `deploy-container-app` — logs in to the registry with `docker login`, and deploys with `az containerapp update`,
  instead of `azure/docker-login@v2` and `azure/container-apps-deploy-action@v2`. Those run on Node 20 and 16, which
  GitHub forces onto Node 24 with a deprecation warning, and have no newer version. Deploying without the
  `containerapp` preview extension also drops its warnings. Removes the `acr_name` input, which the deploy no longer
  used.

Consuming repos don't need to change anything, since none of them pass `acr_name`.

## v0.13

- `sync-release-branches` — replaces `sync-main-into-releases`. Merges the pushed branch into the next active
  release branch only, instead of `main` into every release branch, so the changes cascade up one release at a
  time. Changes merged into a release branch now reach later releases automatically too, not just changes on
  `main`.

Consuming repos must switch their sync workflow to `sync-release-branches`, and trigger it on pushes to
`release/v*` as well as `main`.

## v0.12

- `deploy-container-app` — uses `azure/container-apps-deploy-action@v2`, `azure/login@v3` and
  `azure/docker-login@v2`, up from v1, v2 and v1. `container-apps-deploy-action` v2 is a JavaScript rewrite of
  the v1 composite action, with the same inputs.
- `setup-java-maven` — uses `actions/setup-java@v6`, up from v4.

Consuming repos don't need to change anything. `azure/login` v3 and `setup-java` v5+ run on Node 24, which
needs runner v2.327.1 or later; GitHub-hosted runners already have it.

## v0.11

- `resolve-qa-base-ref` — uses `main` as the QA base, with a warning, when the branch named in
  `QA_RELEASE_BRANCH` doesn't exist in the repo. Before, the QA deploy failed, so after shipping a release (which
  deletes its branch on merge) every `longtest/*` push failed until the next release was promoted or
  the variable emptied, as did any repo where the release branch was never cut.

## v0.10

- `sync-main-into-releases` — no longer syncs release branches already merged into `main`. Before, shipping
  a release (merging its branch into `main`) made the sync merge `main` straight back into that branch and
  push it, since the branch didn't contain the new merge commit. That push redeployed the shipped release to
  TEST, and to QA with a new QA tag if it was still `QA_RELEASE_BRANCH`, and it happened again on every push
  to `main` until the branch was deleted. A release branch cut from `main` with no commits of its own yet is
  still synced.
- `compute-release-tag` — detects a shipped release from its QA tags instead of merge commit messages: if a
  `qa/vX.Y.0.N` tag of a newer release became reachable from `main` since the latest prod tag, it tags
  `prod/vX.Y.0`. Before, it searched merge commit subjects for `release/vX.Y`, so in a repo using the PR title
  as the merge commit title, a shipped release was tagged as a hotfix (patch bump) unless the title contained
  the branch name. A release branch still has to be merged with a merge commit, not squashed or rebased, and
  must have been deployed to QA at least once.

## v0.9

- `compute-release-tag` — fixed the step failing, after the prod deploy, whenever no `release/vX.Y` branch was
  merged since the last tag, i.e. for every hotfix: GitHub runs `shell: bash` with `pipefail`, so finding no
  release merge failed the step instead of choosing a patch bump.
- `merge-longtest-branches` — new `merged` output: the `longtest/*` branches it merged, as space-separated
  `<branch>@<commit>` entries (empty if none).
- `compute-qa-tag` — the tag annotation now describes the deploy: base branch and commit, merged `longtest/*`
  branches, image, trigger and a link to the run. Release-branch tags also list the changes since the previous
  QA tag of that release (or, for its first, the latest prod tag): `feat`, `fix`, `perf` and `vis` commits by
  subject, other types counted. To record the longtest branches and image, pass the new optional inputs
  `longtest_branches` (`merge-longtest-branches`' `merged` output) and `image`.
- `compute-release-tag` — the tag annotation now records the previous tag, why it bumped minor or patch,
  trigger, a link to the run, and the changes since the previous tag, listed as for QA tags. To record the
  image, pass the new optional input `image`.
- `compute-qa-tag` / `compute-release-tag` — tags are now created by `github-actions[bot]`, with its noreply
  address, so GitHub shows and links the bot as the tagger.

## v0.8

- `resolve-qa-base-ref` / `compute-qa-tag` — branch names now reach the scripts through environment variables
  instead of being pasted into them, so a branch named e.g. `longtest/$(cmd)` can't run commands in the job.
- `setup-java-maven` — new action: installs a Temurin JDK (21 by default) with Maven caching, and, if
  `maven_repository_url` is given, writes a `settings.xml` with that repository and its credentials. Replaces
  the `actions/setup-java` step plus the inline `settings.xml` heredoc in callers' workflows; the generated
  file is the same.
- `deploy-container-app` — new action: logs in to Azure (`azure/login@v2`) and the registry, builds the image
  from the checkout tagged with the short HEAD commit hash, pushes it, and deploys it to a Container App.
  Replaces callers' Azure login, ACR login, commit hash, docker build/push and deploy steps. Azure login now
  happens right before the deploy rather than before the build, so a build that needs Azure credentials (e.g.
  tests reading Key Vault) must log in itself first.
- `compute-qa-tag` — also tags branches other than `release/vX.Y`, with a unique
  `qa/branch/<branch>/<run id>.<run attempt>` tag, so callers no longer need their own tag step for manual
  deploys of other branches. Before, those got a meaningless tag such as `qa/vmain.0.1`. The input is still
  called `release_branch`.
- `resolve-qa-base-ref` — new `base_sha` output: the commit of `base_ref` that was checked out, i.e. what to
  tag after deploying. Replaces the step callers needed to save `git rev-parse HEAD` before
  `merge-longtest-branches` moved HEAD.

## v0.7

- `compute-release-tag` — detects a shipped release from a `release/vX.Y` branch merge into `main` again. v0.6
  looked for `prod/vX.Y` merges instead, which never match, so every run was treated as a hotfix (patch bump).
- `sync-main-into-releases` — now always pushes with `push_token`. Before, the `GITHUB_TOKEN` that
  `actions/checkout` stores by default took precedence, so sync pushes didn't trigger the release branches'
  workflows unless the caller's checkout set `persist-credentials: false`. That setting is no longer needed.

## v0.6

- `compute-release-tag` — now creates/pushes the next production `prod/vX.Y.Z` tag instead of
  `release/vX.Y.Z`, so "release" only ever means a branch, never a tag. Existing `release/vX.Y.Z` tags are
  ignored when computing the next one, so recreate them as `prod/vX.Y.Z` before bumping.
- Known issue: `compute-release-tag` treats every run as a hotfix (patch bump). Fixed in v0.7; use that
  instead.

## v0.5

- `compute-qa-tag` / `compute-release-tag` — tags now live under dedicated `qa/` and `release/` namespaces
  (`qa/vX.Y.0.N` and `release/vX.Y.Z`) instead of flat `vX.Y.0-qa.N` / `vX.Y.Z`, so QA and production tags
  are visually and programmatically distinguishable (e.g. `git tag --list "release/*"`). Tags in the old format
  are ignored when computing the next one: QA numbering restarts at `.1` for each release, and existing
  `vX.Y.Z` production tags must be recreated as `release/vX.Y.Z` before bumping.
- `sync-main-into-releases` — new action: merges `main` into every `release/v*` branch that doesn't already
  contain it, and pushes the result. Skips branches with nothing to merge, which also prevents a release
  branch's own merge into `main` from looping back into itself. Requires a non-default push token so the
  sync push retriggers each branch's own CI. Until v0.7, the caller's checkout also needs
  `persist-credentials: false` for that to work.

## v0.4

- `resolve-qa-base-ref` — new action: resolves and checks out whichever branch is actually under QA testing (a release
  branch, or `main` if none is active), regardless of whether `main`, the release branch, or a
  `longtest/*` branch triggered the run.
- `merge-longtest-branches` — new action: ephemerally merges every active `longtest/*` branch (long-lived
  branches for extended external testing that must never reach `main`) on top of the QA base, for the build
  only — never pushed. This is what lets long-lived test work stay visible in QA at all times, even while a
  release is being tested, without ever leaking into a production release.
- To use these, add `longtest/*` to the QA workflow's push trigger, and run `compute-qa-tag` on the resolved
  base commit rather than after `merge-longtest-branches`, so QA tags never point at the ephemeral merge (see
  the usage example in [README.md](README.md)).

## v0.3

- `compute-release-tag` — now auto-detects minor vs. patch by looking for the highest `release/vX.Y` merge
  commit into `main` since the last tag, instead of requiring a manual `bump` input every time. The `bump`
  input is now optional and only needed to force a choice (e.g. if a merge was squashed instead of a real
  merge commit).

## v0.2

- `scripts/promote-to-qa.sh` — reworked to push an empty "chore: promote to QA" commit after updating
  `QA_RELEASE_BRANCH`, instead of manually dispatching `qa-deploy.yml`. This reuses the normal push-based
  trigger (same as any other sync-with-main push) instead of a separate manual-trigger code path. Repos need a
  QA workflow triggered by pushes to the active release branch for this to deploy anything.

## v0.1

- `compute-qa-tag` — creates/pushes the next `vX.Y.0-qa.N` tag for a release branch.
- `compute-release-tag` — creates/pushes the next production `vX.Y.Z` tag (minor/patch bump).
- `scripts/promote-to-qa.sh` — switches the `QA_RELEASE_BRANCH` org variable and triggers `qa-deploy.yml`
  across all repos that have that branch.
