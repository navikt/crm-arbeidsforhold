import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { runCli } from '../../src/cli-app.js';

const temporaryDirectories: string[] = [];

afterEach(async () => {
    await Promise.all(
        temporaryDirectories.splice(0).map((directory) => rm(directory, { recursive: true, force: true }))
    );
});

async function createProject(workflows: Record<string, unknown[]>): Promise<string> {
    const directory = await mkdtemp(path.join(tmpdir(), 'sf-project-workflow-list-'));
    temporaryDirectories.push(directory);
    await writeFile(
        path.join(directory, 'sfdx-project.json'),
        JSON.stringify({ packageDirectories: [{ path: 'force-app' }] })
    );
    await writeFile(
        path.join(directory, 'sf-project.config.json'),
        JSON.stringify({ postSteps: ['deploy'], workflows })
    );
    return directory;
}

describe('workflow list descriptions', () => {
    it('ignores project configuration when --no-config is supplied', async () => {
        const directory = await createProject({ setup: [{ type: 'org.create' }] });
        const stdout: string[] = [];
        const result = await runCli(['--no-config', 'workflow', 'list', '--project-dir', directory, '--json'], {
            stdout: (line) => stdout.push(line),
            stderr: () => undefined
        });
        expect(result).toBe(0);
        expect(JSON.parse(stdout[0] ?? '')).toEqual({ workflows: [] });
    });

    it('uses the shared heading style for human output but never JSON', async () => {
        const directory = await createProject({ setup: [{ type: 'org.create' }] });
        const stdout: string[] = [];
        const output = { stdout: (line: string) => stdout.push(line), stderr: () => undefined };

        expect(await runCli(['--color', 'workflow', 'list', '--project-dir', directory], output)).toBe(0);
        expect(stdout.join('\n')).toContain('\u001b[1;36mConfigured workflows:\u001b[0m');
        expect(stdout.join('\n')).toContain('- Creates or acquires a scratch org');
        expect(stdout.join('\n')).toContain('\u001b[1;36mCreate a workflow\u001b[0m\n\n  Add an entry');
        expect(stdout.join('\n')).toContain('\u001b[1;36mSupported steps:\u001b[0m\n\n  org.create');

        stdout.length = 0;
        const terminal = { ...output, isTTY: true };
        expect(await runCli(['workflow', 'list', '--project-dir', directory], terminal)).toBe(0);
        expect(stdout.join('\n')).toContain('\u001b[1;36mConfigured workflows:\u001b[0m');

        stdout.length = 0;
        expect(await runCli(['--no-color', 'workflow', 'list', '--project-dir', directory], terminal)).toBe(0);
        expect(stdout.join('\n')).not.toContain('\u001b[');

        stdout.length = 0;
        expect(await runCli(['--color', 'workflow', 'list', '--project-dir', directory, '--json'], output)).toBe(0);
        expect(stdout.join('\n')).not.toContain('\u001b[');
        expect(JSON.parse(stdout[0] ?? '')).toEqual({
            workflows: [{ name: 'setup', steps: [{ type: 'org.create' }] }]
        });
    });

    it('explains explicit options, destructive steps, and local dependency refresh', async () => {
        const directory = await createProject({
            'deploy-only': [{ type: 'project.configure', postSteps: ['deploy'], skipPackages: true, fullDeploy: true }],
            replace: [{ type: 'org.replace' }],
            refresh: [{ type: 'dependencies.refresh' }]
        });
        const stdout: string[] = [];
        const stderr: string[] = [];
        const runner = vi.fn(async () => {
            throw new Error('Workflow listing must not run Salesforce commands');
        });

        const code = await runCli(
            ['workflow', 'list', '--project-dir', directory],
            { stdout: (line) => stdout.push(line), stderr: (line) => stderr.push(line) },
            { runCommand: runner }
        );

        const text = stdout.join('\n');
        expect(code).toBe(0);
        expect(stderr).toEqual([]);
        expect(text).toContain('----------------------------------------');
        expect(text).toContain('Post-steps: deploy (set by workflow)');
        expect(text).toContain('Packages: skipped (set by workflow)');
        expect(text).toContain('Full deploy: enabled (set by workflow)');
        expect(text).toContain('Deploy uses --ignore-conflicts and resets source tracking afterward');
        expect(text).toContain('Full deploy deletes local source tracking before deploying');
        expect(text).toContain('Deletes and recreates the target scratch org');
        expect(text).toContain('Clears and retrieves local dependency sources; does not create or delete an org');
        expect(runner).not.toHaveBeenCalled();
    });

    it('distinguishes configured defaults from explicit settings and explains the example', async () => {
        const directory = await createProject({
            default: [{ type: 'project.configure' }],
            explicit: [{ type: 'project.configure', postSteps: [], skipPackages: false, fullDeploy: false }]
        });
        const stdout: string[] = [];
        const code = await runCli(['workflow', 'list', '--project-dir', directory], {
            stdout: (line) => stdout.push(line),
            stderr: () => undefined
        });

        const text = stdout.join('\n');
        expect(code).toBe(0);
        expect(text).toContain('Post-steps: deploy (project default; can be overridden)');
        expect(text).toContain('Packages: installed or updated (default; can be overridden)');
        expect(text).toContain('Post-steps: none (set by workflow)');
        expect(text).toContain('Packages: installed or updated (set by workflow)');
        expect(text).toContain('Full deploy: disabled (set by workflow)');
        expect(text).toContain('skipPackages: true skips package installation');
    });
});
