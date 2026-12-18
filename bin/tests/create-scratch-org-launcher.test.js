const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');
const { getLauncher, main } = require('../create-scratch-org');

const packageDirectory = path.resolve(__dirname, '../../tools/salesforce-project-cli');
const cliEntry = fs.existsSync(path.join(packageDirectory, 'dist/cli.js'))
    ? path.join(packageDirectory, 'dist/cli.js')
    : path.join(packageDirectory, 'node_modules/tsx/dist/cli.mjs');
const availableLauncher = () => ({ command: process.execPath, args: [], available: true });

test('starts the TypeScript CLI and forwards PowerShell arguments on Windows', () => {
    const launcher = getLauncher('win32', ['-DryRun']);

    assert.equal(launcher.command, process.execPath);
    assert.deepEqual(launcher.args, [
        cliEntry,
        ...(cliEntry.endsWith('cli.mjs') ? [path.join(packageDirectory, 'src/cli.ts')] : []),
        'compat',
        'scratch-org',
        '-DryRun'
    ]);
});

test('starts the TypeScript CLI and forwards Bash arguments on macOS', () => {
    const launcher = getLauncher('darwin', ['--dry-run']);

    assert.equal(launcher.command, process.execPath);
    assert.deepEqual(launcher.args.slice(-3), ['compat', 'scratch-org', '--dry-run']);
});

test('preserves forwarded argument boundaries without modifying the caller array', () => {
    const argumentsToForward = ['-OrgAlias', 'alias with spaces', '', 'say "hello"'];
    const launcher = getLauncher('win32', argumentsToForward);

    assert.deepEqual(launcher.args.slice(-argumentsToForward.length), argumentsToForward);
    assert.deepEqual(argumentsToForward, ['-OrgAlias', 'alias with spaces', '', 'say "hello"']);
});

test('main reports a child process launch error', () => {
    const errors = [];
    let exitCode;
    const result = main({
        platform: 'win32',
        forwardedArgs: [],
        resolveLauncher: availableLauncher,
        spawn: () => ({ error: new Error('spawn failed') }),
        writeError: (message) => errors.push(message),
        setExitCode: (code) => {
            exitCode = code;
        }
    });

    assert.equal(result, 1);
    assert.equal(exitCode, 1);
    assert.match(errors.join('\n'), /Unable to start sf-project: spawn failed/);
});

test('main converts a signal-terminated child status to exit code 1', () => {
    let exitCode;
    const result = main({
        platform: 'linux',
        forwardedArgs: [],
        resolveLauncher: availableLauncher,
        spawn: () => ({ status: null, signal: 'SIGTERM' }),
        writeError() {},
        setExitCode: (code) => {
            exitCode = code;
        }
    });

    assert.equal(result, 1);
    assert.equal(exitCode, 1);
});

test('main propagates non-zero child status', () => {
    let exitCode;
    const result = main({
        platform: 'linux',
        forwardedArgs: [],
        resolveLauncher: availableLauncher,
        spawn: () => ({ status: 7 }),
        writeError() {},
        setExitCode: (code) => {
            exitCode = code;
        }
    });

    assert.equal(result, 7);
    assert.equal(exitCode, 7);
});

test('main propagates a successful child status', () => {
    let exitCode;
    const result = main({
        platform: 'linux',
        forwardedArgs: [],
        resolveLauncher: availableLauncher,
        spawn: () => ({ status: 0 }),
        writeError() {},
        setExitCode: (code) => {
            exitCode = code;
        }
    });

    assert.equal(result, 0);
    assert.equal(exitCode, 0);
});

test('main uses an injected launcher resolver independently of installed build artifacts', () => {
    let resolved = false;
    const result = main({
        platform: 'linux',
        forwardedArgs: [],
        resolveLauncher: () => {
            resolved = true;
            return availableLauncher();
        },
        spawn: () => ({ status: 0 })
    });

    assert.equal(resolved, true);
    assert.equal(result, 0);
});

test('resolves built and fallback launchers and reports missing prerequisites in isolation', () => {
    const root = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), 'sf-project launcher ')));
    try {
        const bin = path.join(root, 'bin');
        const project = path.join(root, 'tools', 'salesforce-project-cli');
        fs.mkdirSync(bin, { recursive: true });
        fs.copyFileSync(path.join(__dirname, '../create-scratch-org.js'), path.join(bin, 'create-scratch-org.js'));
        const isolated = require(path.join(bin, 'create-scratch-org.js'));
        const forwarded = ['--project-dir', 'project with spaces æøå'];
        const errors = [];
        let exitCode;
        let spawned = false;
        assert.equal(
            isolated.main({
                forwardedArgs: forwarded,
                spawn: () => {
                    spawned = true;
                },
                writeError: (message) => errors.push(message),
                setExitCode: (code) => {
                    exitCode = code;
                }
            }),
            127
        );
        assert.equal(exitCode, 127);
        assert.equal(spawned, false);
        assert.match(errors.join('\n'), /not built/);

        const tsx = path.join(project, 'node_modules', 'tsx', 'dist', 'cli.mjs');
        fs.mkdirSync(path.dirname(tsx), { recursive: true });
        fs.writeFileSync(tsx, '');
        assert.deepEqual(isolated.getLauncher(process.platform, forwarded).args, [
            tsx,
            path.join(project, 'src', 'cli.ts'),
            'compat',
            'scratch-org',
            ...forwarded
        ]);

        const built = path.join(project, 'dist', 'cli.js');
        fs.mkdirSync(path.dirname(built), { recursive: true });
        fs.writeFileSync(built, '');
        assert.deepEqual(isolated.getLauncher(process.platform, forwarded).args, [
            built,
            'compat',
            'scratch-org',
            ...forwarded
        ]);
    } finally {
        fs.rmSync(root, { recursive: true, force: true });
    }
});
