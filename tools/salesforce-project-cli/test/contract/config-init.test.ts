import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { runCli } from '../../src/cli-app.js';

const temporaryDirectories: string[] = [];

afterEach(async () => {
    await Promise.all(
        temporaryDirectories.splice(0).map((directory) => rm(directory, { force: true, recursive: true }))
    );
});

describe('legacy config initialization', () => {
    it('separates the dry-run heading from the generated configuration without writing it', async () => {
        const projectDirectory = await mkdtemp(path.join(tmpdir(), 'sf-project-config-preview-'));
        temporaryDirectories.push(projectDirectory);
        await writeFile(
            path.join(projectDirectory, 'sfdx-project.json'),
            JSON.stringify({ packageDirectories: [{ path: 'force-app' }] })
        );
        const stdout: string[] = [];
        const runner = vi.fn();

        const exitCode = await runCli(
            ['--no-color', 'config', 'init', '--project-dir', projectDirectory, '--dry-run'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { runCommand: runner }
        );
        expect(exitCode).toBe(0);
        expect(stdout.join('\n')).toMatch(/Dry-run: would write .*:\n\n\{/);
        await expect(readFile(path.join(projectDirectory, 'sf-project.config.json'), 'utf8')).rejects.toMatchObject({
            code: 'ENOENT'
        });
        expect(runner).not.toHaveBeenCalled();
    });

    it('writes effective project settings without running Salesforce commands', async () => {
        const projectDirectory = await mkdtemp(path.join(tmpdir(), 'sf-project-config-init-'));
        temporaryDirectories.push(projectDirectory);
        await writeFile(
            path.join(projectDirectory, 'sfdx-project.json'),
            JSON.stringify({ packageDirectories: [{ path: 'force-app' }] })
        );
        const runner = vi.fn(async () => ({
            executable: 'sf',
            arguments: [],
            exitCode: 0,
            stdout: '{"result":[]}',
            stderr: '',
            durationMs: 0,
            failed: false,
            timedOut: false,
            canceled: false,
            attempts: 1
        }));

        const exitCode = await runCli(
            [
                'compat',
                'scratch-org',
                '--project-dir',
                projectDirectory,
                '--init-config',
                '--alias',
                'local-scratch',
                '--community-name',
                'Aa-registeret'
            ],
            { stdout: () => undefined, stderr: () => undefined },
            { runCommand: runner }
        );

        expect(exitCode).toBe(0);
        expect(runner).not.toHaveBeenCalled();
        await expect(readFile(path.join(projectDirectory, 'sf-project.config.json'), 'utf8')).resolves.toContain(
            '"defaultOrgAlias": "local-scratch"'
        );
        await expect(readFile(path.join(projectDirectory, 'sf-project.config.json'), 'utf8')).resolves.toContain(
            '"communityName": "Aa-registeret"'
        );
        const initializedConfiguration = JSON.parse(
            await readFile(path.join(projectDirectory, 'sf-project.config.json'), 'utf8')
        );
        expect(initializedConfiguration.workflows['scratch-setup']).toEqual([
            { type: 'org.create' },
            { type: 'packages.install' },
            { type: 'project.configure' }
        ]);

        const compatibilityStderr: string[] = [];
        const compatibilityExitCode = await runCli(
            ['compat', 'scratch-org', '--project-dir', projectDirectory, '--dry-run'],
            { stdout: () => undefined, stderr: (line) => compatibilityStderr.push(line) },
            { runCommand: runner, environment: { ORG_ALIAS: 'local-scratch' } }
        );
        expect(compatibilityStderr).toEqual([]);
        expect(compatibilityExitCode).toBe(0);
    });
});
