const assert = require('node:assert/strict');
const path = require('node:path');
const test = require('node:test');
const { getLauncher, main } = require('../package-dependencies');

const packageDirectory = path.resolve('/workspace/tools/salesforce-project-cli');
const projectDirectory = path.resolve('/workspace/project');
const builtCli = path.join(packageDirectory, 'dist/cli.js');
const tsxCli = path.join(packageDirectory, 'node_modules/tsx/dist/cli.mjs');
const sourceCli = path.join(packageDirectory, 'src/cli.ts');

test('forwards dependency-check options to the built sf-project CLI and keeps the legacy report default', () => {
    const launcher = getLauncher({
        packageDirectory,
        projectDirectory,
        forwardedArgs: ['--project-file', 'config/project.json', '--include-unreleased', '--dev-hub', 'hub-alias'],
        existsSync: (file) => file === builtCli
    });

    assert.equal(launcher.command, process.execPath);
    assert.deepEqual(launcher.args, [
        builtCli,
        'dependencies',
        'check',
        '--project-file',
        'config/project.json',
        '--include-unreleased',
        '--dev-hub',
        'hub-alias',
        '--report',
        path.join(projectDirectory, 'config/package-dependencies-report.md')
    ]);
});

test('uses the tsx source entry when the CLI has not been built and preserves an explicit report path', () => {
    const launcher = getLauncher({
        packageDirectory,
        projectDirectory,
        forwardedArgs: ['--report', 'reports/dependencies.md', '--apply', '--no-color'],
        existsSync: (file) => file === tsxCli
    });

    assert.deepEqual(launcher.args, [
        tsxCli,
        sourceCli,
        '--no-color',
        'dependencies',
        'check',
        '--report',
        'reports/dependencies.md',
        '--apply'
    ]);
});

test('surfaces CLI launch and exit failures', () => {
    const errors = [];
    const exitCodes = [];
    const result = main({
        packageDirectory,
        projectDirectory,
        forwardedArgs: [],
        existsSync: (file) => file === builtCli,
        spawn: () => ({ status: 7 }),
        writeError: (message) => errors.push(message),
        setExitCode: (code) => exitCodes.push(code)
    });

    assert.equal(result, 7);
    assert.deepEqual(exitCodes, [7]);
    assert.deepEqual(errors, []);

    const launchFailure = main({
        packageDirectory,
        projectDirectory,
        forwardedArgs: [],
        existsSync: () => false,
        spawn: () => ({ error: new Error('spawn failed') }),
        writeError: (message) => errors.push(message),
        setExitCode: (code) => exitCodes.push(code)
    });
    assert.equal(launchFailure, 127);
    assert.equal(exitCodes.at(-1), 127);
    assert.match(errors.at(-1), /sf-project is not built/);
});
