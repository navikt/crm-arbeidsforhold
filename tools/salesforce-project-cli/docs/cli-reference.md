# CLI reference

The executable name is `sf-project`. It requires Node.js 22 or newer and delegates Salesforce operations to an installed `sf` CLI. Pool workflows additionally require `sfp`.

## Installation and invocation

To install the `sf-project` command, start at the repository root:

```bash
cd tools/salesforce-project-cli
npm run setup
cd ../..
sf-project --help
```

This installs dependencies, builds the CLI and web interface, updates project
configuration, and links the command into npm's global executable directory.
See the [step-by-step guide](../../../docs/sf-project-kom-i-gang.md) for
prerequisites and the complete sequence from the project root.

After setup, from the project root:

```bash
sf-project --help
sf-project doctor --project-dir /path/to/project
```

For development without linking, `npm run dev -- <arguments>` runs
`tsx src/cli.ts` from the module. Building alone creates `dist/cli.js`; it does
not add `sf-project` to the shell's PATH.

The package is currently marked `private`; there is no publish or release script. `npm run test:pack` is the supported independent-package smoke test, not a publication command.

## Global options

Global options must appear before the command:

| Option                         | Default                    | Behavior                                                                                                               |
| ------------------------------ | -------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| `--color`                      | Color when stdout is a TTY | Force ANSI styling                                                                                                     |
| `--no-color`                   | Color when stdout is a TTY | Disable ANSI styling                                                                                                   |
| `--verbose`                    | `false`                    | Include sanitized diagnostic details (executed Salesforce CLI commands and their output)                               |
| `--timeout <seconds>`          | `commandTimeouts` config   | Override the default per-command timeout, in seconds, for both read-only and mutating `sf` invocations in this process |
| `--config-file <path>`         | `sf-project.config.json`   | Select a different project configuration file                                                                          |
| `--project-file <path>`        | `sfdx-project.json`        | Select a different Salesforce project manifest                                                                         |
| `--keychain-service <service>` | Absent                     | Opt in to macOS Keychain lookup when the configured environment key is empty or absent                                 |
| `--keychain-account <account>` | Absent                     | Select an account for the configured Keychain service                                                                  |
| `--no-config`                  | `false`                    | Ignore `sf-project.config.json` and use CLI defaults                                                                   |

Every `sf` invocation runs with a bounded timeout instead of running unbounded: read-only inspection commands (`org display`, `org list`, `org status`) default to `commandTimeouts.readMs` (30 seconds), and mutating commands (`org create`, `org delete`, `project configure`, package operations, dependency retrieval) default to `commandTimeouts.mutationMs` (600 seconds). `--timeout` overrides both defaults for the current invocation; see [Configuration](configuration.md#sf-projectconfigjson) to change the project-wide defaults instead. A command that exceeds its timeout is reported as a normal step failure ("did not respond in time"), not a hang.

Real deletion first inspects the org. By default, it requires an authenticated scratch org and `--yes`. The CLI also accepts the exact non-scratch policy override `--confirm-mutation "MUTATE org.delete <alias>"`; the underlying command is still `sf org delete scratch`. An override is not authorization to disregard repository or organizational rules. Dry-run does not require confirmation or org inspection. Real replacement requires an authenticated scratch org, an explicit target, and `--yes`.

```bash
sf-project --no-color --verbose packages plan --target-org my-scratch-org
sf-project --timeout 120 org create --alias slow-network-org
sf-project org delete --alias my-scratch-org --dry-run
```

## Commands

All `--project-dir` values default to the current working directory.

### `doctor`

```text
sf-project doctor [--project-dir <path>] [--json]
```

Runs read-only checks for Node.js 22, `sf`, project configuration, org-list access, and `sfp` when pool support is configured. `--json` emits NDJSON events.

The org-list check can contact authenticated orgs and associated Dev Hubs,
including outside the intended scratch org. Agents must follow the repository's
org-safety rules; read-only does not make production access permissible.

### `web start`

```text
sf-project web start [--project-dir <path>] [--port <port>] [--json]
```

`--port` defaults to `1717` and accepts an integer from `0` through `65535`; `0` asks the operating system for an available port. `--json` emits NDJSON events for every operation the server executes instead of human-readable text. The command binds to `127.0.0.1`, prints the loopback URL, streams every served operation's events to its own terminal, and remains active until the process stops.

### `org list`

```text
sf-project org list [--project-dir <path>] [--refresh] [--mock] [--json]
```

Lists normalized org summaries. `--refresh` issues a display query for every listed org with an alias or username. `--mock` uses a deterministic local scratch-org fixture and never starts Salesforce CLI. `--json` returns one JSON document, not NDJSON.

The Salesforce CLI org-list operation can contact authenticated orgs and their associated Dev Hubs. `--refresh` also inspects each listed org; it is not restricted to the default target.

### `org status`

```text
sf-project org status [alias] [--project-dir <path>] [--refresh] [--mock] [--json]
```

Resolves the explicit alias or username. Without one, it reads Salesforce CLI `target-org`; it does not use `defaultOrgAlias`. `--refresh` enriches the result with a display query. `--mock` returns the deterministic local mock org. `--json` returns one JSON document.

Without `--mock`, resolving the target also lists authenticated orgs and can
contact their associated Dev Hubs; it is not restricted to the selected target.

### `org info`

```text
sf-project org info <alias> [--project-dir <path>] [--mock] [--json]
```

Displays normalized org details plus API version, edition, creation date, and Dev Hub username. Salesforce CLI can query the associated Dev Hub when displaying a scratch org. When scratch display data omits connection status, the tool additionally queries the explicit target's `Organization` record and requires a matching ID and `IsSandbox=true` before reporting it authenticated. Failed or inconclusive checks do not establish authentication. Failed display calls are normalized as inaccessible or unauthenticated data. `--mock` uses deterministic local fixture data. `--json` returns one JSON document.

### `org create`

```text
sf-project org create [options]
```

| Option                        | Default or precedence                      |
| ----------------------------- | ------------------------------------------ |
| `--project-dir <path>`        | Current directory                          |
| `--alias <alias>`             | First alias choice                         |
| `--target-org <alias>`        | Second alias choice                        |
| `--duration-days <days>`      | Config value, then `14`; integer `1..30`   |
| `--scratch-definition <path>` | Override the configured scratch definition |
| `--use-pool`                  | `pool.use`                                 |
| `--no-use-pool`               | Override pool use to `false`               |
| `--pool-tag <tag>`            | `pool.tag`                                 |
| `--pool-devhub <alias>`       | `pool.devHub`                              |
| `--fallback-to-create`        | `pool.fallbackToCreate`                    |
| `--no-fallback-to-create`     | Override fallback to `false`               |
| `--dry-run`                   | `false`                                    |
| `--json`                      | `false`                                    |

Alias precedence is `--alias`, `--target-org`, then `defaultOrgAlias`. Creation checks that the alias is unused and fails before creation if an org already has that alias or username. It never deletes an existing org, installs packages, or configures the project. Use a named workflow to chain acquisition with package installation and project configuration.

```bash
sf-project org create --alias feature-org --duration-days 7 --dry-run
sf-project org create --alias feature-org --use-pool --pool-devhub dev-hub --no-fallback-to-create
sf-project workflow run scratch-setup --target-org feature-org --dry-run
```

### `org replace`

```text
sf-project org replace [--project-dir <path>] [--alias <alias>] [--target-org <alias>] [--duration-days <days>] [--scratch-definition <path>] [--dry-run] [--json] [--yes]
```

Deletes and recreates the exact target. A real replacement requires `--yes` before inspecting or mutating the org, and proceeds only when the target is authenticated and classified as a scratch org. Replacement does not install packages or run post-steps. If deletion succeeds but creation fails, the command returns partial completion (`5`); the deleted org cannot be restored automatically. Dry-run reports the intended replacement without contacting Salesforce.

```bash
sf-project org replace --target-org feature-org --dry-run
sf-project org replace --target-org feature-org --yes
```

### `workflow list`

```text
sf-project workflow list [--project-dir <path>] [--json]
```

Lists configured workflow names and their ordered step types from `sf-project.config.json`. This is a local, read-only command and does not invoke Salesforce. Human output includes a starter configuration snippet and a dry-run command. `--json` emits one JSON document with each workflow's name and complete configured step objects:

```bash
sf-project workflow list
sf-project workflow list --json
```

Add a named array under the `workflows` object in `sf-project.config.json`. Supported step types are `org.create`, `org.replace`, `packages.install`, `packages.update`, `project.configure`, and `dependencies.refresh`. See [Workflows](workflows.md#named-workflows) for examples and safety details.

### `workflow run`

```text
sf-project workflow run <name> [--project-dir <path>] [--alias <alias>] [--target-org <alias>]
  [--duration-days <days>] [--scratch-definition <path>] [--use-pool | --no-use-pool]
  [--pool-tag <tag>] [--pool-devhub <alias>] [--fallback-to-create | --no-fallback-to-create]
  [--post-steps <steps>] [--skip-packages] [--full-deploy] [--install-latest]
  [--community-name <name>] [--dummy-data-plan <path>] [--permission-sets <names>]
  [--dry-run] [--json] [--yes]
```

Runs the named workflow from `sf-project.config.json` in declaration order. Supported step types are `org.create`, `org.replace`, `packages.install`, `packages.update`, `project.configure`, and `dependencies.refresh`. Workflow steps call shared application services; `project.configure` may also run separately declared custom post-step executables. `org.replace` requires invocation-time `--yes`. A failing step stops later steps; if an earlier step changed state, the workflow reports partial completion (`5`). Dry-run reports workflow steps without mutation; operations that normally query Salesforce may still perform read-only queries.

Human-readable output separates workflow steps from configuration post-steps. In a dry run, `PLAN` denotes a proposed post-step, not a completed change. Use `--json` for structured events.
Step-specific configuration can take precedence over invocation options for `project.configure`; see [Workflows](workflows.md#named-workflows).

```bash
sf-project workflow run scratch-setup --dry-run
sf-project workflow run scratch-setup --target-org feature-org
```

### `config init`

```text
sf-project config init [--project-dir <path>] [--alias <alias>] [--duration-days <days>]
  [--scratch-definition <path>] [--post-steps <steps>] [--community-name <name>]
  [--dummy-data-plan <path>] [--permission-sets <names>] [--use-pool | --no-use-pool]
  [--pool-tag <tag>] [--pool-devhub <alias>] [--fallback-to-create | --no-fallback-to-create]
  [--force] [--dry-run]
```

Creates `sf-project.config.json` from project defaults and supplied overrides.
It does not contact Salesforce. An existing file is not replaced unless
`--force` is supplied; unmanaged top-level keys are preserved. `--dry-run`
prints the merged configuration without writing it.

```bash
sf-project config init --dry-run
sf-project config init --alias local-scratch --force
```

### `org delete`

```text
sf-project org delete [--project-dir <path>] [--alias <alias>] [--target-org <alias>] [--dry-run] [--json] [--yes] [--confirm-mutation <text>]
```

Alias precedence is `--alias`, `--target-org`, then `defaultOrgAlias`. A real deletion first inspects the org. The default policy requires an authenticated scratch org and `--yes`; the explicit non-scratch policy override is described above. Dry-run does not require `--yes` or org inspection, but still evaluates deletion policy as scratch.

```bash
sf-project org delete --alias feature-org --dry-run
sf-project org delete --alias feature-org --yes
```

### `project configure`

```text
sf-project project configure [--project-dir <path>] [--alias <alias>] [--target-org <alias>]
  [--post-steps <steps>] [--skip-packages] [--full-deploy] [--install-latest]
  [--community-name <name>] [--dummy-data-plan <path>] [--permission-sets <names>]
  [--scratch-definition <path>] [--refresh-dependency-sources] [--dry-run] [--json]
  [--confirm-mutation <text>]
```

Alias precedence matches `org create`. Post-steps come from `--post-steps`
when supplied, otherwise from the project configuration. The command installs
configured packages, executes selected post-steps, and optionally refreshes
dependency sources. Use `dependencies refresh` when the intent is only to
refresh local dependency source folders.

When `force-app` contains `experiences` directories, the `deploy` post-step deploys its other source paths first and the Experience bundles in a second deployment. A failure stops subsequent deployments and post-steps. When there are no Experience directories, the existing default-source deployment is unchanged.

`--skip-packages` skips package resolution and installation entirely and runs only the selected post-steps. Built-in Salesforce post-steps use the resolved target org. Custom post-steps run their configured executable and literal arguments without automatically receiving that target; review their targets and side effects separately. This option supports iterating on an existing org without a package plan/install/update command. `--dry-run` reports the same step plan as without the flag, minus the package-installation step. Dry-run still permits real read-only queries.

```bash
sf-project project configure --target-org feature-org --post-steps data,permsets --skip-packages
```

`--full-deploy` makes the `deploy` step run `sf project delete tracking --target-org <alias> --no-prompt` first, deleting local tracking information. The deploy then sends all local source (within `.forceignore` and package-directory scope) instead of only tracked changes. Use it when the org is missing metadata but a normal deploy reports "No changes to deploy". The full operation deploys metadata and resets source tracking after the selected post-steps; it is not a local-only operation.

```bash
sf-project project configure --target-org feature-org --post-steps deploy --skip-packages --full-deploy
```

### `packages plan`

```text
sf-project packages plan [--project-dir <path>] [--target-org <alias-or-username>] [--install-latest] [--dry-run] [--mock] [--mock-scenario <scenario>] [--json]
```

This command is read-only regardless of `--dry-run`. It queries installed and released package versions and emits the selected action. `--install-latest` ignores the configured version family and selects the greatest released version. `--mock` uses local fixtures instead of Salesforce; `--mock-scenario` selects `success`, `failure`, `timeout`, `retry`, or `partial` and defaults to `success`.

### `packages check-versions`

```text
sf-project packages check-versions [--project-dir <path>] [--apply] [--json]
```

Checks each dependency's latest released major/minor/patch against `sfdx-project.json`. It previews changes by default. `--apply` explicitly updates all matching dependency entries to `<latest>.LATEST`, first saving the original file as `sfdx-project.json.backup`. This writes a local project file; it does not install packages or mutate an org. The command requires package-version access through the authenticated Dev Hub.

### `packages install`

```text
sf-project packages install [--project-dir <path>] [--target-org <alias-or-username>] [--install-latest] [--dry-run] [--mock] [--mock-scenario <scenario>] [--json] [--confirm-mutation <text>]
```

Installs missing packages and upgrades older packages in declaration order. It skips equal versions and never downgrades a higher installed version. Dry-run still performs read-only Salesforce queries. Real installation is restricted to scratch orgs. For another org, the exact token `MUTATE packages.install <alias-or-username>` is required.

`--mock` uses deterministic local Salesforce command fixtures and never starts `sf` or mutates an org. Mock mode is shown in human output and included in the `operation-started` JSON event. It can be combined with `--dry-run`; ordinary `--dry-run` remains a real read-only planning mode.
`--mock-scenario` selects `success`, `failure`, `timeout`, `retry`, or `partial`; it defaults to `success`.

Each install submits `sf package install --wait 0`. Polling checks `sf package installed list` first, with a short per-probe timeout, so an already-installed exact version finishes immediately. Only when that check does not find the package does the tool call `sf package install report --request-id <0Hf...>`, also with a short per-probe timeout. The overall polling period is bounded by `commandTimeouts.mutationMs` (default 10 minutes), and a heartbeat progress line (`Installing <package> (Ns, attempt A/3)`) is emitted every 15 seconds while the request is in flight. If the overall period expires, the tool performs a final installed-package check and accepts the operation only when the exact selected package version is present; otherwise it reports the timeout as a failure.

### `packages update`

```text
sf-project packages update [--project-dir <path>] [--target-org <alias-or-username>] [--install-latest] [--dry-run] [--mock] [--mock-scenario <scenario>] [--json] [--confirm-mutation <text>]
```

The current implementation has the same behavior and mock scenarios as `packages install`: install missing, upgrade older, skip equal, and retain higher versions. Real updates are restricted to scratch orgs. For another org, the exact token `MUTATE packages.update <alias-or-username>` is required.

### `coverage check`

```text
sf-project coverage check [--project-dir <path>] [--target-org <alias>] [--package-id <04t-id>] [--minimum-coverage <percent>] [--test-class <name>] [--run-all] [--skip-install] [--skip-deploy] [--class-name-pattern <pattern>] [--dry-run] [--json] [--confirm-mutation <text>]
```

Optionally installs a package and deploys `force-app`, runs the selected Apex test class or all tests, then checks aggregate Apex coverage against the threshold. Defaults come from the `coverage` object in `sf-project.config.json`; generic defaults are 75%, all tests, and class pattern `%`. Real checks are restricted to scratch orgs and require the exact `MUTATE coverage.check <alias>` token for other org types. Dry-run prints the command plan without invoking Salesforce.

### `dependencies clear`

```text
sf-project dependencies clear [--project-dir <path>] [--dry-run] [--json]
```

Removes non-preserved entries from configured dependency source roots. Dry-run validates roots and reports intent without enumerating or deleting children.

### `dependencies check`

```text
sf-project dependencies check [--project-dir <path>] [--project-file <path>] [--dev-hub <alias>] [--include-unreleased] [--latest] [--apply] [--dry-run] [--plan-file <path>] [--report <path.md>] [--json]
```

Checks recursive package requirements, minimum versions, aliases, and install order. It reads Salesforce package metadata but does not mutate an org. `--apply` validates all safe manifest fixes before writing the manifest and a sibling backup; it never downgrades a selected package. `--plan-file` is written only after a valid check. `--report` writes a Markdown summary and a standalone offline HTML graph. Select nodes by mouse or keyboard to trace connections; zoom, pan, fit, and a static table fallback are available.

`--apply` and `--dry-run` cannot be combined; that combination exits with `1`.
A dry-run does not change the manifest, but `--report` and `--plan-file` can
still write local output files.

### `dependencies recover`

```text
sf-project dependencies recover [--project-dir <path>] [--dry-run] [--json]
```

Validates and restores an interrupted `.forceignore` transaction. Dry-run reports the validated recovery plan without changing files.

### `dependencies refresh`

```text
sf-project dependencies refresh [--project-dir <path>] [--target-org <alias-or-username>] [--dry-run] [--json]
```

Recovers any prior transaction, temporarily disables `.forceignore`, clears local dependency roots, retrieves each dependency in order, and restores `.forceignore`. It does not create/delete an org, install packages, deploy source, or run post-steps. Without `--target-org`, Salesforce CLI target resolution applies.

There is no confirmation prompt. Preserve any local changes in the dependency
roots before running it: cleanup happens before retrieval, so a failed retrieval
can leave the local reference sources incomplete. A dry-run reports the planned
roots and retrievals without enumerating every file to be removed or contacting
Salesforce.

## Target resolution

- `org create`, `org delete`, and `project configure`: `--alias` → `--target-org` → `defaultOrgAlias`; absence is invalid.
- `org replace`: explicit `--alias` or `--target-org` is required; `defaultOrgAlias` is not used.
- `workflow run`: `--alias` → `--target-org` → `defaultOrgAlias`; absence is invalid, and workflows containing `org.replace` require an explicit target.
- Package commands: `--target-org` → `defaultOrgAlias` → omit the Salesforce option and let `sf` resolve its default.
- Dependency refresh: explicit `--target-org` or omit it and let `sf` resolve its default.
- `org status`: explicit positional alias or Salesforce CLI `target-org`.

## Output contracts

Human operation output groups operation and step state, progress, retries, warnings, durations, failures, next actions, and summaries. Diagnostic progress is shown only with `--verbose`. Automation must not parse human output. See [Terminal output](terminal-output.md) for the style requirements and examples of each output family.

Operation commands with `--json` emit one `OperationEvent` JSON object per stdout line and finish with `operation-completed`. The terminal event includes the stable exit code, duration, dry-run state, and renderer-added resource summary. Parser errors and non-JSON diagnostics go to stderr.

When a workflow step throws an error, the CLI emits a failed step, a workflow summary, and a terminal event. If earlier steps or reported actions in the failing step changed state, the exit code is `5`; inspect the target before retrying.

`org list`, `org status`, and `org info` use `--json` for one normalized JSON document instead of NDJSON.

## Exit codes

| Code | Meaning                                 |
| ---: | --------------------------------------- |
|  `0` | Success                                 |
|  `1` | Operation failure                       |
|  `2` | Invalid input or configuration          |
|  `3` | Missing prerequisite                    |
|  `4` | Authentication or authorization failure |
|  `5` | Partial completion requiring attention  |

Commander parser errors, malformed JSON configuration, and schema errors map to `2`; errors handled inside individual operations can use a different code, as with the conflicting `dependencies check` flags above. Missing files can map to `3`. Salesforce failures are classified when possible. Package or retrieve failure after earlier successful mutations uses `5` unless authentication classification is more specific. In a named workflow, a failed step returns `5` when an earlier or the failing step changed state, including when creation succeeded before project configuration failed. Standalone `org create` does not run project configuration.

## Destructive confirmation

- Real `org delete` requires an authenticated inspection result and `--yes` for a scratch org. The non-scratch override described above requires its exact confirmation token.
- Dry-run `org delete` does not require `--yes`.
- Web deletion uses a separate `confirmed: true` payload contract and a target-naming alert dialog.
- `org replace` requires `--yes` and an explicit `--alias` or `--target-org`; it will not fall back to `defaultOrgAlias`.
- `workflow run` requires an explicit target when the selected workflow contains `org.replace`.
- `org create` never deletes an existing org; an alias conflict fails before creation.
- Dependency clear, dependency refresh, package install/update, and project configuration do not have interactive confirmation prompts. Use `--dry-run` first where available.
