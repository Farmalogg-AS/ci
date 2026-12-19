# ci

Shared GitHub Actions used across Farmalogg project repos. Public so any repo in the org can reference it via `uses:`
without extra access configuration. Contains no secrets, infrastructure names or business logic: the generic git steps
(tagging, resolving the QA base branch, merging) of the flow described in [RELEASE-FLOW.md](../RELEASE-FLOW.md)
([GitHub](https://github.com/Farmalogg-AS/root/blob/main/RELEASE-FLOW.md)), and build steps several repos share.
Anything repo- or environment-specific, including credentials, is passed in as inputs by the calling workflow.

## Actions

- `.github/actions/compute-qa-tag` — creates and pushes the next `qa/vX.Y.0.N` tag for a release branch, or a
  unique `qa/branch/<branch>/<run>` tag for any other branch deployed to QA. The tag annotation records the
  base commit, the merged `longtest/*` branches, the image, the trigger and a link to the run, and for release
  branches, the changes since the previous QA tag of that release (or the latest prod tag).
- `.github/actions/compute-release-tag` — creates and pushes the next production `prod/vX.Y.Z` tag: `vX.Y.0` if
  `release/vX.Y` was merged into `main` since the latest one, detected from that release's QA tags having
  reached `main`, otherwise the next patch. `bump` forces minor or patch, and `version` sets the version itself,
  e.g. to give several repos the same one. With `dry_run`, it only computes and checks the tag, so a workflow can
  fail on a bad `version` before it deploys. The tag annotation records the previous tag, why it bumped minor
  or patch, the image, the trigger and a link to the run, and the changes since the previous tag.
- `.github/actions/resolve-qa-base-ref` — figures out which branch (a release branch, or `main`) is actually
  under QA testing right now, checks it out, and outputs its name and commit. Used so a push to `main`, the
  active release branch, or any `longtest/*` branch all resolve to the same QA deploy correctly. Uses `main`
  if `QA_RELEASE_BRANCH` is empty, or names a branch that doesn't exist in the repo (e.g. a shipped release
  whose branch was deleted), with a warning in the latter case.
- `.github/actions/merge-longtest-branches` — ephemerally merges every active `longtest/*` branch on top of
  the current checkout, for long-lived external-test work that must always be visible in QA. Never pushed
  anywhere; exists only for the build that follows. Outputs which branches it merged, at which commit.
- `.github/actions/sync-release-branches` — merges the pushed branch into the next release branch:
  `main` into the lowest `release/vX.Y`, a release branch into the next higher one. Its push retriggers that
  branch's own CI, including this sync, so changes cascade up through every later release. Skips release
  branches already merged into `main` (shipped), so shipping a release doesn't push and redeploy it again. A push to
  `main` also merges `main` into every `longtest/*` branch; a conflict fails the job for that branch only.
- `.github/actions/setup-java-maven` — installs a JDK with Maven caching, and optionally configures an
  authenticated Maven repository (e.g. GitHub Packages) to resolve dependencies from.
- `.github/actions/deploy-container-app` — logs in to Azure and the container registry, builds and pushes a
  Docker image tagged with the commit hash, and deploys it to an Azure Container App.
- `.github/actions/scan-image` — builds the Docker image from the checkout, without pushing it, and scans it with
  Trivy for known vulnerabilities in its OS packages and application libraries. It fails on HIGH and CRITICAL ones
  that have a fixed version, unless the repo's `.trivyignore` lists them (one vulnerability ID per line). With
  `report_file`, it instead writes every HIGH and CRITICAL finding, fixed or not, to that JSON file and doesn't fail.
- `.github/actions/kotlin-static-analysis` — runs detekt and ktlint on the Kotlin files changed since a base
  commit, and reports the findings the changes add as warning annotations (GitHub shows the first 10) and in the job
  summary. It never fails on findings. detekt findings a file already had at the base commit aren't reported, even if
  their lines moved; every ktlint finding in a changed file is. The action holds the shared detekt config
  (`detekt.yml`), and the script that does the work (`report-new-findings.sh`), which developers and AI agents also
  run locally (see [Running the static analysis locally](#running-the-static-analysis-locally)).

The tag actions share scripts in `.github/actions/lib/` for their annotations. `describe-changes.sh` lists the
changes, grouping commits by their `<type>: <description>` subject: `feat`, `fix`, `perf` and `vis` commits are
listed, other types only counted.

## Workflows

- `.github/workflows/maven-verify.yml` — a reusable workflow that checks out the calling repo and runs
  `mvn verify`, which builds it and runs its tests, under Spring's default profile like a local run. The Kotlin
  repos with tests run it on pull requests, so a failing test shows up before the merge rather than in the next
  deploy. It pulls the Docker images given in `test_images` in the background while Maven compiles, so tests that
  start a container don't wait for the pull. With `scan_image`, a separate `scan` job then builds the repo's Docker
  image from the tested jar and scans it with `scan-image`, so a vulnerability fails its own check rather than the
  tests'. It skips Dependabot's pull requests, since their runs can't read the repo's secrets.
- `.github/workflows/maven-scan.yml` — a reusable workflow that builds the calling repo's jar without running the
  tests, then builds its Docker image and scans it with `scan-image`. The deployed Kotlin repos run it on every push to
  `main`, so a vulnerability the merge brings in fails a check right away.
- `.github/workflows/scheduled-scan.yml` — a reusable workflow that scans `main` and every `release/v*` and `longtest/*`
  branch of the calling repo, found at run time, and uploads each one's HIGH and CRITICAL findings (fixed or not) as a
  `vulnerability-scan-*` artifact, for the repo that tracks them to download. With `ecosystem: maven` it builds the jar
  first. The deployed repos run it every day, since vulnerabilities get published for what's already
  deployed or about to ship. It fails only when a branch can't be scanned, not on findings.
- `.github/workflows/maven-dependency-submission.yml` — a reusable workflow that resolves the calling repo's full
  Maven dependency tree, transitive dependencies included, and submits it to GitHub's dependency graph. GitHub
  otherwise reads only `pom.xml`, so Dependabot alerts would miss the libraries that the declared ones pull in. The
  Kotlin repos run it on pushes to `main`, since Dependabot alerts cover the default branch only.

See [CHANGELOG.md](CHANGELOG.md) for what changed in each version tag, and [CONTRIBUTING.md](CONTRIBUTING.md)
for how to make and release changes.

## Usage

Replace `v0.N` with the latest version tag, the top section of [CHANGELOG.md](CHANGELOG.md). The examples set every
required input. Each `action.yml` and each workflow's `on: workflow_call` block lists all inputs, outputs and secrets.

```yaml
- name: Create QA tag
  uses: Farmalogg-AS/ci/.github/actions/compute-qa-tag@v0.N
  with:
    release_branch: ${{ vars.QA_RELEASE_BRANCH }}
```

```yaml
# Right after checkout, so a bad version fails before the deploy.
- name: Check the release tag
  uses: Farmalogg-AS/ci/.github/actions/compute-release-tag@v0.N
  with:
    bump: ${{ inputs.bump != 'auto' && inputs.bump || '' }}
    version: ${{ inputs.version }}
    dry_run: true

# ... build and deploy, e.g. with deploy-container-app as step "deploy" ...

- name: Create release tag
  uses: Farmalogg-AS/ci/.github/actions/compute-release-tag@v0.N
  with:
    bump: ${{ inputs.bump != 'auto' && inputs.bump || '' }} # auto-detects minor/patch when empty
    version: ${{ inputs.version }} # optional, e.g. 2.3.1, instead of bumping
    image: ${{ steps.deploy.outputs.image }} # optional, recorded in the tag annotation
```

```yaml
- name: Resolve which branch is actually under QA testing
  id: qa_base
  uses: Farmalogg-AS/ci/.github/actions/resolve-qa-base-ref@v0.N
  with:
    qa_release_branch: ${{ vars.QA_RELEASE_BRANCH }}

- name: Merge active longtest/* branches (ephemeral, not pushed)
  id: longtest
  uses: Farmalogg-AS/ci/.github/actions/merge-longtest-branches@v0.N

# ... build and deploy, e.g. with deploy-container-app as step "deploy" ...

# Tag only after a successful deploy, and on the real base commit rather than the ephemeral longtest merge.
- name: Restore QA base commit for tagging
  run: git checkout --detach "${{ steps.qa_base.outputs.base_sha }}"

- name: Create QA tag
  uses: Farmalogg-AS/ci/.github/actions/compute-qa-tag@v0.N
  with:
    release_branch: ${{ steps.qa_base.outputs.base_ref }}
    longtest_branches: ${{ steps.longtest.outputs.merged }} # optional, listed in the tag annotation
    image: ${{ steps.deploy.outputs.image }} # optional, recorded in the tag annotation
```

```yaml
# Run on pushes to main and release/v*
- name: Sync into the next release branch
  uses: Farmalogg-AS/ci/.github/actions/sync-release-branches@v0.N
  with:
    push_token: ${{ secrets.SYNC_RELEASE_BRANCHES_PAT }} # a PAT/App token, NOT the default GITHUB_TOKEN
```

```yaml
- name: Set up Java and Maven
  uses: Farmalogg-AS/ci/.github/actions/setup-java-maven@v0.N
  with:
    maven_repository_url: https://maven.pkg.github.com/<owner>/<repo> # omit if no extra repository is needed
    maven_repository_username: ${{ secrets.GH_PACKAGES_USERNAME }}
    maven_repository_password: ${{ secrets.GH_PACKAGES_TOKEN }}
```

```yaml
- name: Deploy to Azure Container Apps
  uses: Farmalogg-AS/ci/.github/actions/deploy-container-app@v0.N
  with:
    azure_credentials: ${{ secrets.AZURE_CREDENTIALS }}
    registry_login_server: ${{ vars.REGISTRY_LOGIN_SERVER }}
    registry_username: ${{ vars.REGISTRY_USERNAME }}
    registry_password: ${{ secrets.REGISTRY_PASSWORD }}
    image_name: ${{ vars.APP_NAME }}
    container_app_name: <container app>
    resource_group: <resource group>
```

```yaml
# Run on pull_request
- uses: actions/checkout@v7

- name: Report new Kotlin static analysis findings
  uses: Farmalogg-AS/ci/.github/actions/kotlin-static-analysis@v0.N
  with:
    base_ref: ${{ github.event.pull_request.base.sha }}
```

```yaml
# Run on pull_request, after a step that creates any file the Dockerfile copies but the checkout doesn't have
- name: Scan the Docker image for vulnerabilities
  uses: Farmalogg-AS/ci/.github/actions/scan-image@v0.N
```

```yaml
# A job, not a step. Run on pull_request
test:
  uses: Farmalogg-AS/ci/.github/workflows/maven-verify.yml@v0.N
  with:
    scan_image: true # optional, also scans the Docker image the Dockerfile builds from the tested jar, in a scan job
    test_images: mcr.microsoft.com/mssql/server:2022-latest # optional, images the tests start, separated by spaces
    maven_repository_url: https://maven.pkg.github.com/<owner>/<repo> # omit if no extra repository is needed
  secrets:
    maven_repository_username: ${{ secrets.GH_PACKAGES_USERNAME }}
    maven_repository_password: ${{ secrets.GH_PACKAGES_TOKEN }}
```

```yaml
# A job, not a step. Run on push to main
scan:
  uses: Farmalogg-AS/ci/.github/workflows/maven-scan.yml@v0.N
  with:
    maven_repository_url: https://maven.pkg.github.com/<owner>/<repo> # omit if no extra repository is needed
  secrets:
    maven_repository_username: ${{ secrets.GH_PACKAGES_USERNAME }}
    maven_repository_password: ${{ secrets.GH_PACKAGES_TOKEN }}
```

```yaml
# A job, not a step. Run on a daily schedule
scheduled-scan:
  uses: Farmalogg-AS/ci/.github/workflows/scheduled-scan.yml@v0.N
  with:
    ecosystem: maven # or npm
    empty_files: .env # optional, files the Dockerfile copies that the deploys write
    maven_repository_url: https://maven.pkg.github.com/<owner>/<repo> # omit if no extra repository is needed
  secrets:
    maven_repository_username: ${{ secrets.GH_PACKAGES_USERNAME }}
    maven_repository_password: ${{ secrets.GH_PACKAGES_TOKEN }}
```

```yaml
# A job, not a step. Run on push to main, with permissions: contents: write
submit-dependencies:
  uses: Farmalogg-AS/ci/.github/workflows/maven-dependency-submission.yml@v0.N
  with:
    directory: . # optional, the Maven project's directory
    maven_repository_url: https://maven.pkg.github.com/<owner>/<repo> # omit if no extra repository is needed
  secrets:
    maven_repository_username: ${{ secrets.GH_PACKAGES_USERNAME }}
    maven_repository_password: ${{ secrets.GH_PACKAGES_TOKEN }}
```

The git actions (all but `setup-java-maven`, `deploy-container-app`, `scan-image` and `kotlin-static-analysis`) expect
the calling job's checkout step to use `fetch-depth: 0`, since they read tag history or merge branches. The tag actions
also need `permissions: contents: write` to push the tag. `sync-release-branches` pushes with `push_token` instead,
because pushes made with `GITHUB_TOKEN` don't trigger the release branches' own workflows. The token needs
Contents and Workflows write access (the `repo` and `workflow` scopes on a classic PAT); without Workflows, GitHub
rejects any sync that brings workflow-file changes the target branch doesn't have yet.

Only steps and jobs that are the same in several repos live here. Triggers, choosing which environment to deploy
to, the deploy's build command, and when to tag stay in each project's own workflow files.

## Running the static analysis locally

Install detekt, ktlint and jq (`brew install detekt ktlint jq`), then run the script from the Kotlin repo you
changed, with the branch your changes are based on:

```
<path to ci>/.github/actions/kotlin-static-analysis/report-new-findings.sh origin/release/v2.4
```

It prints the new findings in the files changed since that branch, including uncommitted and untracked files, and
exits 1 if there are any. It runs `detekt` and `ktlint` from `PATH`, or the commands in `$DETEKT` and `$KTLINT`.
It prints `No changed Kotlin files.` when no Kotlin files changed. If Kotlin files changed but neither tool finds
anything new, it prints `No new findings in the N changed Kotlin files.`.

## Scripts

- `scripts/promote-to-qa.sh <release-branch>` — switches which release is under QA testing: updates the
  `QA_RELEASE_BRANCH` org variable, then pushes an empty `chore: promote <release-branch> to QA` commit to that
  branch in every repo, so the normal push-based trigger (`qa.push.yml`) fires, deploys and creates the
  tag. Repos without that branch get it cut from `main` first, so `main`'s changes reach TEST and QA there too
  and the repo stays on the same `vX.Y` as the rest. Repos that have the branch but not yet the new `qa.push.yml`
  still get the empty commit; it just doesn't deploy anything there.

  It needs:
  - the `gh` CLI, logged in with rights to set org variables (on a classic token, the `admin:org` scope:
    `gh auth refresh -h github.com -s admin:org`);
  - git credentials for `git push` (e.g. `gh auth setup-git`);
  - push access to the release branch in every repo in `REPOS`.

### Doing it manually, without the script

1. Update the `QA_RELEASE_BRANCH` org variable (Settings → Organization → Secrets and variables → Actions →
   Variables) to the new release branch, e.g. `release/v2.4`.
2. In each repo that doesn't have that branch yet, cut it from `main`. Then push a commit to it in every repo. If
   you're merging `main` in anyway (the normal "sync" step), that push is enough — it'll trigger the deploy now
   that the variable points there. If the branch is already fully up to date and there's nothing to merge, push
   an empty commit instead so there's still something to trigger it:
    ```
    git checkout release/v2.4
    git commit --allow-empty -m "chore: promote release/v2.4 to QA"
    git push origin release/v2.4
    ```
