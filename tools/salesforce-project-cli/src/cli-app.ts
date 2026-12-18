/**
 * Composes CLI commands from application services and injectable runtime boundaries.
 * Command output is redacted before emission, and handlers return stable exit codes without terminating the process.
 */
import { randomUUID } from 'node:crypto';
import path from 'node:path';
import { Command, CommanderError } from 'commander';
import { ZodError } from 'zod';
import { clearDependencySources } from './application/clear-dependency-sources.js';
import { runDoctor } from './application/doctor.js';
import { initializeProjectConfiguration } from './application/config-initializer.js';
import { runConfiguredWorkflow } from './application/configured-workflow.js';
import { recoverForceignoreTransaction } from './application/forceignore-transaction.js';
import { getOrgInfo, getOrgStatus, listOrgs, renderOrgInfo, renderOrgSummary } from './application/org-inspection.js';
import { isOrgMutationConfirmed, mutationConfirmationToken } from './domain/org-policy.js';
import { configureProject, createOrg, deleteOrg, replaceOrg } from './application/org-workflow.js';
import { installPackages, planPackages, updatePackages } from './application/package-operations.js';
import { updateProjectPackageVersions } from './application/project-version-update.js';
import { runDependencyPreflight } from './application/dependency-preflight-workflow.js';
import { runPackageCoverageCheck } from './application/package-coverage.js';
import { translateLegacyScratchOrgArgs } from './application/legacy-command.js';
import { refreshDependencies, type CommandRunner } from './application/refresh-dependencies.js';
import { createWebServiceFacade } from './application/web-service-facade.js';
import {
    BUILTIN_POST_STEPS,
    DEFAULT_COMMAND_TIMEOUTS,
    loadProjectConfiguration as loadProjectConfigurationFromDisk,
    type PostStep,
    type ProjectConfiguration,
    type WorkflowStep
} from './domain/config.js';
import { EXIT_CODES, type ExitCode, type OperationEvent } from './domain/events.js';
import { runCommand, withDefaultTimeout } from './infrastructure/command-runner.js';
import { createEventWriter, formatHeading } from './infrastructure/output.js';
import { createMockCommandRunner, type MockScenario } from './infrastructure/mock-command-runner.js';
import { createRedactingEventSink, createRedactor } from './infrastructure/redactor.js';
import { resolvePackageInstallKey } from './infrastructure/package-install-key.js';
import { classifySalesforceFailure } from './infrastructure/salesforce-errors.js';
import { startWebServer, type StartWebServerOptions, type StartedWebServer } from './web/server.js';

const LEGACY_SCRATCH_ORG_HELP = `Usage: create-scratch-org [options]

Compatibility wrapper for the original scratch-org script. It accepts legacy options, not sf-project subcommands.
With no operation mode, it runs the configured scratch-setup workflow and may create a scratch org.
Show this help with --help, -h, -?, or help.

Operation modes:
  --self-check                          Run read-only project diagnostics
  --refresh-dependency-sources          Refresh local dependency sources from Salesforce; standalone
  --clear-dependency-sources-only       Clear local dependency source folders
  --delete-org-only --alias <name>      Delete the specified scratch org
  --package-plan                        Show the package installation plan
  --update-packages                     Install or update configured packages
  --check-versions                      Check package versions in the project manifest
  --apply-project-versions              Apply checked package versions to the manifest
  --check-dependencies                  Check package dependencies
  --apply-dependencies                  Check and apply safe dependency fixes
  --coverage-check                      Run the configured package coverage check
  --init-config                         Initialize sf-project.config.json
  --post-steps-only                     Configure an existing org without package setup
  --skip-org                            Skip org acquisition and run project configuration
  --skip-packages                       Skip package installation during setup

Value options:
  -a, --alias, --org-alias, --target-org <name>
  --project-dir <path>                  Salesforce project directory
  -p, --project-file <path>              sfdx-project.json path
  --config <path>                        sf-project.config.json path
  --keychain-service <service>           Opt in to macOS Keychain package-key lookup
  --keychain-account <account>           Select the account for the configured Keychain service
  -d, --duration-days <1-30>             Scratch-org lifetime
  -f, --definition-file <path>           Scratch-org definition file
  -c, --community-name <name>            Experience Cloud community name
  --dummy-data-plan <path>               Dummy-data plan
  --permission-sets <names>              Permission set names (comma-separated)
  -s, --post-steps <steps>               Post-steps (comma-separated)
  --pool-tag <tag>                       Scratch-org pool tag
  --pool-devhub <alias>                  Scratch-org pool Dev Hub
  --dev-hub <alias>                      Dev Hub for dependency checks
  --plan-file <path>                     Dependency plan output/input
  --report, --dependency-report <path>   Dependency report output path
  --coverage-package-id <id>              Package to check for coverage
  --coverage-minimum, --minimum-coverage <percent>
  --coverage-test-class <name>
  --coverage-class-pattern, --coverage-class-name-pattern <pattern>

Modifiers:
  --dry-run                              Preview without applying mutations
  --install-latest                       Select latest released package versions where supported
  --use-pool, --no-use-pool              Enable or disable scratch-org pool use
  --fallback-to-create, --no-fallback-to-create
                                         Enable or disable pool fallback to org creation
  --include-unreleased, --latest         Dependency-check selection options
  --coverage-run-all                      Run all coverage tests
  --coverage-skip-install                 Skip package installation in coverage check
  --coverage-skip-deploy                  Skip deployment in coverage check
  --full-deploy, --redeploy               Deploy all source, not only tracked changes
  --force                                Allow replacing existing config during --init-config
  --no-config                            Ignore sf-project.config.json
  --verbose                              Include sanitized diagnostics
  --color, --no-color                    Force or disable terminal styling

Special cases:
  --refresh-dependency-sources must be used alone; it does not create/delete orgs or install packages.
  --report is only valid with --check-dependencies or --apply-dependencies.
  A non-empty configured package-key environment variable takes precedence over Keychain.
  --skip-version-check is not supported.

Use the sf-project executable for the current command interface:
  sf-project --help
  sf-project help <command>
  sf-project dependencies refresh

When using npm, separate script arguments with --:
  npm run scratch-org -- --refresh-dependency-sources`;

function describeWorkflowStep(step: WorkflowStep, configuration: ProjectConfiguration): string[] {
    switch (step.type) {
        case 'org.create':
            return ['Creates or acquires a scratch org; does not replace an existing org.'];
        case 'org.replace':
            return ['Deletes and recreates the target scratch org; requires an explicit target and --yes.'];
        case 'packages.install':
        case 'packages.update':
            return [
                'Installs missing packages and updates older packages; does not downgrade.',
                `Version selection: ${step.installLatest ? 'latest releases' : 'configured versions'}.`
            ];
        case 'dependencies.refresh':
            return [
                'Clears and retrieves local dependency sources; does not create or delete an org.',
                'It does not install packages or deploy project source.'
            ];
        case 'project.configure': {
            const postSteps = step.postSteps ?? configuration.postSteps;
            const postStepSource =
                step.postSteps === undefined ? 'project default; can be overridden' : 'set by workflow';
            const packages = step.skipPackages ? 'skipped' : 'installed or updated';
            const packagesSource = step.skipPackages === undefined ? 'default; can be overridden' : 'set by workflow';
            const fullDeploySource = step.fullDeploy === undefined ? 'default; can be overridden' : 'set by workflow';
            const details = [
                'Configures an existing scratch org; does not create or delete it.',
                `Post-steps: ${postSteps.length ? postSteps.join(', ') : 'none'} (${postStepSource})`,
                `Packages: ${packages} (${packagesSource})`,
                `Full deploy: ${step.fullDeploy ? 'enabled' : 'disabled'} (${fullDeploySource})`
            ];
            if (postSteps.includes('deploy')) {
                details.push('Deploy uses --ignore-conflicts and resets source tracking afterward.');
                if (step.fullDeploy) details.push('Full deploy deletes local source tracking before deploying.');
            }
            if (step.installLatest !== undefined) {
                details.push(
                    `Latest package versions: ${step.installLatest ? 'enabled' : 'disabled'} (set by workflow)`
                );
            }
            return details;
        }
    }
}

function renderWorkflowList(
    workflows: Array<{ name: string; steps: WorkflowStep[] }>,
    configuration: ProjectConfiguration,
    color: boolean
): string {
    const lines = workflows.length
        ? [formatHeading('Configured workflows:', color)]
        : ['No configured workflows in sf-project.config.json.'];
    for (const workflow of workflows) {
        lines.push('', '----------------------------------------', `  ${JSON.stringify(workflow.name)}`);
        workflow.steps.forEach((step, index) => {
            lines.push('', `    ${index + 1}. ${step.type}`);
            describeWorkflowStep(step, configuration).forEach((detail) => lines.push(`       - ${detail}`));
        });
    }
    lines.push(
        '',
        '----------------------------------------',
        '',
        formatHeading('Create a workflow', color),
        '',
        '  Add an entry inside "workflows" in sf-project.config.json:',
        '  "my-workflow": [',
        '    { "type": "project.configure", "postSteps": ["deploy"], "skipPackages": true }',
        '  ]',
        '  This example configures an existing org and deploys source;',
        '  skipPackages: true skips package installation.',
        '',
        '----------------------------------------',
        '',
        formatHeading('Supported steps:', color),
        '',
        '  org.create           Create or acquire a scratch org',
        '  org.replace          Replace a scratch org (deletes the existing org)',
        '  packages.install     Install packages',
        '  packages.update      Update packages',
        '  project.configure    Configure an existing org',
        '  dependencies.refresh Refresh local dependency sources',
        '',
        formatHeading('Preview before running:', color),
        '',
        '  sf-project workflow run my-workflow --dry-run',
        '  Add --target-org <alias> to select a target.'
    );
    return lines.join('\n');
}

function renderOrgDetails(heading: string, entries: string[], color: boolean): string {
    return [
        formatHeading(heading, color),
        '',
        entries.length === 0
            ? '  - No organizations found.'
            : entries
                  .map((entry) =>
                      entry
                          .split('\n')
                          .map((line) => `  - ${line}`)
                          .join('\n')
                  )
                  .join('\n\n')
    ].join('\n');
}

/** Output channels used by the CLI instead of writing to process streams directly. */
export interface CliOutput {
    /** Receives normal command output, including human-readable text and JSON event lines. */
    stdout: (line: string) => void;
    /** Receives validation, prerequisite, and operation error messages. */
    stderr: (line: string) => void;
    /** Enables terminal styling when `true`; omitted or `false` produces unstyled output. */
    isTTY?: boolean;
}

interface ClearOptions {
    projectDir: string;
    dryRun: boolean;
    json: boolean;
}

interface DependencyCheckOptions {
    projectDir: string;
    projectFile?: string;
    devHub?: string;
    includeUnreleased: boolean;
    latest: boolean;
    apply: boolean;
    dryRun: boolean;
    planFile?: string;
    report?: string;
    json: boolean;
}

interface RefreshOptions extends ClearOptions {
    targetOrg?: string;
}

interface PackageOptions extends RefreshOptions {
    installLatest: boolean;
    confirmMutation?: string;
    mock: boolean;
    mockScenario: MockScenario;
}

interface OrgCreateOptions extends ClearOptions {
    alias?: string;
    targetOrg?: string;
    durationDays?: string;
    scratchDefinition?: string;
    usePool?: boolean;
    poolTag?: string;
    poolDevhub?: string;
    fallbackToCreate?: boolean;
}

interface OrgDeleteOptions extends ClearOptions {
    alias?: string;
    targetOrg?: string;
    yes?: boolean;
    confirmMutation?: string;
}

interface OrgReplaceOptions extends ClearOptions {
    alias?: string;
    targetOrg?: string;
    durationDays?: string;
    scratchDefinition?: string;
    yes?: boolean;
}

interface WorkflowRunOptions extends ClearOptions {
    alias?: string;
    targetOrg?: string;
    durationDays?: string;
    scratchDefinition?: string;
    usePool?: boolean;
    poolTag?: string;
    poolDevhub?: string;
    fallbackToCreate?: boolean;
    postSteps?: string;
    skipPackages?: boolean;
    fullDeploy?: boolean;
    installLatest?: boolean;
    communityName?: string;
    dummyDataPlan?: string;
    permissionSets?: string;
    yes?: boolean;
}

interface OrgReadOptions {
    projectDir: string;
    json: boolean;
    refresh?: boolean;
    mock: boolean;
}

interface OrgInfoOptions extends OrgReadOptions {
    alias: string;
}

interface ProjectConfigureOptions extends ClearOptions {
    alias?: string;
    targetOrg?: string;
    postSteps?: string;
    skipPackages?: boolean;
    fullDeploy?: boolean;
    refreshDependencySources?: boolean;
    installLatest?: boolean;
    communityName?: string;
    dummyDataPlan?: string;
    permissionSets?: string;
    scratchDefinition?: string;
    confirmMutation?: string;
}

interface DoctorCliOptions {
    projectDir: string;
    json: boolean;
}

interface ConfigInitOptions extends ClearOptions {
    alias?: string;
    durationDays?: string;
    scratchDefinition?: string;
    postSteps?: string;
    skipPackages?: boolean;
    installLatest?: boolean;
    communityName?: string;
    dummyDataPlan?: string;
    permissionSets?: string;
    usePool?: boolean;
    poolTag?: string;
    poolDevhub?: string;
    fallbackToCreate?: boolean;
    force?: boolean;
}

/** Replaceable runtime dependencies for embedding or testing the CLI without process-global side effects. */
export interface CliDependencies {
    /** Executes external commands; defaults to the production command runner and may spawn child processes. */
    runCommand?: CommandRunner;
    /** Supplies environment values, including package installation secrets; defaults to `process.env`. */
    environment?: Readonly<Record<string, string | undefined>>;
    /** Overrides the Node.js version inspected by `doctor`; defaults to the active runtime version. */
    nodeVersion?: string;
    /** Starts the loopback web server; injected implementations must honor the returned handle's lifecycle contract. */
    startWebServer?: (options: StartWebServerOptions) => Promise<StartedWebServer>;
}

const SENSITIVE_ARGUMENTS = new Set(['--alias', '--installation-key', '--target-org', '--targetdevhubusername']);

function renderSafeCommand(executable: string, commandArguments: readonly string[]): string {
    const safeArguments = commandArguments.map((argument, index) =>
        index > 0 && SENSITIVE_ARGUMENTS.has(commandArguments[index - 1] ?? '') ? '[REDACTED]' : argument
    );
    return [executable, ...safeArguments].join(' ');
}

function createEventCommandRunner(
    runner: CommandRunner,
    operationId: string,
    emit: (event: OperationEvent) => void,
    verbose: boolean
): CommandRunner {
    return async (request) => {
        if (verbose) {
            emit({
                kind: 'progress',
                operationId,
                timestamp: new Date().toISOString(),
                stepId: `command:${request.executable}`,
                step: 'Run command',
                message: renderSafeCommand(request.executable, request.arguments ?? []),
                diagnostic: true
            });
        }
        return runner(request);
    };
}

function requireAlias(options: { alias?: string; targetOrg?: string }, configuration: ProjectConfiguration): string {
    const alias = options.alias ?? options.targetOrg ?? configuration.defaultOrgAlias;
    if (alias === undefined) {
        throw new CommanderError(
            EXIT_CODES.INVALID_INPUT_OR_CONFIG,
            'sf-project.missingAlias',
            'An org alias is required through --alias, --target-org, or defaultOrgAlias'
        );
    }
    return alias;
}

async function assertMutationTarget(
    projectDirectory: string,
    alias: string | undefined,
    operation: string,
    confirmation: string | undefined,
    runCommand: CommandRunner
): Promise<void> {
    const inspected =
        alias === undefined
            ? await getOrgStatus({ projectDirectory, runCommand })
            : await getOrgInfo({ projectDirectory, alias, runCommand });
    const target = inspected.org.alias ?? inspected.org.username ?? alias;
    if (target === null || target === undefined) {
        throw new CommanderError(
            EXIT_CODES.INVALID_INPUT_OR_CONFIG,
            'sf-project.missingMutationTarget',
            'A resolvable target org is required for mutation'
        );
    }
    if (!isOrgMutationConfirmed(inspected.org.orgType, operation, target, confirmation)) {
        throw new CommanderError(
            EXIT_CODES.INVALID_INPUT_OR_CONFIG,
            'sf-project.mutationNotAllowed',
            `Mutation is restricted to scratch orgs. Override requires: ${mutationConfirmationToken(operation, target)}`
        );
    }
}

function parseDurationDays(value: string | undefined, configuration: ProjectConfiguration): number {
    const durationDays = value === undefined ? configuration.scratchDurationDays : Number(value);
    if (!Number.isInteger(durationDays) || durationDays < 1 || durationDays > 30) {
        throw new CommanderError(
            EXIT_CODES.INVALID_INPUT_OR_CONFIG,
            'sf-project.invalidDuration',
            '--duration-days must be an integer from 1 to 30'
        );
    }
    return durationDays;
}

/**
 * Parses the global `--timeout` flag into milliseconds.
 *
 * @param value - Raw `--timeout` flag value, or `undefined` when not supplied.
 * @returns The timeout in milliseconds, or `undefined` when no override was supplied.
 * @throws `CommanderError` When the value is not a positive number.
 */
function parseTimeoutSeconds(value: string | undefined): number | undefined {
    if (value === undefined) return undefined;
    const seconds = Number(value);
    if (!Number.isFinite(seconds) || seconds <= 0) {
        throw new CommanderError(
            EXIT_CODES.INVALID_INPUT_OR_CONFIG,
            'sf-project.invalidTimeout',
            '--timeout must be a positive number of seconds'
        );
    }
    return Math.round(seconds * 1000);
}

/** Resolves the effective timeout in milliseconds: the `--timeout` override, or the given default. */
function resolveTimeoutMs(defaultMs: number, globalOptions: { timeout?: string }): number {
    return parseTimeoutSeconds(globalOptions.timeout) ?? defaultMs;
}

function parsePort(value: string): number {
    const port = Number(value);
    if (!Number.isInteger(port) || port < 0 || port > 65_535) {
        throw new CommanderError(
            EXIT_CODES.INVALID_INPUT_OR_CONFIG,
            'sf-project.invalidPort',
            '--port must be an integer from 0 to 65535'
        );
    }
    return port;
}

function parsePostSteps(value: string | undefined, configuration: ProjectConfiguration): PostStep[] {
    const customStepNames = configuration.customPostSteps.map((step) => step.name);
    if (value === undefined) {
        return configuration.postSteps;
    }
    if (value === 'all') {
        return [...BUILTIN_POST_STEPS, ...customStepNames];
    }
    if (value === 'none') {
        return [];
    }
    const postSteps = value.split(',').filter(Boolean);
    const validPostSteps: readonly string[] = [...BUILTIN_POST_STEPS, ...customStepNames];
    if (postSteps.some((postStep) => !validPostSteps.includes(postStep))) {
        throw new CommanderError(
            EXIT_CODES.INVALID_INPUT_OR_CONFIG,
            'sf-project.invalidPostSteps',
            `--post-steps accepts all, none, or a comma-separated list of: ${validPostSteps.join(', ')}`
        );
    }
    return postSteps as PostStep[];
}

interface ProjectConfigurationOverrides {
    communityName?: string;
    dummyDataPlan?: string;
    permissionSets?: string;
    scratchDefinition?: string;
}

function withConfigurationOverrides(
    configuration: ProjectConfiguration,
    projectDirectory: string,
    overrides: ProjectConfigurationOverrides
): ProjectConfiguration {
    return {
        ...configuration,
        ...(overrides.communityName === undefined ? {} : { communityName: overrides.communityName }),
        ...(overrides.dummyDataPlan === undefined
            ? {}
            : { dummyDataPlan: path.resolve(projectDirectory, overrides.dummyDataPlan) }),
        ...(overrides.permissionSets === undefined
            ? {}
            : {
                  permissionSets: overrides.permissionSets
                      .split(/[,\s]+/)
                      .map((permissionSet) => permissionSet.trim())
                      .filter(Boolean)
              }),
        ...(overrides.scratchDefinition === undefined
            ? {}
            : { scratchDefinition: path.resolve(projectDirectory, overrides.scratchDefinition) })
    };
}

function emitPackageFailure(
    emit: (event: OperationEvent) => void,
    operationId: string,
    stepId: string,
    error: string,
    total: number,
    outcomes: { installed: number; updated: number; skipped: number; higher: number; missing: number } = {
        installed: 0,
        updated: 0,
        skipped: 0,
        higher: 0,
        missing: 0
    }
): void {
    const timestamp = new Date().toISOString();
    emit({
        kind: 'step-failed',
        operationId,
        timestamp,
        stepId,
        step: 'Resolve packages',
        exitCode: null,
        durationMs: 0,
        error
    });
    emit({
        kind: 'package-summary',
        operationId,
        timestamp,
        total,
        ...outcomes,
        failed: 1
    });
}

/**
 * Parses and executes one CLI invocation using caller-owned output channels and optional runtime dependencies.
 *
 * Command handlers may inspect or mutate the project, invoke external tools, or start a web server according to
 * the selected command. Expected user, configuration, prerequisite, and operation failures are converted to stable
 * numeric exit codes instead of being rethrown.
 *
 * @param argv - Command arguments without the Node.js executable or script path.
 * @param output - Destination channels for all user-visible output.
 * @param cliDependencies - Optional injected environment and side-effecting services.
 * @returns The process exit code for the completed invocation.
 */
export async function runCli(
    argv: string[],
    output: CliOutput,
    cliDependencies: CliDependencies = {}
): Promise<number> {
    if (argv[0] === 'compat' && argv[1] === 'scratch-org') {
        try {
            const translated = translateLegacyScratchOrgArgs(argv.slice(2), {
                projectDirectory: process.cwd(),
                environment: cliDependencies.environment ?? process.env
            });
            if (translated.length === 1 && translated[0] === '--help') {
                output.stdout(LEGACY_SCRATCH_ORG_HELP);
                return EXIT_CODES.SUCCESS;
            }
            return runCli(translated, output, cliDependencies);
        } catch (error) {
            output.stderr(error instanceof Error ? error.message : String(error));
            return EXIT_CODES.INVALID_INPUT_OR_CONFIG;
        }
    }

    const projectDirectoryIndex = argv.indexOf('--project-dir');
    const normalizedArgv =
        projectDirectoryIndex === 0 && argv[1] !== undefined ? [...argv.slice(2), '--project-dir', argv[1]] : argv;
    const program = new Command();
    let exitCode: ExitCode = EXIT_CODES.SUCCESS;
    program.exitOverride();
    program.configureOutput({
        writeOut: (value) => output.stdout(value.trimEnd()),
        writeErr: (value) => output.stderr(value.trimEnd())
    });
    program.name('sf-project');
    program
        .option('--color', 'Force terminal styling')
        .option('--no-color', 'Disable terminal styling')
        .option('--verbose', 'Include sanitized diagnostic details', false)
        .option('--timeout <seconds>', 'Override the default per-command timeout, in seconds')
        .option('--config-file <path>', 'Use a specific sf-project configuration file')
        .option('--project-file <path>', 'Use a specific sfdx project file')
        .option('--keychain-service <service>', 'Use a macOS Keychain service for package keys')
        .option('--keychain-account <account>', 'Use a specific macOS Keychain account for package keys')
        .option('--no-config', 'Ignore sf-project.config.json');
    const loadProjectConfiguration = async (projectDirectory: string): Promise<ProjectConfiguration> => {
        const environment = cliDependencies.environment ?? process.env;
        const globalOptions = program.opts<{
            configFile?: string;
            projectFile?: string;
            config?: boolean;
            keychainService?: string;
            keychainAccount?: string;
        }>();
        const configuration = await loadProjectConfigurationFromDisk(
            projectDirectory,
            globalOptions.config === false ? null : (globalOptions.configFile ?? environment.SF_PROJECT_CONFIG),
            globalOptions.projectFile ?? environment.PROJECT_FILE
        );
        const service = globalOptions.keychainService ?? configuration.packageInstallKeychain?.service;
        const account = globalOptions.keychainAccount ?? configuration.packageInstallKeychain?.account;
        if (account !== undefined && service === undefined) {
            throw new Error('--keychain-account requires --keychain-service or a configured Keychain service.');
        }
        return service === undefined
            ? configuration
            : {
                  ...configuration,
                  packageInstallKeychain: { service, ...(account === undefined ? {} : { account }) }
              };
    };
    const eventWriters = new Map<boolean, ReturnType<typeof createEventWriter>>();
    const useColor = (): boolean => {
        const color = program.opts<{ color?: boolean }>().color;
        return color === true || (output.isTTY === true && color !== false);
    };
    const writeEvent = (event: OperationEvent, json: boolean): void => {
        const globalOptions = program.opts<{ color: boolean; verbose: boolean; timeout?: string }>();
        let writer = eventWriters.get(json);
        if (writer === undefined) {
            writer = createEventWriter({
                color: useColor(),
                verbose: globalOptions.verbose,
                json,
                output
            });
            eventWriters.set(json, writer);
        }
        writer(event);
    };

    program
        .command('doctor')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--json', 'Emit newline-delimited JSON events', false)
        .action(async (options: DoctorCliOptions) => {
            const operationId = randomUUID();
            const operation = 'doctor';
            const startedAt = Date.now();
            const redactor = createRedactor();
            const emit = createRedactingEventSink(redactor, (event) => writeEvent(event, options.json));
            const globalOptions = program.opts<{ verbose: boolean; timeout?: string }>();
            const verbose = globalOptions.verbose;

            emit({
                kind: 'operation-started',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                dryRun: false
            });
            const doctorExitCode = await runDoctor({
                projectDirectory: options.projectDir,
                nodeVersion: cliDependencies.nodeVersion ?? process.versions.node,
                operationId,
                emit,
                runCommand: withDefaultTimeout(
                    cliDependencies.runCommand ?? runCommand,
                    resolveTimeoutMs(DEFAULT_COMMAND_TIMEOUTS.readMs, globalOptions)
                ),
                verbose
            });
            exitCode = doctorExitCode;
            emit({
                kind: 'operation-completed',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                exitCode: doctorExitCode,
                durationMs: Date.now() - startedAt,
                dryRun: false
            });
        });

    const web = program.command('web');
    web.command('start')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--port <port>', 'Local HTTP port', '1717')
        .option('--json', 'Emit newline-delimited JSON events for served operations', false)
        .action(async (options: { projectDir: string; port: string; json: boolean }) => {
            const port = parsePort(options.port);
            const environment = cliDependencies.environment ?? process.env;
            const configuration = await loadProjectConfiguration(options.projectDir);
            const installationKey = environment[configuration.packageInstallKeyEnvironmentVariable];
            const started = await (cliDependencies.startWebServer ?? startWebServer)({
                facade: createWebServiceFacade({
                    projectDirectory: options.projectDir,
                    environment,
                    runCommand: cliDependencies.runCommand ?? runCommand,
                    services: { loadProjectConfiguration }
                }),
                host: '127.0.0.1',
                port,
                onEvent: (event) => writeEvent(event, options.json),
                ...(installationKey === undefined ? {} : { redactionSecrets: [installationKey] })
            });
            output.stdout(`Web server listening at ${started.url}`);
        });

    const org = program.command('org');
    org.command('list')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--refresh', 'Refresh org details before displaying them', false)
        .option('--mock', 'Use deterministic local fixtures instead of Salesforce commands', false)
        .option('--json', 'Emit normalized JSON output', false)
        .action(async (options: OrgReadOptions) => {
            const globalOptions = program.opts<{ timeout?: string }>();
            const commandRunner = options.mock
                ? createMockCommandRunner(await loadProjectConfiguration(options.projectDir))
                : (cliDependencies.runCommand ?? runCommand);
            const result = await listOrgs({
                projectDirectory: options.projectDir,
                runCommand: withDefaultTimeout(
                    commandRunner,
                    resolveTimeoutMs(DEFAULT_COMMAND_TIMEOUTS.readMs, globalOptions)
                ),
                refresh: options.refresh ?? false
            });
            output.stdout(
                options.json
                    ? JSON.stringify(result)
                    : renderOrgDetails('Organizations', result.orgs.map(renderOrgSummary), useColor())
            );
        });

    org.command('status')
        .argument('[alias]', 'Org alias or username')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--refresh', 'Refresh org details before displaying them', false)
        .option('--mock', 'Use deterministic local fixtures instead of Salesforce commands', false)
        .option('--json', 'Emit normalized JSON output', false)
        .action(async (alias: string | undefined, options: OrgReadOptions) => {
            const globalOptions = program.opts<{ timeout?: string }>();
            const commandRunner = options.mock
                ? createMockCommandRunner(await loadProjectConfiguration(options.projectDir))
                : (cliDependencies.runCommand ?? runCommand);
            const result = await getOrgStatus({
                projectDirectory: options.projectDir,
                ...(alias === undefined ? {} : { alias }),
                refresh: options.refresh ?? false,
                runCommand: withDefaultTimeout(
                    commandRunner,
                    resolveTimeoutMs(DEFAULT_COMMAND_TIMEOUTS.readMs, globalOptions)
                )
            });
            output.stdout(
                options.json
                    ? JSON.stringify(result)
                    : renderOrgDetails('Organization status', [renderOrgSummary(result.org)], useColor())
            );
        });

    org.command('info')
        .argument('<alias>', 'Org alias or username')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--mock', 'Use deterministic local fixtures instead of Salesforce commands', false)
        .option('--json', 'Emit normalized JSON output', false)
        .action(async (alias: string, options: OrgInfoOptions) => {
            const globalOptions = program.opts<{ timeout?: string }>();
            const commandRunner = options.mock
                ? createMockCommandRunner(await loadProjectConfiguration(options.projectDir))
                : (cliDependencies.runCommand ?? runCommand);
            const result = await getOrgInfo({
                projectDirectory: options.projectDir,
                alias,
                runCommand: withDefaultTimeout(
                    commandRunner,
                    resolveTimeoutMs(DEFAULT_COMMAND_TIMEOUTS.readMs, globalOptions)
                )
            });
            output.stdout(
                options.json
                    ? JSON.stringify(result)
                    : renderOrgDetails('Organization details', [renderOrgInfo(result.org)], useColor())
            );
        });

    org.command('create')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--alias <alias>', 'Scratch org alias')
        .option('--target-org <alias>', 'Scratch org alias')
        .option('--duration-days <days>', 'Scratch org duration in days')
        .option('--scratch-definition <path>', 'Scratch org definition file')
        .option('--use-pool', 'Fetch a scratch org from an sfp pool')
        .option('--no-use-pool', 'Do not fetch a scratch org from a pool')
        .option('--pool-tag <tag>', 'sfp pool tag')
        .option('--pool-devhub <alias>', 'Dev Hub alias for sfp pool commands')
        .option('--fallback-to-create', 'Create a scratch org when the pool is empty')
        .option('--no-fallback-to-create', 'Fail when the pool is empty')
        .option('--dry-run', 'Plan without mutating an org', false)
        .option('--json', 'Emit newline-delimited JSON events', false)
        .action(async (options: OrgCreateOptions) => {
            const operationId = randomUUID();
            const operation = 'org.create';
            const startedAt = Date.now();
            const loadedConfiguration = await loadProjectConfiguration(options.projectDir);
            const configuration = withConfigurationOverrides(loadedConfiguration, options.projectDir, options);
            const alias = requireAlias(options, configuration);
            const durationDays = parseDurationDays(options.durationDays, configuration);
            const emit = createRedactingEventSink(createRedactor(), (event) => writeEvent(event, options.json));
            emit({
                kind: 'operation-started',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                dryRun: options.dryRun
            });
            const orgExitCode = await createOrg({
                configuration,
                alias,
                durationDays,
                usePool: options.usePool ?? configuration.pool.use,
                poolTag: options.poolTag ?? configuration.pool.tag,
                ...((options.poolDevhub ?? configuration.pool.devHub) === undefined
                    ? {}
                    : { poolDevHub: options.poolDevhub ?? configuration.pool.devHub }),
                fallbackToCreate: options.fallbackToCreate ?? configuration.pool.fallbackToCreate,
                dryRun: options.dryRun,
                operationId,
                emit,
                runCommand: createEventCommandRunner(
                    withDefaultTimeout(
                        cliDependencies.runCommand ?? runCommand,
                        resolveTimeoutMs(configuration.commandTimeouts.mutationMs, program.opts<{ timeout?: string }>())
                    ),
                    operationId,
                    emit,
                    program.opts<{ verbose: boolean }>().verbose
                )
            });
            exitCode = orgExitCode;
            emit({
                kind: 'operation-completed',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                exitCode: orgExitCode,
                durationMs: Date.now() - startedAt,
                dryRun: options.dryRun
            });
        });

    org.command('replace')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--alias <alias>', 'Scratch org alias')
        .option('--target-org <alias>', 'Scratch org alias')
        .option('--duration-days <days>', 'Scratch org duration in days')
        .option('--scratch-definition <path>', 'Scratch org definition file')
        .option('--dry-run', 'Plan without deleting or creating an org', false)
        .option('--json', 'Emit newline-delimited JSON events', false)
        .option('--yes', 'Confirm deleting and recreating the exact target scratch org', false)
        .action(async (options: OrgReplaceOptions) => {
            const operationId = randomUUID();
            const operation = 'org.replace';
            const startedAt = Date.now();
            const loadedConfiguration = await loadProjectConfiguration(options.projectDir);
            const configuration = withConfigurationOverrides(loadedConfiguration, options.projectDir, options);
            const alias = options.alias ?? options.targetOrg;
            if (alias === undefined) {
                throw new CommanderError(
                    EXIT_CODES.INVALID_INPUT_OR_CONFIG,
                    'sf-project.replaceRequiresExplicitTarget',
                    'org replace requires --alias or --target-org to identify the exact scratch org'
                );
            }
            const durationDays = parseDurationDays(options.durationDays, configuration);
            const emit = createRedactingEventSink(createRedactor(), (event) => writeEvent(event, options.json));
            emit({
                kind: 'operation-started',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                dryRun: options.dryRun
            });
            const eventCommandRunner = createEventCommandRunner(
                withDefaultTimeout(
                    cliDependencies.runCommand ?? runCommand,
                    resolveTimeoutMs(configuration.commandTimeouts.mutationMs, program.opts<{ timeout?: string }>())
                ),
                operationId,
                emit,
                program.opts<{ verbose: boolean }>().verbose
            );
            let replaceExitCode: ExitCode;
            if (!options.yes && !options.dryRun) {
                output.stderr(`Replacing scratch org ${alias} requires --yes; no org was changed.`);
                replaceExitCode = EXIT_CODES.INVALID_INPUT_OR_CONFIG;
            } else if (options.dryRun) {
                replaceExitCode = await replaceOrg({
                    configuration,
                    alias,
                    durationDays,
                    usePool: false,
                    poolTag: configuration.pool.tag,
                    fallbackToCreate: true,
                    classification: 'scratch',
                    confirmed: options.yes ?? false,
                    dryRun: true,
                    operationId,
                    emit,
                    runCommand: eventCommandRunner
                });
            } else {
                const inspected = await getOrgInfo({
                    projectDirectory: options.projectDir,
                    alias,
                    runCommand: eventCommandRunner
                });
                if (inspected.org.authStatus !== 'authenticated') {
                    replaceExitCode = EXIT_CODES.AUTH_OR_AUTHORIZATION_FAILURE;
                    output.stderr(`Cannot verify scratch org ${alias}; no org was changed.`);
                } else if (inspected.org.orgType !== 'scratch') {
                    replaceExitCode = EXIT_CODES.INVALID_INPUT_OR_CONFIG;
                    output.stderr(`org replace is restricted to verified scratch orgs; ${alias} was not changed.`);
                } else {
                    replaceExitCode = await replaceOrg({
                        configuration,
                        alias,
                        durationDays,
                        usePool: false,
                        poolTag: configuration.pool.tag,
                        fallbackToCreate: true,
                        classification: inspected.org.orgType,
                        confirmed: true,
                        dryRun: false,
                        operationId,
                        emit,
                        runCommand: eventCommandRunner
                    });
                }
            }
            exitCode = replaceExitCode;
            emit({
                kind: 'operation-completed',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                exitCode: replaceExitCode,
                durationMs: Date.now() - startedAt,
                dryRun: options.dryRun
            });
        });

    org.command('delete')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--alias <alias>', 'Scratch org alias')
        .option('--target-org <alias>', 'Scratch org alias')
        .option('--dry-run', 'Plan without deleting an org', false)
        .option('--json', 'Emit newline-delimited JSON events', false)
        .option('--yes', 'Confirm scratch org deletion', false)
        .option('--confirm-mutation <text>', 'Override scratch-only policy with exact command and org text')
        .action(async (options: OrgDeleteOptions) => {
            const operationId = randomUUID();
            const operation = 'org.delete';
            const startedAt = Date.now();
            const configuration = await loadProjectConfiguration(options.projectDir);
            const alias = requireAlias(options, configuration);
            const emit = createRedactingEventSink(createRedactor(), (event) => writeEvent(event, options.json));
            emit({
                kind: 'operation-started',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                dryRun: options.dryRun
            });
            const eventCommandRunner = createEventCommandRunner(
                withDefaultTimeout(
                    cliDependencies.runCommand ?? runCommand,
                    resolveTimeoutMs(configuration.commandTimeouts.mutationMs, program.opts<{ timeout?: string }>())
                ),
                operationId,
                emit,
                program.opts<{ verbose: boolean }>().verbose
            );
            let deleteExitCode: ExitCode;
            if (options.dryRun) {
                deleteExitCode = await deleteOrg({
                    configuration,
                    alias,
                    classification: 'scratch',
                    confirmed: options.yes ?? false,
                    dryRun: true,
                    operationId,
                    emit,
                    runCommand: eventCommandRunner
                });
            } else {
                const inspected = await getOrgInfo({
                    projectDirectory: options.projectDir,
                    alias,
                    runCommand: eventCommandRunner
                });
                if (
                    inspected.org.authStatus === 'unauthenticated' ||
                    inspected.org.authStatus === 'expired' ||
                    inspected.org.authStatus === 'inaccessible'
                ) {
                    output.stderr(`Cannot verify org ${alias}; no org was changed.`);
                    deleteExitCode = EXIT_CODES.AUTH_OR_AUTHORIZATION_FAILURE;
                } else {
                    deleteExitCode = await deleteOrg({
                        configuration,
                        alias,
                        classification: inspected.org.orgType,
                        confirmed: options.yes ?? false,
                        ...(options.confirmMutation === undefined ? {} : { confirmation: options.confirmMutation }),
                        dryRun: false,
                        operationId,
                        emit,
                        runCommand: eventCommandRunner
                    });
                }
            }
            exitCode = deleteExitCode;
            emit({
                kind: 'operation-completed',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                exitCode: deleteExitCode,
                durationMs: Date.now() - startedAt,
                dryRun: options.dryRun
            });
        });

    const workflowCommand = program
        .command('workflow')
        .description('List or run workflows from sf-project.config.json');
    workflowCommand
        .command('list')
        .description('List configured workflows and show how to define more')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--json', 'Emit configured workflows as one JSON document', false)
        .action(async (options: { projectDir: string; json: boolean }) => {
            const configuration = await loadProjectConfiguration(options.projectDir);
            const workflows = Object.entries(configuration.workflows).map(([name, steps]) => ({ name, steps }));
            output.stdout(
                options.json ? JSON.stringify({ workflows }) : renderWorkflowList(workflows, configuration, useColor())
            );
        });

    workflowCommand
        .command('run <name>')
        .description('Run a named workflow; use --dry-run to preview')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--alias <alias>', 'Target org alias')
        .option('--target-org <alias>', 'Target org alias')
        .option('--duration-days <days>', 'Scratch org duration in days')
        .option('--scratch-definition <path>', 'Scratch org definition file')
        .option('--use-pool', 'Fetch a scratch org from an sfp pool')
        .option('--no-use-pool', 'Do not fetch a scratch org from a pool')
        .option('--pool-tag <tag>', 'sfp pool tag')
        .option('--pool-devhub <alias>', 'Dev Hub alias for sfp pool commands')
        .option('--fallback-to-create', 'Create a scratch org when the pool is empty')
        .option('--no-fallback-to-create', 'Fail when the pool is empty')
        .option('--post-steps <steps>', 'Comma-separated post steps')
        .option('--skip-packages', 'Skip package resolution and installation')
        .option('--full-deploy', 'Deploy all local source')
        .option('--install-latest', 'Select latest released package versions')
        .option('--community-name <name>', 'Override the configured community name')
        .option('--dummy-data-plan <path>', 'Override the configured data plan')
        .option('--permission-sets <names>', 'Comma-separated permission sets')
        .option('--dry-run', 'Show workflow steps without mutating orgs or files', false)
        .option('--json', 'Emit newline-delimited JSON events', false)
        .option('--yes', 'Confirm destructive steps against the exact target', false)
        .action(async (name: string, options: WorkflowRunOptions) => {
            const operationId = randomUUID();
            const operation = 'workflow.run';
            const startedAt = Date.now();
            const loadedConfiguration = await loadProjectConfiguration(options.projectDir);
            const configuration = withConfigurationOverrides(loadedConfiguration, options.projectDir, options);
            const workflowSteps = configuration.workflows[name];
            if (
                workflowSteps?.some((step) => step.type === 'org.replace') &&
                options.alias === undefined &&
                options.targetOrg === undefined
            ) {
                throw new CommanderError(
                    EXIT_CODES.INVALID_INPUT_OR_CONFIG,
                    'sf-project.workflowReplaceRequiresExplicitTarget',
                    `Workflow ${name} contains org.replace; provide --alias or --target-org to identify the exact scratch org`
                );
            }
            const alias = requireAlias(options, configuration);
            const environment = cliDependencies.environment ?? process.env;
            const installationKey = environment[configuration.packageInstallKeyEnvironmentVariable];
            const emit = createRedactingEventSink(
                createRedactor(installationKey === undefined ? [] : [installationKey]),
                (event) => writeEvent(event, options.json)
            );
            emit({
                kind: 'operation-started',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                dryRun: options.dryRun
            });
            const workflowExitCode = await runConfiguredWorkflow({
                configuration,
                workflowName: name,
                alias,
                dryRun: options.dryRun,
                confirmed: options.yes ?? false,
                environment,
                ...(options.durationDays === undefined
                    ? {}
                    : { durationDays: parseDurationDays(options.durationDays, configuration) }),
                ...(options.usePool === undefined ? {} : { usePool: options.usePool }),
                ...(options.poolTag === undefined ? {} : { poolTag: options.poolTag }),
                ...(options.poolDevhub === undefined ? {} : { poolDevHub: options.poolDevhub }),
                ...(options.fallbackToCreate === undefined ? {} : { fallbackToCreate: options.fallbackToCreate }),
                ...(options.postSteps === undefined
                    ? {}
                    : { postSteps: parsePostSteps(options.postSteps, configuration) }),
                ...(options.skipPackages === undefined ? {} : { skipPackages: options.skipPackages }),
                ...(options.fullDeploy === undefined ? {} : { fullDeploy: options.fullDeploy }),
                ...(options.installLatest === undefined ? {} : { installLatest: options.installLatest }),
                operationId,
                emit,
                runCommand: createEventCommandRunner(
                    withDefaultTimeout(
                        cliDependencies.runCommand ?? runCommand,
                        resolveTimeoutMs(configuration.commandTimeouts.mutationMs, program.opts<{ timeout?: string }>())
                    ),
                    operationId,
                    emit,
                    program.opts<{ verbose: boolean }>().verbose
                )
            });
            exitCode = workflowExitCode;
            emit({
                kind: 'operation-completed',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                exitCode: workflowExitCode,
                durationMs: Date.now() - startedAt,
                dryRun: options.dryRun
            });
        });

    const project = program.command('project');
    const config = program.command('config');
    config
        .command('init')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--alias <alias>', 'Default scratch org alias')
        .option('--duration-days <days>', 'Scratch org duration in days')
        .option('--scratch-definition <path>', 'Scratch org definition file')
        .option('--post-steps <steps>', 'Comma-separated post steps')
        .option('--community-name <name>', 'Community name')
        .option('--dummy-data-plan <path>', 'Dummy data plan')
        .option('--permission-sets <names>', 'Comma-separated permission sets')
        .option('--use-pool', 'Enable scratch org pool use')
        .option('--no-use-pool', 'Disable scratch org pool use')
        .option('--pool-tag <tag>', 'Scratch org pool tag')
        .option('--pool-devhub <alias>', 'Dev Hub alias for pool commands')
        .option('--fallback-to-create', 'Create a scratch org when the pool is empty')
        .option('--no-fallback-to-create', 'Fail when the pool is empty')
        .option('--force', 'Update an existing config while preserving unmanaged keys', false)
        .option('--dry-run', 'Preview the generated configuration without writing it', false)
        .action(async (options: ConfigInitOptions) => {
            const loadedConfiguration = await loadProjectConfiguration(options.projectDir);
            const configuration = withConfigurationOverrides(loadedConfiguration, options.projectDir, options);
            const effectiveConfiguration: ProjectConfiguration = {
                ...configuration,
                ...(options.alias === undefined ? {} : { defaultOrgAlias: options.alias }),
                scratchDurationDays: parseDurationDays(options.durationDays, configuration),
                pool: {
                    ...configuration.pool,
                    ...(options.usePool ? { use: true } : {}),
                    ...(options.poolTag === undefined ? {} : { tag: options.poolTag }),
                    ...(options.poolDevhub === undefined ? {} : { devHub: options.poolDevhub }),
                    ...(options.fallbackToCreate === undefined ? {} : { fallbackToCreate: options.fallbackToCreate })
                }
            };
            const globalOptions = program.opts<{ configFile?: string }>();
            const result = await initializeProjectConfiguration({
                projectDirectory: options.projectDir,
                ...(globalOptions.configFile === undefined ? {} : { configurationFile: globalOptions.configFile }),
                configuration: effectiveConfiguration,
                force: options.force ?? false,
                dryRun: options.dryRun
            });
            output.stdout(
                options.dryRun
                    ? `Dry-run: would write ${result.filePath}:\n\n${result.contents.trimEnd()}`
                    : `Wrote ${result.filePath}`
            );
        });

    project
        .command('configure')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--alias <alias>', 'Target org alias')
        .option('--target-org <alias>', 'Target org alias')
        .option('--post-steps <steps>', 'Comma-separated post steps')
        .option('--skip-packages', 'Skip package resolution and installation; run only the selected post-steps', false)
        .option(
            '--full-deploy',
            'Delete local source tracking before the deploy step so all local source is deployed',
            false
        )
        .option('--install-latest', 'Select latest released package versions', false)
        .option('--community-name <name>', 'Override the configured community name')
        .option('--dummy-data-plan <path>', 'Override the configured data plan')
        .option('--permission-sets <names>', 'Comma-separated permission sets')
        .option('--scratch-definition <path>', 'Override the scratch org definition path')
        .option('--refresh-dependency-sources', 'Retrieve dependency sources after project setup')
        .option('--dry-run', 'Plan without mutating an org', false)
        .option('--json', 'Emit newline-delimited JSON events', false)
        .option('--confirm-mutation <text>', 'Override scratch-only policy with exact command and org text')
        .action(async (options: ProjectConfigureOptions) => {
            const operationId = randomUUID();
            const operation = 'project.configure';
            const startedAt = Date.now();
            const loadedConfiguration = await loadProjectConfiguration(options.projectDir);
            const configuration = withConfigurationOverrides(loadedConfiguration, options.projectDir, options);
            const alias = requireAlias(options, configuration);
            const postSteps = parsePostSteps(options.postSteps, configuration);
            const emit = createRedactingEventSink(createRedactor(), (event) => writeEvent(event, options.json));
            emit({
                kind: 'operation-started',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                dryRun: options.dryRun
            });
            if (!options.dryRun) {
                await assertMutationTarget(
                    options.projectDir,
                    alias,
                    'project.configure',
                    options.confirmMutation,
                    withDefaultTimeout(
                        cliDependencies.runCommand ?? runCommand,
                        resolveTimeoutMs(configuration.commandTimeouts.readMs, program.opts<{ timeout?: string }>())
                    )
                );
            }
            const configureExitCode = await configureProject({
                configuration,
                alias,
                postSteps,
                skipPackages: options.skipPackages ?? false,
                fullDeploy: options.fullDeploy ?? false,
                installLatest: options.installLatest ?? false,
                refreshDependencySources: options.refreshDependencySources ?? false,
                dryRun: options.dryRun,
                environment: cliDependencies.environment ?? process.env,
                operationId,
                emit,
                runCommand: createEventCommandRunner(
                    withDefaultTimeout(
                        cliDependencies.runCommand ?? runCommand,
                        resolveTimeoutMs(configuration.commandTimeouts.mutationMs, program.opts<{ timeout?: string }>())
                    ),
                    operationId,
                    emit,
                    program.opts<{ verbose: boolean }>().verbose
                )
            });
            exitCode = configureExitCode;
            emit({
                kind: 'operation-completed',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                exitCode: configureExitCode,
                durationMs: Date.now() - startedAt,
                dryRun: options.dryRun
            });
        });

    const dependencies = program.command('dependencies');
    dependencies
        .command('check')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--project-file <path>', 'Salesforce project manifest', process.env.PROJECT_FILE)
        .option('--dev-hub <alias-or-username>', 'Salesforce Dev Hub')
        .option('--include-unreleased', 'Include unreleased package versions', false)
        .option('--latest', 'Select the latest eligible version regardless of configured version', false)
        .option('--apply', 'Back up and apply safe manifest fixes', false)
        .option('--dry-run', 'Check dependencies without applying fixes', false)
        .option('--plan-file <path>', 'Write the validated package version plan')
        .option('--report <path>', 'Write Markdown and standalone HTML dependency reports')
        .option('--json', 'Emit newline-delimited JSON events', false)
        .action(async (options: DependencyCheckOptions) => {
            const operationId = randomUUID();
            const operation = 'dependencies.check';
            const startedAt = Date.now();
            const dryRun = !options.apply || options.dryRun;
            const redactor = createRedactor();
            const emit = createRedactingEventSink(redactor, (event) => writeEvent(event, options.json));
            const globalOptions = program.opts<{ verbose: boolean; timeout?: string; projectFile?: string }>();

            emit({
                kind: 'operation-started',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                dryRun
            });

            let checkExitCode: ExitCode = EXIT_CODES.SUCCESS;
            try {
                if (options.apply && options.dryRun) {
                    throw new CommanderError(
                        EXIT_CODES.INVALID_INPUT_OR_CONFIG,
                        'sf-project.conflictingDependencyOptions',
                        '--apply cannot be combined with --dry-run.'
                    );
                }
                const environment = cliDependencies.environment ?? process.env;
                const projectFilePath = globalOptions.projectFile ?? options.projectFile ?? environment.PROJECT_FILE;
                const devHub = options.devHub ?? environment.SF_TARGET_DEV_HUB;
                const result = await runDependencyPreflight({
                    projectDirectory: options.projectDir,
                    ...(projectFilePath === undefined ? {} : { projectFilePath }),
                    ...(options.planFile === undefined ? {} : { planFilePath: options.planFile }),
                    ...(options.report === undefined ? {} : { reportFilePath: options.report }),
                    ...(devHub === undefined ? {} : { devHub }),
                    includeUnreleased: options.includeUnreleased,
                    latest: options.latest,
                    apply: options.apply,
                    runCommand: createEventCommandRunner(
                        withDefaultTimeout(
                            cliDependencies.runCommand ?? runCommand,
                            resolveTimeoutMs(DEFAULT_COMMAND_TIMEOUTS.readMs, globalOptions)
                        ),
                        operationId,
                        emit,
                        globalOptions.verbose
                    ),
                    progress: (message) =>
                        emit({
                            kind: 'progress',
                            operationId,
                            timestamp: new Date().toISOString(),
                            stepId: 'dependencies:check',
                            step: 'Check dependencies',
                            message
                        })
                });
                const { preflight } = result;
                if (result.reportPaths !== undefined) {
                    emit({
                        kind: 'progress',
                        operationId,
                        timestamp: new Date().toISOString(),
                        stepId: 'dependencies:check:report',
                        step: 'Write dependency reports',
                        message: `Markdown report: ${result.reportPaths.markdownPath}; HTML report: ${result.reportPaths.htmlPath}`
                    });
                }
                const issueCount = preflight.issues.length;
                if (preflight.valid) {
                    emit({
                        kind: 'progress',
                        operationId,
                        timestamp: new Date().toISOString(),
                        stepId: 'dependencies:check:summary',
                        step: 'Check dependencies',
                        message: result.applied
                            ? `Dependency checks passed; manifest fixes applied. Backup: ${result.backupPath}`
                            : `Dependency checks passed${result.planFilePath === undefined ? '' : `; plan written to ${result.planFilePath}`}`
                    });
                } else {
                    const message = `Dependency checks found ${issueCount} issue(s); review the manifest before package setup.`;
                    checkExitCode = EXIT_CODES.OPERATION_FAILURE;
                    output.stderr(redactor.redact(message));
                    emit({
                        kind: 'step-failed',
                        operationId,
                        timestamp: new Date().toISOString(),
                        stepId: 'dependencies:check',
                        step: 'Check dependencies',
                        exitCode: checkExitCode,
                        durationMs: Date.now() - startedAt,
                        error: message,
                        nextAction: options.apply
                            ? 'Review unresolved package requirements and run the check again.'
                            : 'Review the dependency issues or rerun with --apply to propose safe fixes.'
                    });
                }
            } catch (error) {
                checkExitCode = classifySalesforceFailure(error, EXIT_CODES.OPERATION_FAILURE);
                const message = redactor.redactError(error);
                output.stderr(message);
                emit({
                    kind: 'step-failed',
                    operationId,
                    timestamp: new Date().toISOString(),
                    stepId: 'dependencies:check',
                    step: 'Check dependencies',
                    exitCode: checkExitCode,
                    durationMs: Date.now() - startedAt,
                    error: message
                });
            }
            exitCode = checkExitCode;
            emit({
                kind: 'operation-completed',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                exitCode: checkExitCode,
                durationMs: Date.now() - startedAt,
                dryRun
            });
        });

    dependencies
        .command('clear')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--dry-run', 'Plan without changing files', false)
        .option('--json', 'Emit newline-delimited JSON events', false)
        .action(async (options: ClearOptions) => {
            const operationId = randomUUID();
            const operation = 'dependencies.clear';
            const startedAt = Date.now();
            const emit = (event: OperationEvent): void => writeEvent(event, options.json);

            emit({
                kind: 'operation-started',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                dryRun: options.dryRun
            });

            const configuration = await loadProjectConfiguration(options.projectDir);
            await clearDependencySources({
                configuration,
                dryRun: options.dryRun,
                operationId,
                emit
            });

            emit({
                kind: 'operation-completed',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                exitCode: EXIT_CODES.SUCCESS,
                durationMs: Date.now() - startedAt,
                dryRun: options.dryRun
            });
        });

    dependencies
        .command('recover')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--dry-run', 'Show the validated recovery plan without changing files', false)
        .option('--json', 'Emit newline-delimited JSON events', false)
        .action(async (options: ClearOptions) => {
            const operationId = randomUUID();
            const operation = 'dependencies.recover';
            const startedAt = Date.now();
            const emit = (event: OperationEvent): void => writeEvent(event, options.json);
            emit({
                kind: 'operation-started',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                dryRun: options.dryRun
            });
            const recoverExitCode = await recoverForceignoreTransaction({
                projectDirectory: options.projectDir,
                dryRun: options.dryRun,
                operationId,
                emit
            });
            exitCode = recoverExitCode;
            emit({
                kind: 'operation-completed',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                exitCode: recoverExitCode,
                durationMs: Date.now() - startedAt,
                dryRun: options.dryRun
            });
        });

    const packages = program.command('packages');
    packages
        .command('check-versions')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--apply', 'Back up and update dependency version constraints in sfdx-project.json', false)
        .option('--json', 'Emit newline-delimited JSON events', false)
        .action(async (options: { projectDir: string; apply: boolean; json: boolean }) => {
            const operationId = randomUUID();
            const operation = 'packages.check-versions';
            const startedAt = Date.now();
            const emit = createRedactingEventSink(createRedactor(), (event) => writeEvent(event, options.json));
            emit({
                kind: 'operation-started',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                dryRun: !options.apply
            });
            const configuration = await loadProjectConfiguration(options.projectDir);
            const commandRunner = cliDependencies.runCommand ?? runCommand;
            let updateExitCode: ExitCode = EXIT_CODES.SUCCESS;
            try {
                const result = await updateProjectPackageVersions({
                    configuration,
                    apply: options.apply,
                    runCommand: createEventCommandRunner(
                        withDefaultTimeout(
                            commandRunner,
                            resolveTimeoutMs(configuration.commandTimeouts.readMs, program.opts<{ timeout?: string }>())
                        ),
                        operationId,
                        emit,
                        program.opts<{ verbose: boolean }>().verbose
                    )
                });
                if (result.changes.length === 0) {
                    emit({
                        kind: 'progress',
                        operationId,
                        timestamp: new Date().toISOString(),
                        stepId: 'packages:check-versions',
                        step: 'Check package versions',
                        message: 'All configured package versions are current'
                    });
                } else {
                    for (const change of result.changes) {
                        emit({
                            kind: 'progress',
                            operationId,
                            timestamp: new Date().toISOString(),
                            stepId: `packages:check-versions:${change.packageName}`,
                            step: 'Check package versions',
                            message: `${change.packageName}: ${change.currentVersion || '(unset)'} -> ${change.latestVersion}`
                        });
                    }
                    emit({
                        kind: 'progress',
                        operationId,
                        timestamp: new Date().toISOString(),
                        stepId: 'packages:check-versions:summary',
                        step: 'Check package versions',
                        message: result.applied
                            ? `Updated ${result.changes.length} dependency constraint(s); backup: ${result.backupPath}`
                            : `Preview only: ${result.changes.length} dependency constraint(s) can be updated; pass --apply to write`
                    });
                }
            } catch (error) {
                updateExitCode = classifySalesforceFailure(error, EXIT_CODES.OPERATION_FAILURE);
                const message = createRedactor().redactError(error);
                output.stderr(message);
                emit({
                    kind: 'step-failed',
                    operationId,
                    timestamp: new Date().toISOString(),
                    stepId: 'packages:check-versions',
                    step: 'Check package versions',
                    exitCode: updateExitCode,
                    durationMs: Date.now() - startedAt,
                    error: message
                });
            }
            exitCode = updateExitCode;
            emit({
                kind: 'operation-completed',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                exitCode: updateExitCode,
                durationMs: Date.now() - startedAt,
                dryRun: !options.apply
            });
        });

    const coverage = program.command('coverage');
    coverage
        .command('check')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--target-org <alias-or-username>', 'Salesforce target org')
        .option('--package-id <subscriber-package-version-id>', 'Optional package version to install first')
        .option('--minimum-coverage <percent>', 'Required aggregate coverage percentage; defaults to project config')
        .option('--test-class <class-name>', 'Apex test class to run; otherwise uses project config or all tests')
        .option('--class-name-pattern <pattern>', 'Apex class-name LIKE pattern for aggregate coverage')
        .option('--run-all', 'Run the full Apex test suite instead of one class', false)
        .option('--skip-install', 'Do not install the optional package', false)
        .option('--skip-deploy', 'Do not deploy force-app before tests', false)
        .option('--dry-run', 'Show planned commands without running them', false)
        .option('--json', 'Emit newline-delimited JSON events', false)
        .option('--confirm-mutation <text>', 'Override scratch-only policy with exact command and org text')
        .action(
            async (options: {
                projectDir: string;
                targetOrg?: string;
                packageId?: string;
                minimumCoverage?: string;
                testClass?: string;
                classNamePattern?: string;
                runAll: boolean;
                skipInstall: boolean;
                skipDeploy: boolean;
                dryRun: boolean;
                json: boolean;
                confirmMutation?: string;
            }) => {
                const operationId = randomUUID();
                const operation = 'coverage.check';
                const startedAt = Date.now();
                const environment = cliDependencies.environment ?? process.env;
                const configuration = await loadProjectConfiguration(options.projectDir);
                const alias = requireAlias(
                    options.targetOrg === undefined ? {} : { targetOrg: options.targetOrg },
                    configuration
                );
                const minimumCoverage = Number(options.minimumCoverage ?? configuration.coverage?.minimumPercent ?? 75);
                if (!Number.isFinite(minimumCoverage) || minimumCoverage < 0 || minimumCoverage > 100) {
                    throw new CommanderError(
                        EXIT_CODES.INVALID_INPUT_OR_CONFIG,
                        'sf-project.invalidCoverage',
                        '--minimum-coverage must be from 0 to 100'
                    );
                }
                const installationKey = environment[configuration.packageInstallKeyEnvironmentVariable];
                let redactor = createRedactor(installationKey === undefined ? [] : [installationKey]);
                const emit = (event: OperationEvent): void => writeEvent(redactor.redactValue(event), options.json);
                emit({
                    kind: 'operation-started',
                    operationId,
                    operation,
                    timestamp: new Date().toISOString(),
                    dryRun: options.dryRun
                });

                let coverageExitCode: ExitCode = EXIT_CODES.SUCCESS;
                try {
                    if (!options.dryRun) {
                        await assertMutationTarget(
                            options.projectDir,
                            alias,
                            operation,
                            options.confirmMutation,
                            withDefaultTimeout(
                                cliDependencies.runCommand ?? runCommand,
                                resolveTimeoutMs(
                                    configuration.commandTimeouts.readMs,
                                    program.opts<{ timeout?: string }>()
                                )
                            )
                        );
                    }
                    const testClass = options.testClass ?? configuration.coverage?.testClass ?? undefined;
                    const runAllTests = options.runAll || testClass === undefined;
                    const classNamePattern =
                        options.classNamePattern ?? configuration.coverage?.classNamePattern ?? '%';
                    if (options.dryRun) {
                        const plannedSteps = [
                            ...(!options.skipInstall && options.packageId ? ['Would install package'] : []),
                            ...(!options.skipDeploy ? ['Would deploy force-app'] : []),
                            runAllTests ? 'Would run all Apex tests' : `Would run Apex test ${testClass}`,
                            'Would query aggregate Apex coverage'
                        ];
                        for (const [index, message] of plannedSteps.entries()) {
                            emit({
                                kind: 'progress',
                                operationId,
                                timestamp: new Date().toISOString(),
                                stepId: `coverage:plan:${index + 1}`,
                                step: 'Coverage check plan',
                                message,
                                dryRun: true
                            });
                        }
                    } else {
                        const coverageKey =
                            !options.skipInstall && options.packageId !== undefined
                                ? await resolvePackageInstallKey({
                                      environmentVariable: configuration.packageInstallKeyEnvironmentVariable,
                                      environment,
                                      ...(configuration.packageInstallKeychain === undefined
                                          ? {}
                                          : { keychain: configuration.packageInstallKeychain })
                                  })
                                : undefined;
                        if (coverageKey !== undefined) redactor = createRedactor([coverageKey]);
                        const summary = await runPackageCoverageCheck({
                            targetOrg: alias,
                            projectDirectory: configuration.projectDirectory,
                            ...(options.packageId === undefined ? {} : { packageId: options.packageId }),
                            ...(coverageKey === undefined ? {} : { installationKey: coverageKey }),
                            minimumCoverage,
                            testClass: testClass ?? '',
                            runAllTests,
                            skipInstall: options.skipInstall,
                            skipDeploy: options.skipDeploy,
                            classNamePattern,
                            runCommand: createEventCommandRunner(
                                withDefaultTimeout(
                                    cliDependencies.runCommand ?? runCommand,
                                    resolveTimeoutMs(
                                        configuration.commandTimeouts.mutationMs,
                                        program.opts<{ timeout?: string }>()
                                    )
                                ),
                                operationId,
                                emit,
                                program.opts<{ verbose: boolean }>().verbose
                            )
                        });
                        if (summary === undefined) throw new Error('Coverage check returned no result.');
                        const message = `Apex coverage: ${summary.percentage}% (${summary.covered} covered, ${summary.uncovered} uncovered); required ${summary.minimumCoverage}%`;
                        emit({
                            kind: summary.passed ? 'progress' : 'warning',
                            operationId,
                            timestamp: new Date().toISOString(),
                            stepId: 'coverage:summary',
                            step: 'Aggregate Apex coverage',
                            message
                        });
                        if (!summary.passed) coverageExitCode = EXIT_CODES.OPERATION_FAILURE;
                    }
                } catch (error) {
                    coverageExitCode = classifySalesforceFailure(error, EXIT_CODES.OPERATION_FAILURE);
                    const message = redactor.redactError(error);
                    output.stderr(message);
                    emit({
                        kind: 'step-failed',
                        operationId,
                        timestamp: new Date().toISOString(),
                        stepId: 'coverage:check',
                        step: 'Check Apex coverage',
                        exitCode: coverageExitCode,
                        durationMs: Date.now() - startedAt,
                        error: message
                    });
                }
                exitCode = coverageExitCode;
                emit({
                    kind: 'operation-completed',
                    operationId,
                    operation,
                    timestamp: new Date().toISOString(),
                    exitCode: coverageExitCode,
                    durationMs: Date.now() - startedAt,
                    dryRun: options.dryRun
                });
            }
        );

    packages
        .command('plan')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--target-org <alias-or-username>', 'Salesforce target org')
        .option('--install-latest', 'Select the latest released package version', false)
        .option('--dry-run', 'Plan without installing packages', false)
        .option('--mock', 'Use deterministic local fixtures instead of Salesforce commands', false)
        .option('--mock-scenario <scenario>', 'Mock scenario: success, failure, timeout, retry, or partial', 'success')
        .option('--json', 'Emit newline-delimited JSON events', false)
        .action(async (options: PackageOptions) => {
            const operationId = randomUUID();
            const operation = 'packages.plan';
            const startedAt = Date.now();
            const redactor = createRedactor();
            const emit = createRedactingEventSink(redactor, (event) => writeEvent(event, options.json));

            emit({
                kind: 'operation-started',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                dryRun: options.dryRun,
                ...(options.mock ? { mock: true } : {})
            });
            const configuration = await loadProjectConfiguration(options.projectDir);
            const commandRunner = options.mock
                ? createMockCommandRunner(configuration, options.mockScenario)
                : (cliDependencies.runCommand ?? runCommand);
            let packageExitCode: ExitCode = EXIT_CODES.SUCCESS;
            try {
                await planPackages({
                    configuration,
                    ...(options.targetOrg === undefined ? {} : { targetOrg: options.targetOrg }),
                    installLatest: options.installLatest,
                    operationId,
                    emit,
                    runCommand: createEventCommandRunner(
                        withDefaultTimeout(
                            commandRunner,
                            resolveTimeoutMs(configuration.commandTimeouts.readMs, program.opts<{ timeout?: string }>())
                        ),
                        operationId,
                        emit,
                        program.opts<{ verbose: boolean }>().verbose
                    )
                });
            } catch (error) {
                packageExitCode = classifySalesforceFailure(error, EXIT_CODES.OPERATION_FAILURE);
                const message = redactor.redactError(error);
                output.stderr(message);
                emitPackageFailure(
                    emit,
                    operationId,
                    'packages:plan',
                    message,
                    configuration.packageDependencies.length
                );
            }
            exitCode = packageExitCode;
            emit({
                kind: 'operation-completed',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                exitCode: packageExitCode,
                durationMs: Date.now() - startedAt,
                dryRun: options.dryRun
            });
        });

    const registerPackageMutation = (commandName: 'install' | 'update'): void => {
        packages
            .command(commandName)
            .option('--project-dir <path>', 'Salesforce project root', process.cwd())
            .option('--target-org <alias-or-username>', 'Salesforce target org')
            .option('--install-latest', 'Select the latest released package version', false)
            .option('--dry-run', 'Query and plan without installing packages', false)
            .option('--mock', 'Use deterministic local fixtures instead of Salesforce commands', false)
            .option(
                '--mock-scenario <scenario>',
                'Mock scenario: success, failure, timeout, retry, or partial',
                'success'
            )
            .option('--json', 'Emit newline-delimited JSON events', false)
            .option('--confirm-mutation <text>', 'Override scratch-only policy with exact command and org text')
            .action(async (options: PackageOptions) => {
                const operationId = randomUUID();
                const operation = `packages.${commandName}`;
                const startedAt = Date.now();
                const configuration = await loadProjectConfiguration(options.projectDir);
                const environment = cliDependencies.environment ?? process.env;
                const installationKey = environment[configuration.packageInstallKeyEnvironmentVariable];
                const redactor = createRedactor(installationKey === undefined ? [] : [installationKey]);
                const outcomes = { installed: 0, updated: 0, skipped: 0, higher: 0, missing: 0 };
                const emit = createRedactingEventSink(redactor, (event) => {
                    if (event.kind === 'package-result') {
                        if (event.status === 'installed' || event.status === 'updated' || event.status === 'higher') {
                            outcomes[event.status] += 1;
                        } else if (event.status === 'skip') {
                            outcomes.skipped += 1;
                        } else if (event.status === 'missing') {
                            outcomes.missing += 1;
                        }
                    }
                    writeEvent(event, options.json);
                });

                emit({
                    kind: 'operation-started',
                    operationId,
                    operation,
                    timestamp: new Date().toISOString(),
                    dryRun: options.dryRun,
                    ...(options.mock ? { mock: true } : {})
                });
                const commandRunner = options.mock
                    ? createMockCommandRunner(configuration, options.mockScenario)
                    : (cliDependencies.runCommand ?? runCommand);
                if (!options.dryRun && !options.mock) {
                    emit({
                        kind: 'progress',
                        operationId,
                        timestamp: new Date().toISOString(),
                        stepId: 'packages:target-org',
                        step: 'Check target org',
                        message: 'Checking target organization'
                    });
                    await assertMutationTarget(
                        options.projectDir,
                        options.targetOrg,
                        `packages.${commandName}`,
                        options.confirmMutation,
                        withDefaultTimeout(
                            commandRunner,
                            resolveTimeoutMs(configuration.commandTimeouts.readMs, program.opts<{ timeout?: string }>())
                        )
                    );
                }
                const mutate = commandName === 'install' ? installPackages : updatePackages;
                let packageExitCode: ExitCode;
                try {
                    packageExitCode = await mutate({
                        configuration,
                        ...(options.targetOrg === undefined ? {} : { targetOrg: options.targetOrg }),
                        installLatest: options.installLatest,
                        dryRun: options.dryRun,
                        environment,
                        allowKeychain: !options.mock,
                        operationId,
                        emit,
                        runCommand: createEventCommandRunner(
                            withDefaultTimeout(
                                commandRunner,
                                resolveTimeoutMs(
                                    configuration.commandTimeouts.mutationMs,
                                    program.opts<{ timeout?: string }>()
                                )
                            ),
                            operationId,
                            emit,
                            program.opts<{ verbose: boolean }>().verbose
                        )
                    });
                } catch (error) {
                    packageExitCode = classifySalesforceFailure(
                        error,
                        outcomes.installed + outcomes.updated > 0
                            ? EXIT_CODES.PARTIAL_COMPLETION
                            : EXIT_CODES.OPERATION_FAILURE
                    );
                    const message = redactor.redactError(error);
                    output.stderr(message);
                    emitPackageFailure(
                        emit,
                        operationId,
                        `packages:${commandName}`,
                        message,
                        configuration.packageDependencies.length,
                        outcomes
                    );
                }
                exitCode = packageExitCode;
                emit({
                    kind: 'operation-completed',
                    operationId,
                    operation,
                    timestamp: new Date().toISOString(),
                    exitCode: packageExitCode,
                    durationMs: Date.now() - startedAt,
                    dryRun: options.dryRun
                });
            });
    };

    registerPackageMutation('install');
    registerPackageMutation('update');

    dependencies
        .command('refresh')
        .option('--project-dir <path>', 'Salesforce project root', process.cwd())
        .option('--target-org <alias-or-username>', 'Salesforce target org')
        .option('--dry-run', 'Plan without changing files or retrieving metadata', false)
        .option('--json', 'Emit newline-delimited JSON events', false)
        .action(async (options: RefreshOptions) => {
            const operationId = randomUUID();
            const operation = 'dependencies.refresh';
            const startedAt = Date.now();
            const emit = createRedactingEventSink(createRedactor(), (event) => writeEvent(event, options.json));

            emit({
                kind: 'operation-started',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                dryRun: options.dryRun
            });

            const configuration = await loadProjectConfiguration(options.projectDir);
            const refreshExitCode = await refreshDependencies({
                configuration,
                ...(options.targetOrg === undefined ? {} : { targetOrg: options.targetOrg }),
                dryRun: options.dryRun,
                operationId,
                emit,
                runCommand: createEventCommandRunner(
                    withDefaultTimeout(
                        cliDependencies.runCommand ?? runCommand,
                        resolveTimeoutMs(configuration.commandTimeouts.mutationMs, program.opts<{ timeout?: string }>())
                    ),
                    operationId,
                    emit,
                    program.opts<{ verbose: boolean }>().verbose
                )
            });
            exitCode = refreshExitCode;

            emit({
                kind: 'operation-completed',
                operationId,
                operation,
                timestamp: new Date().toISOString(),
                exitCode: refreshExitCode,
                durationMs: Date.now() - startedAt,
                dryRun: options.dryRun
            });
        });

    // Commander is configured to throw so embedders receive an exit code rather than a process exit.
    try {
        await program.parseAsync(normalizedArgv, { from: 'user' });
        return exitCode;
    } catch (error) {
        if (error instanceof CommanderError) {
            if (error.exitCode !== 0 && error.code.startsWith('sf-project.')) {
                output.stderr(error.message);
            }
            return error.exitCode === 0 ? EXIT_CODES.SUCCESS : EXIT_CODES.INVALID_INPUT_OR_CONFIG;
        }
        if (error instanceof SyntaxError || error instanceof ZodError) {
            output.stderr(error.message);
            return EXIT_CODES.INVALID_INPUT_OR_CONFIG;
        }
        if (error instanceof Error && 'code' in error && error.code === 'ENOENT') {
            output.stderr(error.message);
            return EXIT_CODES.MISSING_PREREQUISITE;
        }
        output.stderr(error instanceof Error ? error.message : String(error));
        return EXIT_CODES.OPERATION_FAILURE;
    }
}
