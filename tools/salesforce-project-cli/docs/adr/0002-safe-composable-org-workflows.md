# ADR-0002: Safe and composable Salesforce project workflows

## Status

Accepted

## Date

2026-12-14

## Context

Project setup exposed several operations through one large script invocation. In particular, `--refresh-dependency-sources` could enter the full org lifecycle, package installation, and project setup path. The TypeScript CLI already provides a shared application core, but org creation and the web dashboard still implied more work than a focused create operation should perform.

The tool needs small Salesforce-CLI-style commands, explicit composition for multi-step work, safe behavior when aliases already exist, and a path to a future Salesforce CLI plugin without a second workflow engine.

## Decision

- Keep the TypeScript domain and application services as the operation engine. CLI, web, and future adapters call these services rather than implementing their own Salesforce command sequences.
- Make `org create` acquire a scratch org only. It checks for alias or username conflicts and fails without mutation when one exists.
- Make deliberate replacement a separate `org replace` operation. It requires `--yes`, an explicit target alias, and runtime verification that the target is an authenticated scratch org. A workflow definition cannot grant confirmation.
- Make dependency refresh a standalone operation that updates local dependency source folders only. The legacy refresh flag routes to that mode and rejects combinations with setup, package, or org-lifecycle options before Salesforce commands run.
- Define named workflows in `sf-project.config.json` using strict, typed built-in operation steps. A workflow executes in order, stops on failure, and reports partial completion when earlier steps have changed state. It cannot declare executable commands or argument vectors.
- Keep project-declared `customPostSteps` as a separate existing project-configuration capability; a workflow can select them through `project.configure`, but cannot define them inline.
- Keep Bash, PowerShell, CMD, and npm entry points during the compatibility period. They remain independent implementations for operations without demonstrated TypeScript parity and are not removed in this decision.
- Keep the core independent of Salesforce plugin APIs. Building, packaging, and releasing an `sf` plugin is out of scope.

## Alternatives considered

### Keep setup as one implicit command

Rejected because a focused maintenance flag could trigger org deletion, creation, package installation, or deployment as a side effect. Explicit command and workflow boundaries make those effects visible.

### Replace the legacy scripts immediately

Rejected because the scripts expose options that do not yet have demonstrated CLI parity. They remain available until supported behavior is inventoried, mapped, and tested.

### Build the Salesforce CLI plugin now

Rejected because it would add packaging and plugin lifecycle work before the core command and workflow contracts are stable. A future plugin should be a thin adapter over the same application services.

## Consequences

- `org create` no longer performs package installation or project configuration; users compose those operations with a named workflow or invoke them separately.
- `org replace` is intentionally non-transactional. If deletion succeeds and recreation fails, the result is partial completion and the deleted org cannot be restored automatically.
- Workflow configuration is declarative and validated, while runtime services retain org safety checks, timeouts, retries, redaction, and failure semantics.
- The legacy scripts still contain duplicated operation logic. This is a known migration gap, not evidence that parity has been reached.
- Local fake-runner tests can verify command boundaries without authenticating to or mutating an org. They do not prove Salesforce-side behavior.

## Follow-up

- Complete the Bash, PowerShell, CMD, and npm parity inventory and migrate supported operations to thin adapters in a separately verified sequence.
- Keep unsupported script operations documented in the legacy behavior matrix until equivalent core contracts exist.
- Revisit plugin packaging only after the application API and workflow contracts are stable and separately approved.

## Subsequent implementation note

The original decision above records the migration state at acceptance. The compatibility entry points now delegate supported operations to the TypeScript CLI rather than retaining independent implementations. The current [legacy behaviour matrix](../legacy-behavior-matrix.md) records supported and unsupported behavior, including the restored opt-in macOS Keychain lookup and offline interactive dependency graph. Cross-platform and authenticated Salesforce verification must be reported separately from this historical decision.
