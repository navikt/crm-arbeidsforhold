import type { PostStep, ProjectConfiguration, WorkflowStep } from '../domain/config.js';
import { EXIT_CODES, type EventSink, type ExitCode } from '../domain/events.js';
import { getOrgInfo } from './org-inspection.js';
import { installPackages, updatePackages } from './package-operations.js';
import { refreshDependencies, type CommandRunner } from './refresh-dependencies.js';
import { configureProject, createOrg, replaceOrg } from './org-workflow.js';
import { classifySalesforceFailure } from '../infrastructure/salesforce-errors.js';

/** Inputs and injected dependencies for running one validated named workflow. */
export interface RunConfiguredWorkflowOptions {
    /** Validated project configuration containing the requested workflow. */
    configuration: ProjectConfiguration;
    /** Name of the workflow selected from project configuration. */
    workflowName: string;
    /** Target org alias shared by each step in the workflow. */
    alias: string;
    /** Optional scratch-org lifetime override for an `org.create` step. */
    durationDays?: number;
    /** Optional pool-use override for an `org.create` step. */
    usePool?: boolean;
    /** Optional pool tag override for an `org.create` step. */
    poolTag?: string;
    /** Optional Dev Hub override for an `org.create` step. */
    poolDevHub?: string;
    /** Optional pool-fallback override for an `org.create` step. */
    fallbackToCreate?: boolean;
    /** Optional post-step selection override for `project.configure` steps. */
    postSteps?: PostStep[];
    /** Optional override for package installation in `project.configure` steps. */
    skipPackages?: boolean;
    /** Optional full-source deploy override for `project.configure` steps. */
    fullDeploy?: boolean;
    /** Optional latest-release selection for package installation. */
    installLatest?: boolean;
    /** When true, plans steps without mutating org or local project state. */
    dryRun: boolean;
    /** Invocation-time confirmation required by destructive workflow steps. */
    confirmed: boolean;
    /** Environment used to resolve package installation keys. */
    environment: Readonly<Record<string, string | undefined>>;
    /** Correlation identifier copied to emitted workflow events. */
    operationId: string;
    /** Event sink receiving step and workflow events. */
    emit: EventSink;
    /** Injected runner used for external commands issued by workflow steps. */
    runCommand: CommandRunner;
    /** Optional cancellation signal aborting in-flight commands. */
    signal?: AbortSignal;
}

async function requireScratchTarget(options: RunConfiguredWorkflowOptions): Promise<ExitCode> {
    const inspected = await getOrgInfo({
        projectDirectory: options.configuration.projectDirectory,
        alias: options.alias,
        runCommand: options.runCommand
    });
    if (inspected.org.authStatus !== 'authenticated') {
        return EXIT_CODES.AUTH_OR_AUTHORIZATION_FAILURE;
    }
    return inspected.org.orgType === 'scratch' ? EXIT_CODES.SUCCESS : EXIT_CODES.INVALID_INPUT_OR_CONFIG;
}

async function executeStep(
    options: RunConfiguredWorkflowOptions,
    step: WorkflowStep,
    stepId: string
): Promise<ExitCode> {
    const shared = {
        configuration: options.configuration,
        alias: options.alias,
        dryRun: options.dryRun,
        operationId: options.operationId,
        emit: options.emit,
        runCommand: options.runCommand,
        ...(options.signal === undefined ? {} : { signal: options.signal })
    };

    switch (step.type) {
        case 'org.create':
            return createOrg({
                configuration: options.configuration,
                alias: options.alias,
                durationDays: options.durationDays ?? options.configuration.scratchDurationDays,
                usePool: options.usePool ?? options.configuration.pool.use,
                poolTag: options.poolTag ?? options.configuration.pool.tag,
                ...((options.poolDevHub ?? options.configuration.pool.devHub) === undefined
                    ? {}
                    : { poolDevHub: options.poolDevHub ?? options.configuration.pool.devHub }),
                fallbackToCreate: options.fallbackToCreate ?? options.configuration.pool.fallbackToCreate,
                dryRun: options.dryRun,
                operationId: options.operationId,
                emit: options.emit,
                runCommand: options.runCommand,
                ...(options.signal === undefined ? {} : { signal: options.signal })
            });
        case 'org.replace': {
            if (!options.dryRun && !options.confirmed) {
                options.emit({
                    kind: 'step-failed',
                    operationId: options.operationId,
                    timestamp: new Date().toISOString(),
                    stepId,
                    step: 'Confirm scratch org replacement',
                    exitCode: EXIT_CODES.INVALID_INPUT_OR_CONFIG,
                    durationMs: 0,
                    error: `Replacing scratch org ${options.alias} requires --yes`
                });
                return EXIT_CODES.INVALID_INPUT_OR_CONFIG;
            }
            const inspected = options.dryRun
                ? null
                : await getOrgInfo({
                      projectDirectory: options.configuration.projectDirectory,
                      alias: options.alias,
                      runCommand: options.runCommand
                  });
            if (inspected !== null && inspected.org.authStatus !== 'authenticated') {
                return EXIT_CODES.AUTH_OR_AUTHORIZATION_FAILURE;
            }
            if (inspected !== null && inspected.org.orgType !== 'scratch') {
                return EXIT_CODES.INVALID_INPUT_OR_CONFIG;
            }
            return replaceOrg({
                configuration: options.configuration,
                alias: options.alias,
                durationDays: options.configuration.scratchDurationDays,
                usePool: false,
                poolTag: options.configuration.pool.tag,
                fallbackToCreate: true,
                classification: inspected?.org.orgType ?? 'scratch',
                confirmed: options.confirmed,
                dryRun: options.dryRun,
                operationId: options.operationId,
                emit: options.emit,
                runCommand: options.runCommand,
                ...(options.signal === undefined ? {} : { signal: options.signal })
            });
        }
        case 'packages.install':
        case 'packages.update': {
            if (!options.dryRun) {
                const targetStatus = await requireScratchTarget(options);
                if (targetStatus !== EXIT_CODES.SUCCESS) return targetStatus;
            }
            const mutate = step.type === 'packages.install' ? installPackages : updatePackages;
            return mutate({
                configuration: options.configuration,
                targetOrg: options.alias,
                installLatest: step.installLatest ?? false,
                dryRun: options.dryRun,
                environment: options.environment,
                operationId: options.operationId,
                emit: options.emit,
                runCommand: options.runCommand,
                ...(options.signal === undefined ? {} : { signal: options.signal })
            });
        }
        case 'project.configure': {
            if (!options.dryRun) {
                const targetStatus = await requireScratchTarget(options);
                if (targetStatus !== EXIT_CODES.SUCCESS) return targetStatus;
            }
            return configureProject({
                ...shared,
                postSteps: step.postSteps ?? options.postSteps ?? options.configuration.postSteps,
                skipPackages: step.skipPackages ?? options.skipPackages ?? false,
                fullDeploy: step.fullDeploy ?? options.fullDeploy ?? false,
                installLatest: step.installLatest ?? options.installLatest ?? false,
                refreshDependencySources: false,
                environment: options.environment
            });
        }
        case 'dependencies.refresh': {
            if (!options.dryRun) {
                const targetStatus = await requireScratchTarget(options);
                if (targetStatus !== EXIT_CODES.SUCCESS) return targetStatus;
            }
            return refreshDependencies({
                configuration: options.configuration,
                targetOrg: options.alias,
                dryRun: options.dryRun,
                operationId: options.operationId,
                emit: options.emit,
                runCommand: options.runCommand,
                ...(options.signal === undefined ? {} : { signal: options.signal })
            });
        }
    }
}

export async function runConfiguredWorkflow(options: RunConfiguredWorkflowOptions): Promise<ExitCode> {
    const steps = options.configuration.workflows[options.workflowName];
    if (steps === undefined) {
        options.emit({
            kind: 'step-failed',
            operationId: options.operationId,
            timestamp: new Date().toISOString(),
            stepId: 'workflow:resolve',
            step: 'Resolve named workflow',
            exitCode: EXIT_CODES.INVALID_INPUT_OR_CONFIG,
            durationMs: 0,
            error: `Unknown workflow: ${options.workflowName}`
        });
        return EXIT_CODES.INVALID_INPUT_OR_CONFIG;
    }

    let completed = 0;
    let changedState = false;
    for (const [index, step] of steps.entries()) {
        const stepId = `workflow:${options.workflowName}:${index + 1}`;
        const startedAt = Date.now();
        options.emit({
            kind: 'step-started',
            operationId: options.operationId,
            timestamp: new Date().toISOString(),
            stepId,
            step: step.type,
            attempt: 1
        });
        let changedDuringStep = false;
        const emit: EventSink = (event) => {
            if (
                !options.dryRun &&
                ((event.kind === 'package-result' && (event.status === 'installed' || event.status === 'updated')) ||
                    (event.kind === 'org-summary' && event.status === 'run' && event.acquisition !== 'configure') ||
                    (event.kind === 'post-step-result' && event.status === 'run'))
            ) {
                changedDuringStep = true;
            }
            options.emit(event);
        };
        let stepExitCode: ExitCode;
        let errorMessage: string | undefined;
        try {
            stepExitCode = await executeStep({ ...options, emit }, step, stepId);
        } catch (error) {
            if (!(error instanceof Error)) throw error;
            stepExitCode = classifySalesforceFailure(error, EXIT_CODES.OPERATION_FAILURE);
            errorMessage = error.message;
        }
        if (stepExitCode !== EXIT_CODES.SUCCESS) {
            const finalExitCode = changedState || changedDuringStep ? EXIT_CODES.PARTIAL_COMPLETION : stepExitCode;
            options.emit({
                kind: 'step-failed',
                operationId: options.operationId,
                timestamp: new Date().toISOString(),
                stepId,
                step: step.type,
                exitCode: finalExitCode,
                durationMs: Date.now() - startedAt,
                error:
                    errorMessage ??
                    (finalExitCode === EXIT_CODES.PARTIAL_COMPLETION
                        ? `Workflow stopped at ${step.type} after earlier steps changed state`
                        : `${step.type} failed`),
                ...(errorMessage === undefined
                    ? {}
                    : { nextAction: 'Inspect the target and completed steps before retrying the workflow.' })
            });
            options.emit({
                kind: 'workflow-summary',
                operationId: options.operationId,
                timestamp: new Date().toISOString(),
                run: completed,
                skipped: steps.length - completed - 1,
                warnings: 0,
                failed: 1,
                dryRun: options.dryRun
            });
            return finalExitCode;
        }
        completed += 1;
        if (!options.dryRun) changedState = true;
        options.emit({
            kind: 'step-completed',
            operationId: options.operationId,
            timestamp: new Date().toISOString(),
            stepId,
            step: step.type,
            exitCode: EXIT_CODES.SUCCESS,
            durationMs: Date.now() - startedAt
        });
    }

    options.emit({
        kind: 'workflow-summary',
        operationId: options.operationId,
        timestamp: new Date().toISOString(),
        run: completed,
        skipped: 0,
        warnings: 0,
        failed: 0,
        dryRun: options.dryRun
    });
    return EXIT_CODES.SUCCESS;
}
