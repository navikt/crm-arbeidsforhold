# Terminal output: style and examples

This is the style contract for `sf-project` terminal output. Use it when adding or changing commands. The examples use synthetic data, omit some repeated lines, and show plain output; values, timings, and messages depend on the command.

Follow the [Command Line Interface Guidelines](https://clig.dev/) as closely as practical and use the [Salesforce CLI command reference](https://developer.salesforce.com/docs/platform/salesforce-cli-reference/guide/cli_reference.html) as the reference for familiar command structure, flags, and help. Design for people and composable automation: make actions discoverable, group information, give actionable errors, use color deliberately, and preserve machine-readable output.

Safety and established contracts take priority over visual or syntactic imitation. In particular, keep destructive operations explicit, describe dry runs accurately, and do not change JSON schemas, output channels, exit codes, or flag meanings merely to imitate `sf`. Document intentional differences and cover them with tests. These references guide new work; they do not imply that every Salesforce CLI flag or behavior already exists here.

## Requirements

1. Make the operation and its target clear. Separate sections with whitespace and use indentation to show which details belong together.
2. Use `-` for individual details in grouped lists. Use numbered workflow steps and the `+--` / `|` tree for nested workflow plans; show post-steps inside their parent step.
3. Use short status labels and keep the meaning readable without color. Distinguish planned work from completed work: never describe a dry-run action or available package update as already performed.
4. Report failures with the cause and a concrete next action when available. Do not hide warnings, partial completion, skipped items, or exit codes.
5. Summaries must identify what they count. Highlight nonzero failures in red, warnings or missing packages in yellow, plans and headings in cyan, and successful completion in green when color is enabled. Zero warnings and failures stay neutral.
6. Never depend on color alone. Color is automatic for a terminal, `--color` forces it, and `--no-color` disables it. JSON must not contain ANSI styling.
7. Respect existing output channels and machine contracts. Operation events use NDJSON; inspection and workflow-list commands return a single JSON document. Human output is not a parsing API. Errors that occur before an event stream can be written go to stderr.
8. Never print secrets or unredacted diagnostic data. Diagnostic progress is visible only with `--verbose`. Examples and tests use synthetic data.
9. Keep Commander help in its familiar `Usage`, `Options`, and `Commands` form. Short standalone messages, such as a server address or parser error, need no decorative heading.
10. Add focused tests for each new rendering case, including plain, colored, JSON, error, and dry-run variants when applicable. Catalogue every distinct layout and direct-write/error variant, and update the CLI reference when its contracts change.

Use a blank line between an operation heading, its results, and each summary; separate a standalone post-step group from preceding target or package details. Keep consecutive progress and package-result lines compact. Separate organization headings and workflow-list guidance headings from their content; separate a configuration-preview heading from its generated document. In workflow plans, use continuation lines to separate post-steps without breaking their tree, and a blank line before the overall workflow summary. Do not insert decorative lines or blank records into JSON.

`--dry-run` describes the command's intended changes, not necessarily every file it can produce. For example, `dependencies check --report` or `--plan-file` can write the requested report or plan even when manifest fixes are not applied. Only a workflow dry run promises the displayed `no changes made` message.

## Color and status key

| Meaning                           | Color when enabled | Plain-text examples             |
| --------------------------------- | ------------------ | ------------------------------- |
| Section, plan, neutral or skipped | Cyan               | `Workflow plan`, `PLAN`, `SKIP` |
| Success                           | Green              | `OK`, `PASS`                    |
| Warning, retry or missing package | Yellow             | `WARNING`, `RETRY`, `MISSING`   |
| Failure                           | Red                | `FAILED`, `FAILURE`             |

Interactive output can use symbols such as `✓`, `✗`, `⚠`, `→`, and `↻` instead of their plain equivalents. Adjacent text and the summary retain the meaning. `--no-color` uses plain labels and contains no ANSI escapes.

## Output catalogue

Apply the contract to both shared event rendering and direct writes:

| Output family                                                         | Examples and checks                                                                             |
| --------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| Operation events, progress, retries, warnings, failures and summaries | Renderer tests in `test/unit/output.test.ts`; command contract tests                            |
| Workflow list, empty state and JSON document                          | `test/contract/workflow-list-details.test.ts`                                                   |
| Workflow run and nested plans                                         | `test/contract/workflow-run.test.ts`                                                            |
| Package planning, installation, partial failure and mock scenarios    | `test/contract/packages-plan.test.ts`, `test/contract/packages-install-update.test.ts`          |
| Org list, status, info and JSON document                              | `test/contract/org-inspection.test.ts`                                                          |
| Doctor, coverage and dependency operations                            | `test/contract/doctor.test.ts`, `test/unit/package-coverage.test.ts`, dependency contract tests |
| Configuration preview and write                                       | `test/contract/config-init.test.ts`                                                             |
| Help, parser errors and legacy wrappers                               | CLI contract and exit-code tests; preserve Commander help conventions                           |
| Web startup and operation events                                      | `test/contract/web-start.test.ts`, `test/contract/web-server.test.ts`                           |

The catalogue covers the distinct output layouts and states. Values, package names, operation names, error causes, paths, and elapsed times vary; it cannot enumerate every combination of dynamic values. New or changed variants must be checked and added when they introduce a distinct layout or contract.

| Variation                                | Required presentation                                                                           |
| ---------------------------------------- | ----------------------------------------------------------------------------------------------- |
| Help, parser error, confirmation refusal | Command-specific help on stdout; actionable errors on stderr                                    |
| Operation or workflow                    | Start, step/progress, success or failure, duration and final summary                            |
| Plan or dry run                          | Planned work is labelled; no completed mutation is claimed                                      |
| Status                                   | Run, planned, skipped, warning, retry, success, failure and cancellation remain distinguishable |
| Package                                  | Missing, installed, update available or performed, skipped, higher version and failed           |
| Org                                      | List, empty list, status, detail, unknown and inaccessible values                               |
| Reports and configuration                | Preview, written paths and recovery errors identify the affected file                           |
| Machine output                           | One JSON document for inspection/list commands, NDJSON for operation events; no ANSI escapes    |
| Terminal presentation                    | Automatic, forced color and no-color; meaning remains clear without color                       |

### Help and invalid arguments

```text
Usage: sf-project org [options] [command]

Options:
  -h, --help                display help for command

Commands:
  list [options]
  status [options] [alias]
  info [options] <alias>
  create [options]
  replace [options]
  delete [options]
  help [command]            display help for command
```

Argument errors are sent to stderr. The legacy `create-scratch-org` wrapper has separate help because it accepts legacy options rather than `sf-project` subcommands.

```text
Usage: create-scratch-org [options]

Compatibility wrapper for the original scratch-org script. It accepts legacy options, not sf-project subcommands.
```

For example, an unrecognized option produces this on stderr and exits with code `2`:

```text
error: unknown option '--not-a-real-option'
```

### Confirmation and recovery errors

The following refusal is written to stderr when replacement is requested without `--yes`; no org is changed:

```text
Replacing scratch org example requires --yes; no org was changed.
```

An interrupted dependency refresh can separately report a restoration failure on stderr:

```text
Unable to restore .forceignore after interruption: Permission denied
```

Preserve the transaction files and use `sf-project dependencies recover --dry-run` to inspect recovery before making changes. Failure or cancellation must not be presented as a completed operation.

### Configured workflows

```text
Configured workflows:

----------------------------------------
  "scratch-setup"

    1. org.create
       - Creates or acquires a scratch org; does not replace an existing org.

    2. project.configure
       - Configures an existing scratch org; does not create or delete it.
       - Post-steps: deploy (project default; can be overridden)
       - Packages: installed or updated (default; can be overridden)
       - Full deploy: disabled (default; can be overridden)
       - Deploy uses --ignore-conflicts and resets source tracking afterward.
```

The list also shows how to create a workflow, supported step types, and a preview command. An empty list says no workflows are configured and still shows that guidance.

### Workflow plan with nested post-steps

```text
Workflow plan
  DRY RUN - no changes will be made

  +-- Step 1: project.configure
  |   - Target: example (configure, planned)
  |   - Would resolve and install packages
  |
  |   Post-steps of project.configure:
  |   +-- PLAN deploy
  |   |   - Deploy local Salesforce source; uses --ignore-conflicts and resets source tracking after success.
  |   |
  |   +-- PLAN data
  |   |   - Import configured dummy data and, if configured, missing users and their permission sets.
  |   +-- End post-steps
  |
  |   - Post-steps planned: 2 | skipped: 0 | warnings: 0 | failed: 0
  +-- End step 1: planned (0.00s)

  Workflow steps planned: 1 | skipped: 0 | warnings: 0 | failed: 0

Dry run complete - no changes made
```

In an actual run the heading is `Workflow run`, `RUN` identifies executed post-steps, and the summaries say `completed`. Other post-step statuses are `SKIPPED`, `WARNING`, and `FAILURE`. The command's exit code determines the final result.

```text
Workflow run

  Step 1: project.configure
    Target: example (configure, run)

    RUN deploy - deploy completed
    RUN data - data completed

    Post-steps completed: 2 | skipped: 0 | warnings: 0 | failed: 0
    project.configure complete (0.00s)

  Workflow steps completed: 1 | skipped: 0 | warnings: 0 | failed: 0
```

### Failed workflow plan

```text
Workflow plan
  DRY RUN - no changes will be made
  FAILED Resolve named workflow (0.00s)
  Cause: Unknown workflow: unknown
  Next action: Review the diagnostic output, correct the failure, and retry.

Dry run failed with exit code 2 - no changes made
```

### Standalone operation and plan

```text
org.create (dry run)

    Would verify that alias example is available
    Fetch a scratch org from the configured pool or create a new scratch org with the selected alias.
  Org summary: create example - planned

Dry run complete
```

Actual operations can additionally show steps, progress, retries, warnings, and a resource summary:

```text
org.create

  -> Acquire scratch org (attempt 1)
    Creating example
  RETRY Acquire scratch org: retry 2/3 in 1.50s - Connection reset
  WARNING Using fallback scratch creation
  OK Acquire scratch org (1.25s)

Summary: created 1 | installed 0 | updated 0 | skipped 0 | failed 0 | restored 0
OK org.create completed in 2.50s
```

A failure shows `FAILED`, a `Cause`, a `Next action`, and the final exit code. A failed standalone dry run ends with `Dry run failed with exit code …`; it does not make a blanket claim about report files.

### Package list and summaries

```text
packages.install (dry run) (mock)

    Preparing package plan for 2 dependencies

  [1/2] MISSING example-package: missing
  [2/2] UPDATE another-package: update

  PACKAGE SUMMARY
    1 package missing
    Total: 2 | Missing: 1 | Installed: 0 | Updates available: 1 | Skipped: 0 | Higher: 0 | Failed: 0

Dry run complete
```

Other package states are `OK` (`installed`), `UPDATE` (`update` or `updated`), `SKIP`, `HIGHER`, and `FAILED`. During a real install, the summary says `Updated`, not `Updates available`. A nonzero failed or missing count is highlighted; long-running work can show `...` heartbeat lines.

Version checks can print a proposed constraint and a preview instruction:

```text
package-one: 1.2.0.LATEST -> 1.2.3.LATEST
Preview only: 1 dependency constraint(s) can be updated; pass --apply to write
```

Dependency report output identifies both generated files:

```text
Markdown report: /project/reports/dependencies.md; HTML report: /project/reports/dependencies.html
```

If a later package needs a missing installation key after an earlier installation, the output retains the completed count and exits with code `5`:

```text
  [1/2] OK first-package: installed
  FAILED Resolve packages (0.00s)
  Cause: Package second-package requires PACKAGE_INSTALL_KEY
  Next action: Review the diagnostic output, correct the failure, and retry.

  PACKAGE SUMMARY
    1 package failed
    Total: 2 | Missing: 0 | Installed: 1 | Updated: 0 | Skipped: 0 | Higher: 0 | Failed: 1

Summary: created 0 | installed 1 | updated 0 | skipped 0 | failed 1 | restored 0
FAILED packages.install finished with exit code 5 in 0.00s
```

### Project post-steps

Outside a named workflow, post-steps use the same status vocabulary:

```text
project.configure (dry run)

  PLAN deploy - Would run deploy

  Post-steps planned: 1 | skipped: 0 | warnings: 0 | failed: 0

Dry run complete
```

Real post-step results can also be `RUN`, `SKIPPED`, `WARNING`, or `FAILURE`, followed by the step name and its message.

### Organization list, status and details

```text
Organizations

  - Alias: example
  - Username: example@example.test
  - Org ID: unknown
  - Org type: scratch
  - Connection status: connected
  - Auth status: authenticated
  - Instance URL classification: scratch
  - Expiration: unknown
  - Remaining lifetime days: unknown
  - Default org: false
  - Default Dev Hub: false
  - Source tracking: unknown
  - Last refresh: unknown
  - Mutation policy: allowed
```

Multiple orgs are separated by a blank line. An empty list says `- No organizations found.` Status and info use `Organization status` and `Organization details`; info adds API version, edition, creation date, and Dev Hub username.

### Doctor, coverage and dependencies

```text
doctor

  PASS Node.js >=22 (0.00s) - Node.js 22
  FAILED Salesforce CLI (0.00s) - Not available
  Next action: Install Salesforce CLI and rerun sf-project doctor.
  SKIP sfp pool support (0.00s) - Pool support is not configured

  Doctor summary: passed 1 | failed 1 | skipped 1
```

Doctor finishes with the same operation summary and completion status as other operations. Coverage emits an `Apex coverage: …` progress or warning message. Dependency checks and refreshes use operation progress, warnings, failure details, and summaries; report and plan paths are shown when written.

### Configuration and web server

```text
Dry-run: would write /path/to/sf-project.config.json:

{ ... generated configuration ... }
```

Successful configuration writes and web startup use distinct direct output:

```text
Wrote /project/sf-project.config.json
Web server listening at http://127.0.0.1:4310
```

The server renders served operation events as they are published. Its `--json` option applies to those events; the startup line remains plain text.

### Machine output

`workflow list --json` and `org list/status/info --json` each emit one JSON document. Operation commands emit one JSON object per line, for example:

```json
{"kind":"operation-started","operationId":"example","timestamp":"2026-01-01T00:00:00.000Z","operation":"org.create","dryRun":true}
{"kind":"operation-completed","operationId":"example","timestamp":"2026-01-01T00:00:00.000Z","operation":"org.create","exitCode":0,"durationMs":1,"dryRun":true,"resources":{"created":0,"installed":0,"updated":0,"skipped":0,"failed":0,"restored":0}}
```

The existing event schema and resource fields are not changed by human rendering. Consumers must interpret event counts together with the operation and `dryRun`; a planned count is not evidence that a resource was changed. See [CLI reference](cli-reference.md#output-contracts) for channel and exit-code details.

## Checking the output

These examples do not mutate a Salesforce org. The mock commands do not call Salesforce; a workflow dry run can still perform read-only Salesforce checks depending on its configured steps:

```bash
sf-project --color workflow list
sf-project --no-color workflow run scratch-setup --dry-run
sf-project --no-color org list --mock
sf-project --no-color packages install --mock --dry-run
```

The configured workflow determines the plan; review it before running a workflow without `--dry-run`. For implementation checks, run the focused renderer and contract tests and the module's core suite, type check, and build. Never use a real org merely to generate presentation examples.
