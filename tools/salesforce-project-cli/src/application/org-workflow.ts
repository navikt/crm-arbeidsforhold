/**
 * Orchestrates org acquisition, configuration, post-steps, and deletion across application services.
 * Mutation requires an allowed org classification, and real deletion additionally requires explicit confirmation.
 */
import { readdir } from 'node:fs/promises';
import path from 'node:path';
import { BUILTIN_POST_STEPS, type PostStep, type ProjectConfiguration } from '../domain/config.js';
import { EXIT_CODES, type EventSink, type ExitCode } from '../domain/events.js';
import { isOrgMutationConfirmed, type OrgClassification } from '../domain/org-policy.js';
import type { CommandRequest, CommandResult } from '../infrastructure/command-runner.js';
import { withProgressHeartbeat } from '../infrastructure/progress-heartbeat.js';
import { listOrgs } from './org-inspection.js';
import {
    classifySalesforceFailure,
    describeCommandFailure,
    isTransientCommandFailure
} from '../infrastructure/salesforce-errors.js';
import { runCommandStep, withCommandOutput } from './command-step-runner.js';
import { clearDependencySources } from './clear-dependency-sources.js';
import { importDummyUsers } from './dummy-users.js';
import { installPackages } from './package-operations.js';
import { refreshDependencies, type CommandRunner } from './refresh-dependencies.js';

/** Built-in steps followed by project-declared custom steps, in the order they always execute. */
function canonicalPostStepOrder(configuration: ProjectConfiguration): readonly PostStep[] {
    return [...BUILTIN_POST_STEPS, ...configuration.customPostSteps.map((step) => step.name)];
}

/** Shared inputs and injected dependencies for configuring an existing org. */
export interface ConfigureProjectOptions {
    /** Validated project configuration used by package, post-step, and refresh operations. */
    configuration: ProjectConfiguration;
    /** Target org alias; falls back to `configuration.defaultOrgAlias` when omitted. */
    alias?: string;
    /** Exact command-and-org token required to configure a non-scratch org. */
    confirmation?: string;
    /** Selected post-steps; execution always follows the service-defined canonical order. */
    postSteps: PostStep[];
    /** Whether dependency sources are refreshed after successful project configuration. */
    refreshDependencySources: boolean;
    /**
     * When `true`, skips package resolution and installation entirely and runs only the selected
     * post-steps against the resolved target org. Defaults to `false`.
     */
    skipPackages?: boolean;
    /** Whether package installation should select the newest released package versions. */
    installLatest?: boolean;
    /**
     * When `true`, the `deploy` post-step deletes local source tracking first so every local source
     * file is deployed instead of only tracked changes. Defaults to `false`.
     */
    fullDeploy?: boolean;
    /** When `true`, emits planned work without installing packages or invoking post-step commands. */
    dryRun: boolean;
    /** Environment used to resolve package installation keys without reading globals directly. */
    environment: Readonly<Record<string, string | undefined>>;
    /** Correlation identifier copied to emitted workflow events. */
    operationId: string;
    /** Event sink receiving package, step, workflow, and org summary events. */
    emit: EventSink;
    /** Injected runner used for every external command in the composed workflow. */
    runCommand: CommandRunner;
    /** Optional cancellation signal aborting any in-flight command issued by this workflow. */
    signal?: AbortSignal;
}

type ResolvedConfigureProjectOptions = ConfigureProjectOptions & { alias: string };

/** Inputs for acquiring a scratch org without deleting or configuring an existing org. */
export interface CreateOrgOptions {
    /** Validated project configuration used for scratch and pool settings. */
    configuration: ProjectConfiguration;
    /** Alias assigned to the acquired or created scratch org. */
    alias: string;
    /** Requested scratch-org lifetime in days. */
    durationDays: number;
    /** Whether acquisition should use the configured `sfp` pool before direct creation. */
    usePool: boolean;
    /** Pool tag passed to `sfp` list and fetch commands. */
    poolTag: string;
    /** Dev Hub alias or username required for pool operations. */
    poolDevHub?: string;
    /** Whether an unavailable or empty pool may fall back to direct scratch-org creation. */
    fallbackToCreate: boolean;
    /** When `true`, reports acquisition intent without checking or changing org state. */
    dryRun: boolean;
    /** Correlation identifier copied to emitted workflow events. */
    operationId: string;
    /** Event sink receiving command and org summary events. */
    emit: EventSink;
    /** Injected runner used for every external command in the acquisition. */
    runCommand: CommandRunner;
    /** Optional cancellation signal aborting in-flight commands. */
    signal?: AbortSignal;
}

/** Inputs and injected dependencies for deleting a scratch org. */
export interface DeleteOrgOptions {
    /** Validated project configuration providing the command working directory. */
    configuration: ProjectConfiguration;
    /** Alias of the org to delete. */
    alias: string;
    /** Previously inspected org classification used to enforce mutation policy. */
    classification: OrgClassification;
    /** Explicit confirmation required for a real deletion. */
    confirmed: boolean;
    /** Exact command-and-org token required to delete a non-scratch org. */
    confirmation?: string;
    /** When `true`, reports an allowed deletion without invoking the command runner. */
    dryRun: boolean;
    /** Correlation identifier copied to emitted events. */
    operationId: string;
    /** Event sink receiving command and org summary events. */
    emit: EventSink;
    /** Injected runner used for the delete command. */
    runCommand: CommandRunner;
    /** Optional cancellation signal aborting the delete command. */
    signal?: AbortSignal;
}

/** Inputs for explicitly deleting and recreating a verified scratch org. */
export interface ReplaceOrgOptions extends CreateOrgOptions {
    /** Previously inspected org classification; replacement is restricted to scratch orgs. */
    classification: OrgClassification;
    /** Explicit confirmation for deleting the target scratch org. */
    confirmed: boolean;
}

function failed(result: CommandResult): boolean {
    return result.failed || result.exitCode !== 0;
}

function emitOrgSummary(
    options: Pick<ResolvedConfigureProjectOptions, 'alias' | 'dryRun' | 'emit' | 'operationId'>,
    acquisition: 'create' | 'pool' | 'delete' | 'configure',
    status: 'run' | 'failed' = 'run'
): void {
    options.emit({
        kind: 'org-summary',
        operationId: options.operationId,
        timestamp: new Date().toISOString(),
        alias: options.alias,
        acquisition,
        status,
        dryRun: options.dryRun
    });
}

async function runStep(
    options: Pick<ConfigureProjectOptions, 'configuration' | 'emit' | 'operationId' | 'runCommand' | 'signal'>,
    stepId: string,
    step: string,
    executable: string,
    commandArguments: string[]
): Promise<ExitCode> {
    return runCommandStep(options, stepId, step, executable, commandArguments);
}

interface PostStepCommand {
    executable: string;
    arguments: string[];
}

async function deployPostStepCommands(configuration: ProjectConfiguration, alias: string): Promise<PostStepCommand[]> {
    const root = 'force-app';
    const collect = async (directory: string): Promise<{ base: string[]; experiences: string[] }> => {
        const entries = await readdir(path.resolve(configuration.projectDirectory, directory), { withFileTypes: true });
        const base: string[] = [];
        const experiences: string[] = [];
        for (const entry of entries) {
            if (entry.name.startsWith('.')) continue;
            const child = path.join(directory, entry.name);
            if (entry.isDirectory() && entry.name === 'experiences') {
                experiences.push(child);
            } else if (entry.isDirectory()) {
                const nested = await collect(child);
                base.push(...nested.base);
                experiences.push(...nested.experiences);
            } else {
                base.push(child);
            }
        }
        return experiences.length === 0 ? { base: [directory], experiences } : { base, experiences };
    };

    let sources: { base: string[]; experiences: string[] };
    try {
        sources = await collect(root);
    } catch (error) {
        if (
            error instanceof Error &&
            'code' in error &&
            error.code === 'ENOENT' &&
            'path' in error &&
            error.path === path.resolve(configuration.projectDirectory, root)
        ) {
            sources = { base: [], experiences: [] };
        } else {
            throw error;
        }
    }

    const command = (directories: string[]): PostStepCommand => ({
        executable: 'sf',
        arguments: [
            'project',
            'deploy',
            'start',
            '--target-org',
            alias,
            ...directories.flatMap((directory) => ['--source-dir', directory]),
            '--ignore-conflicts'
        ]
    });
    if (sources.experiences.length === 0) return [command([])];
    return [...(sources.base.length === 0 ? [] : [command(sources.base)]), command(sources.experiences)];
}

async function postStepCommands(
    configuration: ProjectConfiguration,
    alias: string,
    postStep: PostStep
): Promise<PostStepCommand[] | undefined> {
    switch (postStep) {
        case 'deploy':
            return deployPostStepCommands(configuration, alias);
        case 'permsets':
            return configuration.permissionSets.length === 0
                ? undefined
                : [
                      {
                          executable: 'sf',
                          arguments: [
                              'org',
                              'assign',
                              'permset',
                              '--target-org',
                              alias,
                              ...configuration.permissionSets.flatMap((permissionSet) => ['--name', permissionSet])
                          ]
                      }
                  ];
        case 'data':
            return configuration.dummyDataPlan === null
                ? undefined
                : [
                      {
                          executable: 'sf',
                          arguments: [
                              'data',
                              'import',
                              'tree',
                              '--target-org',
                              alias,
                              '--plan',
                              configuration.dummyDataPlan
                          ]
                      }
                  ];
        case 'community':
            return configuration.communityName === null
                ? undefined
                : [
                      {
                          executable: 'sf',
                          arguments: [
                              'community',
                              'publish',
                              '--target-org',
                              alias,
                              '--name',
                              configuration.communityName
                          ]
                      }
                  ];
        case 'altinn-scenario-users':
            return configuration.communityName === null
                ? undefined
                : [
                      'bin/seed-altinn-scenario-owner.apex',
                      'bin/seed-altinn-scenario-accounts.apex',
                      'bin/seed-altinn-scenario-users.apex',
                      'bin/seed-altinn-scenario-settings.apex'
                  ].map((file) => ({
                      executable: 'sf',
                      arguments: ['apex', 'run', '--target-org', alias, '--file', file]
                  }));
        default: {
            const customStep = configuration.customPostSteps.find((candidate) => candidate.name === postStep);
            return customStep === undefined
                ? undefined
                : [{ executable: customStep.executable, arguments: customStep.arguments }];
        }
    }
}

function postStepLabel(configuration: ProjectConfiguration, postStep: PostStep): string {
    const builtinLabels: Record<string, string> = {
        deploy: 'Deploy metadata',
        permsets: 'Assign permission sets',
        data: 'Import dummy data',
        community: 'Publish community',
        'altinn-scenario-users': 'Seed synthetic Altinn scenario users'
    };
    const builtinLabel = builtinLabels[postStep];
    if (builtinLabel !== undefined) return builtinLabel;
    return configuration.customPostSteps.find((candidate) => candidate.name === postStep)?.label ?? postStep;
}

function emitPostStepResult(
    options: ResolvedConfigureProjectOptions,
    postStep: PostStep,
    status: 'run' | 'skipped' | 'warning' | 'failure',
    message: string
): void {
    options.emit({
        kind: 'post-step-result',
        operationId: options.operationId,
        timestamp: new Date().toISOString(),
        postStep,
        status,
        message,
        dryRun: options.dryRun
    });
}

/**
 * Validates that every requested post-step matches a built-in step or a project-declared
 * `customPostSteps[].name`. Both the CLI and web adapters funnel through this check so an
 * unrecognized step name is always rejected before any step, package, or org command runs.
 *
 * @param options - Resolved configuration and the requested post-steps.
 * @returns The first unrecognized step name, or `undefined` when every requested step is known.
 */
function findUnknownPostStep(
    options: Pick<ConfigureProjectOptions, 'configuration' | 'postSteps'>
): string | undefined {
    const knownSteps = new Set(canonicalPostStepOrder(options.configuration));
    return options.postSteps.find((postStep) => !knownSteps.has(postStep));
}

async function runPostSteps(options: ResolvedConfigureProjectOptions): Promise<ExitCode> {
    let run = 0;
    let skipped = 0;
    let warnings = 0;

    for (const postStep of canonicalPostStepOrder(options.configuration)) {
        if (!options.postSteps.includes(postStep)) {
            skipped += 1;
            emitPostStepResult(options, postStep, 'skipped', `${postStep} was not selected`);
            continue;
        }
        if (options.dryRun && postStep === 'deploy') {
            run += 1;
            emitPostStepResult(
                options,
                postStep,
                'run',
                options.fullDeploy ? 'Would delete local source tracking and run deploy' : 'Would run deploy'
            );
            continue;
        }
        let commands: PostStepCommand[] | undefined;
        try {
            commands = await postStepCommands(options.configuration, options.alias, postStep);
        } catch (error) {
            options.emit({
                kind: 'step-failed',
                operationId: options.operationId,
                timestamp: new Date().toISOString(),
                stepId: `post-step:${postStep}`,
                step: postStepLabel(options.configuration, postStep),
                exitCode: null,
                durationMs: 0,
                error: error instanceof Error ? error.message : String(error)
            });
            emitPostStepResult(options, postStep, 'failure', `${postStep} failed`);
            options.emit({
                kind: 'workflow-summary',
                operationId: options.operationId,
                timestamp: new Date().toISOString(),
                run,
                skipped,
                warnings,
                failed: 1,
                dryRun: options.dryRun
            });
            return EXIT_CODES.OPERATION_FAILURE;
        }
        if (commands === undefined) {
            warnings += 1;
            emitPostStepResult(options, postStep, 'warning', `${postStep} has no configured value`);
            continue;
        }
        if (options.dryRun) {
            run += 1;
            emitPostStepResult(options, postStep, 'run', `Would run ${postStep}`);
            if (postStep === 'data') await importDummyUsers(options);
            continue;
        }
        let stepExitCode: ExitCode = EXIT_CODES.SUCCESS;
        if (postStep === 'deploy' && options.fullDeploy) {
            stepExitCode = await runStep(
                options,
                'post-step:deploy:delete-tracking',
                'Delete local source tracking',
                'sf',
                ['project', 'delete', 'tracking', '--target-org', options.alias, '--no-prompt']
            );
        }
        for (const [index, command] of commands.entries()) {
            if (stepExitCode !== EXIT_CODES.SUCCESS) break;
            const commandStepId =
                commands.length === 1 ? `post-step:${postStep}` : `post-step:${postStep}:${index + 1}`;
            stepExitCode = await runStep(
                options,
                commandStepId,
                postStepLabel(options.configuration, postStep),
                command.executable,
                command.arguments
            );
        }
        if (stepExitCode === EXIT_CODES.SUCCESS && postStep === 'data') {
            stepExitCode = await importDummyUsers(options);
        }
        if (stepExitCode !== EXIT_CODES.SUCCESS) {
            emitPostStepResult(options, postStep, 'failure', `${postStep} failed`);
            options.emit({
                kind: 'workflow-summary',
                operationId: options.operationId,
                timestamp: new Date().toISOString(),
                run,
                skipped,
                warnings,
                failed: 1,
                dryRun: false
            });
            return stepExitCode;
        }
        run += 1;
        emitPostStepResult(options, postStep, 'run', `${postStep} completed`);
    }

    options.emit({
        kind: 'workflow-summary',
        operationId: options.operationId,
        timestamp: new Date().toISOString(),
        run,
        skipped,
        warnings,
        failed: 0,
        dryRun: options.dryRun
    });
    return EXIT_CODES.SUCCESS;
}

async function resetSourceTracking(options: ResolvedConfigureProjectOptions): Promise<ExitCode> {
    if (options.dryRun) {
        options.emit({
            kind: 'progress',
            operationId: options.operationId,
            timestamp: new Date().toISOString(),
            stepId: 'reset-source-tracking',
            step: 'Reset source tracking',
            message: 'Would reset the source-tracking baseline after all post steps',
            dryRun: true
        });
        return EXIT_CODES.SUCCESS;
    }
    const startedAt = Date.now();
    const stepId = 'reset-source-tracking';
    const step = 'Reset remote source tracking';
    // Surfaced in the heartbeat message so a retried command reads as a fresh attempt, not a stall.
    let currentAttempt = 1;
    options.emit({
        kind: 'step-started',
        operationId: options.operationId,
        timestamp: new Date().toISOString(),
        stepId,
        step,
        attempt: 1
    });
    const result = await withProgressHeartbeat(
        {
            emit: options.emit,
            operationId: options.operationId,
            stepId,
            step,
            message: (elapsedSeconds) => `${step} is still running (${elapsedSeconds}s, attempt ${currentAttempt}/3)`
        },
        () =>
            options.runCommand(
                withCommandOutput(options, stepId, step, {
                    executable: 'sf',
                    arguments: ['project', 'reset', 'tracking', '--target-org', options.alias, '--no-prompt', '--json'],
                    cwd: options.configuration.projectDirectory,
                    retry: {
                        maxAttempts: 3,
                        delayMs: 5_000,
                        shouldRetry: isTransientCommandFailure,
                        onRetry: (failure, nextAttempt, delayMs) => {
                            currentAttempt = nextAttempt;
                            options.emit({
                                kind: 'retrying',
                                operationId: options.operationId,
                                timestamp: new Date().toISOString(),
                                stepId,
                                step,
                                attempt: nextAttempt - 1,
                                nextAttempt,
                                maxAttempts: 3,
                                delayMs,
                                message: `Retrying ${step}`,
                                error: failure.error ?? failure.stderr
                            });
                        }
                    }
                })
            )
    );
    if (failed(result)) {
        options.emit({
            kind: 'step-failed',
            operationId: options.operationId,
            timestamp: new Date().toISOString(),
            stepId,
            step,
            exitCode: result.exitCode,
            durationMs: Date.now() - startedAt,
            error: result.error ?? result.stderr ?? 'Remote source tracking reset failed'
        });
        return classifySalesforceFailure(result, EXIT_CODES.OPERATION_FAILURE);
    }

    let sourceMembersSynced: number | undefined;
    let localPathsSynced: number | undefined;
    try {
        const payload = JSON.parse(result.stdout) as {
            result?: { sourceMembersSynced?: unknown; localPathsSynced?: unknown };
        };
        sourceMembersSynced =
            typeof payload.result?.sourceMembersSynced === 'number' ? payload.result.sourceMembersSynced : undefined;
        localPathsSynced =
            typeof payload.result?.localPathsSynced === 'number' ? payload.result.localPathsSynced : undefined;
    } catch {
        // The command succeeded; older CLI versions may not return JSON counters.
    }
    options.emit({
        kind: 'progress',
        operationId: options.operationId,
        timestamp: new Date().toISOString(),
        stepId,
        step,
        message:
            sourceMembersSynced === undefined
                ? 'Remote source tracking reset successfully'
                : `Remote source tracking reset: ${sourceMembersSynced} source members synced, ${localPathsSynced ?? 0} local paths synced`,
        diagnostic: true
    });
    options.emit({
        kind: 'step-completed',
        operationId: options.operationId,
        timestamp: new Date().toISOString(),
        stepId,
        step,
        exitCode: result.exitCode ?? 0,
        durationMs: Date.now() - startedAt
    });
    return EXIT_CODES.SUCCESS;
}

async function configureResolvedProject(options: ResolvedConfigureProjectOptions): Promise<ExitCode> {
    // Compose packages, canonical post-steps, and optional dependency refresh; stop at the first failed stage.
    emitOrgSummary(options, 'configure');
    if (options.skipPackages) {
        options.emit({
            kind: 'progress',
            operationId: options.operationId,
            timestamp: new Date().toISOString(),
            stepId: 'packages:install',
            step: 'Install packages',
            message: 'Package installation skipped (--skip-packages)',
            dryRun: options.dryRun
        });
    } else if (!options.dryRun) {
        let packageExitCode: ExitCode;
        try {
            packageExitCode = await installPackages({
                configuration: options.configuration,
                targetOrg: options.alias,
                installLatest: options.installLatest ?? false,
                dryRun: false,
                environment: options.environment,
                operationId: options.operationId,
                emit: options.emit,
                runCommand: options.runCommand
            });
        } catch (error) {
            options.emit({
                kind: 'step-failed',
                operationId: options.operationId,
                timestamp: new Date().toISOString(),
                stepId: 'packages:install',
                step: 'Install packages',
                exitCode: null,
                durationMs: 0,
                error: error instanceof Error ? error.message : String(error)
            });
            packageExitCode = EXIT_CODES.OPERATION_FAILURE;
        }
        if (packageExitCode !== EXIT_CODES.SUCCESS) {
            return packageExitCode;
        }
    } else {
        options.emit({
            kind: 'progress',
            operationId: options.operationId,
            timestamp: new Date().toISOString(),
            stepId: 'packages:install',
            step: 'Install packages',
            message: 'Would resolve and install packages',
            dryRun: true
        });
    }

    const postStepExitCode = await runPostSteps(options);
    if (postStepExitCode !== EXIT_CODES.SUCCESS) {
        return postStepExitCode;
    }
    // Reset only after deploying; an earlier reset marks local source as synced and the deploy sends nothing.
    if (options.postSteps.includes('deploy')) {
        const trackingExitCode = await resetSourceTracking(options);
        if (trackingExitCode !== EXIT_CODES.SUCCESS) {
            return trackingExitCode;
        }
    }
    if (options.refreshDependencySources) {
        return refreshDependencies({
            configuration: options.configuration,
            targetOrg: options.alias,
            dryRun: options.dryRun,
            operationId: options.operationId,
            emit: options.emit,
            runCommand: options.runCommand
        });
    }
    return EXIT_CODES.SUCCESS;
}

/**
 * Configures a target org by installing packages, running selected post-steps in canonical
 * order, and optionally refreshing dependency sources.
 *
 * Dry-run mode emits package and post-step intent and delegates refresh in dry-run mode; it does
 * not invoke package installation or post-step commands. Setting `skipPackages` skips package
 * resolution and installation entirely (in both dry-run and real runs) so only the selected
 * post-steps run against an already-configured target org. Expected failures are returned as
 * stable exit codes. A missing explicit and default alias returns
 * `EXIT_CODES.INVALID_INPUT_OR_CONFIG`.
 *
 * @param options - Configuration workflow inputs, event sink, environment, and command runner.
 * @returns Success or the first package, post-step, or dependency-refresh exit code.
 * @throws `Error` When an injected dependency or event sink throws outside the guarded
 * package-install stage.
 */
export async function configureProject(options: ConfigureProjectOptions): Promise<ExitCode> {
    const unknownPostStep = findUnknownPostStep(options);
    if (unknownPostStep !== undefined) {
        options.emit({
            kind: 'step-failed',
            operationId: options.operationId,
            timestamp: new Date().toISOString(),
            stepId: 'configure:post-steps',
            step: 'Validate post-steps',
            exitCode: null,
            durationMs: 0,
            error: `Unknown post-step: ${unknownPostStep}. Expected a built-in step or a declared customPostSteps[].name.`
        });
        return EXIT_CODES.INVALID_INPUT_OR_CONFIG;
    }
    const alias = options.alias ?? options.configuration.defaultOrgAlias;
    if (alias === undefined) {
        options.emit({
            kind: 'step-failed',
            operationId: options.operationId,
            timestamp: new Date().toISOString(),
            stepId: 'configure:target',
            step: 'Resolve target org',
            exitCode: null,
            durationMs: 0,
            error: 'An org alias is required through alias or defaultOrgAlias'
        });
        return EXIT_CODES.INVALID_INPUT_OR_CONFIG;
    }
    return configureResolvedProject({ ...options, alias });
}

function parseUnusedPoolOrgCount(stdout: string): number | undefined {
    const match = stdout.match(/Unused Scratch Orgs in the Pool\s*:\s*(\d+)/i);
    return match?.[1] === undefined ? undefined : Number(match[1]);
}

async function resolvePoolDevHub(options: CreateOrgOptions): Promise<string | undefined> {
    if (options.poolDevHub !== undefined) return options.poolDevHub;
    const result = await options.runCommand(
        withCommandOutput(options, 'pool-devhub', 'Resolve pool Dev Hub', {
            executable: 'sf',
            arguments: ['config', 'get', 'target-dev-hub', '--json'],
            cwd: options.configuration.projectDirectory
        })
    );
    if (failed(result)) return undefined;
    try {
        const payload = JSON.parse(result.stdout) as { result?: Array<Record<string, unknown>> };
        const setting = payload.result?.find((item) => item.name === 'target-dev-hub' || item.key === 'target-dev-hub');
        return typeof setting?.value === 'string' && setting.value.length > 0 ? setting.value : undefined;
    } catch {
        return undefined;
    }
}

async function acquireFromPool(options: CreateOrgOptions): Promise<'acquired' | 'fallback' | ExitCode> {
    const poolDevHub = await resolvePoolDevHub(options);
    if (poolDevHub === undefined) {
        options.emit({
            kind: 'step-failed',
            operationId: options.operationId,
            timestamp: new Date().toISOString(),
            stepId: 'pool-list',
            step: 'List scratch org pool',
            exitCode: null,
            durationMs: 0,
            error: 'Pool use requires --pool-devhub, pool.devHub, or Salesforce target-dev-hub configuration'
        });
        return EXIT_CODES.INVALID_INPUT_OR_CONFIG;
    }
    const listResult = await options.runCommand(
        withCommandOutput(options, 'pool-list', 'List scratch org pool', {
            executable: 'sfp',
            arguments: ['pool', 'list', '--tag', options.poolTag, '-a', '--targetdevhubusername', poolDevHub],
            cwd: options.configuration.projectDirectory
        })
    );
    if (failed(listResult)) {
        options.emit({
            kind: 'step-failed',
            operationId: options.operationId,
            timestamp: new Date().toISOString(),
            stepId: 'pool-list',
            step: 'List scratch org pool',
            exitCode: listResult.exitCode,
            durationMs: listResult.durationMs,
            error: listResult.error ?? listResult.stderr ?? 'Could not list scratch org pool'
        });
        return classifySalesforceFailure(listResult, EXIT_CODES.OPERATION_FAILURE);
    }
    const unusedCount = parseUnusedPoolOrgCount(listResult.stdout);
    if (unusedCount === undefined || unusedCount === 0) {
        options.emit({
            kind: 'warning',
            operationId: options.operationId,
            timestamp: new Date().toISOString(),
            stepId: 'pool-list',
            step: 'List scratch org pool',
            message:
                unusedCount === 0 ? 'No unused scratch orgs are available' : 'Could not determine pool availability',
            code: 'POOL_UNAVAILABLE'
        });
        return options.fallbackToCreate ? 'fallback' : EXIT_CODES.OPERATION_FAILURE;
    }
    const fetched = await runStep(options, 'pool-fetch', 'Fetch scratch org from pool', 'sfp', [
        'pool',
        'fetch',
        '--tag',
        options.poolTag,
        '--targetdevhubusername',
        poolDevHub,
        '--alias',
        options.alias,
        '--setdefaultusername'
    ]);
    return fetched === EXIT_CODES.SUCCESS ? 'acquired' : fetched;
}

async function acquireByCreation(options: CreateOrgOptions): Promise<ExitCode> {
    return runStep(options, 'org-create', 'Create scratch org', 'sf', [
        'org',
        'create',
        'scratch',
        '--set-default',
        '--definition-file',
        options.configuration.scratchDefinition,
        '--duration-days',
        String(options.durationDays),
        '--alias',
        options.alias
    ]);
}

/**
 * Acquires a scratch org from a pool or direct creation.
 *
 * Existing aliases are detected before acquisition and fail without mutation. This operation
 * never deletes an existing org or installs packages/runs project configuration; compose those
 * operations explicitly with `project configure` or a named workflow. Dry-run performs no
 * Salesforce commands.
 *
 * @param options - Scratch-org acquisition, dry-run, and injected service inputs.
 * @returns A stable exit code describing validation or acquisition.
 * @throws `Error` When the org list is unavailable or another injected dependency throws outside
 * a command-failure translation boundary.
 */
export async function createOrg(options: CreateOrgOptions): Promise<ExitCode> {
    if (!options.dryRun) {
        const existingOrgs = await listOrgs({
            projectDirectory: options.configuration.projectDirectory,
            runCommand: options.runCommand
        });
        if (existingOrgs.orgs.some((org) => org.alias === options.alias || org.username === options.alias)) {
            options.emit({
                kind: 'step-failed',
                operationId: options.operationId,
                timestamp: new Date().toISOString(),
                stepId: 'org-create-alias',
                step: 'Check scratch org alias',
                exitCode: null,
                durationMs: 0,
                error: `An org already uses alias or username ${options.alias}; choose another alias or use org replace explicitly`
            });
            return EXIT_CODES.INVALID_INPUT_OR_CONFIG;
        }
    } else {
        options.emit({
            kind: 'progress',
            operationId: options.operationId,
            timestamp: new Date().toISOString(),
            stepId: 'org-create-alias',
            step: 'Check scratch org alias',
            message: `Would verify that alias ${options.alias} is available`,
            dryRun: true
        });
    }

    const resolvedPoolDevHub = options.usePool ? await resolvePoolDevHub(options) : options.poolDevHub;
    const resolvedOptions = resolvedPoolDevHub === undefined ? options : { ...options, poolDevHub: resolvedPoolDevHub };
    if (resolvedOptions.usePool && resolvedOptions.poolDevHub === undefined) {
        options.emit({
            kind: 'step-failed',
            operationId: options.operationId,
            timestamp: new Date().toISOString(),
            stepId: 'pool-configuration',
            step: 'Validate scratch org pool',
            exitCode: null,
            durationMs: 0,
            error: 'Pool use requires --pool-devhub, pool.devHub, or Salesforce target-dev-hub configuration'
        });
        return EXIT_CODES.INVALID_INPUT_OR_CONFIG;
    }

    resolvedOptions.emit({
        kind: 'progress',
        operationId: resolvedOptions.operationId,
        timestamp: new Date().toISOString(),
        stepId: 'create-org-workflow',
        step: 'Create scratch org',
        message: 'Fetch a scratch org from the configured pool or create a new scratch org with the selected alias.'
    });

    if (resolvedOptions.dryRun) {
        emitOrgSummary(resolvedOptions, resolvedOptions.usePool ? 'pool' : 'create');
        return EXIT_CODES.SUCCESS;
    }

    let acquisition: 'create' | 'pool' = 'create';
    if (resolvedOptions.usePool) {
        const poolResult = await acquireFromPool(resolvedOptions);
        if (typeof poolResult === 'number') {
            emitOrgSummary(resolvedOptions, 'pool', 'failed');
            return poolResult;
        }
        if (poolResult === 'acquired') {
            acquisition = 'pool';
        } else {
            const createExitCode = await acquireByCreation(resolvedOptions);
            if (createExitCode !== EXIT_CODES.SUCCESS) {
                emitOrgSummary(resolvedOptions, 'create', 'failed');
                return createExitCode;
            }
        }
    } else {
        const createExitCode = await acquireByCreation(resolvedOptions);
        if (createExitCode !== EXIT_CODES.SUCCESS) {
            emitOrgSummary(resolvedOptions, 'create', 'failed');
            return createExitCode;
        }
    }
    emitOrgSummary(resolvedOptions, acquisition);
    return EXIT_CODES.SUCCESS;
}

/**
 * Deletes a confirmed scratch org when local mutation policy permits it.
 *
 * Real deletion requires both explicit confirmation and scratch classification. Dry-run still
 * enforces classification policy but does not require confirmation or invoke the command runner.
 * Policy rejection returns `EXIT_CODES.INVALID_INPUT_OR_CONFIG`; command failures are
 * classified into stable exit codes.
 *
 * @param options - Inspected classification, confirmation, dry-run state, and injected dependencies.
 * @returns Success, invalid input/configuration, or the classified command failure code.
 * @throws `Error` When the injected command runner or event sink throws.
 */
export async function deleteOrg(options: DeleteOrgOptions): Promise<ExitCode> {
    if (!options.confirmed && options.confirmation === undefined && !options.dryRun) {
        return EXIT_CODES.INVALID_INPUT_OR_CONFIG;
    }
    if (!isOrgMutationConfirmed(options.classification, 'org.delete', options.alias, options.confirmation)) {
        return EXIT_CODES.INVALID_INPUT_OR_CONFIG;
    }
    if (options.dryRun) {
        emitOrgSummary(options, 'delete');
        return EXIT_CODES.SUCCESS;
    }
    const deleteExitCode = await runStep(options, 'org-delete', 'Delete scratch org', 'sf', [
        'org',
        'delete',
        'scratch',
        '--no-prompt',
        '--target-org',
        options.alias
    ]);
    emitOrgSummary(options, 'delete', deleteExitCode === EXIT_CODES.SUCCESS ? 'run' : 'failed');
    return deleteExitCode;
}

/**
 * Deletes and recreates one previously inspected scratch org.
 *
 * A failed creation after successful deletion is reported as partial completion because the
 * original org cannot be restored automatically. Dry-run reports both intended operations.
 *
 * @param options - Exact target, verified classification, explicit confirmation, and injected services.
 * @returns Success, a precondition failure, or partial completion after deletion has succeeded.
 */
export async function replaceOrg(options: ReplaceOrgOptions): Promise<ExitCode> {
    const deleteExitCode = await deleteOrg({
        configuration: options.configuration,
        alias: options.alias,
        classification: options.classification,
        confirmed: options.confirmed,
        dryRun: options.dryRun,
        operationId: options.operationId,
        emit: options.emit,
        runCommand: options.runCommand,
        ...(options.signal === undefined ? {} : { signal: options.signal })
    });
    if (deleteExitCode !== EXIT_CODES.SUCCESS) return deleteExitCode;
    if (options.dryRun) return createOrg(options);

    const createExitCode = await createOrg(options);
    return createExitCode === EXIT_CODES.SUCCESS ? createExitCode : EXIT_CODES.PARTIAL_COMPLETION;
}
