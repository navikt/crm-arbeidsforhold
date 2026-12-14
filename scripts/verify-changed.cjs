'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

const FORMAT_EXTENSIONS = new Set([
    '.cls',
    '.cmp',
    '.component',
    '.css',
    '.html',
    '.js',
    '.json',
    '.md',
    '.page',
    '.trigger',
    '.xml',
    '.yaml',
    '.yml'
]);

function run(command, args, cwd, options = {}) {
    const result = spawnSync(command, args, {
        cwd,
        encoding: 'utf8',
        stdio: options.inherit ? 'inherit' : 'pipe'
    });

    if (result.error) {
        throw result.error;
    }

    if (!options.inherit) {
        if (result.stdout) process.stdout.write(result.stdout);
        if (result.stderr) process.stderr.write(result.stderr);
    }

    return result.status ?? 1;
}

function runNpm(args, root) {
    let command = 'npm';
    let commandArgs = args;
    if (process.env.npm_execpath) {
        command = process.execPath;
        commandArgs = [process.env.npm_execpath, ...args];
    } else if (process.platform === 'win32') {
        throw new Error('Run this command through npm so it can safely invoke npm on Windows.');
    }

    const result = spawnSync(command, commandArgs, {
        cwd: root,
        encoding: 'utf8',
        maxBuffer: 32 * 1024 * 1024
    });
    if (result.error) throw result.error;
    if (result.status !== 0) {
        if (result.stdout) process.stdout.write(result.stdout);
        if (result.stderr) process.stderr.write(result.stderr);
    } else {
        const summary = summarizeSuccessfulTestOutput(result.stdout);
        if (summary) console.log(summary);
        if (result.stderr) process.stderr.write(result.stderr);
    }
    return result.status ?? 1;
}

function summarizeSuccessfulTestOutput(output = '') {
    const nodeSummary = Object.fromEntries(
        [...output.matchAll(/^# (tests|pass|fail|skipped) (\d+)$/gm)].map((match) => [match[1], Number(match[2])])
    );
    if (nodeSummary.tests !== undefined && nodeSummary.pass !== undefined && nodeSummary.fail !== undefined) {
        return `Node tests: ${nodeSummary.pass} passed, ${nodeSummary.fail} failed, ${nodeSummary.skipped ?? 0} skipped (${nodeSummary.tests} total).`;
    }

    const jestSummary = output
        .split(/\r?\n/)
        .filter((line) => /^(PASS |Test Suites:|Tests:|Snapshots:|Time:)/.test(line.trim()))
        .map((line) => line.trim());
    if (jestSummary.length > 0) return `Jest:\n${jestSummary.join('\n')}`;

    return output.trim();
}

function gitPaths(root, args) {
    const result = spawnSync('git', args, { cwd: root, encoding: 'utf8' });
    if (result.error) throw result.error;
    if (result.status !== 0) {
        throw new Error(result.stderr.trim() || `git ${args.join(' ')} failed`);
    }
    return result.stdout.split('\0').filter(Boolean);
}

function getChangedFiles(root = process.cwd(), baseRef) {
    const committed =
        baseRef === undefined
            ? []
            : gitPaths(root, ['diff', '--name-only', '--no-renames', '-z', `${baseRef}...HEAD`, '--']);
    const tracked = gitPaths(root, ['diff', '--name-only', '--no-renames', '-z', 'HEAD', '--']);
    const untracked = gitPaths(root, ['ls-files', '--others', '--exclude-standard', '-z']);
    return [...new Set([...committed, ...tracked, ...untracked])].sort();
}

function getLwcTestFiles(file, root) {
    const match = file.match(/^force-app\/main\/default\/lwc\/([^/]+)\//);
    if (!match) return [];

    const bundlePath = `force-app/main/default/lwc/${match[1]}`;
    const testDirectory = path.join(root, bundlePath, '__tests__');
    if (!fs.existsSync(testDirectory)) return [];

    if (file.includes('/__tests__/') && file.endsWith('.test.js')) return [file];

    return fs
        .readdirSync(testDirectory, { withFileTypes: true })
        .filter((entry) => entry.isFile() && entry.name.endsWith('.test.js'))
        .map((entry) => `${bundlePath}/__tests__/${entry.name}`)
        .sort();
}

function createVerificationPlan(files, root = process.cwd()) {
    const plan = {
        files: [...new Set(files)].sort(),
        formatFiles: [],
        unitTests: new Set(),
        requiresAllUnitTests: false,
        requiresNodeTests: false,
        requiresDocsValidation: false,
        requiresE2EValidation: false,
        requiresOrgValidation: false,
        unknownFiles: []
    };

    for (const file of plan.files) {
        const normalized = file.replace(/\\/g, '/');
        const exists = fs.existsSync(path.join(root, normalized));
        const extension = path.extname(normalized);
        let recognized = false;

        if (exists && FORMAT_EXTENSIONS.has(extension)) {
            plan.formatFiles.push(normalized);
            recognized = true;
        }

        if (
            normalized.startsWith('scripts/') ||
            normalized.startsWith('bin/') ||
            normalized === 'package.json' ||
            normalized === 'package-lock.json' ||
            normalized.startsWith('.github/workflows/')
        ) {
            plan.requiresNodeTests = true;
            recognized = true;
        }

        if (
            normalized.startsWith('docs/') ||
            normalized.startsWith('docs-site/') ||
            normalized === 'mkdocs.yml' ||
            normalized === 'requirements-docs.txt' ||
            normalized === 'requirements-docs.in'
        ) {
            plan.requiresDocsValidation = true;
            recognized = true;
        }

        if (normalized.startsWith('e2e/') || normalized === 'playwright.config.ts') {
            plan.requiresE2EValidation = true;
            plan.requiresOrgValidation = true;
            recognized = true;
        }

        if (
            normalized.startsWith('force-app/') ||
            normalized.startsWith('config/') ||
            normalized.startsWith('manifest/') ||
            normalized === 'sfdx-project.json' ||
            normalized === 'sf-project.config.json' ||
            normalized === '.forceignore'
        ) {
            plan.requiresOrgValidation = true;
            recognized = true;

            if (normalized.startsWith('force-app/main/default/lwc/')) {
                const testFiles = getLwcTestFiles(normalized, root);
                for (const testFile of testFiles) {
                    plan.unitTests.add(testFile);
                }
                if (testFiles.length === 0) plan.requiresAllUnitTests = true;
            }
        }

        if (normalized.startsWith('.github/') || normalized === 'AGENTS.md' || normalized === 'CONTEXT.md') {
            recognized = true;
        }

        if (!recognized) plan.unknownFiles.push(normalized);
    }

    plan.formatFiles.sort();
    plan.unitTests = [...plan.unitTests].sort();
    plan.unknownFiles.sort();
    plan.hasRunnableChecks =
        plan.formatFiles.length > 0 ||
        plan.unitTests.length > 0 ||
        plan.requiresAllUnitTests ||
        plan.requiresNodeTests ||
        plan.requiresDocsValidation;
    return plan;
}

function findDocsPython(root) {
    const candidates =
        process.platform === 'win32'
            ? [path.join(root, '.venv-docs', 'Scripts', 'python.exe'), path.join(root, '.venv-docs', 'bin', 'python')]
            : [path.join(root, '.venv-docs', 'bin', 'python')];
    return candidates.find((candidate) => fs.existsSync(candidate));
}

function printPlan(plan) {
    console.log('Changed files:');
    for (const file of plan.files) console.log(`  ${file}`);

    console.log('\nLocal checks:');
    if (plan.requiresNodeTests) console.log('  npm run test:node');
    if (plan.unitTests.length > 0) {
        console.log(`  Focused LWC Jest: ${plan.unitTests.join(', ')}`);
    } else if (plan.requiresAllUnitTests) {
        console.log('  npm run test:unit -- -- --runInBand');
    }
    if (plan.formatFiles.length > 0) console.log(`  Prettier: ${plan.formatFiles.length} changed file(s)`);
    if (plan.requiresDocsValidation) {
        console.log('  Documentation tests, site build, and link validation (requires .venv-docs)');
    }
}

function runChecks(plan, root) {
    let failed = false;
    const blocked = [];
    const formatFiles = plan.formatFiles.filter((file) => fs.existsSync(path.join(root, file)));

    if (plan.requiresNodeTests) {
        console.log('\nRunning Node contract tests: npm run test:node');
        if (runNpm(['run', 'test:node'], root) !== 0) failed = true;
    }

    if (plan.unitTests.length > 0 || plan.requiresAllUnitTests) {
        const tests = plan.requiresAllUnitTests ? [] : plan.unitTests;
        const args = ['run', 'test:unit', '--', '--', '--runInBand', ...tests];
        console.log(`\nRunning LWC Jest: npm ${args.join(' ')}`);
        if (runNpm(args, root) !== 0) failed = true;
    }

    if (formatFiles.length > 0) {
        const prettier = path.join(root, 'node_modules', 'prettier', 'bin', 'prettier.cjs');
        if (!fs.existsSync(prettier)) {
            blocked.push('Prettier is not installed; run npm ci before local validation.');
        } else {
            console.log(`\nChecking formatting for ${formatFiles.length} changed file(s).`);
            if (run(process.execPath, [prettier, '--check', '--', ...formatFiles], root, { inherit: true }) !== 0) {
                failed = true;
            }
        }
    }

    if (plan.requiresDocsValidation) {
        const python = findDocsPython(root);
        if (!python) {
            blocked.push(
                'Documentation validation needs the locked .venv-docs environment; follow the setup in docs/README.md.'
            );
        } else {
            const docsChecks = [
                ['-m', 'unittest', 'discover', '-s', 'docs-site/tests'],
                ['docs-site/build_docs.py'],
                ['docs-site/check_site.py', 'site']
            ];
            for (const args of docsChecks) {
                console.log(`\nRunning documentation check: ${path.relative(root, python)} ${args.join(' ')}`);
                if (run(python, args, root, { inherit: true }) !== 0) {
                    failed = true;
                    break;
                }
            }
        }
    }

    if (plan.requiresOrgValidation) {
        blocked.push(
            'Salesforce validation is required for these changes. This command never contacts an org; follow the approved host-terminal workflow in AGENTS.md.'
        );
    }

    if (plan.requiresE2EValidation) {
        blocked.push(
            'Playwright E2E tests were not run. They require the configured scratch-org/test data and authenticated browser state; follow the E2E guide.'
        );
    }

    if (plan.unknownFiles.length > 0) {
        blocked.push(`No validation mapping exists for: ${plan.unknownFiles.join(', ')}`);
    }

    if (!plan.hasRunnableChecks && blocked.length === 0) {
        blocked.push('No local validation mapping exists for these changed files.');
    }

    if (blocked.length > 0) {
        console.error('\nValidation is incomplete:');
        for (const message of blocked) console.error(`  BLOCKED: ${message}`);
    }

    if (failed) return 1;
    if (blocked.length > 0) return 2;
    console.log('\nAll applicable local checks passed.');
    return 0;
}

function parseArgs(args) {
    const options = { base: undefined };
    for (let index = 0; index < args.length; index += 1) {
        if (args[index] === '--help' || args[index] === '-h') return { ...options, help: true };
        if (args[index] === '--base' && args[index + 1]) {
            options.base = args[index + 1];
            index += 1;
            continue;
        }
        throw new Error(`Unknown or incomplete argument: ${args[index]}`);
    }
    return options;
}

function main(args = process.argv.slice(2)) {
    const options = parseArgs(args);
    if (options.help) {
        console.log('Usage: npm run verify:changed -- [--base <git-ref>]');
        console.log('By default checks the worktree against HEAD; --base also includes committed branch changes.');
        return 0;
    }

    const rootResult = spawnSync('git', ['rev-parse', '--show-toplevel'], { encoding: 'utf8' });
    if (rootResult.error) throw rootResult.error;
    if (rootResult.status !== 0)
        throw new Error(rootResult.stderr.trim() || 'Run this command inside the Git repository.');

    const root = rootResult.stdout.trim();
    if (options.base) {
        const base = spawnSync('git', ['rev-parse', '--verify', '--end-of-options', `${options.base}^{commit}`], {
            cwd: root,
            encoding: 'utf8'
        });
        if (base.error) throw base.error;
        if (base.status !== 0) throw new Error(`Git base reference does not exist: ${options.base}`);
    }

    const files = getChangedFiles(root, options.base);
    if (files.length === 0) {
        console.log('No changed files to validate.');
        return 0;
    }

    const plan = createVerificationPlan(files, root);
    if (options.base) console.log(`Including committed changes since ${options.base}.\n`);
    printPlan(plan);
    return runChecks(plan, root);
}

if (require.main === module) {
    try {
        process.exitCode = main();
    } catch (error) {
        console.error(error instanceof Error ? error.message : String(error));
        process.exitCode = 1;
    }
}

module.exports = { createVerificationPlan, getChangedFiles, parseArgs, summarizeSuccessfulTestOutput };
