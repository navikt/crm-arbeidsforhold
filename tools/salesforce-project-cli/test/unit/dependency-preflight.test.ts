import { describe, expect, it } from 'vitest';
import { checkProjectDependencies, fixProjectDependencies } from '../../src/application/dependency-preflight.js';
import type {
    DependencyPackageReport,
    DependencyPreflightProvider,
    DependencyProject
} from '../../src/application/dependency-preflight.js';

function packageReport(
    id: string,
    packageId: string,
    version: [number, number, number, number],
    dependencies: string[] | null = []
): DependencyPackageReport {
    return {
        SubscriberPackageVersionId: id,
        Package2Id: packageId,
        MajorVersion: version[0],
        MinorVersion: version[1],
        PatchVersion: version[2],
        BuildNumber: version[3],
        SubscriberPackageVersion: {
            Dependencies: {
                ids: (dependencies ?? []).map((subscriberPackageVersionId) => ({ subscriberPackageVersionId }))
            }
        }
    };
}

function createProvider(
    reports: Record<string, DependencyPackageReport>,
    packageIds: Record<string, string>
): DependencyPreflightProvider {
    const packageNames = Object.fromEntries(
        Object.entries(packageIds).flatMap(([name, versionId]) => {
            const packageId = reports[versionId]?.Package2Id;
            return typeof packageId === 'string' ? [[packageId, name]] : [];
        })
    );
    return {
        async resolve(dependency) {
            if (typeof dependency.package !== 'string') throw new Error('Missing package name');
            const id = packageIds[dependency.package];
            if (id === undefined) throw new Error(`Unknown package ${dependency.package}`);
            return id;
        },
        async report(id) {
            const record = reports[id];
            if (record === undefined) throw new Error(`Unknown version ${id}`);
            return record;
        },
        async name(id) {
            const name = packageNames[id];
            if (name === undefined) throw new Error(`Unknown package id ${id}`);
            return name;
        }
    };
}

describe('dependency preflight', () => {
    it('finds transitive missing dependencies and proposes dependency-first order without mutating input', async () => {
        const project: DependencyProject = {
            packageDirectories: [{ path: 'force-app', dependencies: [{ package: 'parent' }] }],
            packageAliases: { parent: 'parent-package', child: 'child-package' }
        };
        const provider = createProvider(
            {
                parentVersion: packageReport('parentVersion', 'parent-package', [1, 0, 0, 1], ['childVersion']),
                childVersion: packageReport('childVersion', 'child-package', [1, 0, 0, 2])
            },
            { parent: 'parentVersion', child: 'childVersion' }
        );

        const result = await checkProjectDependencies(project, provider);

        expect(result.valid).toBe(false);
        expect(result.issues).toContainEqual({
            type: 'missing',
            directory: 'force-app',
            package: 'child',
            parent: 'parent 1.0.0.1',
            required: '1.0.0.2',
            requiredId: 'childVersion'
        });
        expect(result.project.packageDirectories[0]?.dependencies?.map(({ package: name }) => name)).toEqual([
            'child',
            'parent'
        ]);
        expect(project.packageDirectories[0]?.dependencies).toEqual([{ package: 'parent' }]);
    });

    it('accepts a higher declared version and records it as informational review', async () => {
        const project: DependencyProject = {
            packageDirectories: [
                {
                    path: 'force-app',
                    dependencies: [{ package: 'child', versionNumber: '1.0.0.10' }, { package: 'parent' }]
                }
            ],
            packageAliases: { parent: 'parent-package', child: 'child-package' }
        };
        const provider = createProvider(
            {
                parentVersion: packageReport('parentVersion', 'parent-package', [1, 0, 0, 1], ['requiredChild']),
                selectedChild: packageReport('selectedChild', 'child-package', [1, 0, 0, 10]),
                requiredChild: packageReport('requiredChild', 'child-package', [1, 0, 0, 2])
            },
            { parent: 'parentVersion', child: 'selectedChild' }
        );

        const result = await checkProjectDependencies(project, provider);

        expect(result.valid).toBe(true);
        expect(result.reviews).toEqual([
            {
                directory: 'force-app',
                package: 'child',
                parent: 'parent 1.0.0.1',
                required: '1.0.0.2',
                selected: '1.0.0.10'
            }
        ]);
    });

    it('fails closed for missing dependency metadata and cycles', async () => {
        const incomplete = packageReport('parentVersion', 'parent-package', [1, 0, 0, 1]);
        if (incomplete.SubscriberPackageVersion !== null && incomplete.SubscriberPackageVersion !== undefined) {
            delete incomplete.SubscriberPackageVersion.Dependencies;
        }
        const incompleteProvider = createProvider({ parentVersion: incomplete }, { parent: 'parentVersion' });
        const project: DependencyProject = {
            packageDirectories: [{ path: 'force-app', dependencies: [{ package: 'parent' }] }]
        };

        await expect(checkProjectDependencies(project, incompleteProvider)).rejects.toThrow(
            'Missing dependency metadata'
        );

        const cycleProvider = createProvider(
            { parentVersion: packageReport('parentVersion', 'parent-package', [1, 0, 0, 1], ['parentVersion']) },
            { parent: 'parentVersion' }
        );
        await expect(checkProjectDependencies(project, cycleProvider)).rejects.toThrow('Dependency cycle');
    });

    it('autofix upgrades to the highest required release and revalidates the resulting project', async () => {
        const project: DependencyProject = {
            packageDirectories: [
                {
                    path: 'force-app',
                    dependencies: [{ package: 'child', versionNumber: '1.0.0.1' }, { package: 'parent' }]
                }
            ],
            packageAliases: { child: 'child-package', parent: 'parent-package' }
        };
        const provider = createProvider(
            {
                selectedChild: packageReport('selectedChild', 'child-package', [1, 0, 0, 1]),
                requiredChild: packageReport('requiredChild', 'child-package', [1, 0, 0, 5]),
                parentVersion: packageReport('parentVersion', 'parent-package', [1, 0, 0, 1], ['requiredChild'])
            },
            { child: 'selectedChild', parent: 'parentVersion' }
        );
        const initial = await checkProjectDependencies(project, provider);

        const fixed = await fixProjectDependencies(project, initial, provider);

        expect(fixed.valid).toBe(true);
        expect(fixed.project.packageDirectories[0]?.dependencies).toEqual([
            { package: 'child', versionNumber: '1.0.0.5' },
            { package: 'parent' }
        ]);
        expect(project.packageDirectories[0]?.dependencies?.[0]?.versionNumber).toBe('1.0.0.1');
    });
});
