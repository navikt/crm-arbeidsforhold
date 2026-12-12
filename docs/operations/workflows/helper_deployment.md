# [HELPER] Deployment

This manually triggered workflow installs a package in a selected sandbox. It
does not offer production as an input. Production deployment uses the separate
`[HELPER] Deploy to Production` workflow.

## Sandbox deployment

The local workflow accepts a package ID and one of `preprod`, `sit`, `crm-uat`,
`uat` or `dev`. It passes these inputs to the pinned
`navikt/crm-workflows-base` `deployPackage.yml` workflow, along with
`./force-app/unpackagable-with-auto-deploy` and the `SFDX_ENV` values for
`"Dev"` and `DEPLOY_DESTINATION=DEV`.

The local caller has `contents: read` and uses `secrets: inherit`. It does not
itself validate the package ID format; the shared workflow owns the delegated
installation. Criteria-based sharing rules remain in
`unpackagable-with-auto-deploy` because unlocked package creation does not
support them. See
[Aa-registeret-nettstaden og Nav-dekoratøren](../../surfaces/aaregisteret-nettstad.md)
for the source-deployment replacements.

## Production deployment

The separate production helper is manually started from `main`. Its local
approval job uses the `production` environment and validates that the package
ID consists of 15 or 18 alphanumeric characters before invoking the pinned
shared deployment workflow. Production deployments share a non-cancelling
queue. The caller passes `org: prod`, the same unpackagable source directory,
and production replacement values; it also uses `secrets: inherit`.

The repository defines the environment reference, but local tests cannot
verify its GitHub protection settings or approvers. GitHub approval does not
replace the required Team Platforce approval for production metadata changes.

## Ownership and verification

Team Arbeidsforhold owns the local callers. The shared workflow is maintained
in `navikt/crm-workflows-base`; its internal implementation, transitive actions,
secret requirements and environment protections are outside this repository's
local verification. The local SHA pins the referenced version but does not by
itself verify those dependencies.

Changes to the shared interface or secret pass-through require coordination
with its owners. Local contract tests do not deploy packages, access an org or
verify live GitHub settings. See [Workflower og leveranse](../workflows.md) for
the wider package and release boundaries.
