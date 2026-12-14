import { mkdtemp, mkdir, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { describe, expect, it, vi } from 'vitest';
import { configureProject, createOrg } from '../../src/application/org-workflow.js';
import type { ProjectConfiguration } from '../../src/domain/config.js';
import { EXIT_CODES } from '../../src/domain/events.js';
import type { CommandRequest } from '../../src/infrastructure/command-runner.js';

const configuration: ProjectConfiguration = {
    projectDirectory: '/project',
    preserveRootFiles: ['README.md'],
    dependencySources: [],
    unresolvedDependencyNames: [],
    packageDependencies: [],
    packageInstallKeyEnvironmentVariable: 'PACKAGE_INSTALL_KEY',
    commandTimeouts: { readMs: 30_000, mutationMs: 600_000 },
    scratchDefinition: '/project/config/project-scratch-def.json',
    scratchDurationDays: 14,
    permissionSets: [],
    dummyDataPlan: null,
    communityName: null,
    workflows: {},
    coverage: { minimumPercent: 75, testClass: null, classNamePattern: '%' },
    postSteps: ['deploy'],
    customPostSteps: [],
    pool: { use: false, tag: 'dev', fallbackToCreate: true },
    defaultOrgAlias: 'configured-org'
};

describe('configure project', () => {
    it.each([false, true])(
        'deploys Experience bundles after base metadata and stops if the base deploy fails: %s',
        async (baseFails) => {
            const projectDirectory = await mkdtemp(path.join(tmpdir(), 'sf-project-deploy-'));
            try {
                for (const directory of [
                    'force-app/main/default/objects',
                    'force-app/main/default/experiences/Site',
                    'force-app/other/objects',
                    'force-app/other/experiences/OtherSite'
                ]) {
                    await mkdir(path.join(projectDirectory, directory), { recursive: true });
                }
                await writeFile(path.join(projectDirectory, 'force-app/main/default/objects/example.xml'), '');
                const requests: CommandRequest[] = [];
                const runCommand = vi.fn(async (request: CommandRequest) => {
                    requests.push(request);
                    const failed = baseFails && request.arguments?.slice(0, 3).join(' ') === 'project deploy start';
                    return {
                        executable: request.executable,
                        arguments: [...(request.arguments ?? [])],
                        exitCode: failed ? 1 : 0,
                        failed,
                        stdout: '',
                        stderr: failed ? 'Deployment failed' : '',
                        durationMs: 0,
                        timedOut: false,
                        canceled: false,
                        attempts: 1
                    };
                });
                const result = await configureProject({
                    configuration: { ...configuration, projectDirectory },
                    alias: 'configured-org',
                    postSteps: ['deploy'],
                    skipPackages: true,
                    refreshDependencySources: false,
                    dryRun: false,
                    environment: {},
                    operationId: 'configure-experiences',
                    emit: vi.fn(),
                    runCommand
                });
                const deploys = requests.filter(
                    (request) => request.arguments?.slice(0, 3).join(' ') === 'project deploy start'
                );
                expect(result).toBe(baseFails ? EXIT_CODES.OPERATION_FAILURE : EXIT_CODES.SUCCESS);
                expect(deploys).toHaveLength(baseFails ? 1 : 2);
                expect(deploys[0]?.arguments).toEqual(
                    expect.arrayContaining([
                        '--source-dir',
                        path.join('force-app', 'main', 'default', 'objects'),
                        '--source-dir',
                        path.join('force-app', 'other', 'objects')
                    ])
                );
                expect(deploys[0]?.arguments?.some((value) => value.includes('experiences'))).toBe(false);
                if (!baseFails) {
                    expect(deploys[1]?.arguments).toEqual(
                        expect.arrayContaining([
                            '--source-dir',
                            path.join('force-app', 'main', 'default', 'experiences'),
                            '--source-dir',
                            path.join('force-app', 'other', 'experiences')
                        ])
                    );
                } else {
                    expect(requests.some((request) => request.arguments?.includes('tracking'))).toBe(false);
                }
            } finally {
                await rm(projectDirectory, { recursive: true, force: true });
            }
        }
    );

    it('fails before deploying when the local source tree cannot be scanned', async () => {
        const projectDirectory = await mkdtemp(path.join(tmpdir(), 'sf-project-deploy-'));
        try {
            await writeFile(path.join(projectDirectory, 'force-app'), 'not a directory');
            const emit = vi.fn();
            const runCommand = vi.fn();
            await expect(
                configureProject({
                    configuration: { ...configuration, projectDirectory },
                    alias: 'configured-org',
                    postSteps: ['deploy'],
                    skipPackages: true,
                    refreshDependencySources: false,
                    dryRun: false,
                    environment: {},
                    operationId: 'configure-invalid-source',
                    emit,
                    runCommand
                })
            ).resolves.toBe(EXIT_CODES.OPERATION_FAILURE);
            expect(runCommand).not.toHaveBeenCalled();
            expect(emit).toHaveBeenCalledWith(
                expect.objectContaining({ kind: 'step-failed', stepId: 'post-step:deploy' })
            );
        } finally {
            await rm(projectDirectory, { recursive: true, force: true });
        }
    });

    it('does not inspect the local source tree during a deploy dry run', async () => {
        const projectDirectory = await mkdtemp(path.join(tmpdir(), 'sf-project-deploy-'));
        try {
            await writeFile(path.join(projectDirectory, 'force-app'), 'not a directory');
            const runCommand = vi.fn();
            await expect(
                configureProject({
                    configuration: { ...configuration, projectDirectory },
                    alias: 'configured-org',
                    postSteps: ['deploy'],
                    skipPackages: true,
                    refreshDependencySources: false,
                    dryRun: true,
                    environment: {},
                    operationId: 'configure-dry-run',
                    emit: vi.fn(),
                    runCommand
                })
            ).resolves.toBe(EXIT_CODES.SUCCESS);
            expect(runCommand).not.toHaveBeenCalled();
        } finally {
            await rm(projectDirectory, { recursive: true, force: true });
        }
    });

    it('uses the configured default alias when no explicit alias is provided', async () => {
        const emit = vi.fn();
        const runCommand = vi.fn();

        await expect(
            configureProject({
                configuration,
                postSteps: ['deploy'],
                refreshDependencySources: false,
                dryRun: true,
                environment: {},
                operationId: 'configure-default',
                emit,
                runCommand
            })
        ).resolves.toBe(EXIT_CODES.SUCCESS);

        expect(emit).toHaveBeenCalledWith(expect.objectContaining({ kind: 'org-summary', alias: 'configured-org' }));
        expect(runCommand).not.toHaveBeenCalled();
    });

    it('skips package installation and issues no package command when skipPackages is set', async () => {
        const emit = vi.fn();
        const runCommand = vi.fn(async () => ({
            executable: 'sf',
            arguments: [] as string[],
            exitCode: 0,
            failed: false,
            stdout: '',
            stderr: '',
            durationMs: 0,
            timedOut: false,
            canceled: false,
            attempts: 1,
            error: ''
        }));

        await expect(
            configureProject({
                configuration,
                alias: 'configured-org',
                postSteps: [],
                skipPackages: true,
                refreshDependencySources: false,
                dryRun: false,
                environment: {},
                operationId: 'configure-skip-packages',
                emit,
                runCommand
            })
        ).resolves.toBe(EXIT_CODES.SUCCESS);

        expect(emit).toHaveBeenCalledWith(
            expect.objectContaining({
                kind: 'progress',
                stepId: 'packages:install',
                message: 'Package installation skipped (--skip-packages)'
            })
        );
        expect(runCommand).not.toHaveBeenCalled();
    });

    it('rejects an unknown post-step without invoking the command runner', async () => {
        const emit = vi.fn();
        const runCommand = vi.fn();

        await expect(
            configureProject({
                configuration,
                alias: 'configured-org',
                postSteps: ['not-a-real-step'],
                refreshDependencySources: false,
                dryRun: false,
                environment: {},
                operationId: 'configure-unknown-step',
                emit,
                runCommand
            })
        ).resolves.toBe(EXIT_CODES.INVALID_INPUT_OR_CONFIG);

        expect(emit).toHaveBeenCalledWith(
            expect.objectContaining({ kind: 'step-failed', stepId: 'configure:post-steps' })
        );
        expect(runCommand).not.toHaveBeenCalled();
    });

    it('runs a declared custom post-step with its configured executable and arguments', async () => {
        const emit = vi.fn();
        const runCommand = vi.fn(async () => ({
            executable: 'sf',
            arguments: [] as string[],
            exitCode: 0,
            failed: false,
            stdout: '',
            stderr: '',
            durationMs: 0,
            timedOut: false,
            canceled: false,
            attempts: 1,
            error: ''
        }));

        await expect(
            configureProject({
                configuration: {
                    ...configuration,
                    customPostSteps: [
                        {
                            name: 'seed-data',
                            executable: 'sf',
                            arguments: ['apex', 'run', '--file', 'scripts/seed.apex']
                        }
                    ]
                },
                alias: 'configured-org',
                postSteps: ['seed-data'],
                skipPackages: true,
                refreshDependencySources: false,
                dryRun: false,
                environment: {},
                operationId: 'configure-custom-step',
                emit,
                runCommand
            })
        ).resolves.toBe(EXIT_CODES.SUCCESS);

        expect(runCommand).toHaveBeenCalledWith(
            expect.objectContaining({
                executable: 'sf',
                arguments: ['apex', 'run', '--file', 'scripts/seed.apex']
            })
        );
        expect(emit).toHaveBeenCalledWith(
            expect.objectContaining({ kind: 'post-step-result', postStep: 'seed-data', status: 'run' })
        );
    });
});

describe('create org workflow', () => {
    it('checks alias availability before fetching a pool org without deleting it', async () => {
        const emit = vi.fn();
        const runCommand = vi.fn();
        runCommand
            .mockResolvedValueOnce({
                exitCode: 0,
                failed: false,
                stdout: '{"status":0,"result":{}}',
                stderr: '',
                durationMs: 0,
                error: ''
            })
            .mockResolvedValueOnce({
                exitCode: 0,
                failed: false,
                stdout: 'Unused Scratch Orgs in the Pool\n: 1',
                stderr: '',
                durationMs: 0,
                error: ''
            })
            .mockResolvedValueOnce({ exitCode: 0, failed: false, stdout: '', stderr: '', durationMs: 0, error: '' });

        await expect(
            createOrg({
                configuration,
                alias: 'scratch-org',
                durationDays: 14,
                usePool: true,
                poolTag: 'dev',
                poolDevHub: 'devhub',
                fallbackToCreate: true,
                dryRun: false,
                operationId: 'pool-check-first',
                emit,
                runCommand
            })
        ).resolves.toBe(EXIT_CODES.SUCCESS);

        expect(runCommand.mock.calls.map(([request]) => request.arguments)).toEqual([
            ['org', 'list', '--json'],
            ['pool', 'list', '--tag', 'dev', '-a', '--targetdevhubusername', 'devhub'],
            [
                'pool',
                'fetch',
                '--tag',
                'dev',
                '--targetdevhubusername',
                'devhub',
                '--alias',
                'scratch-org',
                '--setdefaultusername'
            ]
        ]);
    });

    it('emits an explicit acquisition plan before the pool request', async () => {
        const emit = vi.fn();
        const runCommand = vi.fn();
        runCommand
            .mockResolvedValueOnce({
                exitCode: 0,
                failed: false,
                stdout: '{"status":0,"result":{}}',
                stderr: '',
                durationMs: 0,
                error: ''
            })
            .mockResolvedValueOnce({
                exitCode: 0,
                failed: false,
                stdout: 'Unused Scratch Orgs in the Pool\n: 1',
                stderr: '',
                durationMs: 0,
                error: ''
            })
            .mockResolvedValueOnce({ exitCode: 0, failed: false, stdout: '', stderr: '', durationMs: 0, error: '' });

        await createOrg({
            configuration,
            alias: 'scratch-org',
            durationDays: 14,
            usePool: true,
            poolTag: 'dev',
            poolDevHub: 'devhub',
            fallbackToCreate: true,
            dryRun: false,
            operationId: 'workflow-plan',
            emit,
            runCommand
        });

        expect(emit).toHaveBeenCalledWith(
            expect.objectContaining({
                kind: 'progress',
                step: 'Create scratch org',
                message: expect.stringMatching(/fetch a scratch org from the configured pool/i)
            })
        );
    });

    it('forwards Salesforce command output as diagnostic progress events', async () => {
        const emit = vi.fn();
        const runCommand = vi.fn(async (request) => {
            request.onStdoutLine?.('Scratch org created: 00D000000000001');
            request.onStderrLine?.('Warning: source tracking is unavailable');
            return {
                executable: request.executable,
                arguments: [...(request.arguments ?? [])],
                exitCode: 0,
                failed: false,
                timedOut: false,
                canceled: false,
                attempts: 1,
                stdout: '{"result":[]}',
                stderr: '',
                durationMs: 0,
                error: ''
            };
        });

        await expect(
            createOrg({
                configuration,
                alias: 'scratch-org',
                durationDays: 14,
                usePool: false,
                poolTag: 'dev',
                fallbackToCreate: true,
                dryRun: false,
                operationId: 'command-output',
                emit,
                runCommand
            })
        ).resolves.toBe(EXIT_CODES.SUCCESS);

        expect(emit).toHaveBeenCalledWith(
            expect.objectContaining({
                kind: 'progress',
                step: 'Create scratch org',
                message: '[stdout] Scratch org created: 00D000000000001',
                diagnostic: true
            })
        );
        expect(emit).toHaveBeenCalledWith(
            expect.objectContaining({
                kind: 'progress',
                step: 'Create scratch org',
                message: '[stderr] Warning: source tracking is unavailable',
                diagnostic: true
            })
        );
    });
});
