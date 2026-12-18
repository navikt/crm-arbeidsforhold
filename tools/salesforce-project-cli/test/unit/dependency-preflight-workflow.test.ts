import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { runDependencyPreflight } from '../../src/application/dependency-preflight-workflow.js';
import { runCli } from '../../src/cli-app.js';
import type { CommandRequest, CommandResult } from '../../src/infrastructure/command-runner.js';

const temporaryDirectories: string[] = [];

afterEach(async () => {
    await Promise.all(
        temporaryDirectories.splice(0).map((directory) => rm(directory, { force: true, recursive: true }))
    );
});

function commandResult(request: CommandRequest, result: unknown): CommandResult {
    return {
        executable: request.executable,
        arguments: [...(request.arguments ?? [])],
        exitCode: 0,
        failed: false,
        stdout: JSON.stringify({ status: 0, result }),
        stderr: '',
        durationMs: 0,
        timedOut: false,
        canceled: false,
        attempts: 1
    };
}

async function createProject(project: unknown): Promise<{ directory: string; projectFile: string; original: string }> {
    const directory = await mkdtemp(path.join(tmpdir(), 'sf-project-dependency-preflight-'));
    temporaryDirectories.push(directory);
    const projectFile = path.join(directory, 'sfdx-project.json');
    const original = `${JSON.stringify(project, null, 4)}\n`;
    await writeFile(projectFile, original);
    return { directory, projectFile, original };
}

function commandRunner(records: Record<string, unknown>, versionList: unknown[]) {
    return vi.fn(async (request: CommandRequest) => {
        const args = request.arguments ?? [];
        if (args[1] === 'version' && args[2] === 'list') return commandResult(request, versionList);
        if (args[1] === 'version' && args[2] === 'report') {
            const id = args[args.indexOf('--package') + 1];
            const report = records[id ?? ''];
            if (report === undefined) throw new Error(`Unknown package version ${id}`);
            return commandResult(request, report);
        }
        throw new Error(`Unexpected command: ${args.join(' ')}`);
    });
}

const packageVersion = {
    MajorVersion: 1,
    MinorVersion: 0,
    PatchVersion: 0,
    BuildNumber: 1,
    SubscriberPackageVersionId: '04t000000000001'
};

const childReport = {
    SubscriberPackageVersionId: '04t000000000001',
    Package2Id: '0Ho000000000001',
    MajorVersion: 1,
    MinorVersion: 0,
    PatchVersion: 0,
    BuildNumber: 1,
    SubscriberPackageVersion: { Dependencies: { ids: [] } }
};

describe('dependency preflight workflow', () => {
    it('writes a read-only resolved plan without changing the manifest', async () => {
        const { directory, projectFile, original } = await createProject({
            packageDirectories: [
                { path: 'force-app', dependencies: [{ package: 'child', versionNumber: '1.0.0.LATEST' }] }
            ],
            packageAliases: { child: '0Ho000000000001' },
            customField: 'preserved'
        });
        const planFilePath = path.join(directory, 'package-plan.json');
        const runCommand = commandRunner({ '04t000000000001': childReport }, [packageVersion]);

        const result = await runDependencyPreflight({
            projectDirectory: directory,
            projectFilePath: projectFile,
            planFilePath,
            runCommand
        });

        expect(result.preflight.valid).toBe(true);
        expect(result.applied).toBe(false);
        expect(await readFile(projectFile, 'utf8')).toBe(original);
        expect(JSON.parse(await readFile(planFilePath, 'utf8')).child.SubscriberPackageVersionId).toBe(
            '04t000000000001'
        );
    });

    it('rejects a package plan path that would overwrite the manifest backup before any Salesforce command', async () => {
        const { directory, projectFile } = await createProject({ packageDirectories: [{ path: 'force-app' }] });
        const runCommand = vi.fn();

        await expect(
            runDependencyPreflight({
                projectDirectory: directory,
                projectFilePath: projectFile,
                planFilePath: `${projectFile}.dependencies.backup`,
                apply: true,
                runCommand
            })
        ).rejects.toThrow('Plan file must be separate');
        expect(runCommand).not.toHaveBeenCalled();
    });

    it('rejects a report path that would overwrite the package plan before any Salesforce command', async () => {
        const { directory, projectFile } = await createProject({ packageDirectories: [{ path: 'force-app' }] });
        const planFilePath = path.join(directory, 'package-plan.json');
        const runCommand = vi.fn();

        await expect(
            runDependencyPreflight({
                projectDirectory: directory,
                projectFilePath: projectFile,
                planFilePath,
                reportFilePath: planFilePath,
                runCommand
            })
        ).rejects.toThrow('reports and package plan must use separate files');
        expect(runCommand).not.toHaveBeenCalled();
    });

    it('does not apply manifest fixes when report output validation fails', async () => {
        const { directory, projectFile, original } = await createProject({
            packageDirectories: [
                { path: 'force-app', dependencies: [{ package: 'child', versionNumber: '1.0.0.LATEST' }] }
            ]
        });
        const runCommand = commandRunner({ '04t000000000001': childReport }, [packageVersion]);

        await expect(
            runDependencyPreflight({
                projectDirectory: directory,
                projectFilePath: projectFile,
                reportFilePath: path.join(directory, 'report.txt'),
                apply: true,
                runCommand
            })
        ).rejects.toThrow('separate .md file');

        expect(await readFile(projectFile, 'utf8')).toBe(original);
        await expect(readFile(`${projectFile}.dependencies.backup`, 'utf8')).rejects.toMatchObject({
            code: 'ENOENT'
        });
    });

    it('does not alter the manifest when metadata is incomplete', async () => {
        const { directory, projectFile, original } = await createProject({
            packageDirectories: [{ path: 'force-app', dependencies: [{ package: 'child', versionNumber: '1.0.0.1' }] }],
            packageAliases: { child: '0Ho000000000001' }
        });
        const incompleteReport = { ...childReport, SubscriberPackageVersion: {} };
        const runCommand = commandRunner({ '04t000000000001': incompleteReport }, [packageVersion]);

        await expect(
            runDependencyPreflight({
                projectDirectory: directory,
                projectFilePath: projectFile,
                apply: true,
                runCommand
            })
        ).rejects.toThrow('Missing dependency metadata');
        expect(await readFile(projectFile, 'utf8')).toBe(original);
        await expect(readFile(`${projectFile}.dependencies.backup`, 'utf8')).rejects.toMatchObject({
            code: 'ENOENT'
        });
    });

    it('backs up and atomically applies only an autofix that passes a second full check', async () => {
        const { directory, projectFile } = await createProject({
            packageDirectories: [
                { path: 'force-app', dependencies: [{ package: 'parent', versionNumber: '1.0.0.1' }] }
            ],
            packageAliases: { parent: '0Ho000000000002' },
            unrelatedSetting: true
        });
        const parentVersion = {
            MajorVersion: 1,
            MinorVersion: 0,
            PatchVersion: 0,
            BuildNumber: 1,
            SubscriberPackageVersionId: '04t000000000002'
        };
        const reports: Record<string, unknown> = {
            '04t000000000002': {
                ...parentVersion,
                Package2Id: '0Ho000000000002',
                SubscriberPackageVersion: {
                    Dependencies: { ids: [{ subscriberPackageVersionId: '04t000000000001' }] }
                }
            },
            '04t000000000001': childReport
        };
        const runCommand = vi.fn(async (request: CommandRequest) => {
            const args = request.arguments ?? [];
            if (args[1] === 'version' && args[2] === 'list') {
                return commandResult(
                    request,
                    args[args.indexOf('--packages') + 1] === 'parent' ? [parentVersion] : [packageVersion]
                );
            }
            if (args[1] === 'version' && args[2] === 'report') {
                const id = args[args.indexOf('--package') + 1];
                const report = reports[id ?? ''];
                if (report === undefined) throw new Error(`Unknown package version ${id}`);
                return commandResult(request, report);
            }
            if (args[1] === 'list') {
                return commandResult(request, [{ Id: '0Ho000000000001', Name: 'child' }]);
            }
            throw new Error(`Unexpected command: ${args.join(' ')}`);
        });
        const original = await readFile(projectFile, 'utf8');

        const result = await runDependencyPreflight({
            projectDirectory: directory,
            projectFilePath: projectFile,
            apply: true,
            runCommand
        });

        expect(result.preflight.valid).toBe(true);
        expect(result.applied).toBe(true);
        expect(await readFile(`${projectFile}.dependencies.backup`, 'utf8')).toBe(original);
        const updated = JSON.parse(await readFile(projectFile, 'utf8'));
        expect(updated.unrelatedSetting).toBe(true);
        expect(
            updated.packageDirectories[0].dependencies.map(({ package: name }: { package: string }) => name)
        ).toEqual(['child', 'parent']);
        expect(updated.packageAliases.child).toBe('0Ho000000000001');
    });

    it('exposes read-only preflight and package plan output through dependencies check', async () => {
        const { directory, projectFile, original } = await createProject({
            packageDirectories: [
                { path: 'force-app', dependencies: [{ package: 'child', versionNumber: '1.0.0.LATEST' }] }
            ],
            packageAliases: { child: '0Ho000000000001' }
        });
        const planFilePath = path.join(directory, 'package-plan.json');
        const reportFilePath = path.join(directory, 'preflight.md');
        const runCommand = commandRunner({ '04t000000000001': childReport }, [packageVersion]);
        const stdout: string[] = [];
        const stderr: string[] = [];

        const exitCode = await runCli(
            [
                'dependencies',
                'check',
                '--project-dir',
                directory,
                '--plan-file',
                planFilePath,
                '--report',
                reportFilePath,
                '--json'
            ],
            { stdout: (line) => stdout.push(line), stderr: (line) => stderr.push(line) },
            { runCommand }
        );

        expect(exitCode).toBe(0);
        expect(stderr).toEqual([]);
        expect(stdout.join('\n')).toContain('"operation":"dependencies.check"');
        expect(stdout.join('\n')).toContain('"kind":"operation-completed"');
        expect(await readFile(projectFile, 'utf8')).toBe(original);
        expect(JSON.parse(await readFile(planFilePath, 'utf8')).child.SubscriberPackageVersionId).toBe(
            '04t000000000001'
        );
        expect(await readFile(reportFilePath, 'utf8')).toContain('Result: **PASSED**');
        expect(await readFile(path.join(directory, 'preflight.html'), 'utf8')).toContain('Package dependency check');
    });
});
