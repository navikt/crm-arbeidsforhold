import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { runCli } from '../../src/cli-app.js';
import type { CommandRequest, CommandResult } from '../../src/infrastructure/command-runner.js';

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
