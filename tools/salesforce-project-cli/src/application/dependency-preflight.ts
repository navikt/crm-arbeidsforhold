/** Resolves recursive Salesforce package requirements and proposes dependency-safe manifest updates. */

export interface DependencyEntry {
    package?: unknown;
    versionNumber?: unknown;
    [key: string]: unknown;
}

export interface DependencyPackageDirectory {
    path: string;
    dependencies?: DependencyEntry[];
    [key: string]: unknown;
}

export interface DependencyProject {
    packageDirectories: DependencyPackageDirectory[];
    packageAliases?: Record<string, string>;
    [key: string]: unknown;
}

export interface DependencyPackageReport {
    SubscriberPackageVersionId?: unknown;
    Package2Id?: unknown;
    MajorVersion?: unknown;
    MinorVersion?: unknown;
    PatchVersion?: unknown;
    BuildNumber?: unknown;
    SubscriberPackageVersion?: {
        Dependencies?: { ids?: unknown } | null;
    } | null;
    [key: string]: unknown;
}

export interface DependencyPreflightProvider {
    resolve(dependency: DependencyEntry): Promise<string>;
    report(subscriberPackageVersionId: string): Promise<DependencyPackageReport>;
    name(packageId: string): Promise<string>;
}

export type DependencyIssue =
    | {
          type: 'missing';
          directory: string;
          package: string;
          parent: string;
          required: string;
          requiredId: string;
      }
    | {
          type: 'conflict';
          directory: string;
          package: string;
          parent: string;
          required: string;
          requiredId: string;
          selected: string;
          selectedId: string;
      }
    | { type: 'order'; directory: string };

export interface DependencyReview {
    directory: string;
    package: string;
    parent: string;
    required: string;
    selected: string;
}

export interface DependencyGraphNode {
    name: string;
    version: string;
    status: 'MISSING' | 'VERSION DIFF' | 'OK';
    selected: string | null;
    review: boolean;
    children: string[];
}

export interface DependencyGraph {
    directory: string;
    roots: string[];
    nodes: Map<string, DependencyGraphNode>;
}

export interface DependencyPreflightResult {
    valid: boolean;
    fixable: boolean;
    errors: string[];
    issues: DependencyIssue[];
    reviews: DependencyReview[];
    graphs: DependencyGraph[];
    project: DependencyProject;
    versions: Record<string, DependencyPackageReport>;
}

export function getDependencyPackageVersionNumber(record: DependencyPackageReport): string {
    const components = [record.MajorVersion, record.MinorVersion, record.PatchVersion, record.BuildNumber];
    if (!components.every((component) => Number.isInteger(component) && Number(component) >= 0)) {
        throw new Error('Package report has invalid version components.');
    }
    return components.join('.');
}

function comparePackageVersions(first: DependencyPackageReport, second: DependencyPackageReport): number {
    return (
        ['MajorVersion', 'MinorVersion', 'PatchVersion', 'BuildNumber']
            .map((key) => Number(first[key]) - Number(second[key]))
            .find((difference) => difference !== 0) ?? 0
    );
}

function dependencyName(dependency: DependencyEntry): string {
    if (typeof dependency.package !== 'string' || dependency.package.length === 0) {
        throw new Error('Package dependency must declare a package name.');
    }
    return dependency.package;
}

function dependencyIds(record: DependencyPackageReport, id: string): string[] {
    const subscriber = record.SubscriberPackageVersion;
    if (subscriber === null || typeof subscriber !== 'object' || !Object.hasOwn(subscriber, 'Dependencies')) {
        throw new Error(`Missing dependency metadata for ${id}; completeness cannot be verified.`);
    }
    const dependencyMetadata = subscriber.Dependencies;
    if (dependencyMetadata === null) return [];
    if (
        dependencyMetadata === undefined ||
        typeof dependencyMetadata !== 'object' ||
        !Array.isArray(dependencyMetadata.ids)
    ) {
        throw new Error(`Missing dependency metadata for ${id}; completeness cannot be verified.`);
    }
    return dependencyMetadata.ids.flatMap((entry: unknown) => {
        if (
            entry === null ||
            typeof entry !== 'object' ||
            !('subscriberPackageVersionId' in entry) ||
            typeof entry.subscriberPackageVersionId !== 'string' ||
            entry.subscriberPackageVersionId.length === 0
        ) {
            throw new Error(`Invalid dependency metadata for ${id}.`);
        }
        return [entry.subscriberPackageVersionId];
    });
}

/**
 * Checks declared package requirements recursively without mutating the supplied project.
 *
 * Missing dependencies and incorrect order are represented in `project` as a proposed manifest
 * while the result remains invalid until the caller explicitly applies that proposal.
 */
export async function checkProjectDependencies(
    project: DependencyProject,
    provider: DependencyPreflightProvider,
    progress: (message: string) => void = () => undefined
): Promise<DependencyPreflightResult> {
    if (!Array.isArray(project.packageDirectories)) throw new Error('packageDirectories must be an array.');
    const updated = structuredClone(project);
    const packageAliases = updated.packageAliases ?? (updated.packageAliases = {});
    const errors: string[] = [];
    const issues: DependencyIssue[] = [];
    const reviews: DependencyReview[] = [];
    const graphs: DependencyGraph[] = [];
    const reports = new Map<string, DependencyPackageReport>();
    const knownNames = new Map<string, string>();
    const versions: Record<string, DependencyPackageReport> = {};

    const report = async (id: string): Promise<DependencyPackageReport> => {
        if (!reports.has(id)) {
            const record = await provider.report(id);
            if (
                record.SubscriberPackageVersionId !== id ||
                typeof record.Package2Id !== 'string' ||
                !record.Package2Id
            ) {
                throw new Error(`Invalid package report for ${id}.`);
            }
            getDependencyPackageVersionNumber(record);
            dependencyIds(record, id);
            reports.set(id, record);
        }
        return reports.get(id)!;
    };

    const total = updated.packageDirectories.reduce(
        (count, directory) => count + (directory.dependencies?.length ?? 0),
        0
    );
    let completed = 0;
    for (const directory of updated.packageDirectories) {
        if (!directory.dependencies?.length) continue;
        const selected = new Map<string, { dependency: DependencyEntry; id: string }>();
        for (const dependency of directory.dependencies) {
            const name = dependencyName(dependency);
            progress(`[${++completed}/${total}] ${name} (${directory.path})`);
            const id = await provider.resolve(dependency);
            const record = await report(id);
            progress(`  Selected ${getDependencyPackageVersionNumber(record)}`);
            if (versions[name] !== undefined && versions[name].SubscriberPackageVersionId !== id) {
                throw new Error(`Conflicting versions for ${name} across package directories.`);
            }
            knownNames.set(record.Package2Id as string, name);
            versions[name] = record;
            if (selected.has(record.Package2Id as string)) {
                throw new Error(`Duplicate package declaration: ${name}`);
            }
            selected.set(record.Package2Id as string, { dependency, id });
        }

        const ordered: DependencyEntry[] = [];
        const declared = new Set(selected.keys());
        const graph: DependencyGraph = {
            directory: directory.path,
            roots: [...selected.values()].map(({ id }) => id),
            nodes: new Map()
        };
        graphs.push(graph);
        const visited = new Set<string>();
        const visiting = new Set<string>();
        progress(`Checking recursive requirements: ${directory.path}`);

        const visit = async (id: string, parent: string): Promise<void> => {
            if (visiting.has(id)) throw new Error(`Dependency cycle: ${[...visiting, id].join(' -> ')}`);
            const record = await report(id);
            const packageId = record.Package2Id as string;
            const name = knownNames.get(packageId) ?? (await provider.name(packageId));
            knownNames.set(packageId, name);
            const existing = selected.get(packageId);
            const selectedRecord = existing === undefined ? null : await report(existing.id);
            const versionDifference = selectedRecord === null ? 0 : comparePackageVersions(selectedRecord, record);

            if (!graph.nodes.has(id)) {
                graph.nodes.set(id, {
                    name,
                    version: getDependencyPackageVersionNumber(record),
                    status: !declared.has(packageId) ? 'MISSING' : versionDifference < 0 ? 'VERSION DIFF' : 'OK',
                    selected:
                        existing !== undefined && existing.id !== id
                            ? getDependencyPackageVersionNumber(await report(existing.id))
                            : null,
                    review: versionDifference > 0,
                    children: []
                });
            }

            if (existing !== undefined && existing.id !== id) {
                if (versionDifference >= 0) {
                    if (versionDifference > 0) {
                        reviews.push({
                            directory: directory.path,
                            package: name,
                            parent,
                            required: getDependencyPackageVersionNumber(record),
                            selected: getDependencyPackageVersionNumber(selectedRecord!)
                        });
                    }
                    await visit(existing.id, parent);
                    return;
                }
                const selectedVersion = getDependencyPackageVersionNumber(selectedRecord!);
                errors.push(
                    `${directory.path}: version mismatch: ${parent} requires ${name} ${getDependencyPackageVersionNumber(record)} (${id}), declared ${existing.id}. Upgrade required.`
                );
                issues.push({
                    type: 'conflict',
                    directory: directory.path,
                    package: name,
                    parent,
                    required: getDependencyPackageVersionNumber(record),
                    requiredId: id,
                    selected: selectedVersion,
                    selectedId: existing.id
                });
                return;
            }

            if (!declared.has(packageId)) {
                errors.push(
                    `${directory.path}: ${parent} requires missing ${name} ${getDependencyPackageVersionNumber(record)} (${id}).`
                );
                issues.push({
                    type: 'missing',
                    directory: directory.path,
                    package: name,
                    parent,
                    required: getDependencyPackageVersionNumber(record),
                    requiredId: id
                });
            }

            if (visited.has(id)) return;
            if (existing === undefined) {
                const priorAlias = packageAliases[name];
                if (priorAlias !== undefined && priorAlias !== packageId) {
                    throw new Error(`Alias collision for ${name}; resolve it manually.`);
                }
                packageAliases[name] = packageId;
                selected.set(packageId, {
                    id,
                    dependency: { package: name, versionNumber: getDependencyPackageVersionNumber(record) }
                });
                versions[name] = record;
            }
            visiting.add(id);
            progress(`  Checking requirements: ${name} ${getDependencyPackageVersionNumber(record)}`);
            const children = dependencyIds(record, id);
            graph.nodes.get(id)!.children.push(...children);
            for (const child of children) {
                await visit(child, `${name} ${getDependencyPackageVersionNumber(record)}`);
            }
            visiting.delete(id);
            visited.add(id);
            const selectedDependency = selected.get(packageId)?.dependency;
            if (selectedDependency === undefined) {
                throw new Error(`Unable to resolve dependency order for ${name}.`);
            }
            ordered.push(selectedDependency);
        };

        for (const { id } of [...selected.values()]) await visit(id, directory.path);
        if (JSON.stringify(ordered) !== JSON.stringify(directory.dependencies)) {
            if (ordered.length === directory.dependencies.length) {
                errors.push(`${directory.path}: incorrect installation order; dependencies must precede dependants.`);
                issues.push({ type: 'order', directory: directory.path });
            }
            directory.dependencies = ordered;
        }
    }

    return { valid: errors.length === 0, fixable: true, errors, issues, reviews, graphs, project: updated, versions };
}

/**
 * Applies safe dependency changes to an in-memory project and rechecks the full graph.
 *
 * The caller remains responsible for backing up and atomically writing the returned manifest.
 */
export async function fixProjectDependencies(
    project: DependencyProject,
    result: DependencyPreflightResult,
    provider: DependencyPreflightProvider,
    progress: (message: string) => void = () => undefined
): Promise<DependencyPreflightResult> {
    let updated = structuredClone(project);
    updated.packageAliases ??= {};
    let checked = result;
    const pinned = new Map(Object.entries(result.versions));
    const attempted = new Set<string>();
    const pinnedProvider: DependencyPreflightProvider = {
        ...provider,
        resolve: async (dependency) =>
            (pinned.get(dependencyName(dependency))?.SubscriberPackageVersionId as string | undefined) ??
            provider.resolve(dependency)
    };

    while (!checked.valid) {
        const conflicts = checked.issues.filter((issue) => issue.type === 'conflict');
        if (conflicts.length > 0) {
            const upgrades = new Set<string>();
            for (const issue of conflicts) {
                const required = await provider.report(issue.requiredId);
                const selected = pinned.get(issue.package);
                if (selected === undefined || comparePackageVersions(required, selected) > 0) {
                    progress(
                        `Upgrade: ${issue.package} ${selected === undefined ? 'NOT DECLARED' : getDependencyPackageVersionNumber(selected)} -> ${getDependencyPackageVersionNumber(required)}`
                    );
                    pinned.set(issue.package, required);
                }
                upgrades.add(issue.package);
                const directory = updated.packageDirectories.find((entry) => entry.path === issue.directory);
                if (directory === undefined) throw new Error(`Unknown package directory: ${issue.directory}`);
                directory.dependencies ??= [];
                if (!directory.dependencies.some((dependency) => dependencyName(dependency) === issue.package)) {
                    directory.dependencies.push({ package: issue.package });
                }
            }
            for (const directory of updated.packageDirectories) {
                for (const dependency of directory.dependencies ?? []) {
                    const name = dependencyName(dependency);
                    if (upgrades.has(name)) {
                        dependency.versionNumber = getDependencyPackageVersionNumber(pinned.get(name)!);
                    }
                }
            }
            for (const name of upgrades) {
                if (updated.packageAliases?.[name]?.startsWith('04t')) {
                    updated.packageAliases[name] = pinned.get(name)!.SubscriberPackageVersionId as string;
                }
            }
        } else {
            updated = structuredClone(checked.project);
            for (const [name, record] of Object.entries(checked.versions)) pinned.set(name, record);
        }

        const signature = JSON.stringify(updated);
        if (attempted.has(signature)) {
            throw new Error('Autofix could not resolve all dependency issues. No manifest changes were written.');
        }
        attempted.add(signature);
        checked = await checkProjectDependencies(updated, pinnedProvider, progress);
    }

    progress('Autofix validation PASSED: upgraded versions, dependencies and installation order checked.');
    return checked;
}
