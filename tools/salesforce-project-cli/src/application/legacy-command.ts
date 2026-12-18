import path from 'node:path';

export interface LegacyCommandContext {
    projectDirectory: string;
    environment: Readonly<Record<string, string | undefined>>;
}

interface LegacyOptions {
    values: Map<string, string>;
    flags: Set<string>;
}

const valueOptionAliases: Record<string, string> = {
    a: 'alias',
    alias: 'alias',
    orgalias: 'alias',
    targetorg: 'alias',
    report: 'report',
    projectdir: 'project-dir',
    d: 'duration-days',
    durationdays: 'duration-days',
    f: 'definition-file',
    definitionfile: 'definition-file',
    p: 'project-file',
    projectfile: 'project-file',
    dependencyreport: 'dependency-report',
    c: 'community-name',
    communityname: 'community-name',
    keychainservice: 'keychain-service',
    keychainaccount: 'keychain-account',
    dummydataplan: 'dummy-data-plan',
    permissionsets: 'permission-sets',
    s: 'post-steps',
    poststeps: 'post-steps',
    config: 'config',
    pooltag: 'pool-tag',
    pooldevhub: 'pool-devhub',
    devhub: 'dev-hub',
    planfile: 'plan-file',
    coveragepackageid: 'coverage-package-id',
    coverageminimum: 'coverage-minimum',
    minimumcoverage: 'coverage-minimum',
    coveragetestclass: 'coverage-test-class',
    coverageclasspattern: 'coverage-class-pattern',
    coverageclassnamepattern: 'coverage-class-pattern'
};

const booleanOptionAliases: Record<string, string> = {
    help: 'help',
    h: 'help',
    '?': 'help',
    noconfig: 'no-config',
    initconfig: 'init-config',
    force: 'force',
    installlatest: 'install-latest',
    updatepackages: 'update-packages',
    usepool: 'use-pool',
    nousepool: 'no-use-pool',
    fallbacktocreate: 'fallback-to-create',
    nofallbacktocreate: 'no-fallback-to-create',
    deleteorgonly: 'delete-org-only',
    selfcheck: 'self-check',
    dryrun: 'dry-run',
    packageplan: 'package-plan',
    checkdependencies: 'check-dependencies',
    applydependencies: 'apply-dependencies',
    includeunreleased: 'include-unreleased',
    latest: 'latest',
    checkversions: 'check-versions',
    applyprojectversions: 'apply-project-versions',
    coveragecheck: 'coverage-check',
    coveragerunall: 'coverage-run-all',
    coverageskipinstall: 'coverage-skip-install',
    coverageskipdeploy: 'coverage-skip-deploy',
    refreshdependencysources: 'refresh-dependency-sources',
    cleardependencysourcesonly: 'clear-dependency-sources-only',
    poststepsonly: 'post-steps-only',
    fulldeploy: 'full-deploy',
    redeploy: 'redeploy',
    skiporg: 'skip-org',
    skippackages: 'skip-packages',
    skipversioncheck: 'skip-version-check',
    verbose: 'verbose',
    color: 'color',
    nocolor: 'no-color'
};

function normalizeOption(argument: string): { name: string; inlineValue?: string } {
    const equalsIndex = argument.indexOf('=');
    const rawName = (equalsIndex < 0 ? argument : argument.slice(0, equalsIndex))
        .replace(/^-+/, '')
        .toLowerCase()
        .replace(/[-_]/g, '');
    const inlineValue = equalsIndex < 0 ? undefined : argument.slice(equalsIndex + 1);
    const name = valueOptionAliases[rawName] ?? booleanOptionAliases[rawName];
    if (name === undefined) throw new Error(`Unknown legacy option: ${argument}`);
    return { name, ...(inlineValue === undefined ? {} : { inlineValue }) };
}

function parseLegacyOptions(arguments_: readonly string[]): LegacyOptions {
    const values = new Map<string, string>();
    const flags = new Set<string>();
    const multiValueOptions = new Set(['permission-sets', 'post-steps']);

    for (let index = 0; index < arguments_.length; index += 1) {
        const argument = arguments_[index];
        if (argument === undefined || !argument.startsWith('-')) {
            throw new Error(`Unexpected value: ${argument ?? ''}`);
        }
        const { name, inlineValue } = normalizeOption(argument);
        const isValueOption = Object.values(valueOptionAliases).includes(name);
        if (!isValueOption) {
            if (inlineValue !== undefined) throw new Error(`${argument} does not accept a value`);
            flags.add(name);
            continue;
        }

        const collected: string[] = [];
        if (inlineValue !== undefined) collected.push(inlineValue);
        else {
            const next = arguments_[index + 1];
            if (next === undefined || next.startsWith('-')) throw new Error(`${argument} requires a value`);
            collected.push(next);
            index += 1;
        }
        if (multiValueOptions.has(name)) {
            while (arguments_[index + 1] !== undefined && !arguments_[index + 1]?.startsWith('-')) {
                collected.push(arguments_[index + 1] as string);
                index += 1;
            }
        }
        values.set(
            name,
            collected
                .join(',')
                .split(',')
                .map((part) => part.trim())
                .filter(Boolean)
                .join(',')
        );
    }

    return { values, flags };
}

function appendValue(arguments_: string[], options: LegacyOptions, name: string, cliOption: string): void {
    const value = options.values.get(name);
    if (value !== undefined) arguments_.push(cliOption, value);
}

function getEffectiveContext(options: LegacyOptions, context: LegacyCommandContext): LegacyCommandContext {
    const projectFile = options.values.get('project-file') ?? context.environment.PROJECT_FILE;
    const resolvedProjectFile =
        projectFile === undefined ? undefined : path.resolve(context.projectDirectory, projectFile);
    const projectDirectory =
        options.values.get('project-dir') ??
        (resolvedProjectFile === undefined ? context.projectDirectory : path.dirname(resolvedProjectFile));
    return {
        ...context,
        projectDirectory,
        environment: {
            ...context.environment,
            ...(resolvedProjectFile === undefined ? {} : { PROJECT_FILE: resolvedProjectFile })
        }
    };
}

function appendValueOrEnvironment(
    arguments_: string[],
    options: LegacyOptions,
    context: LegacyCommandContext,
    name: string,
    environmentName: string,
    cliOption: string
): void {
    const value = options.values.get(name) ?? context.environment[environmentName];
    if (value !== undefined) arguments_.push(cliOption, value);
}

function appendFlag(arguments_: string[], options: LegacyOptions, name: string, cliOption: string): void {
    if (options.flags.has(name)) arguments_.push(cliOption);
}

function addSharedOptions(
    translated: string[],
    options: LegacyOptions,
    context: LegacyCommandContext,
    includeAlias = true
): void {
    translated.push('--project-dir', context.projectDirectory);
    const alias = options.values.get('alias') ?? context.environment.ORG_ALIAS;
    if (includeAlias && alias !== undefined) translated.push('--target-org', alias);
    appendFlag(translated, options, 'dry-run', '--dry-run');
}

function addGlobalOptions(translated: string[], options: LegacyOptions, context: LegacyCommandContext): string[] {
    const globalOptions: string[] = [];
    appendFlag(globalOptions, options, 'verbose', '--verbose');
    appendFlag(globalOptions, options, 'color', '--color');
    appendFlag(globalOptions, options, 'no-color', '--no-color');
    appendValueOrEnvironment(globalOptions, options, context, 'config', 'SF_PROJECT_CONFIG', '--config-file');
    appendValueOrEnvironment(
        globalOptions,
        options,
        context,
        'keychain-service',
        'PACKAGE_INSTALL_KEYCHAIN_SERVICE',
        '--keychain-service'
    );
    appendValueOrEnvironment(
        globalOptions,
        options,
        context,
        'keychain-account',
        'PACKAGE_INSTALL_KEYCHAIN_ACCOUNT',
        '--keychain-account'
    );
    if (context.environment.PROJECT_FILE !== undefined) {
        globalOptions.push('--project-file', context.environment.PROJECT_FILE);
    }
    appendFlag(globalOptions, options, 'no-config', '--no-config');
    return [...globalOptions, ...translated];
}

function selectedMode(options: LegacyOptions): string | undefined {
    const modes = [
        ['refresh-dependency-sources', 'dependencies refresh'],
        ['clear-dependency-sources-only', 'dependencies clear'],
        ['self-check', 'doctor'],
        ['delete-org-only', 'org delete'],
        ['package-plan', 'packages plan'],
        ['update-packages', 'packages update'],
        ['check-versions', 'packages check-versions'],
        ['apply-project-versions', 'packages check-versions'],
        ['check-dependencies', 'dependencies check'],
        ['apply-dependencies', 'dependencies check'],
        ['coverage-check', 'coverage check'],
        ['init-config', 'config init']
    ].filter(([flag]) => options.flags.has(flag as string));
    const uniqueModes = [...new Set(modes.map(([, mode]) => mode))];
    if (uniqueModes.length > 1) throw new Error('Choose one legacy operation mode per invocation.');
    return uniqueModes[0];
}

function translateMode(mode: string, options: LegacyOptions, context: LegacyCommandContext): string[] {
    if (mode === 'doctor') return ['doctor', '--project-dir', context.projectDirectory];

    const translated = mode.split(' ');
    addSharedOptions(translated, options, context, mode !== 'config init');
    if (mode === 'org delete') translated.push('--yes');
    if (mode === 'packages plan' || mode === 'packages update') {
        appendFlag(translated, options, 'install-latest', '--install-latest');
    }
    if (mode === 'packages check-versions') {
        appendFlag(translated, options, 'apply-project-versions', '--apply');
    }
    if (mode === 'dependencies check') {
        appendValueOrEnvironment(translated, options, context, 'dev-hub', 'SF_TARGET_DEV_HUB', '--dev-hub');
        appendValue(translated, options, 'plan-file', '--plan-file');
        appendValue(translated, options, 'report', '--report');
        appendValue(translated, options, 'dependency-report', '--report');
        appendFlag(translated, options, 'include-unreleased', '--include-unreleased');
        appendFlag(translated, options, 'latest', '--latest');
        appendFlag(translated, options, 'apply-dependencies', '--apply');
    }
    if (mode === 'coverage check') {
        appendValue(translated, options, 'coverage-package-id', '--package-id');
        appendValue(translated, options, 'coverage-minimum', '--minimum-coverage');
        appendValue(translated, options, 'coverage-test-class', '--test-class');
        appendValue(translated, options, 'coverage-class-pattern', '--class-name-pattern');
        appendFlag(translated, options, 'coverage-run-all', '--run-all');
        appendFlag(translated, options, 'coverage-skip-install', '--skip-install');
        appendFlag(translated, options, 'coverage-skip-deploy', '--skip-deploy');
    }
    if (mode === 'config init') {
        appendValueOrEnvironment(translated, options, context, 'alias', 'ORG_ALIAS', '--alias');
        appendValueOrEnvironment(translated, options, context, 'duration-days', 'DURATION_DAYS', '--duration-days');
        appendValueOrEnvironment(
            translated,
            options,
            context,
            'definition-file',
            'SCRATCH_DEF_FILE',
            '--scratch-definition'
        );
        appendValueOrEnvironment(translated, options, context, 'post-steps', 'POST_STEPS', '--post-steps');
        appendValueOrEnvironment(translated, options, context, 'community-name', 'COMMUNITY_NAME', '--community-name');
        appendValueOrEnvironment(
            translated,
            options,
            context,
            'dummy-data-plan',
            'DUMMY_DATA_PLAN',
            '--dummy-data-plan'
        );
        appendValueOrEnvironment(
            translated,
            options,
            context,
            'permission-sets',
            'PERMISSION_SETS',
            '--permission-sets'
        );
        appendValueOrEnvironment(translated, options, context, 'pool-tag', 'POOL_TAG', '--pool-tag');
        appendValueOrEnvironment(translated, options, context, 'pool-devhub', 'POOL_DEVHUB_USERNAME', '--pool-devhub');
        if (options.flags.has('use-pool')) {
            translated.push('--use-pool');
        } else if (options.flags.has('no-use-pool')) {
            translated.push('--no-use-pool');
        } else if (context.environment.USE_POOL === 'true') {
            translated.push('--use-pool');
        } else if (context.environment.USE_POOL === 'false') {
            translated.push('--no-use-pool');
        }
        if (options.flags.has('fallback-to-create')) {
            translated.push('--fallback-to-create');
        } else if (options.flags.has('no-fallback-to-create')) {
            translated.push('--no-fallback-to-create');
        } else if (context.environment.FALLBACK_TO_SCRATCH_CREATE_IF_POOL_EMPTY === 'false') {
            translated.push('--no-fallback-to-create');
        } else if (context.environment.FALLBACK_TO_SCRATCH_CREATE_IF_POOL_EMPTY === 'true') {
            translated.push('--fallback-to-create');
        }
        appendFlag(translated, options, 'force', '--force');
    }
    return translated;
}

/**
 * Converts the historical create-scratch-org argument dialect into one canonical sf-project command.
 *
 * This adapter performs no Salesforce or filesystem operations. It deliberately keeps legacy
 * parsing at the boundary while all commands are executed by the shared TypeScript application.
 *
 * @param arguments_ - Arguments received from the Bash, PowerShell, CMD, or Node launcher.
 * @param context - Project directory and legacy environment overrides.
 * @returns Canonical `sf-project` arguments.
 * @throws `Error` When input is invalid, unsupported, or combines exclusive modes.
 */
export function translateLegacyScratchOrgArgs(arguments_: readonly string[], context: LegacyCommandContext): string[] {
    if (arguments_.length === 1 && arguments_[0]?.toLowerCase() === 'help') return ['--help'];

    const options = parseLegacyOptions(arguments_);
    context = getEffectiveContext(options, context);
    if (options.flags.has('init-config') && options.flags.has('no-config')) {
        throw new Error('--init-config cannot be combined with --no-config.');
    }
    if (options.flags.has('help')) return ['--help'];

    if (options.flags.has('skip-version-check')) {
        throw new Error('Version-check suppression is not supported by the sf-project compatibility entry point.');
    }

    const mode = selectedMode(options);
    if ((options.values.has('report') || options.values.has('dependency-report')) && mode !== 'dependencies check') {
        throw new Error('--report is only supported with the legacy dependency-check modes.');
    }
    if (options.flags.has('refresh-dependency-sources')) {
        const conflictingFlags = [
            'clear-dependency-sources-only',
            'delete-org-only',
            'update-packages',
            'package-plan',
            'check-versions',
            'apply-project-versions',
            'check-dependencies',
            'apply-dependencies',
            'coverage-check',
            'self-check',
            'post-steps-only',
            'full-deploy',
            'redeploy',
            'skip-org',
            'skip-packages',
            'install-latest',
            'use-pool'
        ];
        const conflictingValues = [
            'duration-days',
            'definition-file',
            'community-name',
            'dummy-data-plan',
            'permission-sets',
            'post-steps',
            'pool-tag',
            'pool-devhub'
        ];
        if (
            conflictingFlags.some((flag) => options.flags.has(flag)) ||
            conflictingValues.some((name) => options.values.has(name))
        ) {
            throw new Error(
                '--refresh-dependency-sources must be a standalone local dependency refresh; remove setup or package options.'
            );
        }
    }

    if (options.flags.has('color') && options.flags.has('no-color')) {
        throw new Error('--color and --no-color cannot be combined.');
    }
    if (
        (options.flags.has('use-pool') && options.flags.has('no-use-pool')) ||
        (options.flags.has('fallback-to-create') && options.flags.has('no-fallback-to-create'))
    ) {
        throw new Error('Pool enablement and fallback options cannot be enabled and disabled together.');
    }

    if (mode !== undefined) return addGlobalOptions(translateMode(mode, options, context), options, context);

    const configOnly = options.flags.has('post-steps-only');
    const skipOrg = options.flags.has('skip-org');
    const translated = configOnly || skipOrg ? ['project', 'configure'] : ['workflow', 'run', 'scratch-setup'];
    addSharedOptions(translated, options, context);
    appendValueOrEnvironment(translated, options, context, 'post-steps', 'POST_STEPS', '--post-steps');
    if (!configOnly && !skipOrg) {
        appendValueOrEnvironment(translated, options, context, 'duration-days', 'DURATION_DAYS', '--duration-days');
    }
    appendValueOrEnvironment(
        translated,
        options,
        context,
        'definition-file',
        'SCRATCH_DEF_FILE',
        '--scratch-definition'
    );
    appendValueOrEnvironment(translated, options, context, 'community-name', 'COMMUNITY_NAME', '--community-name');
    appendValueOrEnvironment(translated, options, context, 'dummy-data-plan', 'DUMMY_DATA_PLAN', '--dummy-data-plan');
    appendValueOrEnvironment(translated, options, context, 'permission-sets', 'PERMISSION_SETS', '--permission-sets');
    appendFlag(translated, options, 'install-latest', '--install-latest');
    if (!configOnly && !skipOrg) {
        appendValueOrEnvironment(translated, options, context, 'pool-tag', 'POOL_TAG', '--pool-tag');
        appendValueOrEnvironment(translated, options, context, 'pool-devhub', 'POOL_DEVHUB_USERNAME', '--pool-devhub');
        if (options.flags.has('use-pool')) {
            translated.push('--use-pool');
        } else if (options.flags.has('no-use-pool')) {
            translated.push('--no-use-pool');
        } else if (context.environment.USE_POOL === 'true') {
            translated.push('--use-pool');
        } else if (context.environment.USE_POOL === 'false') {
            translated.push('--no-use-pool');
        }
        if (options.flags.has('fallback-to-create')) {
            translated.push('--fallback-to-create');
        } else if (options.flags.has('no-fallback-to-create')) {
            translated.push('--no-fallback-to-create');
        } else if (context.environment.FALLBACK_TO_SCRATCH_CREATE_IF_POOL_EMPTY === 'false') {
            translated.push('--no-fallback-to-create');
        } else if (context.environment.FALLBACK_TO_SCRATCH_CREATE_IF_POOL_EMPTY === 'true') {
            translated.push('--fallback-to-create');
        }
    }
    appendFlag(translated, options, 'full-deploy', '--full-deploy');
    appendFlag(translated, options, 'redeploy', '--full-deploy');
    if (configOnly || options.flags.has('skip-packages')) translated.push('--skip-packages');
    return addGlobalOptions(translated, options, context);
}
