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
    f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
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
    f.write('ci-dependency-vitest.json', f.jest(7, 1, 0, 0));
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
    f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
    f.write('ci-lwc-jest.json', '{invalid');
    const result = f.run();
    assert.notEqual(result.status, 0);
    assert.match(result.stderr, /LWC.*result/i);
    assert.match(fs.readFileSync(f.summary, 'utf8'), /LWC.*result unavailable/i);
});

test('summarizes Jest suites, failures and slowest tests directly in the report', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 4\n# pass 4\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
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
    f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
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

test('redacts percent-encoded email addresses and HTTP URLs in failure output', (t) => {
    const f = fixture(t);
    f.write(
        'ci-prettier.log',
        'Contact: fixture-person%40example.invalid\n' +
            'Endpoint: https%3a%2f%2ffixture-user%3afixture-pass%40example.invalid\n' +
            'Unexpected spacing%20near line 4\n'
    );
    const result = f.run({
        NODE_OUTCOME: 'skipped',
        DEPENDENCY_OUTCOME: 'skipped',
        LWC_OUTCOME: 'skipped',
        FORMAT_OUTCOME: 'failure'
    });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.doesNotMatch(summary, /fixture-person|fixture-user|fixture-pass|example\.invalid|https%3a/i);
    assert.match(summary, /Unexpected spacing%20near line 4/);
});

test('redacts a whole URL even when it contains an independently redacted token', (t) => {
    const f = fixture(t);
    const jwt = `eyJ${'a'.repeat(27)}.e30.${'c'.repeat(30)}`;
    f.write('ci-prettier.log', `Endpoint: https://example.invalid/?value=${jwt}&note=fixture-private\n`);
    const result = f.run({
        NODE_OUTCOME: 'skipped',
        DEPENDENCY_OUTCOME: 'skipped',
        LWC_OUTCOME: 'skipped',
        FORMAT_OUTCOME: 'failure'
    });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /Endpoint: \[REDACTED URL\]/);
    assert.doesNotMatch(summary, /fixture-private|a{27}|c{30}/);
});

test('redacts wrapped JWTs crossing the former Node failure line limit', (t) => {
    const f = fixture(t);
    const header = `eyJ${'a'.repeat(27)}`;
    const payload = 'b'.repeat(30);
    const signature = 'c'.repeat(30);
    f.write(
        'ci-node-tests.log',
        `not ok 1 - rejects invalid output\n${'    diagnostic line\n'.repeat(33)}` +
            `    Received: ${header}.\n    ${payload}.\n    ${signature}\n` +
            '  ...\n# tests 1\n# pass 0\n# fail 1\n# skipped 0\n'
    );
    const result = f.run({ NODE_OUTCOME: 'failure', DEPENDENCY_OUTCOME: 'skipped', LWC_OUTCOME: 'skipped' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.match(summary, /rejects invalid output/);
    assert.match(summary, /redacted multiline token diagnostic/);
    assert.doesNotMatch(summary, /a{27}|b{30}|c{30}/);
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
    f.write('ci-dependency-vitest.log', 'Configuration error: Jest could not load its config.\n');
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
    f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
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
    f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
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
    f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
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

test('redacts unlabelled JWTs in Jest assertion diagnostics before truncation', (t) => {
    const f = fixture(t);
    const jwt = `${'a'.repeat(30)}.${'b'.repeat(30)}.${'c'.repeat(30)}`;
    const shortJwt = `eyJhbGciOiJub25lIn0.eyJzdWIiOiJ4In0.${'d'.repeat(20)}-`;
    f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
    f.write(
        'ci-lwc-jest.json',
        f.jest(0, 1, 0, 0, [
            {
                name: 'example.test.js',
                status: 'failed',
                assertionResults: [
                    {
                        fullName: `unlabelled ${jwt}`,
                        status: 'failed',
                        failureMessages: [`Received: ${jwt}\nReceived: ${shortJwt}\n${'x'.repeat(3950)}${jwt}`]
                    }
                ]
            }
        ])
    );
    const result = f.run({ LWC_OUTCOME: 'failure' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.doesNotMatch(summary, new RegExp(jwt.replace(/\./g, '\\.')));
    assert.doesNotMatch(summary, /a{30}|b{30}|c{30}/);
    assert.doesNotMatch(summary, /eyJhbGciOiJub25lIn0|d{20}/);
    assert.match(summary, /redacted/i);
    assert.match(summary, /Received:/);
});

test('redacts escaped and percent-encoded credentials in Jest diagnostics', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
    f.write(
        'ci-lwc-jest.json',
        f.jest(0, 1, 0, 0, [
            {
                name: 'example.test.js',
                status: 'failed',
                assertionResults: [
                    {
                        fullName: 'escaped credential diagnostic',
                        status: 'failed',
                        failureMessages: [
                            String.raw`Received: {\"clientSecret\":\"fake-escaped-value\"}`,
                            String.raw`Received: force:\/\/fake-escaped-user:fake-escaped-pass@fake-host`,
                            'Received: force%3A%2F%2Ffake-encoded-user%3Afake-encoded-pass%40fake-host'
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
        /fake-escaped-value|fake-escaped-user|fake-escaped-pass|fake-encoded-user|fake-encoded-pass/
    );
    assert.match(summary, /redacted/i);
    assert.match(summary, /escaped credential diagnostic/);
});

test('redacts encoded environment secrets without hiding unrelated encoded diagnostics', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
    f.write(
        'ci-lwc-jest.log',
        'Configuration error: fake%2Fknown%2Bvalue\nAPI result: fake-second-key\nExpected 80%25 coverage\n'
    );
    const result = f.run({
        LWC_OUTCOME: 'failure',
        TEST_SECRET: 'fake/known+value',
        API_KEY: 'fake-second-key'
    });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.doesNotMatch(summary, /fake%2Fknown%2Bvalue|fake\/known\+value|fake-second-key/);
    assert.match(summary, /redacted/i);
    assert.match(summary, /Expected 80%25 coverage/);
});

test('redacts multiline environment secrets in Jest output', (t) => {
    for (const newline of ['\n', '\r\n']) {
        const secret = `fixture-multiline-first${newline}fixture-multiline-last`;
        const f = fixture(t);
        f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
        f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
        f.write('ci-lwc-jest.log', `Received: ${secret}`);
        const result = f.run({ LWC_OUTCOME: 'failure', FAKE_REVIEW_SECRET: secret });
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
    test(`redacts multiline secret fragments in Jest output with ${description}`, (t) => {
        const f = fixture(t);
        f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
        f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
        f.write('ci-lwc-jest.log', `Received: ${diagnostic}`);
        const result = f.run({ LWC_OUTCOME: 'failure', FAKE_REVIEW_SECRET: secret });
        assert.equal(result.status, 0, result.stderr);
        const summary = fs.readFileSync(f.summary, 'utf8');
        assert.doesNotMatch(summary, /fixture-first-line|fixture-second-line/);
        assert.match(summary, /redacted/i);
    });
}

test('only redacts multiline secret fragments of at least eight characters', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
    f.write('ci-lwc-jest.log', 'Received: 12345678 and short');
    const result = f.run({ LWC_OUTCOME: 'failure', FAKE_REVIEW_SECRET: '12345678\nshort' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.doesNotMatch(summary, /12345678/);
    assert.match(summary, /short/);
});

test('redacts UTF-8 encoded environment secrets in Jest output', (t) => {
    const cases = [
        ['fixture-private-ø-value', 'Received: fixture-private-%C3%B8-value', /fixture-private-%C3%B8-value/i],
        ['fixture-private-ø-value', 'Received: fixture-private-%C3\n  %B8-value', /fixture-private-%C3|%B8-value/i],
        ['fixture-private-ø-value', 'Received: %FFfixture-private-%C3%B8-value', /fixture-private-%C3%B8-value/i]
    ];
    for (const [secret, message, leaked] of cases) {
        const f = fixture(t);
        f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
        f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
        f.write('ci-lwc-jest.log', message);
        const result = f.run({ LWC_OUTCOME: 'failure', FAKE_REVIEW_SECRET: secret });
        assert.equal(result.status, 0, result.stderr);
        const summary = fs.readFileSync(f.summary, 'utf8');
        assert.doesNotMatch(summary, leaked);
        assert.match(summary, /redacted/i);
    }
});

test('redacts overlapping environment secrets in Jest output', (t) => {
    for (const message of [
        'Received: fixture-prefix-private-suffix',
        'Received: fixture-prefix%2Dprivate-suffix',
        'Received: fixture-prefix-\n  private-suffix'
    ]) {
        const f = fixture(t);
        f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
        f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
        f.write('ci-lwc-jest.log', message);
        const result = f.run({
            LWC_OUTCOME: 'failure',
            FAKE_REVIEW_SECRET: 'fixture-prefix',
            FAKE_REVIEW_TOKEN: 'fixture-prefix-private-suffix'
        });
        assert.equal(result.status, 0, result.stderr);
        assert.doesNotMatch(fs.readFileSync(f.summary, 'utf8'), /fixture-prefix|private-suffix/);
    }
});

test('redacts environment secrets split across lines', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
    f.write('ci-lwc-jest.log', 'Failure: fake/kn\n  own+value\n');
    const result = f.run({ LWC_OUTCOME: 'failure', TEST_SECRET: 'fake/known+value' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.doesNotMatch(summary, /fake\/kn|own\+value/);
    assert.match(summary, /redacted/i);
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
        f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
        f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
        f.write('ci-lwc-jest.log', message);
        const result = f.run({ LWC_OUTCOME: 'failure', TEST_SECRET: secret });
        assert.equal(result.status, 0, result.stderr);
        const summary = fs.readFileSync(f.summary, 'utf8');
        assert.doesNotMatch(summary, leaked);
        assert.match(summary, /redacted/i);
    }
});

test('redacts nested and multiline credentials even when repeatedly encoded', (t) => {
    const messages = [
        String.raw`"{\"clientSecret\":\"fake-nested-secret\"}"`,
        String.raw`{\"clientSecret\":` + '\n' + String.raw`\"fake-multiline-secret\"}`,
        'force%252525253A%252525252F%252525252Ffake-user%252525253Afake-pass%2525252540fake-host',
        'Received: eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJmYWtlLX\nVzZXIifQ.fake_signature_segment_long_enough_123456789'
    ];
    for (const message of messages) {
        const f = fixture(t);
        f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
        f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
        f.write('ci-lwc-jest.log', message);
        const result = f.run({ LWC_OUTCOME: 'failure' });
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
        f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
        f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
        f.write('ci-lwc-jest.log', message);
        const result = f.run({ LWC_OUTCOME: 'failure', TEST_SECRET: '' });
        assert.equal(result.status, 0, result.stderr);
        const summary = fs.readFileSync(f.summary, 'utf8');
        assert.doesNotMatch(summary, /fake-user|fake-first-segment|fake-tail-segment/);
        assert.match(summary, /redacted/i);
    }
});

test('redacts encoded secrets appearing before a wrapped credential', (t) => {
    const f = fixture(t);
    f.write('ci-node-tests.log', '# tests 1\n# pass 1\n# fail 0\n# skipped 0\n');
    f.write('ci-dependency-vitest.json', f.jest(8, 0, 0, 1));
    f.write(
        'ci-lwc-jest.json',
        f.jest(0, 1, 0, 0, [
            {
                name: 'example.test.js',
                status: 'failed',
                assertionResults: [
                    {
                        fullName:
                            'Context: fake%2Fknown%2Bvalue\nAuthorization: Bearer fake-first-segment\n  fake-tail-segment',
                        status: 'failed',
                        failureMessages: ['failure details']
                    }
                ]
            }
        ])
    );
    const result = f.run({ LWC_OUTCOME: 'failure', TEST_SECRET: 'fake/known+value' });
    assert.equal(result.status, 0, result.stderr);
    const summary = fs.readFileSync(f.summary, 'utf8');
    assert.doesNotMatch(summary, /fake%2Fknown%2Bvalue|fake-first-segment|fake-tail-segment/);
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
