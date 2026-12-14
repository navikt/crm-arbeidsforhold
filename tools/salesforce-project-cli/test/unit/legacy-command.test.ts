import path from 'node:path';
import { describe, expect, it } from 'vitest';
import { translateLegacyScratchOrgArgs } from '../../src/application/legacy-command.js';

describe('legacy scratch-org command adapter', () => {
    const context = {
        projectDirectory: path.resolve('workspace', 'project'),
        environment: { ORG_ALIAS: 'existing-scratch' }
    };

    it('routes standalone dependency refresh without org lifecycle or package setup', () => {
        expect(translateLegacyScratchOrgArgs(['--refresh-dependency-sources'], context)).toEqual([
            'dependencies',
            'refresh',
            '--project-dir',
            context.projectDirectory,
            '--target-org',
            'existing-scratch'
        ]);
    });

    it('rejects refresh when setup-only flags were supplied', () => {
        expect(() =>
            translateLegacyScratchOrgArgs(['--refresh-dependency-sources', '--community-name', 'Portal'], context)
        ).toThrow(/standalone local dependency refresh/);
    });

    it('routes ordinary setup to the configured workflow without implicit replacement', () => {
        expect(translateLegacyScratchOrgArgs([], context)).toEqual([
            'workflow',
            'run',
            'scratch-setup',
            '--project-dir',
            context.projectDirectory,
            '--target-org',
            'existing-scratch'
        ]);
    });

    it('does not forward scratch-org acquisition options to post-step-only configuration', () => {
        const translated = translateLegacyScratchOrgArgs(['--post-steps-only', '--duration-days', '7'], {
            ...context,
            environment: {
                ...context.environment,
                USE_POOL: 'true',
                POOL_TAG: 'dev',
                POOL_DEVHUB_USERNAME: 'dev-hub',
                FALLBACK_TO_SCRATCH_CREATE_IF_POOL_EMPTY: 'true'
            }
        });

        expect(translated).toEqual([
            'project',
            'configure',
            '--project-dir',
            context.projectDirectory,
            '--target-org',
            'existing-scratch',
            '--skip-packages'
        ]);
        expect(translated).not.toContain('--duration-days');
        expect(translated).not.toContain('--use-pool');
        expect(translated).not.toContain('--pool-tag');
        expect(translated).not.toContain('--pool-devhub');
        expect(translated).not.toContain('--fallback-to-create');
    });

    it('translates PowerShell option names and preserves values with spaces', () => {
        expect(
            translateLegacyScratchOrgArgs(['-OrgAlias', 'alias with spaces', '-PostSteps', 'data, permsets'], {
                projectDirectory: context.projectDirectory,
                environment: {}
            })
        ).toEqual([
            'workflow',
            'run',
            'scratch-setup',
            '--project-dir',
            context.projectDirectory,
            '--target-org',
            'alias with spaces',
            '--post-steps',
            'data,permsets'
        ]);
    });

    it('uses custom project and configuration files plus legacy environment overrides', () => {
        expect(
            translateLegacyScratchOrgArgs(
                ['--project-file', 'nested/sfdx-project.json', '--config', 'local config.json'],
                {
                    projectDirectory: context.projectDirectory,
                    environment: {
                        ORG_ALIAS: 'configured-org',
                        POST_STEPS: 'deploy,data',
                        DURATION_DAYS: '8',
                        COMMUNITY_NAME: 'Arbeidsforhold',
                        SF_PROJECT_CONFIG: 'environment-config.json'
                    }
                }
            )
        ).toEqual([
            '--config-file',
            'local config.json',
            '--project-file',
            path.resolve(context.projectDirectory, 'nested/sfdx-project.json'),
            'workflow',
            'run',
            'scratch-setup',
            '--project-dir',
            path.resolve(context.projectDirectory, 'nested'),
            '--target-org',
            'configured-org',
            '--post-steps',
            'deploy,data',
            '--duration-days',
            '8',
            '--community-name',
            'Arbeidsforhold'
        ]);
    });

    it('rejects init-config when configuration loading is disabled', () => {
        expect(() => translateLegacyScratchOrgArgs(['--init-config', '--no-config'], context)).toThrow(
            '--init-config cannot be combined with --no-config'
        );
    });

    it('forwards global output options and rejects contradictory color settings', () => {
        expect(translateLegacyScratchOrgArgs(['--color', '--verbose'], context).slice(0, 2)).toEqual([
            '--verbose',
            '--color'
        ]);
        expect(() => translateLegacyScratchOrgArgs(['--color', '--no-color'], context)).toThrow(
            '--color and --no-color cannot be combined'
        );
    });

    it('routes legacy dependency checks and reports to the TypeScript command', () => {
        expect(translateLegacyScratchOrgArgs(['--check-dependencies'], context)).toContain('dependencies');
        expect(translateLegacyScratchOrgArgs(['--apply-dependencies'], context)).toContain('--apply');
        expect(translateLegacyScratchOrgArgs(['--check-dependencies', '--report', 'report.md'], context)).toContain(
            '--report'
        );
        expect(
            translateLegacyScratchOrgArgs(['--check-dependencies', '--dependency-report', 'report.md'], context)
        ).toContain('report.md');
        expect(() => translateLegacyScratchOrgArgs(['--report', 'report.md'], context)).toThrow(
            'only supported with the legacy dependency-check modes'
        );
        expect(() => translateLegacyScratchOrgArgs(['--skip-version-check'], context)).toThrow(
            'Version-check suppression is not supported'
        );
    });

    it('forwards explicitly configured legacy Keychain selection', () => {
        expect(
            translateLegacyScratchOrgArgs(
                ['--keychain-service', 'package-key', '--keychain-account', 'fixture-account', '--package-plan'],
                context
            )
        ).toEqual(
            expect.arrayContaining(['--keychain-service', 'package-key', '--keychain-account', 'fixture-account'])
        );
    });
});
