# Workflows

Application services compose small, ordered operations and return stable exit codes. Unless stated otherwise, a workflow stops at its first failed mutating stage. Use `--dry-run` to inspect supported plans before mutation.

## Dependency source clear

`dependencies clear` derives dependency source roots from `sfdx-project.json` and processes them in deduplicated dependency-name order.

1. Emit a `warning` for each name in `unresolvedDependencyNames` (a dependency with no matching package directory, only possible when `dependencySourcePolicy.requireLocalDirectories` is `false`) and skip it; this runs the same way in dry-run and real runs.
2. Resolve the project and dependency root real paths.
3. Reject a root outside the project, a symbolic-link root, or a root whose real path escapes the project.
4. Skip a missing root.
5. Emit the root, package name, preserved entries, and dry-run state.
6. In a real run, enumerate root children other than configured preserved names.
7. Before each deletion, revalidate that the root has not changed.
8. Reject symbolic-link or escaping children; recursively remove validated children.

Dry-run validates each existing root and emits intent, but does not enumerate or delete its children. The operation does not prompt for confirmation.

## Dependency refresh

```mermaid
flowchart TD
    A[Recover prior transaction] -->|success| B{Dry run?}
    A -->|failure| X[Stop]
    B -->|yes| C[Validate and plan clear]
    C --> D[Emit retrieve plan in dependency order]
    B -->|no| E[Create durable marker and backup]
    E --> F[Disable .forceignore]
    F --> G[Clear dependency roots]
    G --> H[Retrieve each dependency sequentially]
    H --> I[Restore .forceignore in finally]
```

Every refresh first runs validated transaction recovery so a prior interrupted operation cannot be overwritten. A real refresh then disables `.forceignore`, clears sources, and invokes `sf project retrieve start` once per dependency source with `-n <package-name>`. An explicit target adds `--target-org`; otherwise Salesforce CLI target resolution applies.

Restoration occurs in `finally`, including after cleanup, retrieval, or event failures. The transaction also registers best-effort SIGINT and SIGTERM restoration. A first retrieve failure returns a classified failure. A failure after at least one successful retrieve falls back to partial completion (`5`) unless authentication classification is more specific.

## Dependency recovery

`dependencies recover` examines the durable marker and backup left by interrupted `.forceignore` handling. Recovery validates:

- canonical project identity
- marker and backup ownership and exclusive identity
- regular-file types rather than links or special files
- original byte length and SHA-256 checksum
- encoded original content
- absence of a conflicting active `.forceignore`

Ambiguity fails closed and leaves artifacts available for inspection. Recovery never overwrites an active `.forceignore`. Dry-run validates and reports the plan without restoring or removing transaction files.

## Package plan

The package planner:

1. Queries installed packages once for the target org.
2. Walks configured dependencies sequentially in declaration order, including duplicates.
3. Requires a package alias and configured version for each planned dependency.
4. Queries released versions by package alias.
5. Selects the greatest matching build for a three-part, `.LATEST`, or `.NEXT` configured version; an exact four-part version must match exactly.
6. With `--install-latest`, selects the greatest released version regardless of configured version family.
7. Compares installed and selected versions as `missing`, `update`, `skip`, or `higher`.
8. Emits one result per declaration and an aggregate summary.

Package plan is read-only. Its `--dry-run` flag changes event metadata but does not make the command more read-only.

## Package install and update

Install and update currently share one implementation:

- missing package: install selected version
- lower installed version: upgrade to selected version
- equal version: skip
- higher installed version: retain it; never downgrade

Mutations run sequentially and stop at the first failure. A required key is resolved only when that package reaches a real install: a non-empty configured environment variable takes precedence over an explicitly configured macOS Keychain entry. Successful earlier installs followed by failure produce partial completion unless the failure is classified as authentication/authorization.

Recognized transient transport failures retry with a fixed five-second delay for at most three attempts, using the shared classifier `isTransientCommandFailure`. Signatures are `TypeError: terminated`, `ECONNRESET`, `socket hang up`, `ETIMEDOUT`, `ENOTFOUND`, and `UND_ERR_`. Package, authorization, and unrecognized failures are single-attempt. Dry-run performs the installed and released version queries but issues no install commands and does not read the installation key.

## Org creation

`org create` validates alias, duration, and pool requirements before acquisition. It lists configured orgs first and fails if the requested alias or username is already in use. It never deletes an existing org, installs packages, or runs project configuration. Use `org replace --target-org <alias> --yes` when deliberate replacement is intended; replacement is restricted to an authenticated scratch org.

### Pool acquisition

Pool use resolves the Dev Hub in this order: `--pool-devhub`, `pool.devHub`, then Salesforce CLI `target-dev-hub`. The service lists the selected pool tag. A positive parsed unused count leads to pool fetch and sets the fetched org as default. Zero or unparseable availability emits `POOL_UNAVAILABLE`; the workflow either falls back to direct creation or fails according to `fallbackToCreate`.

### Direct creation

Direct creation creates a scratch org from the configured definition, duration, and alias and sets it as default.

### Configuration after acquisition

Package installation and project configuration are separate operations. `project configure` installs configured packages and runs selected post-steps; `packages install` and `packages update` can be selected independently. A failure in a standalone operation returns that operation's exit code.

Dry-run performs no acquisition. It emits the selected acquisition mode. It does not check whether the alias is already in use.

## Named workflows

List available workflows and their ordered steps without accessing Salesforce:

```bash
sf-project workflow list
sf-project workflow list --json
```

The JSON response contains a `workflows` array; each entry has a `name` and the complete configured `steps`. The human-readable output also explains how to add a workflow and how to preview it.

`workflow run <name>` resolves a workflow from the validated `workflows` map in `sf-project.config.json`. Supported operation steps are `org.create`, `org.replace`, `packages.install`, `packages.update`, `project.configure`, and `dependencies.refresh`. Each step invokes its application service directly; workflow definitions cannot declare executable names or argument vectors. A `project.configure` step may select a `customPostSteps` entry declared separately in project configuration.

Steps execute in their configured order and stop at the first non-success result. A real `org.replace` requires invocation-time `--yes` and an authenticated scratch target. Package, project configuration and dependency-refresh steps also inspect the target and are restricted to scratch orgs. These checks do not constrain commands in custom post-steps: those run with their configured arguments, without automatically receiving the verified target. Check their targets and side effects separately. Dry-run emits step events and the workflow summary without mutations; read-only Salesforce queries required by a package plan may still run.

If a later step fails after an earlier step has succeeded, the workflow returns partial completion (`5`) because the earlier side effects cannot be rolled back. This includes local dependency-source refreshes.

```json
{
    "workflows": {
        "scratch-setup": [{ "type": "org.create" }, { "type": "project.configure" }],
        "deploy-existing-scratch": [{ "type": "project.configure", "postSteps": ["deploy"], "skipPackages": true }]
    }
}
```

Add new entries inside the existing `workflows` object; workflow names must be unique and each value must contain at least one supported step. After editing `sf-project.config.json`, run `sf-project workflow list` to confirm it is available, then replace the placeholder with the verified scratch alias and preview it before execution:

```bash
sf-project workflow run deploy-existing-scratch --dry-run --target-org "SET_IN_SCRATCH_ALIAS"
```

`project.configure` uses configured `postSteps` unless its workflow step or the invocation supplies a list. A value in the workflow step takes precedence over the invocation for `postSteps`, `skipPackages`, `fullDeploy`, and `installLatest`. These post-steps may include `customPostSteps` declared separately in project configuration; review their executables and arguments before running the workflow. Set `skipPackages: true` when a preceding `packages.install` step already handled packages.

For `packages.install` and `packages.update` workflow steps, set `installLatest` on the step itself. The workflow invocation's `--install-latest` applies to `project.configure`, not these package steps.

## Org deletion

A real CLI deletion resolves and inspects the target before calling the delete service. Unauthenticated, expired, or inaccessible inspection returns `4`. By default, deletion requires `--yes` and scratch classification. Other classifications require the exact command-and-org override token; the invoked Salesforce command is still `sf org delete scratch`. The token does not replace repository or organizational authorization.

Dry-run skips org inspection and confirmation but still supplies scratch classification to the deletion policy. The web API independently requires `confirmed: true` for a real delete and preauthorizes the target through current org status.

## Project configuration

`project configure` executes:

1. Validate every requested post-step against the canonical catalog (built-in steps plus declared `customPostSteps`); an unrecognized name is rejected with `EXIT_CODES.INVALID_INPUT_OR_CONFIG` before any org, package, or step command runs.
2. Package installation, unless `project configure --skip-packages` is set, in which case this step is skipped and reported as skipped in both `--dry-run` and real runs.
3. Selected post-steps in canonical order: the built-in steps `deploy`, `permsets`, `data`, `community`, `altinn-scenario-users`, followed by any project-declared `customPostSteps` in the order they are configured. `deploy` runs `sf project deploy start --ignore-conflicts`, tolerating source-tracking conflicts against a reused org. A custom step runs its configured `executable`/`arguments` exactly as declared.
4. When `deploy` is selected, reset local and remote source tracking (`sf project reset tracking --json`) after all selected post-steps complete, so a stale baseline never blocks a later deploy or preview. Tracking is never reset before the deploy: that would mark all local source as synced and the deploy would send nothing. With `project configure --full-deploy`, the deploy step first runs `sf project delete tracking --no-prompt` so all local source is deployed.
5. Optional dependency refresh when explicitly requested with `--refresh-dependency-sources`.

The canonical order applies even if the CLI list uses another order. Unselected steps emit `skipped`. Selected `permsets`, `data`, or `community` without corresponding configuration emit warnings and do not fail; a custom step always has a command, since it is only selectable when declared. Deploy always has a command. A post-step failure emits a workflow summary and stops later work; a tracking-reset failure stops the workflow the same way.

If `force-app` contains `experiences` directories, deploy sends the other `force-app` sources first, then the Experience bundles in a separate command. If the first deployment fails, the second is not attempted. Without Experience directories, the default-source deploy remains unchanged.

Dry-run emits package intent and each post-step outcome without invoking package installation or post-step commands. Optional dependency refresh also receives dry-run. `--skip-packages` is only available on `project configure` and is the supported way to run only post-steps against an already-configured org.

## Doctor

`doctor` is read-only and always reports every applicable check:

1. Node.js major version is at least 22.
2. `sf --version --json` succeeds.
3. Project configuration loads and validates.
4. `sf org list --json` succeeds when `sf` is available; otherwise auth is skipped.
5. `sfp --version` succeeds when pool use is configured; otherwise pool support is skipped.

Aggregate failure precedence is missing prerequisite (`3`), invalid configuration (`2`), then authentication/authorization (`4`). Verbose mode emits sanitized attempted command lines.

## Ordering, timeouts, retries, and partial completion

Package declarations, package mutation, and dependency retrieval are sequential and preserve configuration order. Post-steps have a service-defined canonical order. There is no parallel mutation.

Every `sf` invocation runs with a bounded timeout (`commandTimeouts.readMs` for read-only inspection, `commandTimeouts.mutationMs` for mutations, both overridable by the global `--timeout <seconds>` flag; see [Configuration](configuration.md#sf-projectconfigjson)). A command that exceeds its timeout is terminated and reported as a normal step failure rather than hanging the process.

Package installation, org creation and deletion, project configuration's post-steps (built-in and custom), remote source-tracking reset, and dependency retrieval all use the same bounded retry policy: up to three attempts with a five-second delay between attempts, retrying only recognized transient transport signatures (see above). Read-only inspection commands (`org display`, `org list`, `org status`, `config get`) remain single-attempt by design — a hang is solved by the timeout, not a retry, and re-querying is cheap. Other command failures stop their current workflow. Partial completion means earlier side effects may exist; it does not imply rollback. Safe continuation depends on the workflow:

- Package operations can be rerun because current and higher versions are skipped
- project configuration can be rerun, but already completed external side effects must be reviewed
- dependency refresh restores `.forceignore`, then can be rerun after resolving the failed retrieve
- org creation does not delete a newly acquired org when later configuration fails

## Legacy scope

The Bash, Batch, PowerShell, and Node entry points are compatibility launchers for the TypeScript CLI. The [legacy behaviour matrix](legacy-behavior-matrix.md) lists supported operations and deliberate differences. Keychain lookup is opt-in on macOS, and the dependency checker writes an interactive offline HTML graph with a static table fallback.
