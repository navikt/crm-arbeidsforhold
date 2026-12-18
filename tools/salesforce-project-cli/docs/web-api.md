# Web API

The local HTTP server is a privileged developer-tool adapter over the shared application services. It binds only to IPv4 loopback.

## Lifecycle

Start the production dashboard with:

```bash
sf-project web start --project-dir /path/to/project
sf-project web start --project-dir /path/to/project --port 4310
sf-project --verbose web start --project-dir /path/to/project --json
```

The CLI loads project configuration, creates the production facade, starts the server on `127.0.0.1`, and prints only the URL. The default port is `1717`; port `0` selects an available port. Built assets default to `web-dist`. The listening server keeps the process alive. The normal CLI path does not install explicit shutdown handlers; embedded callers receive a handle whose `close()` ends SSE responses and the HTTP server.

The terminal that ran `web start` also renders every served operation's events as they are published, using the same renderer as other commands. `--verbose` includes diagnostic command details (executed Salesforce CLI commands and their stdout/stderr); `--json` emits NDJSON instead of human-readable text. This terminal stream is independent of the browser dashboard's SSE stream.

History is bounded process memory and disappears when the process exits.

## Bootstrap and authentication

Each server process generates 32 random bytes and encodes them as a 64-character hexadecimal bearer token. `GET /` injects it into the built HTML:

```html
<meta name="sf-project-session-token" content="..." />
```

The browser reads the token from the meta element. It is not placed in the URL, local storage, normal CLI output, or retained API fields. Embedded callers receive it in memory on the returned server handle and must not log or persist it.

Every request requires an exact `Host` value of `127.0.0.1:<bound-port>` or receives `421`. `GET /api/v1/health` is the only unauthenticated API route. All other `/api/v1` and SSE requests require:

```text
Authorization: Bearer <session-token>
```

Bearer comparison is length-checked and timing-safe. Every POST additionally requires an HTTP `Origin` whose host exactly matches the request `Host` and whose hostname is `127.0.0.1`; missing or mismatched origin receives `403`.

Use placeholders in diagnostics and examples. Never paste a real token into documentation, issues, or logs:

```bash
BASE_URL='http://127.0.0.1:1717'
SESSION_TOKEN='<ephemeral-token-from-the-served-page>'

curl --fail-with-body "$BASE_URL/api/v1/health"
curl --fail-with-body \
  -H "Authorization: Bearer $SESSION_TOKEN" \
  "$BASE_URL/api/v1/orgs"
```

## Limits and retention

| Limit                         |                                            Default |
| ----------------------------- | -------------------------------------------------: |
| Request body                  |                                             64 KiB |
| String value                  | 1,024 characters, non-empty, no control characters |
| Retained operations           |                                                100 |
| Retained events per operation |                                                500 |
| Total SSE subscribers         |                                                 32 |
| SSE subscribers per operation |                                                  4 |

When operation capacity is exceeded, the oldest operation is removed and its subscribers are closed. When event capacity is exceeded, oldest events are dropped. Limit overrides are available only to embedded callers of `startWebServer`, must be positive integers, and are not CLI flags.

## Response models

Org summaries include nullable alias, username, org ID, expiration and lifetime data; normalized org, connection, authentication, and instance classifications; default flags; source tracking; refresh timestamp; and `{sourceTracking, mutationPolicy}` capabilities. Org detail adds nullable API version, edition, creation date, and Dev Hub username. Instance URLs are classified but not returned.

Project info returns the resolved project directory plus git metadata, derived read-only from the local `.git` directory and never mutating it:

```json
{
    "projectDirectory": "/path/to/project",
    "repositoryName": "crm-arbeidsforhold",
    "repositoryUrl": "https://github.com/navikt/crm-arbeidsforhold",
    "branch": "main",
    "status": "clean",
    "statusSummary": "Ingen endringer",
    "isGitRepository": true
}
```

A non-Git project directory returns `isGitRepository: false` with null repository fields and `status: "unknown"`; git command failures degrade the same way rather than failing the request.

Package status returns:

```json
{
    "targetOrg": "feature-org",
    "packages": [
        {
            "packageName": "shared-package",
            "configuredVersion": "2.4.0.LATEST",
            "installedVersion": "2.3.0.7",
            "selectedVersion": "2.4.0.3",
            "status": "update-available"
        }
    ],
    "summary": {
        "total": 1,
        "current": 0,
        "updateAvailable": 1,
        "higher": 0,
        "missing": 0,
        "unknown": 0
    }
}
```

Operation records contain `id`, `command`, `status`, `createdAt`, optional `completedAt`, optional `exitCode`, and retained `events`. Lists are newest first. Status is `running`, `completed`, or `failed`; only exit code `0` becomes `completed`.

## Endpoints

| Method and path                      | Success                                 | Behavior and failures                                                                     |
| ------------------------------------ | --------------------------------------- | ----------------------------------------------------------------------------------------- |
| `GET /`                              | `200` HTML                              | Injects bootstrap token; `404` when the web app is not built                              |
| `GET /api/v1/health`                 | `200 {"status":"ok","apiVersion":"v1"}` | No bearer token required                                                                  |
| `GET /api/v1/orgs`                   | `200` org-list result                   | Facade failure is redacted `500`                                                          |
| `GET /api/v1/project-info`           | `200` project info result               | Facade failure is redacted `500`                                                          |
| `GET /api/v1/orgs/:alias`            | `200` org result                        | Alias is URI-decoded; facade failure is redacted `404`                                    |
| `GET /api/v1/orgs/:alias/packages`   | `200` package status                    | Facade failure is redacted `500`                                                          |
| `GET /api/v1/operations`             | `200` operation array                   | Newest first                                                                              |
| `GET /api/v1/operations/:id`         | `200` operation                         | Unknown ID is `404`                                                                       |
| `GET /api/v1/operations/:id/events`  | `200` SSE                               | Unknown ID is `404`; capacity is `429`                                                    |
| `POST /api/v1/operations`            | `202 {"id":"..."}`                      | Invalid payload `400`; oversized body `413`; denied mutation `403`                        |
| `POST /api/v1/operations/:id/cancel` | `202 {"cancelled":true}`                | Unknown ID or non-`running` operation is `409 {"cancelled":false}`; denied mutation `403` |

Unknown routes and disallowed static assets return `404`. Request `Content-Type` is not enforced, but the body must parse as JSON for operation creation.

## Operation requests

The top-level body must contain exactly `command` and `payload`; unknown fields are rejected. Payloads also use exact allowlists.

| Command                | Allowed payload                                                                                                                                                                                                    |
| ---------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `dependencies.clear`   | `{dryRun?: boolean}`                                                                                                                                                                                               |
| `dependencies.refresh` | `{targetOrg?: string, dryRun?: boolean}`                                                                                                                                                                           |
| `packages.plan`        | `{targetOrg?: string, installLatest?: boolean, dryRun?: boolean, mock?: boolean, mockScenario?: string}`                                                                                                           |
| `packages.install`     | `{targetOrg?: string, installLatest?: boolean, dryRun?: boolean, confirmMutation?: string, mock?: boolean, mockScenario?: string}`                                                                                 |
| `packages.update`      | `{targetOrg?: string, installLatest?: boolean, dryRun?: boolean, confirmMutation?: string, mock?: boolean, mockScenario?: string}`                                                                                 |
| `org.create`           | `{alias: string, durationDays?: integer 1..30, usePool?: boolean, poolTag?: string, poolDevHub?: string, fallbackToCreate?: boolean, dryRun?: boolean}`                                                            |
| `workflow.run`         | `{name: string, alias: string, durationDays?: integer 1..30, postSteps?: PostStep[], usePool?: boolean, poolTag?: string, poolDevHub?: string, fallbackToCreate?: boolean, confirmed?: boolean, dryRun?: boolean}` |
| `org.delete`           | `{alias: string, confirmed?: boolean, dryRun?: boolean, confirmMutation?: string}`; a real request requires `confirmed: true` or `confirmMutation`                                                                 |
| `project.configure`    | `{alias?: string, postSteps?: PostStep[], skipPackages?: boolean, refreshDependencySources?: boolean, dryRun?: boolean, confirmMutation?: string}`                                                                 |

`PostStep` names may select built-in steps (`deploy`, `permsets`, `data`, `community`, or `altinn-scenario-users`) or separately declared custom post-steps. The HTTP adapter checks their shape; the application rejects unknown names before running steps. Strings must be non-empty, at most 1,024 characters, and contain no control characters.

`org.create` only acquires an org and rejects extra setup fields. `workflow.run` resolves a named workflow from `sf-project.config.json`; the web dashboard uses `scratch-setup` to compose acquisition and project configuration. Workflow steps remain subject to the same scratch-org checks as their standalone operations.

The web adapter rejects live workflows containing `dependencies.refresh` before executing any step, because refresh clears local dependency sources. Dry runs remain available. Review and explicitly run such workflows through `sf-project` instead.

Example dry-run request:

```bash
curl --fail-with-body \
  -X POST \
  -H "Authorization: Bearer $SESSION_TOKEN" \
  -H "Origin: $BASE_URL" \
  -H 'Content-Type: application/json' \
  --data '{"command":"packages.install","payload":{"targetOrg":"feature-org","dryRun":true}}' \
  "$BASE_URL/api/v1/operations"
```

Example scratch-org deletion preview (no org is deleted):

```bash
curl --fail-with-body \
  -X POST \
  -H "Authorization: Bearer $SESSION_TOKEN" \
  -H "Origin: $BASE_URL" \
  -H 'Content-Type: application/json' \
  --data '{"command":"org.delete","payload":{"alias":"feature-org","dryRun":true}}' \
  "$BASE_URL/api/v1/operations"
```

Example cancellation of a running operation:

```bash
OPERATION_ID='<id-returned-by-operation-create>'
curl --fail-with-body \
  -X POST \
  -H "Authorization: Bearer $SESSION_TOKEN" \
  -H "Origin: $BASE_URL" \
  "$BASE_URL/api/v1/operations/$OPERATION_ID/cancel"
```

The server aborts the `AbortSignal` passed to the running service. The standard runner uses it to interrupt in-flight commands; a custom facade must honor the signal itself. An accepted cancellation does not roll back completed side effects or guarantee that a remote operation stopped. Check the eventual result and target state before retrying. Canceling an operation that is unknown or already `completed`/`failed` returns `409 {"cancelled":false}` without side effects.

## Mutation authorization

Dry runs, package plan, dependency clear, and org creation do not trigger target preauthorization in the HTTP adapter. Real package install/update and dependency refresh resolve `targetOrg` or the configured default; project configure resolves its payload alias or configured default; org delete resolves its required alias. The server calls `getOrgStatus` and allows dispatch only when mutation policy is `allowed`.

Production, Dev Hub, development, sandbox, and unknown orgs are read-only by default. The standard policy allows mutations only for scratch orgs; an HTTP caller must use the exact command-and-org confirmation contract exposed by the application service for an override, where the payload accepts `confirmMutation`. This technical override does not grant authorization to bypass repository or organization rules. Server preauthorization is a defense in depth layer, not a substitute for service policy.

Preauthorization checks the operation's selected org, not the effects of a
configured custom post-step. Such a step runs its own executable and literal
arguments and may target a different org or affect other resources. Inspect
custom post-steps separately before starting `project.configure` or a workflow.

When no target is in a web package/configure payload, preauthorization resolves `sf-project.config.json` `defaultOrgAlias`. This can differ from Salesforce CLI `target-org`; operators should configure targets explicitly to avoid checking one default and mutating another.

For package commands, `mock: true` bypasses real-org preauthorization and routes execution to deterministic local fixtures. It never invokes `sf`/`sfp` or mutates an org. Supported package scenarios are `success`, `failure`, `timeout`, `retry`, and `partial`. This mock boundary is currently limited to package commands; org workflow and dependency-refresh mock support remain separate work.

## SSE

The events route responds as `text/event-stream`, replays retained events in order, then subscribes the connection to live events:

```text
event: operation
data: {"kind":"progress","operationId":"...","timestamp":"..."}
```

Every accepted operation receives server-owned `operation-started` and, when its facade finishes, exactly one replayable `operation-completed`. A rejected facade promise also produces a redacted `step-failed` followed by terminal failure. For cancellation behavior and its limits, see [Timeouts, retries, and cancellation](operations-and-troubleshooting.md#timeouts-retries-and-cancellation).

The stream has no heartbeat, SSE `id`, `Last-Event-ID` support, resume cursor, or automatic reconnect contract. Clients should treat disconnect as loss of the live stream and refetch operation history when appropriate.

Example stream:

```bash
OPERATION_ID='<id-returned-by-operation-create>'
curl --no-buffer \
  -H "Authorization: Bearer $SESSION_TOKEN" \
  "$BASE_URL/api/v1/operations/$OPERATION_ID/events"
```

## Errors, redaction, and static assets

JSON errors use `{ "error": "message" }`. Errors, API values, stored history, and SSE events remove recursively named sensitive fields and redact the session token, configured install key, Salesforce access-token patterns, and auth URLs. Raw command environments are never exposed.

Responses set no-store for HTML/API/SSE and include CSP, same-origin opener policy, no-referrer, MIME-sniff prevention, and frame denial. Static assets are limited to CSS, JavaScript, source-map, SVG, WOFF, and WOFF2 extensions and must pass lexical and realpath containment checks. Although `.map` is an allowed server extension, the pack smoke rejects source maps from the npm artifact.

See [Security](../SECURITY.md) for the trust boundary and residual risks.
