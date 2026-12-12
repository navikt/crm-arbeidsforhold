const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');

const script = path.resolve(__dirname, '../ci-fast-check-summary.cjs');

function fixture(t) {
    const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'fast-check-summary-'));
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
                CHECKOUT_OUTCOME: 'success',
                CHANGES_OUTCOME: 'success',
                NODE_SETUP_OUTCOME: 'success',
                INSTALL_OUTCOME: 'success',
                NODE_OUTCOME: 'success',
                DEPENDENCY_OUTCOME: 'success',
                LWC_OUTCOME: 'success',
                FORMAT_OUTCOME: 'success',
                DEPENDENCY_REQUIRED: 'true',
                LWC_REQUIRED: 'true',
                ...overrides
            }
        });
    const jest = (passed, failed, skipped, suites, testResults = []) =>
        JSON.stringify({
            numPassedTests: passed,
            numFailedTests: failed,
            numPendingTests: skipped,
            numPassedTestSuites: suites,
            numFailedTestSuites: 0,
            numPendingTestSuites: 0,
            testResults
        });
    return { directory, summary, write, run, jest };
}

test('reports actual results for all PR fast checks without Salesforce fixture output', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 467\n# pass 460\n# fail 2\n# skipped 5\n');
    f.write('ci-dependency-jest.json', f.jest(8, 0, 0, 1));
    f.write('ci-lwc-jest.json', f.jest(269, 0, 1, 40));
    const result = f.run({ NODE_OUTCOME: 'failure' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /Node.*Failed.*460.*2.*5/);
    assert.match(summary, /Checkout.*Passed/);
    assert.match(summary, /Change classification.*Passed/);
    assert.match(summary, /Node setup.*Passed/);
    assert.match(summary, /Dependency installation.*Passed/);
    assert.match(summary, /Dependency.*Passed.*8.*0.*0/);
    assert.match(summary, /LWC.*Passed.*269.*0.*1/);
    assert.match(summary, /Prettier.*Passed/);
    assert.doesNotMatch(summary, /Apex|Salesforce|coverage/i);
});

test('distinguishes unnecessary checks from checks blocked by an earlier failure', (t) => {
    const f = fixture(t);
    const result = f.run({
        NODE_OUTCOME: 'failure',
        INSTALL_OUTCOME: 'failure',
        DEPENDENCY_OUTCOME: 'skipped',
        DEPENDENCY_REQUIRED: 'false',
        LWC_OUTCOME: 'skipped',
        LWC_REQUIRED: 'true',
        FORMAT_OUTCOME: 'skipped'
    });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /Node.*Failed.*unavailable/i);
    assert.match(summary, /Dependency installation.*Failed/);
    assert.match(summary, /Dependency.*Not required/);
    assert.match(summary, /LWC.*Not run/);
    assert.match(summary, /Prettier.*Not run/);
});

test('reports failing Jest counts even when later checks cannot run', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 4\n# pass 4\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-jest.json', f.jest(7, 1, 0, 0));
    const result = f.run({
        DEPENDENCY_OUTCOME: 'failure',
        LWC_OUTCOME: 'skipped',
        FORMAT_OUTCOME: 'skipped'
    });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /Dependency.*Failed.*7.*1.*0/);
    assert.match(summary, /LWC.*Not run/);
    assert.match(summary, /Prettier.*Not run/);
});

test('does not present missing or invalid successful Jest results as a success', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-jest.json', f.jest(8, 0, 0, 1));
    f.write('ci-lwc-jest.json', '{invalid');
    const result = f.run();
    assert.notEqual(result.status, 0);
    assert.match(result.stderr, /LWC.*result/i);
    assert.match(fs.readFileSync(f.summary, 'utf8'), /LWC.*result unavailable/i);
});

test('summarizes Jest suites, failures and slowest tests directly in the report', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 4\n# pass 4\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-jest.json', f.jest(8, 0, 0, 1));
    f.write(
        'ci-lwc-jest.json',
        f.jest(1, 1, 1, 1, [
            {
                name: path.join(process.cwd(), 'force-app/example/__tests__/example.test.js'),
                status: 'failed',
                startTime: 1000,
                endTime: 3500,
                assertionResults: [
                    { fullName: 'component loads', status: 'passed', duration: 500, failureMessages: [] },
                    {
                        fullName: 'component shows error',
                        status: 'failed',
                        duration: 1500,
                        failureMessages: ['Expected: visible\nReceived: hidden']
                    },
                    { fullName: 'component skipped', status: 'pending', duration: null, failureMessages: [] }
                ]
            }
        ])
    );
    const result = f.run({ LWC_OUTCOME: 'failure', FORMAT_OUTCOME: 'skipped' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /force-app\/example\/__tests__\/example\.test\.js/);
    assert.match(summary, /component shows error/);
    assert.match(summary, /Expected: visible/);
    assert.match(summary, /Received: hidden/);
    assert.match(summary, /Slowest/i);
    assert.match(summary, /1\.50 s/);
    assert.doesNotMatch(summary, /see the job log/i);
});

test('redacts sensitive values and escapes markup in failure details', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-jest.json', f.jest(8, 0, 0, 1));
    f.write(
        'ci-lwc-jest.json',
        f.jest(0, 1, 0, 0, [
            {
                name: path.join(process.cwd(), 'force-app/example.test.js'),
                status: 'failed',
                assertionResults: [
                    {
                        fullName: 'renders <script> | safe',
                        status: 'failed',
                        duration: 4,
                        failureMessages: [
                            'Error: test-secret-value user@example.invalid https://example.invalid <script>\n{"token": "fixture-value", "Authorization": "Bearer fixture-bearer"}'
                        ]
                    }
                ]
            }
        ])
    );
    const result = f.run({ LWC_OUTCOME: 'failure', TEST_SECRET: 'test-secret-value' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.doesNotMatch(
        summary,
        /test-secret-value|user@example\.invalid|https:\/\/example\.invalid|<script>|fixture-value|fixture-bearer/
    );
    assert.match(summary, /REDACTED/);
    assert.match(summary, /&lt;script&gt;/);
});

test('includes actionable Node and Prettier failures in the summary', (t) => {
    const f = fixture(t);
    f.write(
        'ci-node-tests.log',
        'not ok 1 - rejects invalid input\n  ---\n  error: |\n    Expected an error\n  ...\n# tests 1\n# pass 0\n# fail 1\n# skipped 0\n'
    );
    f.write(
        'ci-prettier.log',
        'Would format force-app/example.js.\nPrettier failed for force-app/example.js: Incorrect formatting.\n'
    );
    const result = f.run({
        NODE_OUTCOME: 'failure',
        DEPENDENCY_OUTCOME: 'skipped',
        LWC_OUTCOME: 'skipped',
        FORMAT_OUTCOME: 'failure'
    });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /rejects invalid input/);
    assert.match(summary, /Expected an error/);
    assert.match(summary, /force-app\/example\.js/);
    assert.match(summary, /Incorrect formatting/);
});

test('reports Jest startup errors when no structured results were produced', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-jest.log', 'Configuration error: Jest could not load its config.\n');
    const result = f.run({
        DEPENDENCY_OUTCOME: 'failure',
        LWC_OUTCOME: 'skipped',
        FORMAT_OUTCOME: 'skipped'
    });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /result unavailable/i);
    assert.match(summary, /Jest could not load its config/);
});

test('reports a suite that fails before its tests can execute', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-jest.json', f.jest(8, 0, 0, 1));
    f.write(
        'ci-lwc-jest.json',
        f.jest(0, 0, 0, 0, [
            {
                name: path.join(process.cwd(), 'force-app/broken.test.js'),
                status: 'failed',
                message: 'SyntaxError: Unexpected token',
                assertionResults: []
            }
        ])
    );
    const result = f.run({ LWC_OUTCOME: 'failure' });
    assert.equal(result.status, 0, result.stderr);
    assert.match(fs.readFileSync(f.summary, 'utf8'), /SyntaxError: Unexpected token/);
});

test('uses portable separators for Windows-style suite paths', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-jest.json', f.jest(8, 0, 0, 1));
    f.write(
        'ci-lwc-jest.json',
        f.jest(1, 0, 0, 1, [
            {
                name: 'force-app\\example\\example.test.js',
                status: 'passed',
                assertionResults: [{ fullName: 'works', status: 'passed', duration: 10, failureMessages: [] }]
            }
        ])
    );
    const result = f.run();
    assert.equal(result.status, 0, result.stderr);
    assert.match(fs.readFileSync(f.summary, 'utf8'), /force-app\/example\/example\.test\.js/);
});

test('redacts Salesforce auth URLs and compound credential values in test diagnostics', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-jest.json', f.jest(8, 0, 0, 1));
    f.write(
        'ci-lwc-jest.json',
        f.jest(0, 1, 0, 0, [
            {
                name: 'example.test.js',
                status: 'failed',
                assertionResults: [
                    {
                        fullName: 'credential diagnostics',
                        status: 'failed',
                        duration: 1,
                        failureMessages: [
                            'force://fake-user:fake-pass@fake-host sfdx://fake-other:fake-private@fake-host',
                            '{"access_token":"fake-access-a","accessToken":"fake-access-b","clientSecret":"fake-first \\"quoted\\" fake-tail","api_key":"fake-api-key"}',
                            'refresh-token=fake-refresh consumer_secret=fake-consumer password="fake one \\"quoted\\" fake end"'
                        ]
                    }
                ]
            }
        ])
    );
    const result = f.run({ LWC_OUTCOME: 'failure' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.doesNotMatch(
        summary,
        /fake-user|fake-pass|fake-other|fake-private|fake-access|fake-first|fake-tail|fake-api-key|fake-refresh|fake-consumer|fake one|fake end/
    );
    assert.match(summary, /redacted/i);
});

test('reports late Node test failures when final totals are missing', (t) => {
    const f = fixture(t);
    f.write(
        'ci-node-tests.log',
        `${'successful test output\n'.repeat(300)}not ok 8 - failure after many passes\n  ---\n  error: |\n    Important failure reason\n  ...\n`
    );
    const result = f.run({
        NODE_OUTCOME: 'failure',
        DEPENDENCY_OUTCOME: 'skipped',
        LWC_OUTCOME: 'skipped',
        FORMAT_OUTCOME: 'skipped'
    });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /result unavailable/i);
    assert.match(summary, /failure after many passes/);
    assert.match(summary, /Important failure reason/);
});
