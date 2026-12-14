import { mkdtemp, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { runCli } from '../../src/cli-app.js';
import { loadProjectConfiguration } from '../../src/domain/config.js';
import { createMockCommandRunner } from '../../src/infrastructure/mock-command-runner.js';
import * as packageInstallKey from '../../src/infrastructure/package-install-key.js';
import type { StartedWebServer, StartWebServerOptions } from '../../src/web/server.js';

const temporaryDirectories: string[] = [];

afterEach(async () => {
    const { rm } = await import('node:fs/promises');
    await Promise.all(
        temporaryDirectories.splice(0).map((directory) => rm(directory, { force: true, recursive: true }))
    );
});

describe('web start', () => {
    it('passes explicit Keychain options to dashboard package operations', async () => {
        const projectDirectory = await mkdtemp(path.join(tmpdir(), 'sf-project-web-key-'));
        temporaryDirectories.push(projectDirectory);
        await writeFile(
            path.join(projectDirectory, 'sfdx-project.json'),
            JSON.stringify({
                packageDirectories: [
                    { path: 'force-app', dependencies: [{ package: 'fixture', versionNumber: '1.0.0.LATEST' }] },
                    { path: 'fixture' }
                ],
                packageAliases: { fixture: '0Ho-fixture' }
            })
        );
        const resolver = vi.spyOn(packageInstallKey, 'resolvePackageInstallKey').mockResolvedValue('fixture-key');
        const start = vi.fn(async (options: StartWebServerOptions): Promise<StartedWebServer> => {
            const result = await options.facade.execute(
                { operationId: 'fixture', command: 'packages.install', payload: { targetOrg: 'mock-org' } },
                () => undefined
            );
            expect(result).toBe(0);
            return {
                server: {} as never,
                sessionToken: 'c'.repeat(64),
                url: 'http://127.0.0.1:4312',
                subscriberCount: () => 0,
                close: async () => undefined
            };
        });
        try {
            expect(
                await runCli(
                    ['--keychain-service', 'fixture-service', 'web', 'start', '--project-dir', projectDirectory],
                    { stdout: () => undefined, stderr: () => undefined },
                    {
                        startWebServer: start,
                        environment: {},
                        runCommand: createMockCommandRunner(await loadProjectConfiguration(projectDirectory))
                    }
                )
            ).toBe(0);
            expect(resolver).toHaveBeenCalledWith(
                expect.objectContaining({ keychain: { service: 'fixture-service' } })
            );
        } finally {
            resolver.mockRestore();
        }
    });

    it('starts on the configured loopback port without logging the session token', async () => {
        const projectDirectory = await mkdtemp(path.join(tmpdir(), 'sf-project-web-'));
        temporaryDirectories.push(projectDirectory);
        await writeFile(
            path.join(projectDirectory, 'sfdx-project.json'),
            JSON.stringify({ packageDirectories: [{ path: 'force-app' }] })
        );
        const sessionToken = 'a'.repeat(64);
        const start = vi.fn(async (): Promise<StartedWebServer> => ({
            server: {} as never,
            sessionToken,
            url: 'http://127.0.0.1:4310',
            subscriberCount: () => 0,
            close: async () => undefined
        }));
        const stdout: string[] = [];
        const stderr: string[] = [];

        const exitCode = await runCli(
            ['web', 'start', '--project-dir', projectDirectory, '--port', '4310'],
            {
                stdout: (line) => stdout.push(line),
                stderr: (line) => stderr.push(line)
            },
            { startWebServer: start }
        );

        expect(exitCode).toBe(0);
        expect(start).toHaveBeenCalledWith(
            expect.objectContaining({ host: '127.0.0.1', port: 4310, facade: expect.any(Object) })
        );
        expect(stdout).toEqual(['Web server listening at http://127.0.0.1:4310']);
        expect(JSON.stringify({ stdout, stderr })).not.toContain(sessionToken);
    });

    it('rejects an invalid port before starting the server', async () => {
        const start = vi.fn();
        const stderr: string[] = [];

        const exitCode = await runCli(
            ['web', 'start', '--port', '70000'],
            { stdout: () => undefined, stderr: (line) => stderr.push(line) },
            { startWebServer: start }
        );

        expect(exitCode).toBe(2);
        expect(start).not.toHaveBeenCalled();
        expect(stderr.join('\n')).toContain('--port');
    });

    it('renders served operation events to the terminal as they are published', async () => {
        const projectDirectory = await mkdtemp(path.join(tmpdir(), 'sf-project-web-'));
        temporaryDirectories.push(projectDirectory);
        await writeFile(
            path.join(projectDirectory, 'sfdx-project.json'),
            JSON.stringify({ packageDirectories: [{ path: 'force-app' }] })
        );
        const start = vi.fn(async (options: StartWebServerOptions): Promise<StartedWebServer> => {
            options.onEvent?.({
                kind: 'operation-started',
                operationId: 'operation-1',
                timestamp: '2026-09-13T00:00:00.000Z',
                operation: 'org.create',
                dryRun: false
            });
            return {
                server: {} as never,
                sessionToken: 'b'.repeat(64),
                url: 'http://127.0.0.1:4311',
                subscriberCount: () => 0,
                close: async () => undefined
            };
        });
        const stdout: string[] = [];

        const exitCode = await runCli(
            ['web', 'start', '--project-dir', projectDirectory, '--port', '4311'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { startWebServer: start }
        );

        expect(exitCode).toBe(0);
        expect(stdout).toContain('org.create');
    });
});
