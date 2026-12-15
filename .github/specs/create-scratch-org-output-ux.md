---
slug: create-scratch-org-output-ux
status: implemented-local-validation
github-epic: 1075
---

# create-scratch-org.sh: readable, coloured output and progress indicators

## Current user documentation

This specification records the original output contract and subsequent
PowerShell extension, not the current independent script implementations.
The Bash, PowerShell and CMD entry points now forward to the Node-based
compatibility launcher. Current dependency reporting includes a local
interactive HTML/SVG explorer.
See the maintained [usage guide](../../bin/README.md),
[command reference](../../bin/COMMANDS.md) and
[verification matrix](../../bin/COMPATIBILITY.md) for those surfaces and their
current validation limits. The earlier problem statement below is historical.

## Problem statement

`bin/create-scratch-org.sh` prints long, flat output. Settings appear as a list of more than 40 unaligned lines, phases are not separated, and statuses are hard to see. Only warnings and the final status use colour. Package installation can take many minutes per package without a sign that the script is still working, and there is no position indicator such as "package 3 of 12". The full Salesforce CLI output of every successful package install is printed, which hides the important lines.

Several flows also lack offline tests: package installation retries, `--update-packages` version comparison, `--package-plan`, `--self-check`, `--delete-org-only`, `--help`, and the run summary.

## Desired outcome

A developer can see at a glance which phase is running, how far it has come, and whether each step succeeded, was skipped, or failed. Colour and icons support the text but never replace it, so the output stays readable in CI logs, with `NO_COLOR`, and in terminals without UTF-8. Existing messages that tests and users depend on keep their wording.

## Guiding decisions

- Use a small set of output helpers (section, phase, step, success, warning, failure, key/value, progress) instead of ad hoc `echo` calls.
- Colour precedence is **`--color`/`--no-color` > `NO_COLOR` > `FORCE_COLOR` > terminal detection**, following <https://no-color.org> and the common `FORCE_COLOR` convention.
- Use Unicode icons only when the locale is UTF-8; otherwise use ASCII equivalents.
- Show animated spinners only on an interactive terminal outside CI. Non-interactive output prints one start line and one result line.
- Keep the dry-run `Would run:` lines, error messages, and documented messages unchanged in wording so existing tests and habits keep working.
- Do not change behaviour, defaults, or the commands the script runs.
- The initial delivery covered Bash. The PowerShell parity extension below applies the same output contract following the user's request on 2026-10-23.

## Functional requirements

### Output foundation

- **REQ-300:** All status output goes through shared helpers with consistent styling: green check for success, yellow warning sign for warnings, red cross for failures, cyan marker for steps, dimmed text for secondary detail.
- **REQ-301:** Colour is enabled only when stdout is a terminal and `TERM` is not `dumb`. `NO_COLOR` (any non-empty value) disables colour; `FORCE_COLOR` (non-empty, not `0`) enables it in non-terminal output; `--color` and `--no-color` override both.
- **REQ-302:** Icons are Unicode when `LC_ALL`, `LC_CTYPE`, or `LANG` declares UTF-8, otherwise ASCII.
- **REQ-303:** Errors are printed as a single highlighted failure block without the misleading generic "Installation failed." line for non-installation errors.

### Progress

- **REQ-310:** The main run is divided into numbered phases (`[n/N]`) covering only the phases that actually run: scratch org, packages, post-steps, and dependency retrieval.
- **REQ-311:** Package install, update, and plan loops show the position of each package (`[i/N] package-name`).
- **REQ-312:** Selected post-steps show their position (`[i/N] step`); unselected post-steps are listed on one line instead of one line each.
- **REQ-313:** Package installation shows a spinner with elapsed time on an interactive terminal and a start line plus a result line with duration otherwise. Retries show the attempt number.
- **REQ-314:** Salesforce CLI output from a successful package install is hidden unless `--verbose` is given. Output from a failed install is always shown.

### Readable summaries

- **REQ-320:** Settings are grouped (target, scratch org, project and packages, post-steps, pool, install key) with aligned labels, and active modes are listed on one line.
- **REQ-321:** The run summary shows a coloured status, timing, org action, package counts with icons, post-steps, and actions.
- **REQ-322:** Self-check results use the same icons, and the summary table colours the status column without breaking alignment.

### Tests

- **REQ-330:** Offline tests verify that non-terminal output has no ANSI escape sequences, that `FORCE_COLOR` and `--color` enable colour, and that `NO_COLOR` and `--no-color` disable it.
- **REQ-331:** Offline tests verify phase, package, and post-step progress counters.
- **REQ-332:** Offline tests verify package install retries for transient errors, no retry for other errors, and that failed CLI output is shown.
- **REQ-333:** Offline tests cover `--update-packages` (install missing, update lower, skip equal, no downgrade), `--package-plan`, `--self-check`, `--delete-org-only`, `--help`, and the run summary for success and failure.

### Source tracking and recovery

Manual use exposed a defect shared by `create-scratch-org.sh`, `create-scratch-org.ps1`, and `sf-project project configure`: the `deploy` step reset source tracking _before_ deploying. Tracking then marked all local source as synced, and Salesforce CLI reported "No changes to deploy". Running the post-steps again did not help.

- **REQ-340:** In all three tools, the `deploy` post-step deploys first. Source tracking is reset only after the selected post-steps have succeeded.
- **REQ-341:** A full-deploy option (`--full-deploy`, `-FullDeploy`, `sf-project project configure --full-deploy`) runs `sf project delete tracking --target-org <alias> --no-prompt` before the deploy. The next deploy then treats all local source as new while keeping `.forceignore` and package-directory scope. It changes only local tracking files, not the org.
- **REQ-342:** `create-scratch-org.sh --redeploy` and `create-scratch-org.ps1 -Redeploy` are shortcuts for "post-steps only, `deploy` step only, full deploy" against the configured org.
- **REQ-343:** After the deploy step, the scripts print how to force a full deploy if no changes were deployed.

### Help

- **REQ-350:** `create-scratch-org.sh --help` starts with a short description and a "Common tasks" section that maps everyday goals to commands. These include a new scratch org, re-running post-steps, forcing a redeploy, updating packages, previewing, and checking setup.
- **REQ-351:** Options are grouped by purpose (target and scratch org, what to run, packages, preview and checks, maintenance, configuration, output) instead of one long list. Environment variables are listed separately.
- **REQ-352:** The PowerShell help lists the same common tasks, including `-Redeploy` and `-FullDeploy`.

## Delivery order

| Step | Issue | Title | Requirements |
| ---: | ----- | ----- | ------------ |
| 1 | #1071 | Output foundation: colours, icons and helpers | REQ-300 to REQ-303 |
| 2 | #1072 | Progress indicators for phases, packages and post-steps | REQ-310 to REQ-314 |
| 3 | #1073 | Readable settings, run summary and self-check | REQ-320 to REQ-322 |
| 4 | #1074 | Offline tests for output and untested flows | REQ-330 to REQ-333 |
| 5 | #1076 | Deploy must not be preceded by a source-tracking reset; add full redeploy | REQ-340 to REQ-343 |
| 6 | #1077 | Make `--help` task-oriented and grouped | REQ-350 to REQ-352 |

## Verification strategy

- `bash -n` on the script and the test.
- `bash bin/tests/create-scratch-org.test.sh` with the fake `sf` on `PATH`. No Salesforce org is contacted.
- Manual visual check of a dry run in an interactive terminal (`./bin/create-scratch-org.sh --dry-run`) and with `NO_COLOR=1`.
- Authenticated scratch-org verification is not part of this work and must not be reported as passed.

## Out of scope

- Changes to CMD launchers beyond forwarding the PowerShell output parameters.
- Changing which Salesforce CLI commands run, or their arguments, except the source-tracking order and full-deploy option (REQ-340 to REQ-342).
- `sf-project` web API support for `fullDeploy`; the CLI option is enough for recovery.
- Moving warnings and errors from stdout to stderr.

## Issue mapping

- Epic: #1075
- Delivery issues: #1071, #1072, #1073, #1074, #1076, #1077

## Implementation status

### PowerShell parity extension (2026-10-23)

PowerShell must provide the same readable phases and outcome model as Bash, not just functional command parity.
This extension does not authorize Salesforce access or change command arguments, source scope or org lifecycle.

- **PS-UX-001:** Show grouped settings, effective target/configuration, active modes and selected post-steps before work starts. Never print the installation key.
- **PS-UX-002:** Number only active phases; show `[i/N]` counters for packages and selected post-steps. Print operation start and result with elapsed seconds.
- **PS-UX-003:** While a command is running, show an elapsed-time spinner in an interactive terminal outside CI. In redirected logs/CI, emit plain `Still running:` feedback every five seconds with no cursor-control animation. Do not invent Salesforce completion percentages.
- **PS-UX-004:** Keep command results separate from UI so JSON parsing and exit codes are preserved. Hide successful raw CLI output unless `-Verbose`; always show failed command details and redact the configured key.
- **PS-UX-005:** Provide `-Color` / `-NoColor` with the same CLI/environment/terminal precedence as Bash; plain-text/ASCII output remains readable without color or UTF-8.
- **PS-UX-006:** Print a final summary on success and failure, including status, timing, org action, package categories and completed/skipped post-steps. Dry-run actions are planned, not completed. Failed or skipped steps must not be counted as run.
- **PS-UX-007:** Offline tests must assert the actual output shape, color precedence, quiet/verbose/error output and package/step counts. A delayed fake command must prove progress appears before the script exits, not merely in a captured result afterwards.

The PowerShell worker uses the ThreadJob module bundled with PowerShell 7 to capture CLI results while the main runspace renders progress. The worker retains native invocation rather than evaluating a constructed shell command; existing argument-boundary and failure tests remain mandatory.

Windows rendering and process execution still require #1148; Mac offline results must not be described as Windows or authenticated Salesforce verification.

PowerShell validation evidence:

- Output tests initially failed with 27 assertions before the implementation.
- `pwsh -NoLogo -NoProfile -File bin/tests/create-scratch-org.Tests.ps1`: 179 assertions passed on macOS, with one explicitly skipped Windows-only group. The delayed fake deploy emitted a heartbeat while the child process was still running.
- `npm run test:node`: 34 tests passed.
- `bash bin/tests/create-scratch-org.test.sh`: 282 assertions passed.
- Focused Prettier checks and `git diff --check` passed.
- These checks use fake CLI executables. They do not verify Windows terminal rendering or an authenticated Salesforce setup.

### Earlier Bash delivery

All delivery issues are implemented and committed on `scripts-tooling-pr`; they are awaiting PR review and merge. Validation run on 2026-10-02:

- New offline tests were written first and failed (26 failing assertions) before the implementation.
- `bash bin/tests/create-scratch-org.test.sh` passes 258 assertions offline (Bash 5.3), including 25 new tests for colour, icons, phases, progress counters, install retries, `--verbose`, `--update-packages`, `--package-plan`, `--self-check`, `--delete-org-only`, `--help`, and the run summary.
- The spinner path was checked under a pseudo-terminal (`script`) with a fake `sf`.
- With macOS `/bin/bash` 3.2, `test_empty_preserve_list_keeps_nothing` fails. The failure already exists in the committed script (empty array under `set -u` in `is_preserved_root_file`) and is outside this specification.

Related fix found during manual use: the `deploy` post-step reset source tracking _before_ `sf project deploy start`, so tracking reported "No changes to deploy" and nothing was deployed. Fixed under #1076 (REQ-340 to REQ-343):

- `create-scratch-org.sh`, `create-scratch-org.ps1` and `sf-project project configure` now deploy first and reset tracking afterwards.
- `--full-deploy` / `-FullDeploy` / `sf-project project configure --full-deploy` delete local tracking before the deploy.
- `--redeploy` / `-Redeploy` combine post-steps-only, deploy only, and full deploy.
- The scripts print a `--redeploy` hint after a tracked deploy.

`--help` was reorganized under #1077 (REQ-350 to REQ-352) into a description, "Common tasks", option groups and environment variables.

Validation for #1076 and #1077:

- The new tests were written first and failed: 15 Bash assertions and 5 `sf-project` contract tests.
- `bash bin/tests/create-scratch-org.test.sh` passes 286 assertions, including a fake-pool regression test confirming configured post-steps continue after a successful pool fetch.
- `npm run check` in `tools/salesforce-project-cli` passes: 190 core tests, 16 web tests, docs check, type-check and build.
- The PowerShell harness was not run because `pwsh` is not installed locally.

Authenticated verification against a scratch org was not run and is not claimed as passed.
