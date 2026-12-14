import type { CommandRunner } from './refresh-dependencies.js';
import {
    getDependencyPackageVersionNumber,
    type DependencyEntry,
    type DependencyPackageReport,
    type DependencyPreflightProvider,
    type DependencyProject
} from './dependency-preflight.js';

export interface DependencyPreflightProviderOptions {
    project: DependencyProject;
    projectDirectory: string;
    runCommand: CommandRunner;
    devHub?: string;
    latest?: boolean;
    includeUnreleased?: boolean;
    signal?: AbortSignal;
}

interface PackageVersionRecord extends DependencyPackageReport {
    SubscriberPackageVersionId: string;
}

function isRecord(value: unknown): value is Record<string, unknown> {
    return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function parseCommandResult(stdout: string, command: string): unknown {
    const jsonStart = stdout.indexOf('{');
    if (jsonStart < 0) throw new Error(`${command} returned no JSON response`);
    let response: unknown;
    try {
        response = JSON.parse(stdout.slice(jsonStart));
    } catch {
        throw new Error(`${command} returned malformed JSON`);
    }
    if (!isRecord(response) || response.status !== 0 || !('result' in response)) {
        const message =
            isRecord(response) && typeof response.message === 'string' ? response.message : 'invalid response';
        throw new Error(`${command} failed: ${message}`);
    }
    return response.result;
}

function packageVersionRecord(value: unknown): PackageVersionRecord {
    if (
        !isRecord(value) ||
        typeof value.SubscriberPackageVersionId !== 'string' ||
        !Number.isInteger(value.MajorVersion) ||
        !Number.isInteger(value.MinorVersion) ||
        !Number.isInteger(value.PatchVersion) ||
        !Number.isInteger(value.BuildNumber)
    ) {
        throw new Error('Package version list returned an invalid version record');
    }
    return value as PackageVersionRecord;
}

function requestedVersionMatches(requested: string, version: string): boolean {
    const requestedParts = requested.split('.');
    const versionParts = version.split('.');
    return requestedParts.every(
        (part, index) => part === 'LATEST' || part === 'NEXT' || Number(part) === Number(versionParts[index])
    );
}

function sortVersions(versions: readonly PackageVersionRecord[]): PackageVersionRecord[] {
    return [...versions].sort((first, second) => {
        const firstVersion = getDependencyPackageVersionNumber(first).split('.').map(Number);
        const secondVersion = getDependencyPackageVersionNumber(second).split('.').map(Number);
        return (
            firstVersion
                .map((component, index) => component - (secondVersion[index] ?? 0))
                .find((difference) => difference !== 0) ?? 0
        );
    });
}

/**
 * Creates a read-only Salesforce package metadata provider for recursive preflight checks.
 *
 * @param options - Project aliases, command runner, project directory, and release-selection policy.
 * @returns Provider that resolves version IDs, package metadata, and package names.
 * @throws `Error` When Salesforce CLI fails or returns invalid package metadata.
 */
export function createDependencyPreflightProvider(
    options: DependencyPreflightProviderOptions
): DependencyPreflightProvider {
    const aliases = options.project.packageAliases ?? {};
    const names = new Map(
        Object.entries(aliases)
            .filter((entry): entry is [string, string] => typeof entry[1] === 'string')
            .map(([name, id]) => [id, name])
    );
    let packagesLoaded = false;
    const reports = new Map<string, DependencyPackageReport>();

    const query = async (commandArguments: string[]): Promise<unknown> => {
        const arguments_ = [
            ...commandArguments,
            ...(options.devHub === undefined ? [] : ['--target-dev-hub', options.devHub]),
            '--json'
        ];
        const result = await options.runCommand({
            executable: 'sf',
            arguments: arguments_,
            cwd: options.projectDirectory,
            ...(options.signal === undefined ? {} : { signal: options.signal })
        });
        if (result.failed || result.exitCode !== 0) {
            throw new Error(result.error ?? result.stderr ?? 'Salesforce package metadata query failed');
        }
        return parseCommandResult(result.stdout, `sf ${commandArguments.slice(0, 3).join(' ')}`);
    };

    return {
        async resolve(dependency: DependencyEntry): Promise<string> {
            if (typeof dependency.package !== 'string' || dependency.package.length === 0) {
                throw new Error('Package dependency must declare a package name.');
            }
            const reference = aliases[dependency.package] ?? dependency.package;
            if (/^04t[a-zA-Z0-9]{12}(?:[a-zA-Z0-9]{3})?$/.test(reference)) return reference;
            const versionsPayload = await query([
                'package',
                'version',
                'list',
                '--packages',
                dependency.package,
                ...(options.includeUnreleased ? [] : ['--released']),
                '--order-by',
                'CreatedDate'
            ]);
            if (!Array.isArray(versionsPayload)) {
                throw new Error(`Invalid version list for ${dependency.package}.`);
            }
            const requested = dependency.versionNumber;
            if (
                !options.latest &&
                (typeof requested !== 'string' || !/^\d+\.\d+\.\d+\.(?:LATEST|NEXT|\d+)$/.test(requested))
            ) {
                throw new Error(`Invalid or missing versionNumber for ${dependency.package}.`);
            }
            const sorted = sortVersions(versionsPayload.map(packageVersionRecord));
            const candidates = options.latest
                ? sorted
                : sorted.filter((record) =>
                      requestedVersionMatches(requested as string, getDependencyPackageVersionNumber(record))
                  );
            const selected = candidates.at(-1);
            if (selected === undefined) {
                throw new Error(
                    options.includeUnreleased
                        ? `Cannot resolve version for ${dependency.package} ${typeof requested === 'string' ? requested : ''}.`
                        : `Cannot resolve released version for ${dependency.package} ${typeof requested === 'string' ? requested : ''}.`
                );
            }
            return selected.SubscriberPackageVersionId;
        },
        async report(id: string): Promise<DependencyPackageReport> {
            if (!reports.has(id)) {
                const payload = await query(['package', 'version', 'report', '--package', id, '--verbose']);
                if (!isRecord(payload)) throw new Error(`Invalid package report for ${id}.`);
                reports.set(id, payload);
            }
            return reports.get(id)!;
        },
        async name(id: string): Promise<string> {
            if (!names.has(id) && !packagesLoaded) {
                const payload = await query(['package', 'list']);
                if (!Array.isArray(payload)) throw new Error('Invalid package list response.');
                for (const entry of payload) {
                    if (isRecord(entry) && typeof entry.Id === 'string' && typeof entry.Name === 'string') {
                        names.set(entry.Id, entry.Name);
                    }
                }
                packagesLoaded = true;
            }
            const name = names.get(id);
            if (name === undefined) throw new Error(`Cannot resolve package name for ${id}; check Dev Hub access.`);
            return name;
        }
    };
}
