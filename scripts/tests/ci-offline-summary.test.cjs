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

test('accepts migrated Windows PowerShell result summaries', (t) => {
    const f = fixture(t);
    f.write('offline-shell.log', 'Passed: 5\n');
    f.write('offline-legacy.log', 'Passed: 7\n');
    const result = f.run({ NODE_OUTCOME: 'skipped' });

    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /PowerShell.*5 passed.*0 failed/i);
    assert.match(summary, /Legacy.*7 passed.*0 failed/i);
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

test('accepts the migrated Bash launcher suite result format', (t) => {
    const f = fixture(t);
    f.write('offline-shell.log', 'Bash launcher tests passed.\n');
    const result = f.run({
        OFFLINE_PLATFORM: 'macos',
        LEGACY_OUTCOME: 'skipped',
        NODE_OUTCOME: 'skipped',
        SHELL_SETUP_OUTCOME: 'success'
    });

    assert.equal(result.status, 0, result.stderr);
    assert.match(fs.readFileSync(f.summary, 'utf8'), /Bash launcher tests passed/);
});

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

test('redacts percent-encoded email addresses and HTTP URLs in offline failures', (t) => {
    const f = fixture(t);
    f.write(
        'offline-shell.log',
        'FAIL: unexpected output\n' +
            '  Contact: fixture-person%2540example.invalid\n' +
            '  Endpoint: http:%2F%2Ffixture-user%3Afixture-pass%40example.invalid\n' +
            '  Expected a valid result\n'
    );
    const result = f.run({ SHELL_OUTCOME: 'failure', LEGACY_OUTCOME: 'skipped', NODE_OUTCOME: 'skipped' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.doesNotMatch(summary, /fixture-person|fixture-user|fixture-pass|example\.invalid|http:%2f/i);
    assert.match(summary, /Expected a valid result/);
});

test('redacts wrapped JWTs crossing the former offline failure line limit', (t) => {
    const f = fixture(t);
    const header = `eyJ${'a'.repeat(27)}`;
    const payload = 'b'.repeat(30);
    const signature = 'c'.repeat(30);
    f.write(
        'offline-shell.log',
        `FAIL: rejects invalid output\n${'  diagnostic line\n'.repeat(28)}` +
            `  Received: ${header}.\n  ${payload}.\n  ${signature}\nPassed: 0; failed: 1\n`
    );
    const result = f.run({ SHELL_OUTCOME: 'failure', LEGACY_OUTCOME: 'skipped', NODE_OUTCOME: 'skipped' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /redacted multiline token diagnostic/);
    assert.doesNotMatch(summary, /a{27}|b{30}|c{30}/);
});

test('redacts wrapped encoded addresses and URL continuations', (t) => {
    const f = fixture(t);
    f.write(
        'offline-shell.log',
        'FAIL: unexpected output\n' +
            '  Contact: fixture-person%\n  40example.invalid\n' +
            '  Endpoint: https%3A%2F%2Fexample.invalid%2F\n  fixture-private%3Fid%3D7\n' +
            '  Expected a valid result\n'
    );
    const result = f.run({ SHELL_OUTCOME: 'failure', LEGACY_OUTCOME: 'skipped', NODE_OUTCOME: 'skipped' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.doesNotMatch(summary, /fixture-person|fixture-private|example\.invalid|https%3a/i);
    assert.match(summary, /Expected a valid result/);
});

test('redacts a wrapped JWT with a short payload starting on its own line', (t) => {
    const f = fixture(t);
    const header = `eyJ${'a'.repeat(27)}`;
    const signature = 'c'.repeat(30);
    f.write('offline-shell.log', `FAIL: malformed output\n  Received value\n  ${header}.\n  e30.\n  ${signature}\n`);
    const result = f.run({ SHELL_OUTCOME: 'failure', LEGACY_OUTCOME: 'skipped', NODE_OUTCOME: 'skipped' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /redacted multiline token diagnostic/);
    assert.doesNotMatch(summary, /a{27}|e30|c{30}/);
});

test('redacts unlabelled JWTs in offline failure diagnostics', (t) => {
    const f = fixture(t);
    const jwt = `${'a'.repeat(30)}.${'b'.repeat(30)}.${'c'.repeat(30)}`;
    f.write('offline-shell.log', `FAIL: assertion failed\n  Received: ${jwt}\n`);
    const result = f.run({ SHELL_OUTCOME: 'failure', LEGACY_OUTCOME: 'skipped', NODE_OUTCOME: 'skipped' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.doesNotMatch(summary, /a{30}|b{30}|c{30}/);
    assert.match(summary, /redacted/i);
    assert.match(summary, /Received:/);
});

test('redacts multiline environment secrets in offline output', (t) => {
    for (const newline of ['\n', '\r\n']) {
        const secret = `fixture-multiline-first${newline}fixture-multiline-last`;
        const f = fixture(t);
        f.write('offline-shell.log', `FAIL: diagnostic\n  Received: ${secret}`);
        const result = f.run({
            SHELL_OUTCOME: 'failure',
            LEGACY_OUTCOME: 'skipped',
            NODE_OUTCOME: 'skipped',
            FAKE_REVIEW_SECRET: secret
        });
        assert.equal(result.status, 0, result.stderr);
        const summary = fs.readFileSync(f.summary, 'utf8');
        assert.doesNotMatch(summary, /fixture-multiline-first|fixture-multiline-last/);
        assert.match(summary, /redacted/i);
    }
});

for (const [description, secret, diagnostic] of [
    ['CRLF log lines', 'fixture-first-line\nfixture-second-line', 'fixture-first-line\r\nfixture-second-line'],
    ['indented continuation', 'fixture-first-line\nfixture-second-line', 'fixture-first-line\n  fixture-second-line'],
    ['a single secret line', 'fixture-first-line\nfixture-second-line', 'fixture-second-line'],
    ['a trailing newline', 'fixture-first-line\nfixture-second-line\n', 'fixture-second-line']
]) {
    test(`redacts multiline secret fragments in offline output with ${description}`, (t) => {
        const f = fixture(t);
        f.write('offline-shell.log', `FAIL: diagnostic\n  Received: ${diagnostic}`);
        const result = f.run({
            SHELL_OUTCOME: 'failure',
            LEGACY_OUTCOME: 'skipped',
            NODE_OUTCOME: 'skipped',
            FAKE_REVIEW_SECRET: secret
        });
        assert.equal(result.status, 0, result.stderr);
        const summary = fs.readFileSync(f.summary, 'utf8');
        assert.doesNotMatch(summary, /fixture-first-line|fixture-second-line/);
        assert.match(summary, /redacted/i);
    });
}

test('redacts UTF-8 encoded environment secrets in offline output', (t) => {
    const cases = [
        ['fixture-private-ø-value', 'Received: fixture-private-%C3%B8-value', /fixture-private-%C3%B8-value/i],
        ['fixture-private-ø-value', 'Received: fixture-private-%C3\n  %B8-value', /fixture-private-%C3|%B8-value/i]
    ];
    for (const [secret, message, leaked] of cases) {
        const f = fixture(t);
        f.write('offline-shell.log', `FAIL: diagnostic\n  ${message}`);
        const result = f.run({
            SHELL_OUTCOME: 'failure',
            LEGACY_OUTCOME: 'skipped',
            NODE_OUTCOME: 'skipped',
            FAKE_REVIEW_SECRET: secret
        });
        assert.equal(result.status, 0, result.stderr);
        const summary = fs.readFileSync(f.summary, 'utf8');
        assert.doesNotMatch(summary, leaked);
        assert.match(summary, /redacted/i);
    }
});

test('redacts overlapping environment secrets in offline output', (t) => {
    const f = fixture(t);
    f.write('offline-shell.log', 'FAIL: diagnostic\n  Received: fixture-prefix-private-suffix');
    const result = f.run({
        SHELL_OUTCOME: 'failure',
        LEGACY_OUTCOME: 'skipped',
        NODE_OUTCOME: 'skipped',
        FAKE_REVIEW_SECRET: 'fixture-prefix',
        FAKE_REVIEW_TOKEN: 'fixture-prefix-private-suffix'
    });
    assert.equal(result.status, 0, result.stderr);
    assert.doesNotMatch(fs.readFileSync(f.summary, 'utf8'), /fixture-prefix|private-suffix/);
});

test('redacts labelled and encoded environment secrets split across lines', (t) => {
    const cases = [
        ['fake/known+value', 'Received: fake%2Fkn\n  own%2Bvalue', /fake%2Fkn|own%2Bvalue/],
        ['fake/known+value', 'Received: fake%2\n  Fknown%2Bvalue', /fake%2|Fknown%2Bvalue/],
        ['fake/known+value', 'fake/known+value\nfake%2Fkn\n  own%2Bvalue', /fake\/known\+value|fake%2Fkn|own%2Bvalue/],
        [
            'fake/known+value',
            'Received: fake%2Fknown%2Bvalue\r\nAgain: fake%2Fkn\r\n  own%2Bvalue',
            /fake%2Fknown%2Bvalue|fake%2Fkn|own%2Bvalue/
        ],
        [
            'fake-first-segmentfake-tail-segment',
            'Authorization: Bearer fake-first-segment\n  fake-tail-segment',
            /fake-first-segment|fake-tail-segment/
        ]
    ];
    for (const [secret, message, leaked] of cases) {
        const f = fixture(t);
        f.write('offline-shell.log', `FAIL: credential diagnostics\n${message}`);
        const result = f.run({
            SHELL_OUTCOME: 'failure',
            LEGACY_OUTCOME: 'skipped',
            NODE_OUTCOME: 'skipped',
            TEST_SECRET: secret
        });
        assert.equal(result.status, 0, result.stderr);
        const summary = fs.readFileSync(f.summary, 'utf8');
        assert.doesNotMatch(summary, leaked);
        assert.match(summary, /redacted/i);
    }
});

test('redacts escaped and percent-encoded credentials in offline failures', (t) => {
    const f = fixture(t);
    f.write(
        'offline-shell.log',
        String.raw`FAIL: credential diagnostics
  Received: {\"clientSecret\":\"fake-escaped-value\"}
  Received: force:\/\/fake-escaped-user:fake-escaped-pass@fake-host
  Received: force%3A%2F%2Ffake-encoded-user%3Afake-encoded-pass%40fake-host` + '\n'
    );
    const result = f.run({ SHELL_OUTCOME: 'failure', LEGACY_OUTCOME: 'skipped', NODE_OUTCOME: 'skipped' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.doesNotMatch(
        summary,
        /fake-escaped-value|fake-escaped-user|fake-escaped-pass|fake-encoded-user|fake-encoded-pass/
    );
    assert.match(summary, /redacted/i);
    assert.match(summary, /credential diagnostics/);
});

test('redacts nested and multiline credentials and split JWTs in offline failures', (t) => {
    const messages = [
        String.raw`"{\"clientSecret\":\"fake-nested-secret\"}"`,
        String.raw`{\"clientSecret\":` + '\n' + String.raw`\"fake-multiline-secret\"}`,
        'force%252525253A%252525252F%252525252Ffake-user%252525253Afake-pass%2525252540fake-host',
        'Received: eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJmYWtlLX\nVzZXIifQ.fake_signature_segment_long_enough_123456789'
    ];
    for (const message of messages) {
        const f = fixture(t);
        f.write('offline-shell.log', `FAIL: credential diagnostics\n${message}`);
        const result = f.run({ SHELL_OUTCOME: 'failure', LEGACY_OUTCOME: 'skipped', NODE_OUTCOME: 'skipped' });
        assert.equal(result.status, 0, result.stderr);
        const summary = fs.readFileSync(f.summary, 'utf8');
        assert.doesNotMatch(
            summary,
            /fake-nested-secret|fake-multiline-secret|fake-user|fake-pass|eyJhbGci|fake_signature/
        );
        assert.match(summary, /redacted/i);
    }
});

test('redacts wrapped credentials absent from the environment', (t) => {
    const messages = [
        'Authorization: Bearer fake-first-segment\n  fake-tail-segment',
        'force://fake-user:fake-first-segment\n  fake-tail-segment@fake-host',
        'force%3A%2F%2Ffake-user%3Afake-first-segment\n  fake-tail-segment%40fake-host',
        'Received: force%3\n  A%2F%2Ffake-user%3Afake-first-segment%40fake-host'
    ];
    for (const message of messages) {
        const f = fixture(t);
        f.write('offline-shell.log', `FAIL: credential diagnostics\n  ${message}`);
        const result = f.run({
            SHELL_OUTCOME: 'failure',
            LEGACY_OUTCOME: 'skipped',
            NODE_OUTCOME: 'skipped',
            TEST_SECRET: ''
        });
        assert.equal(result.status, 0, result.stderr);
        const summary = fs.readFileSync(f.summary, 'utf8');
        assert.doesNotMatch(summary, /fake-user|fake-first-segment|fake-tail-segment/);
        assert.match(summary, /redacted/i);
    }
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
