import { copyFile, lstat, readFile, rename, rm, writeFile } from 'node:fs/promises';
import { constants as fsConstants } from 'node:fs';
import { randomUUID } from 'node:crypto';
import path from 'node:path';
import {
    checkProjectDependencies,
    fixProjectDependencies,
    type DependencyPackageDirectory,
    type DependencyPreflightResult,
    type DependencyProject
} from './dependency-preflight.js';
import { writeDependencyPreflightReports, type DependencyPreflightReportPaths } from './dependency-report.js';
import { createDependencyPreflightProvider } from './dependency-preflight-provider.js';
import type { CommandRunner } from './refresh-dependencies.js';

export interface RunDependencyPreflightOptions {
    projectDirectory: string;
    projectFilePath?: string;
    planFilePath?: string;
    reportFilePath?: string;
    devHub?: string;
    includeUnreleased?: boolean;
    latest?: boolean;
    apply?: boolean;
    runCommand: CommandRunner;
    progress?: (message: string) => void;
    signal?: AbortSignal;
}

export interface RunDependencyPreflightResult {
    preflight: DependencyPreflightResult;
    applied: boolean;
    backupPath?: string;
    planFilePath?: string;
    reportPaths?: DependencyPreflightReportPaths;
}

function isRecord(value: unknown): value is Record<string, unknown> {
    return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function validateProjectDocument(value: unknown): DependencyProject {
    if (!isRecord(value) || !Array.isArray(value.packageDirectories)) {
        throw new Error('sfdx-project.json packageDirectories must be an array.');
    }
    const packageDirectories: DependencyPackageDirectory[] = value.packageDirectories.map((directory) => {
        if (!isRecord(directory) || typeof directory.path !== 'string' || directory.path.length === 0) {
            throw new Error('sfdx-project.json contains an invalid package directory.');
        }
        if (directory.dependencies !== undefined && !Array.isArray(directory.dependencies)) {
            throw new Error(`${directory.path}: dependencies must be an array.`);
        }
        return directory as DependencyPackageDirectory;
    });
    const aliases = value.packageAliases;
    if (
        aliases !== undefined &&
        (!isRecord(aliases) || Object.values(aliases).some((alias) => typeof alias !== 'string'))
    ) {
        throw new Error('sfdx-project.json packageAliases must map names to strings.');
    }
    return {
        ...value,
        packageDirectories,
        ...(aliases === undefined ? {} : { packageAliases: aliases as Record<string, string> })
    };
}

async function assertNotSymlink(filePath: string): Promise<void> {
    try {
        if ((await lstat(filePath)).isSymbolicLink()) {
            throw new Error(`Dependency preflight path must not be a symbolic link: ${filePath}`);
        }
    } catch (error) {
        if (error instanceof Error && 'code' in error && error.code === 'ENOENT') return;
        throw error;
    }
}

async function assertDoesNotExist(filePath: string): Promise<void> {
    try {
        await lstat(filePath);
    } catch (error) {
        if (error instanceof Error && 'code' in error && error.code === 'ENOENT') return;
        throw error;
    }
    throw new Error(`Dependency preflight output already exists: ${filePath}`);
}

async function writeManifestAtomically(
    projectFilePath: string,
    original: string,
    project: DependencyProject
): Promise<string | undefined> {
    const serialized = `${JSON.stringify(project, null, 4)}\n`;
    if (serialized === original) return undefined;
    const backupPath = `${projectFilePath}.dependencies.backup`;
    await assertNotSymlink(backupPath);
    await assertDoesNotExist(backupPath);
    if ((await readFile(projectFilePath, 'utf8')) !== original) {
        throw new Error('Project file changed during dependency check; retry after reviewing it.');
    }
    const temporaryPath = `${projectFilePath}.dependencies-${process.pid}-${randomUUID()}.tmp`;
    try {
        await writeFile(temporaryPath, serialized, { encoding: 'utf8', flag: 'wx' });
        await copyFile(projectFilePath, backupPath, fsConstants.COPYFILE_EXCL);
        await rename(temporaryPath, projectFilePath);
        return backupPath;
    } finally {
        await rm(temporaryPath, { force: true });
    }
}

async function writePlan(planFilePath: string, result: DependencyPreflightResult): Promise<void> {
    await assertNotSymlink(planFilePath);
    await writeFile(planFilePath, JSON.stringify(result.versions), { encoding: 'utf8', flag: 'wx' });
}

/**
 * Runs a recursive Salesforce dependency check, with optional validated manifest autofix.
 *
 * Manifest changes are written only after the fixed dependency graph passes a second check.
 * The original file is copied to a sibling backup before atomic replacement.
 *
 * @param options - Project paths, release policy, command runner, and optional output hooks.
 * @returns The checked graph and any manifest backup or package plan written.
 * @throws `Error` When project data, Salesforce responses, or safe filesystem operations fail.
 */
export async function runDependencyPreflight(
    options: RunDependencyPreflightOptions
): Promise<RunDependencyPreflightResult> {
    const projectDirectory = path.resolve(options.projectDirectory);
    const projectFilePath = path.resolve(projectDirectory, options.projectFilePath ?? 'sfdx-project.json');
    const planFilePath = options.planFilePath === undefined ? undefined : path.resolve(options.planFilePath);
    const reportFilePath = options.reportFilePath === undefined ? undefined : path.resolve(options.reportFilePath);
    if (planFilePath === projectFilePath || planFilePath === `${projectFilePath}.dependencies.backup`) {
        throw new Error('Plan file must be separate from the project file and its dependency backup.');
    }
    if (reportFilePath !== undefined && planFilePath !== undefined) {
        const htmlReportPath = `${reportFilePath.slice(0, -3)}.html`;
        if (reportFilePath === planFilePath || htmlReportPath === planFilePath) {
            throw new Error('Dependency reports and package plan must use separate files.');
        }
    }
    await assertNotSymlink(projectFilePath);
    if (planFilePath !== undefined) await assertDoesNotExist(planFilePath);
    const original = await readFile(projectFilePath, 'utf8');
    let project: DependencyProject;
    try {
        project = validateProjectDocument(JSON.parse(original));
    } catch (error) {
        if (error instanceof SyntaxError) throw new Error('sfdx-project.json is not valid JSON');
        throw error;
    }

    const provider = createDependencyPreflightProvider({
        project,
        projectDirectory,
        runCommand: options.runCommand,
        ...(options.devHub === undefined ? {} : { devHub: options.devHub }),
        ...(options.latest === undefined ? {} : { latest: options.latest }),
        ...(options.includeUnreleased === undefined ? {} : { includeUnreleased: options.includeUnreleased }),
        ...(options.signal === undefined ? {} : { signal: options.signal })
    });
    let preflight = await checkProjectDependencies(project, provider, options.progress);
    if (!preflight.valid && options.apply) {
        preflight = await fixProjectDependencies(project, preflight, provider, options.progress);
    }
    const reportPaths =
        reportFilePath === undefined
            ? undefined
            : await writeDependencyPreflightReports({
                  result: preflight,
                  projectFilePath,
                  reportFilePath
              });

    if (planFilePath !== undefined && preflight.valid) {
        if (options.apply) {
            const backupPath = await writeManifestAtomically(projectFilePath, original, preflight.project);
            await writePlan(planFilePath, preflight);
            return {
                preflight,
                applied: backupPath !== undefined,
                ...(backupPath === undefined ? {} : { backupPath }),
                ...(reportPaths === undefined ? {} : { reportPaths }),
                planFilePath
            };
        }
        await writePlan(planFilePath, preflight);
        return { preflight, applied: false, planFilePath, ...(reportPaths === undefined ? {} : { reportPaths }) };
    }

    if (!preflight.valid || !options.apply) {
        return { preflight, applied: false, ...(reportPaths === undefined ? {} : { reportPaths }) };
    }
    const backupPath = await writeManifestAtomically(projectFilePath, original, preflight.project);
    return {
        preflight,
        applied: backupPath !== undefined,
        ...(reportPaths === undefined ? {} : { reportPaths }),
        ...(backupPath === undefined ? {} : { backupPath })
    };
}
