import { describe, expect, it, vi } from 'vitest';
import { createDependencyPreflightProvider } from '../../src/application/dependency-preflight-provider.js';
import type { DependencyProject } from '../../src/application/dependency-preflight.js';
import type { CommandRequest, CommandResult } from '../../src/infrastructure/command-runner.js';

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

const versions = [
    {
        MajorVersion: 1,
        MinorVersion: 2,
        PatchVersion: 0,
        BuildNumber: 2,
        SubscriberPackageVersionId: '04t000000000002'
    },
    {
        MajorVersion: 1,
        MinorVersion: 2,
        PatchVersion: 0,
        BuildNumber: 10,
        SubscriberPackageVersionId: '04t000000000010'
    }
];

describe('dependency preflight provider', () => {
    it('selects the highest matching version numerically and defaults to released versions', async () => {
        const runCommand = vi.fn(async (request: CommandRequest) => commandResult(request, versions));
        const project: DependencyProject = {
            packageDirectories: [{ path: 'force-app', dependencies: [] }],
            packageAliases: { packageOne: '0Ho000000000001' }
        };
        const provider = createDependencyPreflightProvider({
            project,
            projectDirectory: '/workspace',
            runCommand
        });

        await expect(provider.resolve({ package: 'packageOne', versionNumber: '1.2.0.LATEST' })).resolves.toBe(
            '04t000000000010'
        );
        expect(runCommand).toHaveBeenCalledWith(
            expect.objectContaining({
                executable: 'sf',
                cwd: '/workspace',
                arguments: [
                    'package',
                    'version',
                    'list',
                    '--packages',
                    'packageOne',
                    '--released',
                    '--order-by',
                    'CreatedDate',
                    '--json'
                ]
            })
        );
    });

    it('supports direct subscriber version IDs without querying a version list', async () => {
        const runCommand = vi.fn(async (request: CommandRequest) => commandResult(request, []));
        const provider = createDependencyPreflightProvider({
            project: { packageDirectories: [], packageAliases: { packageOne: '04t000000000001' } },
            projectDirectory: '/workspace',
            runCommand
        });

        await expect(provider.resolve({ package: 'packageOne' })).resolves.toBe('04t000000000001');
        expect(runCommand).not.toHaveBeenCalled();
    });

    it('includes unreleased versions only when requested and forwards the selected dev hub', async () => {
        const runCommand = vi.fn(async (request: CommandRequest) => commandResult(request, versions));
        const provider = createDependencyPreflightProvider({
            project: { packageDirectories: [] },
            projectDirectory: '/workspace',
            devHub: 'local-hub',
            includeUnreleased: true,
            runCommand
        });

        await expect(provider.resolve({ package: 'packageOne', versionNumber: '1.2.0.10' })).resolves.toBe(
            '04t000000000010'
        );
        const arguments_ = runCommand.mock.calls[0]?.[0].arguments ?? [];
        expect(arguments_).not.toContain('--released');
        expect(arguments_).toContain('--target-dev-hub');
        expect(arguments_).toContain('local-hub');
    });

    it('rejects invalid constraints and unavailable releases instead of guessing', async () => {
        const runCommand = vi.fn(async (request: CommandRequest) => commandResult(request, versions));
        const provider = createDependencyPreflightProvider({
            project: { packageDirectories: [] },
            projectDirectory: '/workspace',
            runCommand
        });

        await expect(provider.resolve({ package: 'packageOne', versionNumber: 'latest' })).rejects.toThrow(
            'Invalid or missing versionNumber'
        );
        await expect(provider.resolve({ package: 'packageOne', versionNumber: '2.0.0.LATEST' })).rejects.toThrow(
            'Cannot resolve released version'
        );
    });
});
