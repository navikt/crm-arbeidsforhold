import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { runCli } from '../../src/cli-app.js';
import { loadProjectConfiguration } from '../../src/domain/config.js';
import type { CommandRequest, CommandResult } from '../../src/infrastructure/command-runner.js';
import { createMockCommandRunner } from '../../src/infrastructure/mock-command-runner.js';

const temporaryDirectories: string[] = [];

afterEach(async () => {
    await Promise.all(
        temporaryDirectories.splice(0).map((directory) => rm(directory, { force: true, recursive: true }))
    );
});

async function createProject(workflows: Record<string, unknown[]>): Promise<string> {
    const projectDirectory = await mkdtemp(path.join(tmpdir(), 'sf-project-workflow-'));
    temporaryDirectories.push(projectDirectory);
    await writeFile(
        path.join(projectDirectory, 'sfdx-project.json'),
        JSON.stringify({ packageDirectories: [{ path: 'force-app' }] })
    );
    await writeFile(
        path.join(projectDirectory, 'sf-project.config.json'),
        JSON.stringify({
            defaultOrgAlias: 'configured-org',
            postSteps: ['deploy'],
            workflows
        })
    );
    return projectDirectory;
}

function successfulResult(request: CommandRequest, result: unknown = {}): CommandResult {
    return {
        executable: request.executable,
        arguments: [...(request.arguments ?? [])],
        exitCode: 0,
        stdout: JSON.stringify({ status: 0, result }),
        stderr: '',
        durationMs: 1,
        failed: false,
        timedOut: false,
        canceled: false,
        attempts: 1
    };
}

describe('configured workflow', () => {
    it('ends the JSON event stream when a workflow command throws', async () => {
        const projectDirectory = await createProject({ setup: [{ type: 'org.create' }] });
        const stdout: string[] = [];
        const stderr: string[] = [];
        const exitCode = await runCli(
            ['workflow', 'run', 'setup', '--project-dir', projectDirectory, '--json'],
            { stdout: (line) => stdout.push(line), stderr: (line) => stderr.push(line) },
            {
                runCommand: async () => {
                    throw new Error('Simulated command failure');
                }
            }
        );
        const events = stdout.map((line) => JSON.parse(line));
        expect(exitCode).not.toBe(0);
        expect(events).toContainEqual(
            expect.objectContaining({ kind: 'step-failed', error: 'Simulated command failure' })
        );
        expect(events.at(-1)).toMatchObject({ kind: 'operation-completed' });
    });

    it('reports partial completion if an exception follows an earlier successful workflow step', async () => {
        const projectDirectory = await createProject({
            setup: [{ type: 'org.create' }, { type: 'project.configure' }]
        });
        const stdout: string[] = [];
        const exitCode = await runCli(
            ['workflow', 'run', 'setup', '--project-dir', projectDirectory, '--json'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            {
                runCommand: async (request) => {
                    if (request.arguments?.[0] === 'org' && request.arguments[1] === 'display') {
                        throw new Error('Simulated inspection failure');
                    }
                    return successfulResult(request);
                }
            }
        );
        const events = stdout.map((line) => JSON.parse(line));
        expect(exitCode).toBe(5);
        expect(events).toContainEqual(expect.objectContaining({ kind: 'workflow-summary', run: 1, failed: 1 }));
        expect(events.at(-1)).toMatchObject({ kind: 'operation-completed', exitCode: 5 });
    });

    it('reports partial completion when a later package in the same step needs a key', async () => {
        const projectDirectory = await createProject({ setup: [{ type: 'packages.install' }] });
        await writeFile(
            path.join(projectDirectory, 'sfdx-project.json'),
            JSON.stringify({
                packageDirectories: [
                    {
                        path: 'force-app',
                        dependencies: [
                            { package: 'first', versionNumber: '1.0.0.LATEST' },
                            { package: 'second', versionNumber: '1.0.0.LATEST' }
                        ]
                    },
                    { path: 'first' },
                    { path: 'second' }
                ],
                packageAliases: { first: '0Ho-first', second: '0Ho-second' },
                packageKeyConfig: { first: false }
            })
        );
        const runner = createMockCommandRunner(await loadProjectConfiguration(projectDirectory));
        const stdout: string[] = [];
        const exitCode = await runCli(
            ['workflow', 'run', 'setup', '--project-dir', projectDirectory, '--json'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { runCommand: runner, environment: {} }
        );
        const events = stdout.map((line) => JSON.parse(line));
        expect(exitCode).toBe(5);
        expect(events).toContainEqual(
            expect.objectContaining({ kind: 'package-result', packageName: 'first', status: 'installed' })
        );
        expect(events).toContainEqual(
            expect.objectContaining({ kind: 'step-failed', error: expect.stringContaining('PACKAGE_INSTALL_KEY') })
        );
        expect(events.at(-1)).toMatchObject({
            kind: 'operation-completed',
            exitCode: 5,
            resources: { installed: 1, failed: 1 }
        });
    });

    it('redacts a configured installation key from workflow errors', async () => {
        const projectDirectory = await createProject({ setup: [{ type: 'org.create' }] });
        const stdout: string[] = [];
        await runCli(
            ['workflow', 'run', 'setup', '--project-dir', projectDirectory, '--json'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            {
                runCommand: async () => {
                    throw new Error('Failure: fixture-secret');
                },
                environment: { PACKAGE_INSTALL_KEY: 'fixture-secret' }
            }
        );
        expect(stdout.join('\n')).not.toContain('fixture-secret');
        expect(stdout.join('\n')).toContain('[REDACTED]');
    });

    it('shows distinct planned steps and summaries without claiming changes in a dry run', async () => {
        const projectDirectory = await createProject({
            'scratch-setup': [{ type: 'org.create' }, { type: 'project.configure' }]
        });
        const runner = vi.fn(async (request: CommandRequest) => successfulResult(request));
        const stdout: string[] = [];

        const exitCode = await runCli(
            ['workflow', 'run', 'scratch-setup', '--project-dir', projectDirectory, '--dry-run'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { runCommand: runner }
        );

        const rendered = stdout.join('\n');
        expect(exitCode).toBe(0);
        expect(rendered).toContain('DRY RUN - no changes will be made');
        expect(rendered).toContain('Step 1: org.create');
        expect(rendered).toContain('Step 2: project.configure');
        expect(rendered).toContain('Target: configured-org (create, planned)');
        expect(rendered).toContain('PLAN deploy');
        expect(rendered).not.toContain('deploy: run - Would run deploy');
        expect(rendered).toContain('Post-steps planned:');
        expect(rendered).toContain('Workflow steps planned:');
        expect(rendered).toContain('Dry run complete - no changes made');
        expect(rendered).not.toContain('Summary: created 1');
        expect(runner).not.toHaveBeenCalled();
    });

    it('runs configured operations in order through application services', async () => {
        const projectDirectory = await createProject({
            'scratch-setup': [{ type: 'org.create' }, { type: 'project.configure' }]
        });
        const requests: CommandRequest[] = [];
        const runner = vi.fn(async (request: CommandRequest) => {
            requests.push(request);
            if (request.arguments?.[0] === 'org' && request.arguments[1] === 'display') {
                return successfulResult(request, {
                    alias: 'configured-org',
                    orgType: 'Scratch Org',
                    instanceUrl: 'https://example.scratch.my.salesforce.com',
                    connectedStatus: 'Connected'
                });
            }
            if (request.arguments?.[0] === 'package' && request.arguments[1] === 'installed') {
                return successfulResult(request, []);
            }
            return successfulResult(request);
        });
        const stdout: string[] = [];

        const exitCode = await runCli(
            ['workflow', 'run', 'scratch-setup', '--project-dir', projectDirectory, '--json'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { runCommand: runner }
        );

        expect(exitCode).toBe(0);
        expect(requests.map((request) => request.arguments?.slice(0, 2))).toEqual([
            ['org', 'list'],
            ['org', 'create'],
            ['org', 'display'],
            ['config', 'get'],
            ['package', 'installed'],
            ['project', 'deploy'],
            ['project', 'reset']
        ]);
        const events = stdout.map((line) => JSON.parse(line) as Record<string, unknown>);
        expect(
            events
                .filter(
                    (event) =>
                        event.kind === 'step-started' && String(event.stepId).startsWith('workflow:scratch-setup:')
                )
                .map((event) => event.step)
        ).toEqual(['org.create', 'project.configure']);
        expect(events).toContainEqual(expect.objectContaining({ kind: 'workflow-summary', run: 2, failed: 0 }));
    });

    it('does not execute destructive workflow steps without --yes', async () => {
        const projectDirectory = await createProject({ replace: [{ type: 'org.replace' }] });
        const runner = vi.fn(async (request: CommandRequest) => successfulResult(request));

        const exitCode = await runCli(
            ['workflow', 'run', 'replace', '--project-dir', projectDirectory],
            { stdout: () => undefined, stderr: () => undefined },
            { runCommand: runner }
        );

        expect(exitCode).toBe(2);
        expect(runner).not.toHaveBeenCalled();
    });

    it('requires an explicit target when a workflow contains org replacement', async () => {
        const projectDirectory = await createProject({ replace: [{ type: 'org.replace' }] });
        const runner = vi.fn(async (request: CommandRequest) => successfulResult(request));

        const exitCode = await runCli(
            ['workflow', 'run', 'replace', '--project-dir', projectDirectory, '--yes'],
            { stdout: () => undefined, stderr: () => undefined },
            { runCommand: runner }
        );

        expect(exitCode).toBe(2);
        expect(runner).not.toHaveBeenCalled();
    });

    it('checks a dependency-refresh target is a scratch org before changing local sources', async () => {
        const projectDirectory = await createProject({ refresh: [{ type: 'dependencies.refresh' }] });
        const requests: CommandRequest[] = [];
        const runner = vi.fn(async (request: CommandRequest) => {
            requests.push(request);
            if (request.arguments?.[0] === 'org' && request.arguments[1] === 'display') {
                return successfulResult(request, {
                    alias: 'configured-org',
                    orgType: 'Production',
                    instanceUrl: 'https://example.salesforce.com',
                    connectedStatus: 'Connected'
                });
            }
            return successfulResult(request);
        });

        const exitCode = await runCli(
            ['workflow', 'run', 'refresh', '--project-dir', projectDirectory],
            { stdout: () => undefined, stderr: () => undefined },
            { runCommand: runner }
        );

        expect(exitCode).toBe(2);
        expect(requests.some((request) => request.arguments?.includes('retrieve'))).toBe(false);
    });

    it('does not execute workflow steps in dry-run mode', async () => {
        const projectDirectory = await createProject({
            'scratch-setup': [{ type: 'org.create' }, { type: 'project.configure' }]
        });
        const runner = vi.fn(async (request: CommandRequest) => successfulResult(request));
        const stdout: string[] = [];

        const exitCode = await runCli(
            ['workflow', 'run', 'scratch-setup', '--project-dir', projectDirectory, '--dry-run', '--json'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { runCommand: runner }
        );

        expect(exitCode).toBe(0);
        expect(runner).not.toHaveBeenCalled();
        expect(stdout.map((line) => JSON.parse(line))).toEqual(
            expect.arrayContaining([
                expect.objectContaining({ kind: 'workflow-summary', run: 2, failed: 0, dryRun: true })
            ])
        );
    });
});

describe('configured workflow list', () => {
    it('describes both list and run in workflow help', async () => {
        const stdout: string[] = [];
        const exitCode = await runCli(['workflow', '--help'], {
            stdout: (line) => stdout.push(line),
            stderr: () => undefined
        });

        expect(exitCode).toBe(0);
        expect(stdout.join('\n')).toMatch(/list \[options\].*List/);
        expect(stdout.join('\n')).toMatch(/run \[options\] <name>.*Run/);
    });

    it('lists configured workflow names and steps and explains how to add one without invoking Salesforce', async () => {
        const projectDirectory = await createProject({
            'scratch-setup': [{ type: 'org.create' }, { type: 'project.configure' }],
            'refresh-dependencies': [{ type: 'dependencies.refresh' }]
        });
        const output: string[] = [];
        const runner = vi.fn(async (request: CommandRequest) => successfulResult(request));

        const exitCode = await runCli(
            ['workflow', 'list', '--project-dir', projectDirectory],
            { stdout: (line) => output.push(line), stderr: () => undefined },
            { runCommand: runner }
        );

        expect(exitCode).toBe(0);
        expect(output.join('\n')).toContain('scratch-setup');
        expect(output.join('\n')).toContain('1. org.create');
        expect(output.join('\n')).toContain('2. project.configure');
        expect(output.join('\n')).toContain('refresh-dependencies');
        expect(output.join('\n')).toContain('"my-workflow"');
        expect(output.join('\n')).toContain('sf-project workflow run my-workflow --dry-run');
        expect(runner).not.toHaveBeenCalled();
    });

    it('emits configured workflow definitions as one JSON document', async () => {
        const projectDirectory = await createProject({
            'scratch-setup': [{ type: 'org.create' }, { type: 'project.configure' }]
        });
        const output: string[] = [];
        const runner = vi.fn(async (request: CommandRequest) => successfulResult(request));

        const exitCode = await runCli(
            ['workflow', 'list', '--project-dir', projectDirectory, '--json'],
            { stdout: (line) => output.push(line), stderr: () => undefined },
            { runCommand: runner }
        );

        expect(exitCode).toBe(0);
        expect(output).toHaveLength(1);
        expect(JSON.parse(output[0] ?? '')).toEqual({
            workflows: [
                {
                    name: 'scratch-setup',
                    steps: [{ type: 'org.create' }, { type: 'project.configure' }]
                }
            ]
        });
        expect(runner).not.toHaveBeenCalled();
    });

    it('shows how to add a workflow when none are configured', async () => {
        const projectDirectory = await createProject({});
        const output: string[] = [];

        const exitCode = await runCli(['workflow', 'list', '--project-dir', projectDirectory], {
            stdout: (line) => output.push(line),
            stderr: () => undefined
        });

        expect(exitCode).toBe(0);
        expect(output.join('\n')).toContain('No configured workflows');
        expect(output.join('\n')).toContain('sf-project.config.json');
        expect(output.join('\n')).toContain('Supported steps:');
    });
});
