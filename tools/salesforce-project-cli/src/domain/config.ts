/**
 * Loads Salesforce project settings into the normalized configuration used by application services.
 * Paths are resolved absolutely, optional tool settings receive defaults, and malformed configuration fails validation.
 */
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { z } from 'zod';
import type { KeychainLocation } from '../infrastructure/package-install-key.js';
import type { PackageDependency } from './packages.js';

/** Built-in post-steps every project can select; a project may declare additional named steps. */
export const BUILTIN_POST_STEPS = ['deploy', 'permsets', 'data', 'community', 'altinn-scenario-users'] as const;

/**
 * Default per-command timeouts applied when neither `sf-project.config.json` nor a CLI flag
 * overrides them. Read-only inspection commands fail fast; mutating commands (org lifecycle,
 * package operations, dependency retrieval, post-steps) allow enough time for Salesforce CLI
 * operations that can legitimately take minutes.
 */
export const DEFAULT_COMMAND_TIMEOUTS = Object.freeze({
    readMs: 30_000,
    mutationMs: 600_000
});

const dependencySchema = z.object({
    package: z.string().min(1),
    versionNumber: z.string().optional()
});

const packageDirectorySchema = z.object({
    path: z.string().min(1),
    package: z.string().min(1).optional(),
    dependencies: z.array(dependencySchema).optional()
});

const sfdxProjectSchema = z.object({
    packageDirectories: z.array(packageDirectorySchema).min(1),
    packageAliases: z.record(z.string(), z.string().min(1)).default({}),
    packageKeyConfig: z.record(z.string(), z.boolean()).default({})
});

const customPostStepSchema = z.object({
    name: z.string().min(1),
    executable: z.string().min(1),
    arguments: z.array(z.string()).default([]),
    label: z.string().min(1).optional()
});

const workflowStepSchema = z.discriminatedUnion('type', [
    z.object({ type: z.literal('org.create') }).strict(),
    z.object({ type: z.literal('org.replace') }).strict(),
    z.object({ type: z.literal('packages.install'), installLatest: z.boolean().optional() }).strict(),
    z.object({ type: z.literal('packages.update'), installLatest: z.boolean().optional() }).strict(),
    z
        .object({
            type: z.literal('project.configure'),
            postSteps: z.array(z.string().min(1)).optional(),
            skipPackages: z.boolean().optional(),
            fullDeploy: z.boolean().optional(),
            installLatest: z.boolean().optional()
        })
        .strict(),
    z.object({ type: z.literal('dependencies.refresh') }).strict()
]);

const workflowsSchema = z.record(z.string().min(1), z.array(workflowStepSchema).min(1)).default({});

const dummyUsersSchema = z.object({
    file: z.string().min(1),
    profileName: z.string().min(1).default('Standard User'),
    profileAssignments: z
        .array(
            z.object({
                profileName: z.string().min(1),
                usernames: z.array(z.string().min(1)).min(1)
            })
        )
        .default([]),
    permissionSetAssignments: z
        .array(
            z.object({
                permissionSets: z.array(z.string().min(1)).min(1),
                usernames: z.array(z.string().min(1)).min(1)
            })
        )
        .default([])
});

const coverageSchema = z.object({
    minimumPercent: z.number().min(0).max(100).default(75),
    testClass: z.string().min(1).nullable().default(null),
    classNamePattern: z.string().min(1).default('%')
});

const toolConfigSchema = z
    .object({
        schemaVersion: z.literal(1).default(1),
        defaultOrgAlias: z.string().min(1).optional(),
        scratchDefinition: z.string().min(1).default('config/project-scratch-def.json'),
        scratchDurationDays: z.number().int().min(1).max(30).default(14),
        permissionSets: z.array(z.string().min(1)).default([]),
        dummyDataPlan: z.string().min(1).nullable().default(null),
        communityName: z.string().min(1).nullable().default(null),
        workflows: workflowsSchema,
        dummyUsers: dummyUsersSchema.optional(),
        coverage: coverageSchema.default({ minimumPercent: 75, testClass: null, classNamePattern: '%' }),
        postSteps: z.array(z.string().min(1)).default(['deploy']),
        customPostSteps: z.array(customPostStepSchema).default([]),
        pool: z
            .object({
                use: z.boolean().default(false),
                tag: z.string().min(1).default('dev'),
                devHub: z.string().min(1).optional(),
                fallbackToCreate: z.boolean().default(true)
            })
            .default({ use: false, tag: 'dev', fallbackToCreate: true }),
        packageInstallKeyEnvironmentVariable: z.string().min(1).default('PACKAGE_INSTALL_KEY'),
        packageInstallKeychain: z
            .object({ service: z.string().min(1), account: z.string().min(1).optional() })
            .strict()
            .optional(),
        commandTimeouts: z
            .object({
                readMs: z.number().int().positive().default(DEFAULT_COMMAND_TIMEOUTS.readMs),
                mutationMs: z.number().int().positive().default(DEFAULT_COMMAND_TIMEOUTS.mutationMs)
            })
            .default({ ...DEFAULT_COMMAND_TIMEOUTS }),
        dependencySourcePolicy: z
            .object({
                preserveRootFiles: z.array(z.string().min(1)).default(['README.md']),
                requireLocalDirectories: z.boolean().default(true)
            })
            .default({ preserveRootFiles: ['README.md'], requireLocalDirectories: true })
    })
    .superRefine((config, ctx) => {
        const profileUsernames =
            config.dummyUsers?.profileAssignments.flatMap((assignment) => assignment.usernames) ?? [];
        const duplicateProfileUsernames = profileUsernames.filter(
            (username, index) => profileUsernames.indexOf(username) !== index
        );
        for (const username of new Set(duplicateProfileUsernames)) {
            ctx.addIssue({
                code: z.ZodIssueCode.custom,
                path: ['dummyUsers', 'profileAssignments'],
                message: `dummyUsers assigns more than one profile to username: ${username}`
            });
        }

        const customNames = config.customPostSteps.map((step) => step.name);
        for (const name of customNames) {
            if ((BUILTIN_POST_STEPS as readonly string[]).includes(name)) {
                ctx.addIssue({
                    code: z.ZodIssueCode.custom,
                    path: ['customPostSteps'],
                    message: `customPostSteps name collides with a built-in post-step: ${name}`
                });
            }
        }
        const duplicateCustomNames = customNames.filter((name, index) => customNames.indexOf(name) !== index);
        for (const name of new Set(duplicateCustomNames)) {
            ctx.addIssue({
                code: z.ZodIssueCode.custom,
                path: ['customPostSteps'],
                message: `customPostSteps declares the same name more than once: ${name}`
            });
        }
        const knownStepNames = new Set<string>([...BUILTIN_POST_STEPS, ...customNames]);
        for (const step of config.postSteps) {
            if (!knownStepNames.has(step)) {
                ctx.addIssue({
                    code: z.ZodIssueCode.custom,
                    path: ['postSteps'],
                    message: `postSteps references an unknown step: ${step}`
                });
            }
        }
        for (const [workflowName, steps] of Object.entries(config.workflows)) {
            for (const [stepIndex, step] of steps.entries()) {
                if (step.type !== 'project.configure') continue;
                for (const postStep of step.postSteps ?? []) {
                    if (!knownStepNames.has(postStep)) {
                        ctx.addIssue({
                            code: z.ZodIssueCode.custom,
                            path: ['workflows', workflowName, stepIndex, 'postSteps'],
                            message: `workflow ${workflowName} references an unknown post-step: ${postStep}`
                        });
                    }
                }
            }
        }
    });

/** A package dependency whose retrieved metadata is stored inside the project. */
export interface DependencySource {
    /** Package name as declared in `sfdx-project.json`. */
    packageName: string;
    /** Absolute path to the declared package directory. */
    directory: string;
}

/**
 * Validated, normalized configuration consumed by application services.
 *
 * All filesystem paths are absolute. Optional project configuration has already
 * been merged with portable defaults.
 */
export interface ProjectConfiguration {
    /** Absolute Salesforce project root. */
    projectDirectory: string;
    /** Root-level files retained when dependency source directories are cleared. */
    preserveRootFiles: string[];
    /** Declared package dependencies that have local source directories. */
    dependencySources: DependencySource[];
    /**
     * Dependency package names with no matching local package directory, present only when
     * `dependencySourcePolicy.requireLocalDirectories` is `false`. `dependencies clear` and
     * `dependencies refresh` report each as a warning and skip it rather than failing.
     */
    unresolvedDependencyNames: string[];
    /** Package dependencies in installation order. */
    packageDependencies: PackageDependency[];
    /** Environment variable from which package installation keys are read. */
    packageInstallKeyEnvironmentVariable: string;
    /** Optional explicit macOS Keychain location for a package key when the environment is empty. */
    packageInstallKeychain?: KeychainLocation;
    /** Per-command timeout defaults; a CLI flag or explicit request value may override these. */
    commandTimeouts: CommandTimeouts;
    /** Absolute path to the scratch-org definition. */
    scratchDefinition: string;
    /** Default scratch-org lifetime, constrained to Salesforce limits. */
    scratchDurationDays: number;
    /** Permission sets assigned by the `permsets` post-step. */
    permissionSets: string[];
    /** Absolute dummy-data plan path, or `null` when data import is disabled. */
    dummyDataPlan: string | null;
    /** Experience Cloud community name, or `null` when publishing is disabled. */
    communityName: string | null;
    /** Named workflows composed from supported built-in operations only. */
    workflows: Record<string, WorkflowStep[]>;
    /** Users imported and assigned permission sets by the `data` post-step; absent when not configured. */
    dummyUsers?: DummyUsersConfiguration;
    /** Defaults for the optional post-package aggregate Apex coverage check. */
    coverage: CoverageConfiguration;
    /** Ordered project configuration steps. Values are built-in step names or declared `customPostSteps[].name` values. */
    postSteps: PostStep[];
    /** Project-declared post-steps beyond the built-in setup steps. */
    customPostSteps: CustomPostStep[];
    /** Scratch-org pool defaults. */
    pool: PoolConfiguration;
    /** Default target org alias used when a command does not provide one. */
    defaultOrgAlias?: string;
}

/** Post-configuration step name: a built-in step or a project-declared custom step name. */
export type PostStep = string;

/** Resolved default timeouts, in milliseconds, applied to commands that do not set their own. */
export interface CommandTimeouts {
    /** Default timeout for read-only inspection commands (org display/list/status, config get). */
    readMs: number;
    /** Default timeout for mutating commands (org lifecycle, packages, dependency retrieval, post-steps). */
    mutationMs: number;
}

/** A project-declared post-step run as an external command in canonical order after the built-in steps. */
export interface CustomPostStep {
    /** Step name used in `postSteps` selections; must not collide with a built-in step name. */
    name: string;
    /** Executable invoked for this step, using the same command-runner boundary as built-in steps. */
    executable: string;
    /** Literal argument vector passed to the executable. */
    arguments: string[];
    /** Human-readable label shown in interactive output; defaults to the step name. */
    label?: string;
}

/** Dummy users imported by the `data` post-step after the data plan. */
export interface DummyUsersConfiguration {
    /** Absolute path to the data tree file containing User records. */
    file: string;
    /** Profile resolved by name in the target org and assigned to imported users. */
    profileName: string;
    /** Optional named profiles assigned to specific usernames when those users are created. */
    profileAssignments: Array<{ profileName: string; usernames: string[] }>;
    /** Permission sets assigned to each group of usernames; existing assignments are tolerated. */
    permissionSetAssignments: Array<{ permissionSets: string[]; usernames: string[] }>;
}

/** Project defaults used by the standalone and `sf-project` coverage check commands. */
export interface CoverageConfiguration {
    /** Minimum aggregate coverage percent required for a passing check. */
    minimumPercent: number;
    /** Default Apex test class; `null` means run all tests. */
    testClass: string | null;
    /** Apex class-name LIKE pattern used for aggregate coverage. */
    classNamePattern: string;
}

/** Defaults for optional scratch-org pool acquisition. */
export interface PoolConfiguration {
    /** Whether org creation should try the configured pool first. */
    use: boolean;
    /** Pool tag passed to the `sfp` command. */
    tag: string;
    /** Whether an empty or unavailable pool may fall back to org creation. */
    fallbackToCreate: boolean;
    /** Explicit Dev Hub alias or username for pool commands. */
    devHub?: string;
}

/** A single built-in operation selected by a named project workflow. */
export type WorkflowStep =
    | { type: 'org.create' }
    | { type: 'org.replace' }
    | { type: 'packages.install'; installLatest?: boolean | undefined }
    | { type: 'packages.update'; installLatest?: boolean | undefined }
    | {
          type: 'project.configure';
          postSteps?: PostStep[] | undefined;
          skipPackages?: boolean | undefined;
          fullDeploy?: boolean | undefined;
          installLatest?: boolean | undefined;
      }
    | { type: 'dependencies.refresh' };

async function readJson(filePath: string): Promise<unknown> {
    return JSON.parse(await readFile(filePath, 'utf8'));
}

/**
 * Loads and normalizes Salesforce and tool configuration for one project.
 *
 * `sfdx-project.json` is required. `sf-project.config.json` is optional and is
 * merged with schema defaults before relative paths are resolved.
 *
 * @param projectDirectory - Salesforce project root, absolute or relative to the current process.
 * @returns A validated configuration with absolute filesystem paths.
 * @throws `SyntaxError` When a configuration file is not valid JSON.
 * @throws `z.ZodError` When either configuration violates its schema.
 * @throws `Error` When a dependency has no declared package directory and
 * `dependencySourcePolicy.requireLocalDirectories` is `true` (the default).
 */
export async function loadProjectConfiguration(
    projectDirectory: string,
    configurationFile?: string | null,
    projectFile?: string
): Promise<ProjectConfiguration> {
    const resolvedProjectDirectory = path.resolve(projectDirectory);
    const resolvedProjectFile =
        projectFile === undefined
            ? path.join(resolvedProjectDirectory, 'sfdx-project.json')
            : path.resolve(resolvedProjectDirectory, projectFile);
    const project = sfdxProjectSchema.parse(await readJson(resolvedProjectFile));

    let toolConfig = toolConfigSchema.parse({});
    if (configurationFile !== null) {
        try {
            const resolvedConfigurationFile =
                configurationFile === undefined
                    ? path.join(resolvedProjectDirectory, 'sf-project.config.json')
                    : path.resolve(resolvedProjectDirectory, configurationFile);
            toolConfig = toolConfigSchema.parse(await readJson(resolvedConfigurationFile));
        } catch (error) {
            if (!(error instanceof Error && 'code' in error && error.code === 'ENOENT')) {
                throw error;
            }
        }
    }

    const dependencyNames = [
        ...new Set(
            project.packageDirectories.flatMap((packageDirectory) =>
                (packageDirectory.dependencies ?? []).map((dependency) => dependency.package)
            )
        )
    ];

    const packageDependencies = project.packageDirectories.flatMap((packageDirectory) =>
        (packageDirectory.dependencies ?? []).map((dependency) => {
            const packageAlias = project.packageAliases[dependency.package];
            return {
                packageName: dependency.package,
                ...(packageAlias === undefined ? {} : { packageAlias }),
                ...(dependency.versionNumber === undefined ? {} : { configuredVersion: dependency.versionNumber }),
                requiresInstallationKey: project.packageKeyConfig[dependency.package] ?? true
            };
        })
    );

    const requireLocalDirectories = toolConfig.dependencySourcePolicy.requireLocalDirectories;
    const dependencySources: DependencySource[] = [];
    const unresolvedDependencyNames: string[] = [];
    for (const packageName of dependencyNames) {
        const packageDirectory = project.packageDirectories.find((candidate) => {
            return candidate.package === packageName || path.basename(candidate.path) === packageName;
        });

        if (!packageDirectory) {
            if (requireLocalDirectories) {
                throw new Error(`Dependency package directory is not declared: ${packageName}`);
            }
            unresolvedDependencyNames.push(packageName);
            continue;
        }

        dependencySources.push({
            packageName,
            directory: path.resolve(resolvedProjectDirectory, packageDirectory.path)
        });
    }

    return {
        projectDirectory: resolvedProjectDirectory,
        preserveRootFiles: toolConfig.dependencySourcePolicy.preserveRootFiles,
        dependencySources,
        unresolvedDependencyNames,
        packageDependencies,
        packageInstallKeyEnvironmentVariable: toolConfig.packageInstallKeyEnvironmentVariable,
        ...(toolConfig.packageInstallKeychain === undefined
            ? {}
            : {
                  packageInstallKeychain: {
                      service: toolConfig.packageInstallKeychain.service,
                      ...(toolConfig.packageInstallKeychain.account === undefined
                          ? {}
                          : { account: toolConfig.packageInstallKeychain.account })
                  }
              }),
        commandTimeouts: { ...toolConfig.commandTimeouts },
        scratchDefinition: path.resolve(resolvedProjectDirectory, toolConfig.scratchDefinition),
        scratchDurationDays: toolConfig.scratchDurationDays,
        permissionSets: toolConfig.permissionSets,
        dummyDataPlan:
            toolConfig.dummyDataPlan === null ? null : path.resolve(resolvedProjectDirectory, toolConfig.dummyDataPlan),
        communityName: toolConfig.communityName,
        workflows: toolConfig.workflows,
        coverage: toolConfig.coverage,
        ...(toolConfig.dummyUsers === undefined
            ? {}
            : {
                  dummyUsers: {
                      file: path.resolve(resolvedProjectDirectory, toolConfig.dummyUsers.file),
                      profileName: toolConfig.dummyUsers.profileName,
                      profileAssignments: toolConfig.dummyUsers.profileAssignments,
                      permissionSetAssignments: toolConfig.dummyUsers.permissionSetAssignments
                  }
              }),
        postSteps: toolConfig.postSteps,
        customPostSteps: toolConfig.customPostSteps.map((step) => ({
            name: step.name,
            executable: step.executable,
            arguments: step.arguments,
            ...(step.label === undefined ? {} : { label: step.label })
        })),
        pool: {
            use: toolConfig.pool.use,
            tag: toolConfig.pool.tag,
            fallbackToCreate: toolConfig.pool.fallbackToCreate,
            ...(toolConfig.pool.devHub === undefined ? {} : { devHub: toolConfig.pool.devHub })
        },
        ...(toolConfig.defaultOrgAlias === undefined ? {} : { defaultOrgAlias: toolConfig.defaultOrgAlias })
    };
}
