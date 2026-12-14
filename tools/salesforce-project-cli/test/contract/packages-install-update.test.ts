import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { runCli } from '../../src/cli-app.js';
import { loadProjectConfiguration } from '../../src/domain/config.js';
import * as packageInstallKey from '../../src/infrastructure/package-install-key.js';
import type { CommandRequest, CommandResult } from '../../src/infrastructure/command-runner.js';
import { createMockCommandRunner } from '../../src/infrastructure/mock-command-runner.js';

const temporaryDirectories: string[] = [];

afterEach(async () => {
    await Promise.all(
        temporaryDirectories.splice(0).map((directory) => rm(directory, { force: true, recursive: true }))
    );
});

async function createProject(): Promise<string> {
    const projectDirectory = await mkdtemp(path.join(tmpdir(), 'sf-project-packages-'));
    temporaryDirectories.push(projectDirectory);
    await writeFile(
        path.join(projectDirectory, 'sfdx-project.json'),
        JSON.stringify({
            packageDirectories: [
                {
                    path: 'force-app',
                    dependencies: [
                        { package: 'keyless', versionNumber: '1.0.0.LATEST' },
                        { package: 'protected', versionNumber: '2.0.0.LATEST' }
                    ]
                },
                { path: 'keyless' },
                { path: 'protected' }
            ],
            packageAliases: { keyless: '0Ho-keyless', protected: '0Ho-protected' },
            packageKeyConfig: { keyless: false }
        })
    );
    await writeFile(
        path.join(projectDirectory, 'sf-project.config.json'),
        JSON.stringify({
            schemaVersion: 1,
            packageInstallKeyEnvironmentVariable: 'TEST_PACKAGE_KEY'
        })
    );
    return projectDirectory;
}

function commandResult(
    request: CommandRequest,
    payload: unknown,
    overrides: Partial<CommandResult> = {}
): CommandResult {
    return {
        executable: request.executable,
        arguments: [...(request.arguments ?? [])],
        exitCode: 0,
        stdout: JSON.stringify({ status: 0, result: payload }),
        stderr: '',
        durationMs: 1,
        failed: false,
        timedOut: false,
        canceled: false,
        attempts: 1,
        ...overrides
    };
}

function released(packageName: string, versionNumber: string, id: string) {
    const [MajorVersion, MinorVersion, PatchVersion, BuildNumber] = versionNumber.split('.').map(Number);
    return {
        PackageName: packageName,
        MajorVersion,
        MinorVersion,
        PatchVersion,
        BuildNumber,
        SubscriberPackageVersionId: id
    };
}

function createRunner(installed: unknown[] = []) {
    const requests: CommandRequest[] = [];
    const runner = vi.fn(async (request: CommandRequest) => {
        requests.push(request);
        if (request.arguments?.[1] === 'installed') {
            return commandResult(request, installed);
        }
        if (request.arguments?.[1] === 'display') {
            return commandResult(request, {
                alias: 'scratch-org',
                username: 'scratch@example.test',
                orgId: '00D000000000001',
                orgType: 'scratch',
                connectedStatus: 'Connected',
                instanceUrl: 'https://example.scratch.my.salesforce.com'
            });
        }
        if (request.arguments?.[1] === 'version') {
            const alias = request.arguments[4];
            return commandResult(
                request,
                alias === '0Ho-keyless'
                    ? [
                          released('keyless', '1.0.0.3', '04t-keyless'),
                          released('keyless', '1.1.0.1', '04t-keyless-latest')
                      ]
                    : [
                          released('protected', '2.0.0.4', '04t-protected'),
                          released('protected', '2.1.0.1', '04t-protected-latest')
                      ]
            );
        }
        if (request.arguments?.[1] === 'install' && request.arguments?.[2] === 'report') {
            return commandResult(request, { Status: 'SUCCESS' });
        }
        if (request.arguments?.[1] === 'install') {
            return commandResult(request, { Id: '0Hf-install-request', Status: 'IN_PROGRESS' });
        }
        return commandResult(request, {});
    });
    return { requests, runner };
}

describe('packages install and update', () => {
    it('resolves a configured Keychain key only for a protected package that needs installation', async () => {
        const projectDirectory = await createProject();
        await writeFile(
            path.join(projectDirectory, 'sf-project.config.json'),
            JSON.stringify({
                packageInstallKeyEnvironmentVariable: 'TEST_PACKAGE_KEY',
                packageInstallKeychain: { service: 'fixture-service', account: 'fixture-account' }
            })
        );
        const { requests, runner } = createRunner();
        const resolver = vi.spyOn(packageInstallKey, 'resolvePackageInstallKey').mockResolvedValue('fixture-key');

        try {
            const exitCode = await runCli(
                ['packages', 'install', '--project-dir', projectDirectory, '--target-org', 'scratch-org', '--json'],
                { stdout: () => undefined, stderr: () => undefined },
                { runCommand: runner, environment: {} }
            );
            expect(exitCode).toBe(0);
            expect(resolver).toHaveBeenCalledOnce();
            expect(resolver).toHaveBeenCalledWith(
                expect.objectContaining({ keychain: { service: 'fixture-service', account: 'fixture-account' } })
            );
            const protectedRequest = requests.find((request) => request.arguments?.includes('04t-protected'));
            expect(protectedRequest?.secretValues).toEqual(['fixture-key']);
        } finally {
            resolver.mockRestore();
        }
    });

    it('redacts a resolved key from install errors and retry events', async () => {
        const projectDirectory = await createProject();
        const { runner } = createRunner();
        const resolver = vi.spyOn(packageInstallKey, 'resolvePackageInstallKey').mockResolvedValue('fixture-key');
        const stdout: string[] = [];
        const stderr: string[] = [];
        const failingRunner = async (request: CommandRequest): Promise<CommandResult> => {
            if (request.arguments?.includes('04t-protected')) {
                const failed = commandResult(request, {}, { failed: true, exitCode: 1, stderr: 'fixture-key' });
                request.retry?.onRetry?.(failed, 2, 0);
                return failed;
            }
            return runner(request);
        };
        try {
            const exitCode = await runCli(
                ['packages', 'install', '--project-dir', projectDirectory, '--target-org', 'scratch-org', '--json'],
                { stdout: (line) => stdout.push(line), stderr: (line) => stderr.push(line) },
                { runCommand: failingRunner, environment: {} }
            );
            expect(exitCode).toBe(5);
            expect([...stdout, ...stderr].join('\n')).not.toContain('fixture-key');
        } finally {
            resolver.mockRestore();
        }
    });

    it('uses the opt-in key provider in named workflows but never during their dry run', async () => {
        const projectDirectory = await createProject();
        await writeFile(
            path.join(projectDirectory, 'sf-project.config.json'),
            JSON.stringify({
                packageInstallKeyEnvironmentVariable: 'TEST_PACKAGE_KEY',
                packageInstallKeychain: { service: 'fixture-service' },
                workflows: { 'packages-only': [{ type: 'packages.update' }] }
            })
        );
        const { runner } = createRunner();
        const resolver = vi.spyOn(packageInstallKey, 'resolvePackageInstallKey').mockResolvedValue('fixture-key');
        const output = { stdout: () => undefined, stderr: () => undefined };
        try {
            const arguments_ = [
                'workflow',
                'run',
                'packages-only',
                '--project-dir',
                projectDirectory,
                '--target-org',
                'scratch-org',
                '--json'
            ];
            expect(await runCli([...arguments_, '--dry-run'], output, { runCommand: runner, environment: {} })).toBe(0);
            expect(resolver).not.toHaveBeenCalled();
            expect(await runCli(arguments_, output, { runCommand: runner, environment: {} })).toBe(0);
            expect(resolver).toHaveBeenCalledOnce();
        } finally {
            resolver.mockRestore();
        }
    });

    it('never accesses Keychain when package operations use mock fixtures', async () => {
        const projectDirectory = await createProject();
        await writeFile(
            path.join(projectDirectory, 'sf-project.config.json'),
            JSON.stringify({
                packageInstallKeyEnvironmentVariable: 'TEST_PACKAGE_KEY',
                packageInstallKeychain: { service: 'fixture-service' }
            })
        );
        const resolver = vi.spyOn(packageInstallKey, 'resolvePackageInstallKey').mockResolvedValue(undefined);
        try {
            const exitCode = await runCli(
                ['packages', 'install', '--project-dir', projectDirectory, '--mock', '--json'],
                { stdout: () => undefined, stderr: () => undefined },
                { environment: {} }
            );
            expect(exitCode).toBe(5);
            expect(resolver).toHaveBeenCalledOnce();
            expect(resolver).toHaveBeenCalledWith(expect.not.objectContaining({ keychain: expect.anything() }));
        } finally {
            resolver.mockRestore();
        }
    });

    it('applies explicit legacy Keychain selection to the package operation', async () => {
        const projectDirectory = await createProject();
        const { runner } = createRunner();
        const resolver = vi.spyOn(packageInstallKey, 'resolvePackageInstallKey').mockResolvedValue('fixture-key');
        try {
            const exitCode = await runCli(
                [
                    'compat',
                    'scratch-org',
                    '--update-packages',
                    '--project-dir',
                    projectDirectory,
                    '--alias',
                    'scratch-org',
                    '--keychain-service',
                    'fixture-service',
                    '--keychain-account',
                    'fixture-account'
                ],
                { stdout: () => undefined, stderr: () => undefined },
                { runCommand: runner, environment: {} }
            );
            expect(exitCode).toBe(0);
            expect(resolver).toHaveBeenCalledWith(
                expect.objectContaining({ keychain: { service: 'fixture-service', account: 'fixture-account' } })
            );
        } finally {
            resolver.mockRestore();
        }
    });

    it('treats an empty configured environment value as a missing package key', async () => {
        const projectDirectory = await createProject();
        const { requests, runner } = createRunner();
        const stdout: string[] = [];

        const exitCode = await runCli(
            ['packages', 'install', '--project-dir', projectDirectory, '--target-org', 'scratch-org', '--json'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { runCommand: runner, environment: { TEST_PACKAGE_KEY: '' } }
        );

        expect(exitCode).toBe(5);
        expect(requests.filter((request) => request.arguments?.includes('--installation-key'))).toHaveLength(0);
        expect(stdout.join('\n')).toContain('TEST_PACKAGE_KEY');
    });

    it('reports completed installs when a later package needs a missing key', async () => {
        const projectDirectory = await createProject();
        const stdout: string[] = [];
        const exitCode = await runCli(
            ['packages', 'install', '--project-dir', projectDirectory, '--mock', '--json'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { environment: {} }
        );
        const events = stdout.map((line) => JSON.parse(line));
        expect(exitCode).toBe(5);
        expect(events).toContainEqual(
            expect.objectContaining({
                kind: 'step-failed',
                error: expect.stringContaining('TEST_PACKAGE_KEY')
            })
        );
        expect(events).toContainEqual(
            expect.objectContaining({
                kind: 'package-summary',
                total: 2,
                installed: 1,
                failed: 1
            })
        );
        expect(events.at(-1)).toMatchObject({ kind: 'operation-completed', exitCode: 5 });
    });

    it.each([
        ['failure', 1],
        ['timeout', 1],
        ['retry', 0],
        ['partial', 5]
    ] as const)('reproduces the %s mock scenario without external commands', async (mockScenario, expectedExitCode) => {
        const projectDirectory = await createProject();
        const runner = vi.fn(async (request: CommandRequest) => commandResult(request, {}));
        const stdout: string[] = [];

        const exitCode = await runCli(
            [
                'packages',
                'install',
                '--project-dir',
                projectDirectory,
                '--mock',
                '--mock-scenario',
                mockScenario,
                '--json'
            ],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { runCommand: runner, environment: { TEST_PACKAGE_KEY: 'mock-key' } }
        );

        expect(exitCode).toBe(expectedExitCode);
        expect(runner).not.toHaveBeenCalled();
        expect(JSON.parse(stdout[0] ?? '')).toMatchObject({ kind: 'operation-started', mock: true });
    });

    it('runs package installation from local mock fixtures without invoking the command runner', async () => {
        const projectDirectory = await createProject();
        const runner = vi.fn(async (request: CommandRequest) => commandResult(request, {}));
        const stdout: string[] = [];

        const exitCode = await runCli(
            ['packages', 'install', '--project-dir', projectDirectory, '--target-org', 'mock-org', '--mock', '--json'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { runCommand: runner, environment: { TEST_PACKAGE_KEY: 'mock-key' } }
        );

        expect(exitCode).toBe(0);
        expect(runner).not.toHaveBeenCalled();
        expect(JSON.parse(stdout[0] ?? '')).toMatchObject({
            kind: 'operation-started',
            operation: 'packages.install',
            mock: true,
            dryRun: false
        });
        expect(stdout.map((line) => JSON.parse(line))).toContainEqual(
            expect.objectContaining({ kind: 'package-summary', installed: 2, failed: 0 })
        );
    });

    it('returns the timeout mock from install submission instead of status probes', async () => {
        const projectDirectory = await createProject();
        const configuration = await loadProjectConfiguration(projectDirectory);
        const runner = createMockCommandRunner(configuration, 'timeout');

        const submission = await runner({
            executable: 'sf',
            arguments: ['package', 'install', '--target-org', 'scratch-org', '--package', '04t-package', '--json']
        });
        const report = await runner({
            executable: 'sf',
            arguments: ['package', 'install', 'report', '--request-id', '0Hf-request', '--json']
        });

        expect(submission).toMatchObject({ failed: true, timedOut: true, error: 'Mock timeout' });
        expect(report).toMatchObject({ failed: false, timedOut: false });
    });

    it('installs selected latest versions sequentially with keys only when required', async () => {
        const projectDirectory = await createProject();
        const { requests, runner } = createRunner();
        const stdout: string[] = [];

        const exitCode = await runCli(
            [
                'packages',
                'install',
                '--project-dir',
                projectDirectory,
                '--target-org',
                'scratch-org',
                '--install-latest',
                '--json'
            ],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { runCommand: runner, environment: { TEST_PACKAGE_KEY: 'top-secret' } }
        );

        expect(exitCode).toBe(0);
        const installRequests = requests.filter(
            (request) => request.arguments?.[1] === 'install' && request.arguments?.[2] !== 'report'
        );
        expect(installRequests.map((request) => request.arguments)).toEqual([
            [
                'package',
                'install',
                '--package',
                '04t-keyless-latest',
                '--target-org',
                'scratch-org',
                '--wait',
                '0',
                '--json'
            ],
            [
                'package',
                'install',
                '--package',
                '04t-protected-latest',
                '--installation-key',
                'top-secret',
                '--target-org',
                'scratch-org',
                '--wait',
                '0',
                '--json'
            ]
        ]);
        expect(installRequests[0]?.secretValues).toBeUndefined();
        expect(installRequests[1]?.secretValues).toEqual(['top-secret']);
        expect(stdout.join('\n')).not.toContain('top-secret');
        expect(stdout.map((line) => JSON.parse(line))).toContainEqual(
            expect.objectContaining({
                kind: 'package-summary',
                installed: 2,
                updated: 0,
                failed: 0
            })
        );
        expect(JSON.parse(stdout.at(-1) ?? '')).toMatchObject({
            kind: 'operation-completed',
            resources: { installed: 2, updated: 0, skipped: 0, failed: 0 }
        });
    });

    it('accepts a timed-out install when the selected version is present afterwards', async () => {
        const projectDirectory = await createProject();
        let installedQueryCount = 0;
        let installCount = 0;
        const runner = vi.fn(async (request: CommandRequest) => {
            if (request.arguments?.[1] === 'installed') {
                installedQueryCount += 1;
                return commandResult(
                    request,
                    installedQueryCount === 1
                        ? []
                        : [
                              {
                                  SubscriberPackageName: 'keyless',
                                  SubscriberPackageVersionNumber: '1.0.0.1',
                                  SubscriberPackageVersionId: '04t-keyless-latest'
                              }
                          ]
                );
            }
            if (request.arguments?.[1] === 'version') {
                return commandResult(
                    request,
                    request.arguments[4] === '0Ho-keyless'
                        ? [released('keyless', '1.0.0.1', '04t-keyless-latest')]
                        : [released('protected', '2.0.0.1', '04t-protected-latest')]
                );
            }
            if (request.arguments?.[1] === 'display') {
                return commandResult(request, {
                    alias: 'scratch-org',
                    username: 'scratch@example.test',
                    orgId: '00D000000000001',
                    orgType: 'scratch',
                    connectedStatus: 'Connected',
                    instanceUrl: 'https://example.scratch.my.salesforce.com'
                });
            }
            if (request.arguments?.[1] === 'install') {
                if (request.arguments?.[2] === 'report') {
                    return commandResult(request, { Status: 'SUCCESS' });
                }
                installCount += 1;
                return installCount === 1
                    ? commandResult(
                          request,
                          { status: 'Succeeded' },
                          { failed: true, timedOut: true, error: 'Command timed out' }
                      )
                    : commandResult(request, { Id: '0Hf-protected-request', Status: 'IN_PROGRESS' });
            }
            return commandResult(request, {});
        });
        const stdout: string[] = [];

        const exitCode = await runCli(
            ['packages', 'install', '--project-dir', projectDirectory, '--target-org', 'scratch-org', '--json'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { runCommand: runner, environment: { TEST_PACKAGE_KEY: 'test-key' } }
        );

        expect(exitCode).toBe(0);
        expect(stdout.map((line) => JSON.parse(line))).toContainEqual(
            expect.objectContaining({
                kind: 'package-result',
                packageName: 'keyless',
                status: 'installed'
            })
        );
    });

    it('updates only missing and older packages and never downgrades a higher installed version', async () => {
        const projectDirectory = await createProject();
        const { requests, runner } = createRunner([
            {
                SubscriberPackageName: 'keyless',
                SubscriberPackageVersionNumber: '1.0.0.2',
                SubscriberPackageVersionId: '04t-keyless-old'
            },
            {
                SubscriberPackageName: 'protected',
                SubscriberPackageVersionNumber: '2.2.0.1',
                SubscriberPackageVersionId: '04t-protected-higher'
            }
        ]);
        const stdout: string[] = [];

        const exitCode = await runCli(
            ['packages', 'update', '--project-dir', projectDirectory, '--target-org', 'scratch-org', '--json'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { runCommand: runner, environment: { TEST_PACKAGE_KEY: 'top-secret' } }
        );

        expect(exitCode).toBe(0);
        expect(
            requests
                .filter((request) => request.arguments?.[1] === 'install' && request.arguments?.[2] !== 'report')
                .map((request) => request.arguments?.[3])
        ).toEqual(['04t-keyless']);
        expect(stdout.map((line) => JSON.parse(line))).toEqual(
            expect.arrayContaining([
                expect.objectContaining({ kind: 'package-result', packageName: 'keyless', status: 'updated' }),
                expect.objectContaining({ kind: 'package-result', packageName: 'protected', status: 'higher' })
            ])
        );

        const missingRun = createRunner([
            {
                SubscriberPackageName: 'protected',
                SubscriberPackageVersionNumber: '2.0.0.4',
                SubscriberPackageVersionId: '04t-protected'
            }
        ]);
        const missingExitCode = await runCli(
            ['packages', 'update', '--project-dir', projectDirectory, '--target-org', 'scratch-org', '--json'],
            { stdout: () => undefined, stderr: () => undefined },
            { runCommand: missingRun.runner, environment: { TEST_PACKAGE_KEY: 'top-secret' } }
        );

        expect(missingExitCode).toBe(0);
        expect(
            missingRun.requests
                .filter((request) => request.arguments?.[1] === 'install' && request.arguments?.[2] !== 'report')
                .map((request) => request.arguments?.[3])
        ).toEqual(['04t-keyless']);
    });

    it('skips exact installed versions without issuing install commands', async () => {
        const projectDirectory = await createProject();
        const { requests, runner } = createRunner([
            {
                SubscriberPackageName: 'keyless',
                SubscriberPackageVersionNumber: '1.0.0.3',
                SubscriberPackageVersionId: '04t-keyless'
            },
            {
                SubscriberPackageName: 'protected',
                SubscriberPackageVersionNumber: '2.0.0.4',
                SubscriberPackageVersionId: '04t-protected'
            }
        ]);

        const exitCode = await runCli(
            ['packages', 'install', '--project-dir', projectDirectory, '--target-org', 'scratch-org', '--json'],
            { stdout: () => undefined, stderr: () => undefined },
            { runCommand: runner, environment: {} }
        );

        expect(exitCode).toBe(0);
        expect(requests.every((request) => request.arguments?.[1] !== 'install')).toBe(true);
    });

    it('performs read-only queries but no package install during dry-run', async () => {
        const projectDirectory = await createProject();
        const { requests, runner } = createRunner();

        const exitCode = await runCli(
            [
                'packages',
                'install',
                '--project-dir',
                projectDirectory,
                '--target-org',
                'scratch-org',
                '--dry-run',
                '--json'
            ],
            { stdout: () => undefined, stderr: () => undefined },
            { runCommand: runner, environment: {} }
        );

        expect(exitCode).toBe(0);
        expect(requests).toHaveLength(3);
        expect(requests.every((request) => request.arguments?.[1] !== 'install')).toBe(true);
    });

    it('retries only documented transient signatures and emits sanitized retry attempts', async () => {
        const projectDirectory = await createProject();
        const secret = 'retry-secret';
        const { runner } = createRunner();
        runner.mockImplementation(async (request) => {
            if (request.arguments?.[1] === 'display') {
                return commandResult(request, {
                    alias: 'scratch-org',
                    orgType: 'scratch',
                    connectedStatus: 'Connected'
                });
            }
            if (request.arguments?.[1] === 'installed') return commandResult(request, []);
            if (request.arguments?.[1] === 'version') {
                const alias = request.arguments[4];
                return commandResult(
                    request,
                    alias === '0Ho-keyless'
                        ? [released('keyless', '1.0.0.3', '04t-keyless')]
                        : [released('protected', '2.0.0.4', '04t-protected')]
                );
            }
            if (request.arguments?.[1] === 'install' && request.arguments?.[2] === 'report') {
                return commandResult(request, { Status: 'SUCCESS' });
            }
            if (request.arguments?.[1] === 'install' && request.arguments?.[3] === '04t-protected') {
                const transient = commandResult(request, [], {
                    exitCode: 1,
                    failed: true,
                    stderr: `read ECONNRESET ${secret}`,
                    error: `failed ${secret}`
                });
                expect(await request.retry?.shouldRetry?.(transient)).toBe(true);
                expect(
                    await request.retry?.shouldRetry?.({ ...transient, stderr: 'INVALID_CROSS_REFERENCE_KEY' })
                ).toBe(false);
                request.retry?.onRetry?.(transient, 2, request.retry.delayMs ?? 0);
                return commandResult(request, { Id: '0Hf-protected-request', Status: 'IN_PROGRESS' }, { attempts: 2 });
            }
            if (request.arguments?.[1] === 'install') {
                return commandResult(request, { Id: '0Hf-keyless-request', Status: 'IN_PROGRESS' });
            }
            return commandResult(request, {});
        });
        const stdout: string[] = [];

        const exitCode = await runCli(
            ['packages', 'install', '--project-dir', projectDirectory, '--target-org', 'scratch-org', '--json'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { runCommand: runner, environment: { TEST_PACKAGE_KEY: secret } }
        );

        expect(exitCode).toBe(0);
        expect(stdout.join('\n')).not.toContain(secret);
        expect(stdout.map((line) => JSON.parse(line))).toContainEqual(
            expect.objectContaining({
                kind: 'retrying',
                stepId: 'install:protected',
                attempt: 1,
                nextAttempt: 2
            })
        );
    });

    it('shows sanitized Salesforce commands in global verbose mode', async () => {
        const projectDirectory = await createProject();
        const secret = 'verbose-install-secret';
        const { runner } = createRunner();
        const stdout: string[] = [];

        const exitCode = await runCli(
            [
                '--verbose',
                'packages',
                'install',
                '--project-dir',
                projectDirectory,
                '--target-org',
                'sensitive-org-alias'
            ],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { runCommand: runner, environment: { TEST_PACKAGE_KEY: secret } }
        );

        const rendered = stdout.join('\n');
        expect(exitCode).toBe(0);
        expect(rendered).toContain('sf package installed list --target-org [REDACTED] --json');
        expect(rendered).toContain('--installation-key [REDACTED]');
        expect(rendered).not.toContain('sensitive-org-alias');
        expect(rendered).not.toContain(secret);
    });

    it('stops after a failed install and emits a sanitized failure summary', async () => {
        const projectDirectory = await createProject();
        const secret = 'failure-secret';
        const { requests, runner } = createRunner();
        runner.mockImplementation(async (request) => {
            requests.push(request);
            if (request.arguments?.[1] === 'display') {
                return commandResult(request, {
                    alias: 'scratch-org',
                    orgType: 'scratch',
                    connectedStatus: 'Connected'
                });
            }
            if (request.arguments?.[1] === 'installed') return commandResult(request, []);
            if (request.arguments?.[1] === 'version') {
                return commandResult(
                    request,
                    request.arguments[4] === '0Ho-keyless'
                        ? [released('keyless', '1.0.0.3', '04t-keyless')]
                        : [released('protected', '2.0.0.4', '04t-protected')]
                );
            }
            return commandResult(request, [], {
                exitCode: 1,
                failed: true,
                stderr: `INVALID_CROSS_REFERENCE_KEY ${secret}`,
                error: `Install failed with ${secret}`
            });
        });
        const stdout: string[] = [];

        const exitCode = await runCli(
            ['packages', 'install', '--project-dir', projectDirectory, '--target-org', 'scratch-org', '--json'],
            { stdout: (line) => stdout.push(line), stderr: () => undefined },
            { runCommand: runner, environment: { TEST_PACKAGE_KEY: secret } }
        );

        expect(exitCode).toBe(1);
        expect(requests.filter((request) => request.arguments?.[1] === 'install')).toHaveLength(1);
        expect(stdout.join('\n')).not.toContain(secret);
        expect(stdout.map((line) => JSON.parse(line))).toEqual(
            expect.arrayContaining([
                expect.objectContaining({ kind: 'package-result', packageName: 'keyless', status: 'failed' }),
                expect.objectContaining({ kind: 'package-summary', failed: 1 }),
                expect.objectContaining({ kind: 'operation-completed', exitCode: 1 })
            ])
        );
    });

    it.each(['plan', 'install'] as const)('maps package %s authentication failures to exit 4', async (command) => {
        const projectDirectory = await createProject();
        const authFailure = (request: CommandRequest) =>
            commandResult(request, [], {
                exitCode: 1,
                failed: true,
                stderr: 'INVALID_SESSION_ID: Session expired or invalid'
            });
        const runner = vi.fn(async (request: CommandRequest) => {
            if (command === 'plan') return authFailure(request);
            if (request.arguments?.[1] === 'display') {
                return commandResult(request, {
                    alias: 'scratch-org',
                    orgType: 'scratch',
                    connectedStatus: 'Connected'
                });
            }
            if (request.arguments?.[1] === 'installed') return commandResult(request, []);
            if (request.arguments?.[1] === 'version') {
                return commandResult(
                    request,
                    request.arguments[4] === '0Ho-keyless'
                        ? [released('keyless', '1.0.0.3', '04t-keyless')]
                        : [released('protected', '2.0.0.4', '04t-protected')]
                );
            }
            return authFailure(request);
        });

        const exitCode = await runCli(
            ['packages', command, '--project-dir', projectDirectory, '--target-org', 'scratch-org'],
            { stdout: () => undefined, stderr: () => undefined },
            { runCommand: runner, environment: {} }
        );

        expect(exitCode).toBe(4);
    });

    it.each([
        ['malformed JSON', (request: CommandRequest) => commandResult(request, [], { stdout: '{bad json' })],
        [
            'command failure',
            (request: CommandRequest) =>
                commandResult(request, [], { exitCode: 1, failed: true, stderr: 'query failed', error: 'query failed' })
        ]
    ])('fails cleanly for %s from Salesforce CLI', async (_name, installedResult) => {
        const projectDirectory = await createProject();
        const runner = vi.fn(async (request: CommandRequest) => installedResult(request));
        const stdout: string[] = [];
        const stderr: string[] = [];

        const exitCode = await runCli(
            ['packages', 'plan', '--project-dir', projectDirectory, '--target-org', 'scratch-org', '--json'],
            { stdout: (line) => stdout.push(line), stderr: (line) => stderr.push(line) },
            { runCommand: runner }
        );

        expect(exitCode).toBe(1);
        expect(stderr.join('\n')).toMatch(/malformed JSON|query failed/);
        expect(stdout.map((line) => JSON.parse(line))).toEqual(
            expect.arrayContaining([
                expect.objectContaining({ kind: 'step-failed', stepId: 'packages:plan' }),
                expect.objectContaining({ kind: 'package-summary', failed: 1 }),
                expect.objectContaining({ kind: 'operation-completed', operation: 'packages.plan', exitCode: 1 })
            ])
        );
    });
});
