/**
 * Defines the public package boundary for CLI-first Salesforce project tooling.
 *
 * The package exposes a shell-free Salesforce command adapter for embedding, but does not
 * guarantee validation against an authenticated Salesforce org.
 *
 * @packageDocumentation
 */
export { runCli } from './cli-app.js';
export type { CliDependencies, CliOutput } from './cli-app.js';
export { runDoctor } from './application/doctor.js';
export type { DoctorOptions } from './application/doctor.js';
export { recoverForceignoreTransaction } from './application/forceignore-transaction.js';
export type { RecoverForceignoreOptions } from './application/forceignore-transaction.js';
export { BUILTIN_POST_STEPS, DEFAULT_COMMAND_TIMEOUTS, loadProjectConfiguration } from './domain/config.js';
export type {
    ProjectConfiguration,
    CoverageConfiguration,
    CommandTimeouts,
    DependencySource,
    PoolConfiguration,
    PostStep,
    CustomPostStep,
    DummyUsersConfiguration,
    WorkflowStep
} from './domain/config.js';
export { runConfiguredWorkflow, type RunConfiguredWorkflowOptions } from './application/configured-workflow.js';
export { configureProject, createOrg, deleteOrg, replaceOrg } from './application/org-workflow.js';
export type {
    ConfigureProjectOptions,
    CreateOrgOptions,
    DeleteOrgOptions,
    ReplaceOrgOptions
} from './application/org-workflow.js';
export { getOrgInfo, getOrgStatus, listOrgs, renderOrgInfo, renderOrgSummary } from './application/org-inspection.js';
export type {
    AuthStatus,
    ConnectionStatus,
    GetOrgInfoOptions,
    GetOrgStatusOptions,
    InstanceUrlClassification,
    ListOrgsOptions,
    MutationPolicy,
    OrgCapabilities,
    OrgInfo,
    OrgListResult,
    OrgResult,
    OrgSummary
} from './application/org-inspection.js';
export {
    getOrgPackageStatus,
    installPackages,
    isRetryablePackageInstallFailure,
    planPackages,
    updatePackages
} from './application/package-operations.js';
export type { MutatePackagesOptions, PlanPackagesOptions } from './application/package-operations.js';
export { comparePackageVersions, normalizeConfiguredVersion, selectLatestPackageVersion } from './domain/packages.js';
export type {
    PackageDependency,
    OrgPackageStatusItem,
    OrgPackageStatusKind,
    OrgPackageStatusResult,
    PackageOperationSummary,
    PackagePlanItem,
    PackagePlanStatus,
    PackageVersion
} from './domain/packages.js';
export { EXIT_CODES } from './domain/events.js';
export type { EventBase, OperationEvent, EventSink, ExitCode } from './domain/events.js';
export { isOrgMutationAllowed, isOrgMutationConfirmed, mutationConfirmationToken } from './domain/org-policy.js';
export type { OrgClassification } from './domain/org-policy.js';
export { runCommand, withDefaultTimeout } from './infrastructure/command-runner.js';
export type { AsyncDelay, CommandRequest, CommandResult, RetryOptions } from './infrastructure/command-runner.js';
export { DEFAULT_HEARTBEAT_INTERVAL_MS, withProgressHeartbeat } from './infrastructure/progress-heartbeat.js';
export type { HeartbeatOptions } from './infrastructure/progress-heartbeat.js';
export {
    classifySalesforceFailure,
    describeCommandFailure,
    isSalesforceAuthFailure,
    isTransientCommandFailure
} from './infrastructure/salesforce-errors.js';
export { createRedactingEventSink, createRedactor } from './infrastructure/redactor.js';
export type { Redactor } from './infrastructure/redactor.js';
export type { KeychainLocation } from './infrastructure/package-install-key.js';
export { createWebServiceFacade } from './application/web-service-facade.js';
export type { CreateWebServiceFacadeOptions, WebApplicationServices } from './application/web-service-facade.js';
export type { ClearDependencySourcesOptions } from './application/clear-dependency-sources.js';
export type { CommandRunner, RefreshDependenciesOptions } from './application/refresh-dependencies.js';
export { startWebServer } from './web/server.js';
export type {
    ProjectInfo,
    StartedWebServer,
    StartWebServerOptions,
    WebOperationCommand,
    WebOperationRequest,
    WebServiceFacade
} from './web/server.js';
