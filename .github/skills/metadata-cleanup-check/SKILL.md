---
name: metadata-cleanup-check
description: Build a read-only metadata cleanup preflight and runbook checklist from an explicit manifest or proposed list.
disable-model-invocation: true
---

Review the metadata cleanup manifest or proposed API-name list supplied by the
user. Read `docs/operations/salesforce-metadata-cleanup-runbook.md`,
`AGENTS.md`, the package manifest, and relevant metadata references.

1. Identify each exact metadata type and API name, the owning package, known
   source references, dependencies, and any old/new name mapping. Do not infer
   missing names or claim a reference search proves org usage.
2. Compare the proposal with the current source inventory using the existing
   read-only metadata inventory tooling when appropriate. Do not contact a
   Salesforce org or alter metadata.
3. Produce a preflight table with evidence, uncertainty, required owner
   approvals, a proposed rollback, and the verification evidence still needed.
   Include the required SIT2 verification and Team Platforce production
   verification/deletion boundaries where applicable.
4. Do not delete, rename, deploy, retrieve, update an issue, or claim that
   org-side verification has happened. If a required runbook detail is absent,
   mark the cleanup blocked and ask for that detail.

Report a go/no-go recommendation for planning only; it is not authorization to
perform the cleanup.
