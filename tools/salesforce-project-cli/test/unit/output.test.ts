import { describe, expect, it } from 'vitest';
import type { OperationEvent } from '../../src/domain/events.js';
import { createEventWriter } from '../../src/infrastructure/output.js';

const common = {
    operationId: 'operation-1',
    timestamp: '2026-09-13T12:00:00.000Z'
};

const events: OperationEvent[] = [
    { ...common, kind: 'operation-started', operation: 'org.create', dryRun: false },
    { ...common, kind: 'step-started', stepId: 'acquire', step: 'Acquire scratch org', attempt: 1 },
    {
        ...common,
        kind: 'progress',
        stepId: 'acquire',
        step: 'Acquire scratch org',
        message: 'Creating crm-arbeidsforhold'
    },
    {
        ...common,
        kind: 'progress',
        stepId: 'acquire',
        step: 'Acquire scratch org',
        message: 'sf org create scratch --alias crm-arbeidsforhold',
        diagnostic: true
    },
    {
        ...common,
        kind: 'retrying',
        stepId: 'acquire',
        step: 'Acquire scratch org',
        attempt: 1,
        nextAttempt: 2,
        maxAttempts: 3,
        delayMs: 1500,
        message: 'Salesforce CLI connection reset'
    },
    {
        ...common,
        kind: 'warning',
        stepId: 'acquire',
        step: 'Acquire scratch org',
        message: 'Using fallback scratch creation'
    },
    {
        ...common,
        kind: 'step-completed',
        stepId: 'acquire',
        step: 'Acquire scratch org',
        exitCode: 0,
        durationMs: 1250
    },
    {
        ...common,
        kind: 'operation-completed',
        operation: 'org.create',
        exitCode: 0,
        durationMs: 2500,
        dryRun: false
    }
];

function render(options: { color: boolean; verbose: boolean; json?: boolean }): { stdout: string[]; stderr: string[] } {
    const stdout: string[] = [];
    const stderr: string[] = [];
    const write = createEventWriter({
        ...options,
        json: options.json ?? false,
        output: { stdout: (line) => stdout.push(line), stderr: (line) => stderr.push(line) }
    });
    events.forEach(write);
    return { stdout, stderr };
}

describe('CLI event output', () => {
    it('highlights nonzero failures and warnings in package and doctor summaries', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: true,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });
        write({
            ...common,
            kind: 'package-summary',
            total: 3,
            missing: 0,
            installed: 1,
            updated: 0,
            skipped: 1,
            higher: 0,
            failed: 1
        });
        write({ ...common, kind: 'doctor-summary', passed: 3, failed: 1, skipped: 1, exitCode: 2 });
        expect(stdout.join('\n')).toContain('\u001b[31mFailed: 1\u001b[0m');
        expect(stdout.join('\n')).toContain('\u001b[31mfailed 1\u001b[0m');
    });

    it('highlights nonzero failures in the final resource summary', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: true,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });
        write({ ...common, kind: 'operation-started', operation: 'org.create', dryRun: false });
        write({
            ...common,
            kind: 'step-failed',
            stepId: 'create',
            step: 'Create',
            exitCode: 1,
            durationMs: 1,
            error: 'Unavailable'
        });
        write({
            ...common,
            kind: 'operation-completed',
            operation: 'org.create',
            exitCode: 1,
            durationMs: 1,
            dryRun: false
        });
        expect(stdout.join('\n')).toContain('\u001b[31mfailed 1\u001b[0m');
    });

    it('reports missing packages without suggesting that no changes are needed', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: false,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });
        write({
            ...common,
            kind: 'package-summary',
            total: 2,
            missing: 2,
            installed: 0,
            updated: 0,
            skipped: 0,
            higher: 0,
            failed: 0
        });
        expect(stdout.join('\n')).toContain('2 packages missing');
        expect(stdout.join('\n')).toContain('Missing: 2');
        expect(stdout.join('\n')).not.toContain('No package changes were needed');
    });

    it('labels available package updates as planned instead of completed', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: false,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });
        write({ ...common, kind: 'operation-started', operation: 'packages.plan', dryRun: false });
        write({
            ...common,
            kind: 'package-summary',
            total: 1,
            missing: 0,
            installed: 0,
            updated: 1,
            skipped: 0,
            higher: 0,
            failed: 0
        });
        write({
            ...common,
            kind: 'operation-completed',
            operation: 'packages.plan',
            exitCode: 0,
            durationMs: 1,
            dryRun: false
        });
        expect(stdout.join('\n')).toContain('Updates available: 1');
        expect(stdout.join('\n')).not.toContain('1 package changed');
        expect(stdout.join('\n')).not.toContain('Summary: created 0 | installed 0 | updated 1');
    });

    it('does not report planned resources as created during an ordinary dry run', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: false,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });
        write({ ...common, kind: 'operation-started', operation: 'org.create', dryRun: true });
        write({ ...common, kind: 'org-summary', alias: 'scratch', acquisition: 'create', status: 'run', dryRun: true });
        write({
            ...common,
            kind: 'operation-completed',
            operation: 'org.create',
            exitCode: 0,
            durationMs: 1,
            dryRun: true
        });
        expect(stdout.join('\n')).not.toContain('Summary: created 1');
        expect(stdout.join('\n')).toContain('Org summary: create scratch - planned');
        expect(stdout.join('\n')).toContain('Dry run complete');
        expect(stdout.join('\n')).not.toContain('no changes made');
    });

    it('shows post-step state and summary consistently outside named workflows', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: true,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });
        write({ ...common, kind: 'operation-started', operation: 'project.configure', dryRun: true });
        write({
            ...common,
            kind: 'post-step-result',
            postStep: 'deploy',
            status: 'run',
            message: 'Would run deploy',
            dryRun: true
        });
        write({ ...common, kind: 'workflow-summary', run: 1, skipped: 0, warnings: 1, failed: 1, dryRun: true });
        expect(stdout.join('\n')).toContain('\u001b[36mPLAN\u001b[0m deploy');
        expect(stdout.join('\n')).toContain('\u001b[33mwarnings: 1\u001b[0m');
        expect(stdout.join('\n')).toContain('\u001b[31mfailed: 1\u001b[0m');
    });

    it('separates standalone post-steps from target and package details', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: false,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });
        write({ ...common, kind: 'operation-started', operation: 'project.configure', dryRun: true });
        write({
            ...common,
            kind: 'org-summary',
            alias: 'scratch',
            acquisition: 'configure',
            status: 'run',
            dryRun: true
        });
        write({ ...common, kind: 'progress', stepId: 'packages', step: 'Packages', message: 'Would resolve packages' });
        write({
            ...common,
            kind: 'post-step-result',
            postStep: 'deploy',
            status: 'run',
            message: 'Would run deploy',
            dryRun: true
        });
        write({
            ...common,
            kind: 'post-step-result',
            postStep: 'data',
            status: 'run',
            message: 'Would run data',
            dryRun: true
        });
        const text = stdout.join('\n');
        expect(text).toContain('Would resolve packages\n\n  PLAN deploy');
        expect(text).toContain('PLAN deploy - Would run deploy\n  PLAN data');
    });

    it('separates live workflow post-steps from target details and their summary', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: false,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });
        write({ ...common, kind: 'operation-started', operation: 'workflow.run', dryRun: false });
        write({ ...common, kind: 'step-started', stepId: 'workflow:example:1', step: 'project.configure', attempt: 1 });
        write({
            ...common,
            kind: 'org-summary',
            alias: 'scratch',
            acquisition: 'configure',
            status: 'run',
            dryRun: false
        });
        write({
            ...common,
            kind: 'post-step-result',
            postStep: 'deploy',
            status: 'run',
            message: 'deploy completed',
            dryRun: false
        });
        write({
            ...common,
            kind: 'post-step-result',
            postStep: 'data',
            status: 'run',
            message: 'data completed',
            dryRun: false
        });
        write({ ...common, kind: 'workflow-summary', run: 2, skipped: 0, warnings: 0, failed: 0, dryRun: false });

        const text = stdout.join('\n');
        expect(text).toContain('Target: scratch (configure, run)\n\n    RUN deploy');
        expect(text).toContain('RUN deploy - deploy completed\n    RUN data');
        expect(text).toContain('RUN data - data completed\n\n    Post-steps completed: 2');
    });

    it('colors workflow plan headings and statuses only in human color mode', () => {
        const workflowEvents: OperationEvent[] = [
            { ...common, kind: 'operation-started', operation: 'workflow.run', dryRun: true },
            { ...common, kind: 'step-started', stepId: 'workflow:example:1', step: 'project.configure', attempt: 1 },
            {
                ...common,
                kind: 'post-step-result',
                postStep: 'deploy',
                status: 'run',
                message: 'Would run deploy',
                dryRun: true
            },
            {
                ...common,
                kind: 'post-step-result',
                postStep: 'data',
                status: 'warning',
                message: 'Data is unavailable',
                dryRun: true
            },
            {
                ...common,
                kind: 'post-step-result',
                postStep: 'community',
                status: 'failure',
                message: 'Publish failed',
                dryRun: true
            },
            { ...common, kind: 'workflow-summary', run: 5, skipped: 0, warnings: 0, failed: 0, dryRun: true },
            {
                ...common,
                kind: 'step-completed',
                stepId: 'workflow:example:1',
                step: 'project.configure',
                exitCode: 0,
                durationMs: 1
            },
            { ...common, kind: 'workflow-summary', run: 2, skipped: 1, warnings: 1, failed: 1, dryRun: true },
            {
                ...common,
                kind: 'operation-completed',
                operation: 'workflow.run',
                exitCode: 0,
                durationMs: 1,
                dryRun: true
            }
        ];
        const renderEvents = (color: boolean, json: boolean): string => {
            const stdout: string[] = [];
            const write = createEventWriter({
                color,
                verbose: false,
                json,
                output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
            });
            workflowEvents.forEach(write);
            return stdout.join('\n');
        };

        const colored = renderEvents(true, false);
        expect(colored).toContain('\u001b[1;36mWorkflow plan\u001b[0m');
        expect(colored).toContain('\u001b[33mDRY RUN - no changes will be made\u001b[0m');
        expect(colored).toContain('\u001b[36mPLAN\u001b[0m');
        expect(colored).toContain('\u001b[33mWARNING\u001b[0m');
        expect(colored).toContain('\u001b[31mFAILURE\u001b[0m');
        expect(colored).toContain('\u001b[36mPost-steps planned: 5\u001b[0m');
        expect(colored).toContain('\u001b[36mskipped: 0\u001b[0m');
        expect(colored).toContain('warnings: 0');
        expect(colored).toContain('failed: 0');
        expect(colored).toContain('\u001b[33mwarnings: 1\u001b[0m');
        expect(colored).toContain('\u001b[31mfailed: 1\u001b[0m');
        expect(renderEvents(false, false)).not.toContain('\u001b[');
        expect(renderEvents(true, true)).not.toContain('\u001b[');
    });

    it('visually groups a dry-run step and explains planned post-steps', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: false,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });

        write({ ...common, kind: 'operation-started', operation: 'workflow.run', dryRun: true });
        write({ ...common, kind: 'step-started', stepId: 'workflow:example:1', step: 'project.configure', attempt: 1 });
        write({
            ...common,
            kind: 'org-summary',
            alias: 'scratch',
            acquisition: 'configure',
            status: 'run',
            dryRun: true
        });
        write({
            ...common,
            kind: 'post-step-result',
            postStep: 'deploy',
            status: 'run',
            message: 'Would run deploy',
            dryRun: true
        });
        write({
            ...common,
            kind: 'post-step-result',
            postStep: 'data',
            status: 'run',
            message: 'Would run data',
            dryRun: true
        });
        write({
            ...common,
            kind: 'progress',
            stepId: 'dummy-users',
            step: 'Import dummy users',
            message: 'Would import missing users',
            dryRun: true
        });
        write({
            ...common,
            kind: 'post-step-result',
            postStep: 'custom-step',
            status: 'warning',
            message: 'custom-step is unavailable',
            dryRun: true
        });
        write({
            ...common,
            kind: 'step-completed',
            stepId: 'workflow:example:1',
            step: 'project.configure',
            exitCode: 0,
            durationMs: 1
        });

        const text = stdout.join('\n');
        expect(text).toContain('+-- Step 1: project.configure');
        expect(text).toContain('|   - Target: scratch (configure, planned)');
        expect(text).toContain('|   Post-steps of project.configure:');
        expect(text).toContain('|   +-- PLAN deploy');
        expect(text).toContain('|   |   - Deploy local Salesforce source');
        expect(text).toContain('uses --ignore-conflicts');
        expect(text).toContain('success.\n  |   |\n  |   +-- PLAN data');
        expect(text).toContain('|   +-- PLAN data');
        expect(text).toContain('Import configured dummy data');
        expect(text).toContain('|   |   - Would import missing users');
        expect(text).toContain('WARNING custom-step - custom-step is unavailable');
        expect(text).toContain('+-- End step 1');
    });

    it('separates workflow steps from their overall summary', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: false,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });
        write({ ...common, kind: 'operation-started', operation: 'workflow.run', dryRun: true });
        write({ ...common, kind: 'step-started', stepId: 'workflow:example:1', step: 'org.create', attempt: 1 });
        write({
            ...common,
            kind: 'step-completed',
            stepId: 'workflow:example:1',
            step: 'org.create',
            exitCode: 0,
            durationMs: 1
        });
        write({ ...common, kind: 'workflow-summary', run: 1, skipped: 0, warnings: 0, failed: 0, dryRun: true });
        expect(stdout.join('\n')).toContain('+-- End step 1: planned (0.00s)\n\n  Workflow steps planned: 1');
    });

    it('separates standalone headings, package summaries, and completion', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: false,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });
        write({ ...common, kind: 'operation-started', operation: 'packages.install', dryRun: false });
        write({
            ...common,
            kind: 'package-summary',
            total: 0,
            missing: 0,
            installed: 0,
            updated: 0,
            skipped: 0,
            higher: 0,
            failed: 0
        });
        write({
            ...common,
            kind: 'operation-completed',
            operation: 'packages.install',
            exitCode: 0,
            durationMs: 1,
            dryRun: false
        });
        const text = stdout.join('\n');
        expect(text).toContain('packages.install\n\n  PACKAGE SUMMARY');
        expect(text).toContain('Failed: 0\n\nSummary: created');
        expect(text).not.toContain('\n\n\n');
    });

    it('separates package resolution from the first package result without spacing every item', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: false,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });
        write({ ...common, kind: 'operation-started', operation: 'packages.plan', dryRun: false });
        write({ ...common, kind: 'progress', stepId: 'resolve', step: 'Resolve', message: 'Resolving packages' });
        for (const [ordinal, packageName] of [
            [1, 'first'],
            [2, 'second']
        ] as const) {
            write({
                ...common,
                kind: 'package-result',
                packageName,
                ordinal,
                total: 2,
                attempt: 1,
                status: 'missing',
                selectedVersion: '1.0.0.1',
                selectedVersionId: 'fixture',
                message: 'Not installed'
            });
        }
        const text = stdout.join('\n');
        expect(text).toContain('Resolving packages\n\n  [1/2] MISSING first');
        expect(text).toContain('first: missing\n  [2/2] MISSING second');
    });

    it('separates doctor results and successive streamed operations', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: false,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });
        write({ ...common, kind: 'operation-started', operation: 'doctor', dryRun: false });
        write({
            ...common,
            kind: 'doctor-check',
            check: 'node',
            label: 'Node.js',
            status: 'pass',
            durationMs: 1,
            message: 'Available'
        });
        write({ ...common, kind: 'doctor-summary', passed: 1, failed: 0, skipped: 0, exitCode: 0 });
        write({
            ...common,
            kind: 'operation-completed',
            operation: 'doctor',
            exitCode: 0,
            durationMs: 1,
            dryRun: false
        });
        write({ ...common, kind: 'operation-started', operation: 'packages.plan', dryRun: true });

        const text = stdout.join('\n');
        expect(text).toContain('Available\n\n  Doctor summary:');
        expect(text).toContain('doctor completed in 0.00s\n\npackages.plan (dry run)');
        expect(text).not.toContain('\n\n\n');
    });

    it('keeps failure details visible in a failed workflow dry run', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: false,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });

        write({ ...common, kind: 'operation-started', operation: 'workflow.run', dryRun: true });
        write({ ...common, kind: 'step-started', stepId: 'workflow:example:1', step: 'project.configure', attempt: 1 });
        write({
            ...common,
            kind: 'step-failed',
            stepId: 'workflow:example:1',
            step: 'project.configure',
            exitCode: 2,
            durationMs: 1,
            error: 'Invalid post-step',
            nextAction: 'Fix the configuration.'
        });
        write({ ...common, kind: 'workflow-summary', run: 0, skipped: 0, warnings: 0, failed: 1, dryRun: true });
        write({
            ...common,
            kind: 'operation-completed',
            operation: 'workflow.run',
            exitCode: 2,
            durationMs: 1,
            dryRun: true
        });

        expect(stdout.join('\n')).toContain('Cause: Invalid post-step');
        expect(stdout.join('\n')).toContain('Next action: Fix the configuration.');
        expect(stdout.join('\n')).toContain('Workflow steps planned: 0 | skipped: 0 | warnings: 0 | failed: 1');
        expect(stdout.join('\n')).toContain('Dry run failed with exit code 2 - no changes made');
        expect(stdout.join('\n')).not.toContain('Dry run complete');
    });

    it('renders package progress as a scannable status list', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: false,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });

        write({ ...common, kind: 'operation-started', operation: 'packages.install', dryRun: false });
        write({
            ...common,
            kind: 'package-result',
            packageName: 'platform-data-model',
            ordinal: 1,
            total: 19,
            attempt: 1,
            status: 'skip',
            selectedVersion: '1.0.0.1',
            selectedVersionId: '04t-platform',
            message: 'platform-data-model: skip'
        });
        write({
            ...common,
            kind: 'progress',
            stepId: 'install:crm-platform-base',
            step: 'Install package',
            message: 'Installing crm-platform-base (15s, attempt 1/3)',
            heartbeat: true
        });
        write({
            ...common,
            kind: 'package-summary',
            total: 19,
            missing: 0,
            installed: 1,
            updated: 0,
            skipped: 18,
            higher: 0,
            failed: 0
        });

        expect(stdout).toEqual([
            'packages.install',
            '',
            '  [ 1/19] SKIP platform-data-model: skip',
            '    ... Installing crm-platform-base (15s, attempt 1/3)',
            '',
            '  PACKAGE SUMMARY',
            '    1 package changed',
            '    Total: 19 | Missing: 0 | Installed: 1 | Updated: 0 | Skipped: 18 | Higher: 0 | Failed: 0'
        ]);
    });

    it('renders a colored operation and step hierarchy for an interactive terminal', () => {
        expect(render({ color: true, verbose: false }).stdout.join('\n')).toMatchInlineSnapshot(`
          "[1;36morg.create[0m

            [36m→[0m Acquire scratch org (attempt 1)
              Creating crm-arbeidsforhold
            [33m↻[0m Acquire scratch org: retry 2/3 in 1.50s - Salesforce CLI connection reset
            [33m⚠[0m Using fallback scratch creation
            [32m✓[0m Acquire scratch org (1.25s)

          Summary: created 0 | installed 0 | updated 0 | skipped 0 | failed 0 | restored 0
          [32m✓[0m org.create completed in 2.50s"
        `);
    });

    it('renders plain text with no ANSI escapes when color is disabled', () => {
        const rendered = render({ color: false, verbose: false }).stdout.join('\n');

        expect(rendered.split('\n').slice(0, 4).join('\n')).toMatchInlineSnapshot(`
          "org.create

            -> Acquire scratch org (attempt 1)
              Creating crm-arbeidsforhold"
        `);
        expect(rendered).not.toContain('\u001b[');
    });

    it('includes sanitized diagnostic events only in verbose mode', () => {
        expect(render({ color: false, verbose: false }).stdout.join('\n')).not.toContain('sf org create');
        expect(render({ color: false, verbose: true }).stdout.join('\n')).toContain(
            '    sf org create scratch --alias crm-arbeidsforhold'
        );
    });

    it('keeps stdout data-only NDJSON in JSON mode', () => {
        const rendered = render({ color: true, verbose: true, json: true });

        expect(rendered.stderr).toEqual([]);
        expect(rendered.stdout).toHaveLength(events.length);
        expect(rendered.stdout.every((line) => JSON.parse(line))).toBe(true);
        expect(rendered.stdout.map((line) => JSON.parse(line).kind)).toEqual(events.map((event) => event.kind));
        expect(JSON.parse(rendered.stdout.at(-1) ?? '')).toMatchObject({
            kind: 'operation-completed',
            resources: { created: 0, installed: 0, updated: 0, skipped: 0, failed: 0, restored: 0 }
        });
    });

    it('renders the failed step, cause, and next action', () => {
        const stdout: string[] = [];
        const write = createEventWriter({
            color: false,
            verbose: false,
            json: false,
            output: { stdout: (line) => stdout.push(line), stderr: () => undefined }
        });

        write({
            ...common,
            kind: 'step-failed',
            stepId: 'authenticate',
            step: 'Read org access',
            exitCode: 4,
            durationMs: 40,
            error: 'No authenticated org is available',
            nextAction: 'Run sf org login web and retry.'
        });

        expect(stdout.join('\n')).toMatchInlineSnapshot(`
          "  FAILED Read org access (0.04s)
            Cause: No authenticated org is available
            Next action: Run sf org login web and retry."
        `);
    });
});
