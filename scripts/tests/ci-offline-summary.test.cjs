const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');

const script = path.resolve(__dirname, '../ci-offline-summary.cjs');

function fixture(t) {
    const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'offline-summary-'));
    t.after(() => fs.rmSync(directory, { recursive: true, force: true }));
    const summary = path.join(directory, 'summary.md');
    const write = (name, value) => fs.writeFileSync(path.join(directory, name), value);
    const run = (overrides = {}) =>
        spawnSync(process.execPath, [script], {
            encoding: 'utf8',
            env: {
                ...process.env,
                RUNNER_TEMP: directory,
                GITHUB_STEP_SUMMARY: summary,
                GITHUB_EVENT_NAME: 'pull_request',
                OFFLINE_PLATFORM: 'windows',
                CHECKOUT_OUTCOME: 'success',
                NODE_SETUP_OUTCOME: 'success',
                SHELL_SETUP_OUTCOME: 'success',
                RUNTIME_OUTCOME: 'success',
                SHELL_OUTCOME: 'success',
                LEGACY_OUTCOME: 'success',
                NODE_OUTCOME: 'success',
                ...overrides
            }
        });
    return { directory, summary, write, run };
}

test('reports Windows PowerShell, legacy and Node results separately', (t) => {
    const f = fixture(t);
    f.write('offline-shell.log', 'PASS: creates org\nPassed: 12; failed: 0; skipped groups: 0\n');
    f.write('offline-legacy.log', 'PASS: checks coverage\nPassed: 7; failed: 0\n');
    f.write('offline-node.log', '# tests 4\n# pass 3\n# fail 0\n# skipped 1\n');
    const result = f.run();
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /Windows/);
    assert.match(summary, /PowerShell.*12 passed.*0 failed.*0 skipped/i);
    assert.match(summary, /Legacy.*7 passed.*0 failed/i);
    assert.match(summary, /Node.*3 passed.*0 failed.*1 skipped/i);
    assert.doesNotMatch(summary, /Apex|Salesforce validation/i);
});

for (const platform of ['ubuntu', 'macos']) {
    test(`reports ${platform} offline assertions and preserves PR Node omission`, (t) => {
        const f = fixture(t);
        f.write(
            'offline-shell.log',
            'SKIP [example]: optional tool missing\nPassed assertions: 22\nFailed assertions: 0\n'
        );
        const result = f.run({
            OFFLINE_PLATFORM: platform,
            LEGACY_OUTCOME: 'skipped',
            NODE_OUTCOME: 'skipped',
            SHELL_SETUP_OUTCOME: platform === 'macos' ? 'success' : 'skipped'
        });
        assert.equal(result.status, 0, result.stderr);
        const summary = fs.readFileSync(f.summary, 'utf8');
        assert.match(summary, /22 passed.*0 failed.*1 skipped/i);
        assert.match(summary, /optional tool missing/);
        assert.match(summary, platform === 'macos' ? /Bash 3\.2/ : /Node.*not required.*PR fast.check/i);
    });
}

test('includes failed tests and safe diagnostics even without final counts', (t) => {
    const f = fixture(t);
    f.write('offline-shell.log', 'FAIL: expected a useful error\n  received <script> {"token": "fixture-value"}\n');
    const result = f.run({ SHELL_OUTCOME: 'failure', LEGACY_OUTCOME: 'skipped', NODE_OUTCOME: 'skipped' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /Failed/);
    assert.match(summary, /expected a useful error/);
    assert.match(summary, /received &lt;script&gt;/);
    assert.doesNotMatch(summary, /fixture-value|<script>/);
    assert.match(summary, /unavailable/i);
});

test('redacts auth URLs and compound credential values in failure diagnostics', (t) => {
    const f = fixture(t);
    f.write(
        'offline-shell.log',
        'FAIL: credential diagnostics\n  force://fake-user:fake-pass@fake-host sfdx://fake-other:fake-private@fake-host\n  {"access_token":"fake-access-a","accessToken":"fake-access-b","clientSecret":"fake-first \\"quoted\\" fake-tail","api_key":"fake-api-key"}\n'
    );
    const result = f.run({ SHELL_OUTCOME: 'failure', LEGACY_OUTCOME: 'skipped', NODE_OUTCOME: 'skipped' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.doesNotMatch(
        summary,
        /fake-user|fake-pass|fake-other|fake-private|fake-access|fake-first|fake-tail|fake-api-key/
    );
    assert.match(summary, /redacted/i);
});

test('does not present missing successful test results as a success', (t) => {
    const f = fixture(t);
    const result = f.run({ LEGACY_OUTCOME: 'skipped', NODE_OUTCOME: 'skipped' });
    assert.notEqual(result.status, 0);
    assert.match(fs.readFileSync(f.summary, 'utf8'), /result.*unavailable/i);
});

test('reports setup and runtime failure details when available', (t) => {
    const f = fixture(t);
    f.write('offline-runtime.log', 'Expected macOS system Bash 3.2 first on PATH.\n');
    const result = f.run({
        OFFLINE_PLATFORM: 'macos',
        RUNTIME_OUTCOME: 'failure',
        SHELL_OUTCOME: 'skipped'
    });
    assert.equal(result.status, 0, result.stderr);
    assert.match(fs.readFileSync(f.summary, 'utf8'), /Expected macOS system Bash 3\.2 first on PATH/);
});

test('shows a Node failure and its diagnostics without directing users to logs', (t) => {
    const f = fixture(t);
    f.write('offline-shell.log', 'Passed assertions: 3\nFailed assertions: 0\n');
    f.write(
        'offline-node.log',
        'not ok 1 - rejects invalid input\n  ---\n  error: |\n    Expected an error\n  ...\n# tests 1\n# pass 0\n# fail 1\n# skipped 0\n'
    );
    const result = f.run({
        OFFLINE_PLATFORM: 'ubuntu',
        GITHUB_EVENT_NAME: 'push',
        SHELL_SETUP_OUTCOME: 'skipped',
        LEGACY_OUTCOME: 'skipped',
        NODE_OUTCOME: 'failure'
    });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /rejects invalid input/);
    assert.match(summary, /Expected an error/);
    assert.doesNotMatch(summary, /see the job log/i);
});

test('finds a late Node test failure even when the process exits without totals', (t) => {
    const f = fixture(t);
    f.write('offline-shell.log', 'Passed assertions: 3\nFailed assertions: 0\n');
    f.write(
        'offline-node.log',
        `${'successful test output\n'.repeat(300)}not ok 8 - failure after many passes\n  ---\n  error: |\n    Important failure reason\n  ...\n`
    );
    const result = f.run({
        OFFLINE_PLATFORM: 'ubuntu',
        GITHUB_EVENT_NAME: 'push',
        SHELL_SETUP_OUTCOME: 'skipped',
        LEGACY_OUTCOME: 'skipped',
        NODE_OUTCOME: 'failure'
    });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /failure after many passes/);
    assert.match(summary, /Important failure reason/);
    assert.match(summary, /unavailable/i);
});
