import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import { runCli } from '../../src/cli-app.js';
import { EXIT_CODES } from '../../src/domain/events.js';

const temporaryDirectories: string[] = [];
const output = { stdout: () => undefined, stderr: () => undefined };

afterEach(async () => {
    await Promise.all(
        temporaryDirectories.splice(0).map((directory) => rm(directory, { force: true, recursive: true }))
    );
});

describe('CLI exit codes', () => {
    it.each(['--help', 'help'])('shows compatibility help for the legacy launcher when given %s', async (argument) => {
        const stdout: string[] = [];
        const stderr: string[] = [];

        await expect(
            runCli(['compat', 'scratch-org', argument], {
                stdout: (line) => stdout.push(line),
                stderr: (line) => stderr.push(line)
            })
        ).resolves.toBe(EXIT_CODES.SUCCESS);

        const help = stdout.join('\n');
        expect(help).toContain('Usage: create-scratch-org [options]');
        expect(help).toContain('--refresh-dependency-sources');
        expect(help).toContain('--init-config');
        expect(help).toContain('--coverage-check');
        expect(help).toContain('--plan-file <path>');
        expect(help).toContain('--no-fallback-to-create');
        expect(help).toContain('--keychain-service <service>');
        expect(help).toContain('--keychain-account <account>');
        expect(help).toContain('--skip-version-check is not supported');
        expect(help).not.toContain(
            '--keychain-service, --keychain-account, and --skip-version-check are not supported'
        );
        expect(help).toContain('sf-project --help');
        expect(help).not.toContain('Commands:');
        expect(stderr).toEqual([]);
    });

    it('returns invalid-input for an unknown command', async () => {
        await expect(runCli(['unknown-command'], output)).resolves.toBe(EXIT_CODES.INVALID_INPUT_OR_CONFIG);
    });

    it('returns invalid-input for malformed project configuration', async () => {
        const projectDirectory = await mkdtemp(path.join(tmpdir(), 'sf-project-invalid-config-'));
        temporaryDirectories.push(projectDirectory);
        await writeFile(path.join(projectDirectory, 'sfdx-project.json'), '{ invalid json');

        await expect(runCli(['dependencies', 'clear', '--project-dir', projectDirectory], output)).resolves.toBe(
            EXIT_CODES.INVALID_INPUT_OR_CONFIG
        );
    });

    it('returns missing-prerequisite when the Salesforce project file is absent', async () => {
        const projectDirectory = await mkdtemp(path.join(tmpdir(), 'sf-project-missing-project-'));
        temporaryDirectories.push(projectDirectory);

        await expect(runCli(['dependencies', 'clear', '--project-dir', projectDirectory], output)).resolves.toBe(
            EXIT_CODES.MISSING_PREREQUISITE
        );
    });
});
