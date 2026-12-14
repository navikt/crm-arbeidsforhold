/**
 * Renders structured operation events as human-readable terminal output or newline-delimited JSON.
 * The stateful writer expects lifecycle order so terminal resource summaries remain accurate.
 */
import type { OperationEvent } from '../domain/events.js';

/** Line-oriented destinations used by CLI output rendering. */
export interface OutputTarget {
    /** Writes one stdout record without assuming terminal capabilities. */
    stdout: (line: string) => void;
    /** Writes one stderr record without assuming terminal capabilities. */
    stderr: (line: string) => void;
}

/** Rendering policy and destinations for structured operation events. */
export interface EventWriterOptions {
    /** Enables ANSI styling for human-readable output. */
    color: boolean;
    /** Includes diagnostic progress events in human-readable output. */
    verbose: boolean;
    /** Emits one JSON object per stdout line instead of human-readable text. */
    json: boolean;
    /** Output destinations supplied by the CLI boundary. */
    output: OutputTarget;
}

interface ResourceSummary {
    created: number;
    installed: number;
    updated: number;
    skipped: number;
    failed: number;
    restored: number;
}

const ANSI = {
    reset: '\u001b[0m',
    boldCyan: '\u001b[1;36m',
    cyan: '\u001b[36m',
    green: '\u001b[32m',
    yellow: '\u001b[33m',
    red: '\u001b[31m'
} as const;

const POST_STEP_EXPLANATIONS = new Map([
    ['deploy', 'Deploy local Salesforce source; uses --ignore-conflicts and resets source tracking after success.'],
    ['permsets', 'Assign the configured permission sets to the target org user.'],
    ['data', 'Import configured dummy data and, if configured, missing users and their permission sets.'],
    ['community', 'Publish the configured Experience Cloud community.'],
    ['altinn-scenario-users', 'Seed synthetic Altinn scenario users and related data.']
]);

function styled(value: string, color: string, enabled: boolean): string {
    return enabled ? `${color}${value}${ANSI.reset}` : value;
}

export function formatHeading(value: string, color: boolean): string {
    return styled(value, ANSI.boldCyan, color);
}

function duration(milliseconds: number): string {
    return `${(milliseconds / 1000).toFixed(2)}s`;
}

function marker(symbol: string, plain: string, color: string, options: EventWriterOptions): string {
    return options.color ? styled(symbol, color, true) : plain;
}

function packageStatusMarker(status: OperationEvent & { kind: 'package-result' }, options: EventWriterOptions): string {
    switch (status.status) {
        case 'installed':
            return marker('✓', 'OK', ANSI.green, options);
        case 'updated':
        case 'update':
            return marker('↻', 'UPDATE', ANSI.cyan, options);
        case 'failed':
            return marker('✗', 'FAILED', ANSI.red, options);
        case 'missing':
            return marker('!', 'MISSING', ANSI.yellow, options);
        case 'higher':
            return marker('↑', 'HIGHER', ANSI.cyan, options);
        case 'skip':
            return marker('-', 'SKIP', ANSI.cyan, options);
    }
}

function packageSummaryLines(
    event: Extract<OperationEvent, { kind: 'package-summary' }>,
    options: EventWriterOptions,
    planning: boolean
): string[] {
    const conclusion =
        event.failed > 0
            ? `${event.failed} package${event.failed === 1 ? '' : 's'} failed`
            : event.missing > 0
              ? `${event.missing} package${event.missing === 1 ? '' : 's'} missing`
              : planning && event.updated > 0
                ? `${event.updated} package update${event.updated === 1 ? '' : 's'} available`
                : event.installed + event.updated > 0
                  ? `${event.installed + event.updated} package${event.installed + event.updated === 1 ? '' : 's'} changed`
                  : event.skipped === event.total
                    ? 'All packages are already up to date'
                    : 'No package changes were needed';
    return [
        `  ${styled('PACKAGE SUMMARY', ANSI.boldCyan, options.color)}`,
        `    ${conclusion}`,
        `    Total: ${event.total} | ${styled(`Missing: ${event.missing}`, ANSI.yellow, options.color && event.missing > 0)} | Installed: ${event.installed} | ${planning ? 'Updates available' : 'Updated'}: ${event.updated} | Skipped: ${event.skipped} | Higher: ${event.higher} | ${styled(`Failed: ${event.failed}`, ANSI.red, options.color && event.failed > 0)}`
    ];
}

function postStepStatus(
    event: Extract<OperationEvent, { kind: 'post-step-result' }>,
    options: EventWriterOptions
): string {
    const status = event.status === 'run' && event.dryRun ? 'PLAN' : event.status.toUpperCase();
    const color =
        event.status === 'failure'
            ? ANSI.red
            : event.status === 'warning'
              ? ANSI.yellow
              : event.status === 'run' && !event.dryRun
                ? ANSI.green
                : ANSI.cyan;
    return styled(status, color, options.color);
}

function workflowSummary(
    event: Extract<OperationEvent, { kind: 'workflow-summary' }>,
    label: string,
    options: EventWriterOptions
): string {
    const action = event.dryRun ? 'planned' : 'completed';
    return [
        styled(`${label} ${action}: ${event.run}`, ANSI.cyan, options.color),
        styled(`skipped: ${event.skipped}`, ANSI.cyan, options.color),
        styled(`warnings: ${event.warnings}`, ANSI.yellow, options.color && event.warnings > 0),
        styled(`failed: ${event.failed}`, ANSI.red, options.color && event.failed > 0)
    ].join(' | ');
}

function describeEvent(event: OperationEvent, options: EventWriterOptions, planning = false): string[] {
    switch (event.kind) {
        case 'operation-started':
            return [
                styled(
                    `${event.operation}${event.dryRun ? ' (dry run)' : ''}${event.mock ? ' (mock)' : ''}`,
                    ANSI.boldCyan,
                    options.color
                )
            ];
        case 'step-started':
            return [`  ${marker('→', '->', ANSI.cyan, options)} ${event.step} (attempt ${event.attempt})`];
        case 'progress':
            if (event.diagnostic && !options.verbose) {
                return [];
            }
            return [`    ${event.heartbeat ? '... ' : ''}${event.message}`];
        case 'retrying':
            return [
                `  ${marker('↻', 'RETRY', ANSI.yellow, options)} ${event.step}: retry ${event.nextAttempt}/${event.maxAttempts} in ${duration(event.delayMs)} - ${event.message}`
            ];
        case 'warning':
            return [`  ${marker('⚠', 'WARNING', ANSI.yellow, options)} ${event.message}`];
        case 'step-completed':
            return [`  ${marker('✓', 'OK', ANSI.green, options)} ${event.step} (${duration(event.durationMs)})`];
        case 'step-failed':
            return [
                `  ${marker('✗', 'FAILED', ANSI.red, options)} ${event.step} (${duration(event.durationMs)})`,
                `  Cause: ${event.error}`,
                `  Next action: ${event.nextAction ?? 'Review the diagnostic output, correct the failure, and retry.'}`
            ];
        case 'package-result':
            return [
                `  [${String(event.ordinal).padStart(String(event.total).length, ' ')}/${event.total}] ${packageStatusMarker(event, options)} ${event.packageName}: ${event.status}${event.status === 'failed' ? ` - ${event.message}` : ''}`
            ];
        case 'package-summary':
            return packageSummaryLines(event, options, planning);
        case 'org-summary':
            return [
                `  Org summary: ${event.acquisition} ${event.alias} - ${event.status === 'run' && event.dryRun ? 'planned' : event.status}`
            ];
        case 'post-step-result':
            return [`  ${postStepStatus(event, options)} ${event.postStep} - ${event.message}`];
        case 'workflow-summary':
            return [`  ${workflowSummary(event, 'Post-steps', options)}`];
        case 'doctor-check': {
            const checkMarker =
                event.status === 'pass'
                    ? marker('✓', 'PASS', ANSI.green, options)
                    : event.status === 'fail'
                      ? marker('✗', 'FAILED', ANSI.red, options)
                      : marker('-', 'SKIP', ANSI.cyan, options);
            const lines = [`  ${checkMarker} ${event.label} (${duration(event.durationMs)}) - ${event.message}`];
            if (event.status === 'fail') {
                lines.push(
                    `  Next action: ${event.nextAction ?? 'Correct the failed check and rerun sf-project doctor.'}`
                );
            }
            return lines;
        }
        case 'doctor-summary':
            return [
                `  Doctor summary: passed ${event.passed} | ${styled(`failed ${event.failed}`, ANSI.red, options.color && event.failed > 0)} | skipped ${event.skipped}`
            ];
        case 'operation-completed':
            return event.exitCode === 0
                ? [
                      `${marker('✓', 'OK', ANSI.green, options)} ${event.operation} completed in ${duration(event.durationMs)}`
                  ]
                : [
                      `${marker('✗', 'FAILED', ANSI.red, options)} ${event.operation} finished with exit code ${event.exitCode} in ${duration(event.durationMs)}`
                  ];
    }
}

/**
 * Creates a stateful writer that renders lifecycle events and an operation resource summary.
 *
 * JSON mode preserves one event per stdout line and augments only the terminal operation event
 * with accumulated resources. Human-readable mode filters diagnostic progress unless verbose.
 *
 * @param options - Rendering mode, terminal capabilities, and output destinations.
 * @returns A writer that must receive events in lifecycle order for accurate summaries.
 */
export function createEventWriter(options: EventWriterOptions): (event: OperationEvent) => void {
    const resources: ResourceSummary = {
        created: 0,
        installed: 0,
        updated: 0,
        skipped: 0,
        failed: 0,
        restored: 0
    };
    const restoredPackages = new Set<string>();
    let operation = '';
    let dryRun = false;
    let activeWorkflowStep: string | undefined;
    let postStepsShown = false;
    let packageResultsShown = false;
    let hasHumanOutput = false;
    let lastHumanLineEmpty = false;
    const writeHuman = (line: string): void => {
        options.output.stdout(line);
        hasHumanOutput = true;
        lastHumanLineEmpty = line === '' || line.endsWith('\n');
    };
    const separateSections = (): void => {
        if (hasHumanOutput && !lastHumanLineEmpty) writeHuman('');
    };

    return (event) => {
        if (event.kind === 'operation-started') {
            operation = event.operation;
            dryRun = event.dryRun;
            packageResultsShown = false;
            postStepsShown = false;
        } else if (event.kind === 'org-summary' && event.acquisition === 'create' && event.status === 'run') {
            resources.created += 1;
        } else if (event.kind === 'package-result' && (event.status === 'installed' || event.status === 'updated')) {
            resources[event.status] += 1;
        } else if (event.kind === 'package-summary') {
            resources.installed = Math.max(resources.installed, event.installed);
            resources.updated = Math.max(resources.updated, event.updated);
            resources.skipped = event.skipped;
            resources.failed = event.failed;
        } else if (event.kind === 'workflow-summary') {
            resources.skipped += event.skipped;
            resources.failed = Math.max(resources.failed, event.failed);
        } else if (event.kind === 'step-failed') {
            resources.failed = Math.max(resources.failed, 1);
        } else if (event.kind === 'progress' && operation === 'dependencies.refresh' && event.packageName) {
            restoredPackages.add(event.packageName);
            resources.restored = restoredPackages.size;
        }

        // Keep JSON mode as stable NDJSON; only the terminal event carries accumulated resources.
        if (options.json) {
            options.output.stdout(
                JSON.stringify(event.kind === 'operation-completed' ? { ...event, resources } : event)
            );
            return;
        }

        if (event.kind === 'operation-started') separateSections();
        if (operation === 'workflow.run') {
            if (event.kind === 'operation-started') {
                writeHuman(
                    event.dryRun
                        ? `${styled('Workflow plan', ANSI.boldCyan, options.color)}\n  ${styled('DRY RUN - no changes will be made', ANSI.yellow, options.color)}`
                        : styled('Workflow run', ANSI.boldCyan, options.color)
                );
                return;
            }
            if (event.kind === 'step-started' && event.stepId.startsWith('workflow:')) {
                activeWorkflowStep = event.stepId;
                postStepsShown = false;
                packageResultsShown = false;
                const index = event.stepId.slice(event.stepId.lastIndexOf(':') + 1);
                writeHuman(
                    `\n  ${dryRun ? styled('+-- ', ANSI.cyan, options.color) : ''}${styled(`Step ${index}: ${event.step}`, ANSI.boldCyan, options.color)}`
                );
                return;
            }
            if (event.kind === 'step-completed' && event.stepId === activeWorkflowStep) {
                const status = event.exitCode === 0 ? (dryRun ? 'planned' : 'complete') : 'failed';
                if (dryRun) {
                    const index = event.stepId.slice(event.stepId.lastIndexOf(':') + 1);
                    writeHuman(
                        `  ${styled('+-- ', ANSI.cyan, options.color)}End step ${index}: ${styled(status, event.exitCode === 0 ? ANSI.cyan : ANSI.red, options.color)} (${duration(event.durationMs)})`
                    );
                } else {
                    writeHuman(`    ${event.step} ${status} (${duration(event.durationMs)})`);
                }
                activeWorkflowStep = undefined;
                return;
            }
            if (activeWorkflowStep && event.kind === 'org-summary') {
                const status = event.status === 'failed' ? 'failed' : event.dryRun ? 'planned' : 'run';
                writeHuman(`${dryRun ? '  |   - ' : '    '}Target: ${event.alias} (${event.acquisition}, ${status})`);
                return;
            }
            if (activeWorkflowStep && event.kind === 'post-step-result') {
                const detail = event.message === `Would run ${event.postStep}` ? '' : ` - ${event.message}`;
                if (!postStepsShown) {
                    if (dryRun) {
                        writeHuman('  |');
                        writeHuman(`  |   ${styled('Post-steps of project.configure:', ANSI.boldCyan, options.color)}`);
                    } else {
                        separateSections();
                    }
                    postStepsShown = true;
                } else if (dryRun) {
                    writeHuman('  |   |');
                }
                writeHuman(
                    `${dryRun ? '  |   +-- ' : '    '}${postStepStatus(event, options)} ${event.postStep}${detail}`
                );
                const explanation =
                    event.dryRun && event.status === 'run' ? POST_STEP_EXPLANATIONS.get(event.postStep) : undefined;
                if (explanation !== undefined) writeHuman(`  |   |   - ${explanation}`);
                return;
            }
            if (event.kind === 'workflow-summary') {
                const label = activeWorkflowStep ? 'Post-steps' : 'Workflow steps';
                if (activeWorkflowStep && dryRun && postStepsShown) {
                    writeHuman('  |   +-- End post-steps');
                    writeHuman('  |');
                } else if (activeWorkflowStep && postStepsShown) {
                    separateSections();
                }
                const summary = workflowSummary(event, label, options);
                if (!activeWorkflowStep) separateSections();
                writeHuman(`${activeWorkflowStep ? (dryRun ? '  |   - ' : '    ') : '  '}${summary}`);
                return;
            }
            if (event.kind === 'operation-completed' && event.dryRun) {
                writeHuman(
                    event.exitCode === 0
                        ? `\n${styled('Dry run complete - no changes made', ANSI.green, options.color)}`
                        : `\n${styled(`Dry run failed with exit code ${event.exitCode} - no changes made`, ANSI.red, options.color)}`
                );
                return;
            }
            if (activeWorkflowStep && event.kind !== 'operation-completed') {
                const nestedData = event.kind === 'progress' && event.stepId === 'dummy-users';
                if (event.kind === 'package-summary' || (event.kind === 'package-result' && !packageResultsShown)) {
                    if (dryRun) writeHuman('  |');
                    else separateSections();
                }
                if (event.kind === 'package-result') packageResultsShown = true;
                describeEvent(event, options, dryRun).forEach((line) =>
                    writeHuman(dryRun ? `${nestedData ? '  |   |   - ' : '  |   - '}${line.trimStart()}` : `  ${line}`)
                );
                if (event.kind === 'step-failed' && event.stepId === activeWorkflowStep) {
                    activeWorkflowStep = undefined;
                }
                return;
            }
        }

        if (event.kind === 'operation-completed' && event.dryRun) {
            separateSections();
            writeHuman(
                event.exitCode === 0
                    ? styled('Dry run complete', ANSI.green, options.color)
                    : styled(`Dry run failed with exit code ${event.exitCode}`, ANSI.red, options.color)
            );
            return;
        }
        if (
            event.kind === 'package-summary' ||
            event.kind === 'doctor-summary' ||
            event.kind === 'workflow-summary' ||
            (event.kind === 'package-result' && !packageResultsShown) ||
            (event.kind === 'post-step-result' && !postStepsShown) ||
            event.kind === 'operation-completed'
        ) {
            separateSections();
        }
        if (event.kind === 'package-result') packageResultsShown = true;
        if (event.kind === 'post-step-result') postStepsShown = true;
        if (event.kind === 'operation-completed' && operation !== 'packages.plan') {
            writeHuman(
                `Summary: created ${resources.created} | installed ${resources.installed} | updated ${resources.updated} | skipped ${resources.skipped} | ${styled(`failed ${resources.failed}`, ANSI.red, options.color && resources.failed > 0)} | restored ${resources.restored}`
            );
        }
        describeEvent(event, options, dryRun || operation === 'packages.plan').forEach(writeHuman);
        if (event.kind === 'operation-started') separateSections();
    };
}
