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
    const jest = (passed, failed, skipped, suites) =>
        JSON.stringify({
            numPassedTests: passed,
            numFailedTests: failed,
            numPendingTests: skipped,
            numPassedTestSuites: suites,
            numFailedTestSuites: 0,
            numPendingTestSuites: 0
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
