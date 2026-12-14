import { randomUUID } from 'node:crypto';
import { lstat, readFile, rename, unlink, writeFile } from 'node:fs/promises';
import path from 'node:path';
import type { ProjectConfiguration } from '../domain/config.js';

export interface InitializeProjectConfigurationOptions {
    projectDirectory: string;
    configurationFile?: string;
    configuration: ProjectConfiguration;
    force: boolean;
    dryRun: boolean;
}

export interface InitializeProjectConfigurationResult {
    filePath: string;
    contents: string;
    written: boolean;
}

function isMissingFile(error: unknown): boolean {
    return error instanceof Error && 'code' in error && error.code === 'ENOENT';
}

export async function initializeProjectConfiguration(
    options: InitializeProjectConfigurationOptions
): Promise<InitializeProjectConfigurationResult> {
    const projectDirectory = path.resolve(options.projectDirectory);
    const filePath = path.resolve(projectDirectory, options.configurationFile ?? 'sf-project.config.json');
    const existingMetadata = await lstat(filePath).catch((error: unknown) => {
        if (isMissingFile(error)) return undefined;
        throw error;
    });
    if (existingMetadata?.isSymbolicLink()) {
        throw new Error(`Configuration path must not be a symbolic link: ${filePath}`);
    }

    let existing: Record<string, unknown> = {};
    if (existingMetadata !== undefined) {
        if (!existingMetadata.isFile()) throw new Error(`Configuration path is not a regular file: ${filePath}`);
        if (!options.force && !options.dryRun) {
            throw new Error(`${filePath} already exists. Use --force to update it; unmanaged keys are preserved.`);
        }
        try {
            const parsed: unknown = JSON.parse(await readFile(filePath, 'utf8'));
            if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
                throw new Error('Configuration must contain a JSON object.');
            }
            existing = parsed as Record<string, unknown>;
        } catch (error) {
            throw new Error(`Unable to read existing configuration ${filePath}: ${String(error)}`);
        }
    }

    const configuration = options.configuration;
    const generated: Record<string, unknown> = {
        schemaVersion: 1,
        ...(configuration.defaultOrgAlias === undefined ? {} : { defaultOrgAlias: configuration.defaultOrgAlias }),
        scratchDefinition: path.relative(projectDirectory, configuration.scratchDefinition),
        scratchDurationDays: configuration.scratchDurationDays,
        permissionSets: configuration.permissionSets,
        dummyDataPlan:
            configuration.dummyDataPlan === null ? null : path.relative(projectDirectory, configuration.dummyDataPlan),
        communityName: configuration.communityName,
        workflows: {
            ...configuration.workflows,
            'scratch-setup': configuration.workflows['scratch-setup'] ?? [
                { type: 'org.create' },
                { type: 'packages.install' },
                { type: 'project.configure' }
            ]
        },
        postSteps: configuration.postSteps,
        pool: configuration.pool,
        packageInstallKeyEnvironmentVariable: configuration.packageInstallKeyEnvironmentVariable,
        coverage: configuration.coverage
    };
    const contents = `${JSON.stringify({ ...existing, ...generated }, null, 4)}\n`;
    if (!options.dryRun) {
        const temporaryPath = `${filePath}.sf-project-${randomUUID()}.tmp`;
        try {
            await writeFile(temporaryPath, contents, { flag: 'wx' });
            await rename(temporaryPath, filePath);
        } finally {
            await unlink(temporaryPath).catch((error: unknown) => {
                if (!isMissingFile(error)) throw error;
            });
        }
    }
    return { filePath, contents, written: !options.dryRun };
}
