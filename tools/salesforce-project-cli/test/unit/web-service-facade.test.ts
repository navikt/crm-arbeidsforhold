import { mkdir, mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { describe, expect, it, vi } from 'vitest';
import { createWebServiceFacade } from '../../src/application/web-service-facade.js';
import type { CommandRunner } from '../../src/application/refresh-dependencies.js';
import type { ProjectConfiguration } from '../../src/domain/config.js';
import { EXIT_CODES } from '../../src/domain/events.js';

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
    pool: { use: false, tag: 'dev', fallbackToCreate: true }
};

describe('web service facade', () => {
    it('never forwards Keychain configuration to mock operations, including nested workflows', async () => {
        const sharedConfiguration: ProjectConfiguration = {
            ...configuration,
            packageInstallKeychain: { service: 'fixture-service' },
            workflows: { safe: [{ type: 'packages.install' }] }
        };
        const installPackages = vi.fn(async () => EXIT_CODES.SUCCESS);
        const configureProject = vi.fn(async () => EXIT_CODES.SUCCESS);
        const runConfiguredWorkflow = vi.fn(async () => EXIT_CODES.SUCCESS);
        const facade = createWebServiceFacade({
            projectDirectory: '/project',
            services: {
                loadProjectConfiguration: vi.fn(async () => sharedConfiguration),
                installPackages,
                configureProject,
                runConfiguredWorkflow
            }
        });
        for (const [command, payload] of [
            ['packages.install', { mock: true, targetOrg: 'mock-org' }],
            ['project.configure', { mock: true, alias: 'mock-org' }],
            ['workflow.run', { mock: true, name: 'safe', alias: 'mock-org' }]
        ] as const) {
            expect(await facade.execute({ command, operationId: command, payload }, vi.fn())).toBe(EXIT_CODES.SUCCESS);
        }
        for (const service of [installPackages, configureProject, runConfiguredWorkflow]) {
            expect(service).toHaveBeenCalledWith(
                expect.objectContaining({
                    configuration: expect.not.objectContaining({ packageInstallKeychain: expect.anything() })
                })
            );
        }
        expect(sharedConfiguration.packageInstallKeychain).toEqual({ service: 'fixture-service' });
    });

    it('blocks a live workflow containing dependency refresh before executing any step', async () => {
        const runConfiguredWorkflow = vi.fn(async () => EXIT_CODES.SUCCESS);
        const runCommand = vi.fn<CommandRunner>();
        const facade = createWebServiceFacade({
            projectDirectory: '/project',
            runCommand,
            services: {
                loadProjectConfiguration: vi.fn(async (): Promise<ProjectConfiguration> => ({
                    ...configuration,
                    workflows: {
                        'scratch-setup': [{ type: 'org.create' }, { type: 'dependencies.refresh' }]
                    }
                })),
                runConfiguredWorkflow
            }
        });
        const emit = vi.fn();

        const exitCode = await facade.execute(
            {
                command: 'workflow.run',
                operationId: 'workflow-safety',
                payload: { name: 'scratch-setup', alias: 'scratch', dryRun: false }
            },
            emit
        );

        expect(exitCode).toBe(EXIT_CODES.INVALID_INPUT_OR_CONFIG);
        expect(emit).toHaveBeenCalledWith(
            expect.objectContaining({
                kind: 'step-failed',
                error: expect.stringContaining('dependencies.refresh'),
                nextAction: expect.stringContaining('sf-project')
            })
        );
        expect(runConfiguredWorkflow).not.toHaveBeenCalled();
        expect(runCommand).not.toHaveBeenCalled();
    });

    it('allows previewing a workflow with dependency refresh without blocking safe workflows', async () => {
        const runConfiguredWorkflow = vi.fn(async () => EXIT_CODES.SUCCESS);
        const facade = createWebServiceFacade({
            projectDirectory: '/project',
            services: {
                loadProjectConfiguration: vi.fn(async (): Promise<ProjectConfiguration> => ({
                    ...configuration,
                    workflows: {
                        preview: [{ type: 'dependencies.refresh' }],
                        safe: [{ type: 'org.create' }, { type: 'project.configure' }]
                    }
                })),
                runConfiguredWorkflow
            }
        });

        for (const [name, dryRun] of [
            ['preview', true],
            ['safe', false]
        ] as const) {
            await expect(
                facade.execute(
                    { command: 'workflow.run', operationId: name, payload: { name, alias: 'scratch', dryRun } },
                    vi.fn()
                )
            ).resolves.toBe(EXIT_CODES.SUCCESS);
        }
        expect(runConfiguredWorkflow).toHaveBeenCalledTimes(2);
    });

    it('reads project Git information through the injected command runner', async () => {
        const projectDirectory = await mkdtemp(path.join(tmpdir(), 'sf-project-git-info-'));
        try {
            await mkdir(path.join(projectDirectory, '.git'));
            const result = {
                executable: 'git',
                arguments: [],
                exitCode: 0,
                failed: false,
                timedOut: false,
                canceled: false,
                attempts: 1,
                stdout: '',
                stderr: '',
                durationMs: 0
            };
            const runCommand = vi
                .fn<CommandRunner>()
                .mockResolvedValueOnce({ ...result, stdout: 'feature/project-info\n' })
                .mockResolvedValueOnce({ ...result, stdout: ' M README.md\n' })
                .mockResolvedValueOnce({ ...result, stdout: 'https://example.test/team/fixture.git\n' });
            const facade = createWebServiceFacade({ projectDirectory, runCommand });

            await expect(facade.getProjectInfo()).resolves.toEqual({
                projectDirectory,
                repositoryName: 'fixture',
                repositoryUrl: 'https://example.test/team/fixture.git',
                branch: 'feature/project-info',
                status: 'dirty',
                statusSummary: 'Endringer i arbeidskatalogen',
                isGitRepository: true
            });
            expect(runCommand.mock.calls.map(([request]) => request)).toEqual([
                expect.objectContaining({
                    executable: 'git',
                    arguments: ['rev-parse', '--abbrev-ref', 'HEAD'],
                    cwd: projectDirectory
                }),
                expect.objectContaining({
                    executable: 'git',
                    arguments: ['status', '--short'],
                    cwd: projectDirectory
                }),
                expect.objectContaining({
                    executable: 'git',
                    arguments: ['remote', 'get-url', 'origin'],
                    cwd: projectDirectory
                })
            ]);
        } finally {
            await rm(projectDirectory, { recursive: true, force: true });
        }
    });

    it('dispatches every allowlisted command to application services without spawning the CLI', async () => {
        const services = {
            clearDependencySources: vi.fn(async () => undefined),
            refreshDependencies: vi.fn(async () => EXIT_CODES.SUCCESS),
            planPackages: vi.fn(async () => ({ items: [], summary: {} }) as never),
            installPackages: vi.fn(async () => EXIT_CODES.SUCCESS),
            updatePackages: vi.fn(async () => EXIT_CODES.SUCCESS),
            createOrg: vi.fn(async () => EXIT_CODES.SUCCESS),
            runConfiguredWorkflow: vi.fn(async () => EXIT_CODES.SUCCESS),
            deleteOrg: vi.fn(async () => EXIT_CODES.SUCCESS),
            configureProject: vi.fn(async () => EXIT_CODES.SUCCESS),
            listOrgs: vi.fn(async () => ({ orgs: [] })),
            getOrgPackageStatus: vi.fn(async ({ targetOrg }) => ({
                targetOrg,
                packages: [],
                summary: { total: 0, current: 0, updateAvailable: 0, higher: 0, missing: 0, unknown: 0 }
            })),
            getOrgInfo: vi.fn(
                async () =>
                    ({
                        org: { orgType: 'scratch', capabilities: { mutationPolicy: 'allowed' } }
                    }) as never
            ),
            loadProjectConfiguration: vi.fn(async () => configuration)
        };
        const runCommand = vi.fn(async () => {
            throw new Error('A real command must not run');
        });
        const facade = createWebServiceFacade({
            projectDirectory: '/project',
            environment: {},
            runCommand,
            services
        });
        const emit = vi.fn();
        await expect(facade.getOrgPackages('scratch')).resolves.toMatchObject({ targetOrg: 'scratch' });
        const requests = [
            ['dependencies.clear', { dryRun: true }],
            ['dependencies.refresh', { dryRun: true }],
            ['packages.plan', { targetOrg: 'scratch', installLatest: false, dryRun: true }],
            ['packages.install', { installLatest: false, dryRun: true }],
            ['packages.update', { installLatest: false, dryRun: true }],
            ['org.create', { alias: 'scratch', dryRun: true }],
            [
                'workflow.run',
                {
                    name: 'scratch-setup',
                    alias: 'scratch',
                    durationDays: 14,
                    postSteps: ['deploy'],
                    usePool: false,
                    poolTag: 'dev',
                    fallbackToCreate: true,
                    dryRun: true
                }
            ],
            ['org.delete', { alias: 'scratch', confirmed: true, dryRun: true }],
            ['project.configure', { dryRun: true }]
        ] as const;

        for (const [command, payload] of requests) {
            await expect(facade.execute({ operationId: command, command, payload }, emit)).resolves.toBe(
                EXIT_CODES.SUCCESS
            );
        }

        expect(services.clearDependencySources).toHaveBeenCalledOnce();
        expect(services.getOrgPackageStatus).toHaveBeenCalledWith({
            configuration,
            targetOrg: 'scratch',
            runCommand: expect.any(Function)
        });
        expect(services.refreshDependencies).toHaveBeenCalledOnce();
        expect(services.planPackages).toHaveBeenCalledOnce();
        expect(services.installPackages).toHaveBeenCalledOnce();
        expect(services.updatePackages).toHaveBeenCalledOnce();
        expect(services.refreshDependencies).toHaveBeenCalledWith(
            expect.not.objectContaining({ targetOrg: 'undefined' })
        );
        expect(services.installPackages).toHaveBeenCalledWith(expect.not.objectContaining({ targetOrg: 'undefined' }));
        expect(services.updatePackages).toHaveBeenCalledWith(expect.not.objectContaining({ targetOrg: 'undefined' }));
        expect(services.createOrg).toHaveBeenCalledOnce();
        expect(services.runConfiguredWorkflow).toHaveBeenCalledWith(
            expect.objectContaining({
                workflowName: 'scratch-setup',
                alias: 'scratch',
                durationDays: 14,
                postSteps: ['deploy'],
                usePool: false,
                dryRun: true
            })
        );
        expect(services.deleteOrg).toHaveBeenCalledOnce();
        expect(services.configureProject).toHaveBeenCalledOnce();
        expect(services.configureProject).toHaveBeenCalledWith(expect.not.objectContaining({ alias: 'undefined' }));
        expect(runCommand).not.toHaveBeenCalled();
    });

    it('streams external command, stdout, stderr, and exit details to the web operation', async () => {
        const services = {
            ...{
                clearDependencySources: vi.fn(async () => undefined),
                refreshDependencies: vi.fn(async () => EXIT_CODES.SUCCESS),
                planPackages: vi.fn(async () => ({ items: [], summary: {} }) as never),
                installPackages: vi.fn(async () => EXIT_CODES.SUCCESS),
                updatePackages: vi.fn(async () => EXIT_CODES.SUCCESS),
                deleteOrg: vi.fn(async () => EXIT_CODES.SUCCESS),
                configureProject: vi.fn(async () => EXIT_CODES.SUCCESS),
                listOrgs: vi.fn(async () => ({ orgs: [] })),
                getOrgPackageStatus: vi.fn(async ({ targetOrg }) => ({
                    targetOrg,
                    packages: [],
                    summary: { total: 0, current: 0, updateAvailable: 0, higher: 0, missing: 0, unknown: 0 }
                })),
                getOrgInfo: vi.fn(async () => ({ org: { orgType: 'scratch' } }) as never),
                loadProjectConfiguration: vi.fn(async () => configuration)
            },
            createOrg: vi.fn(async ({ runCommand }) => {
                await runCommand({
                    executable: 'sf',
                    arguments: ['org', 'create', 'scratch', '--installation-key', 'secret-value'],
                    cwd: '/project',
                    secretValues: ['secret-value']
                });
                return EXIT_CODES.SUCCESS;
            })
        };
        const runCommand = vi.fn(async (request) => {
            request.onStdoutLine?.('Org created');
            request.onStderrLine?.('A harmless warning');
            return {
                executable: request.executable,
                arguments: [...(request.arguments ?? [])],
                exitCode: 0,
                failed: false,
                timedOut: false,
                canceled: false,
                attempts: 1,
                stdout: '',
                stderr: '',
                durationMs: 12
            };
        });
        const facade = createWebServiceFacade({ projectDirectory: '/project', runCommand, services });
        const emit = vi.fn();

        await expect(
            facade.execute(
                { operationId: 'operation-output', command: 'org.create', payload: { alias: 'scratch' } },
                emit
            )
        ).resolves.toBe(EXIT_CODES.SUCCESS);

        expect(emit).toHaveBeenCalledWith(
            expect.objectContaining({
                kind: 'progress',
                message: 'Running: sf org create scratch --installation-key [REDACTED]',
                diagnostic: true
            })
        );
        expect(emit).toHaveBeenCalledWith(
            expect.objectContaining({ kind: 'progress', message: '[stdout] Org created', diagnostic: true })
        );
        expect(emit).toHaveBeenCalledWith(
            expect.objectContaining({ kind: 'progress', message: '[stderr] A harmless warning', diagnostic: true })
        );
        expect(emit).toHaveBeenCalledWith(
            expect.objectContaining({
                kind: 'progress',
                message: 'Finished: sf (exit code 0, 12 ms)',
                diagnostic: true
            })
        );
        expect(emit.mock.calls.flat()).not.toContain('secret-value');
    });
});
