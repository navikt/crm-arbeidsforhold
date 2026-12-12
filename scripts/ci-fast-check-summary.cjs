const fs = require('node:fs');
const path = require('node:path');
const { cell, block, nodeTestFailures, nodeTestResults } = require('./ci-summary-format.cjs');

const directory = process.env.RUNNER_TEMP;
const summary = process.env.GITHUB_STEP_SUMMARY;
if (!directory || !summary) throw new Error('RUNNER_TEMP and GITHUB_STEP_SUMMARY are required.');

const errors = [];
const warnings = [];
const details = [];

function duration(milliseconds) {
    return Number.isFinite(milliseconds) && milliseconds >= 0 ? `${(milliseconds / 1000).toFixed(2)} s` : '—';
}

function status(outcome, required = 'true') {
    if (outcome === 'success') return 'Passed';
    if (outcome === 'failure') return 'Failed';
    if (outcome === 'cancelled') return 'Cancelled';
    if (outcome === 'skipped' && required === 'false') return 'Not required';
    return 'Not run';
}

function readResult(name, file, outcome, parse, fallbackLog) {
    if (!['success', 'failure'].includes(outcome)) return '—';
    let data;
    try {
        data = fs.readFileSync(path.join(directory, file), 'utf8');
    } catch (error) {
        if (error.code !== 'ENOENT') throw error;
        const message = `${name} result unavailable; no result file was produced.`;
        if (outcome === 'success') errors.push(message);
        else {
            warnings.push(message);
            if (fallbackLog) failureLog(name, fallbackLog, outcome);
        }
        return message;
    }
    try {
        return parse(data);
    } catch (error) {
        if (!(error instanceof SyntaxError) && !(error instanceof TypeError)) throw error;
        const message = `${name} result unavailable or invalid.`;
        const failures = name === 'Node' ? nodeTestFailures(data) : [];
        addNodeFailures(failures);
        if (outcome === 'success') errors.push(message);
        else {
            warnings.push(message);
            if (fallbackLog && failures.length === 0) failureLog(name, fallbackLog, outcome);
        }
        return message;
    }
}

function count(value) {
    if (!Number.isSafeInteger(value) || value < 0) throw new TypeError('Invalid test count.');
    return value;
}

function addNodeFailures(failures) {
    if (failures.length > 0) details.push(`## Failed Node contract tests\n\n${failures.slice(0, 20).join('\n\n')}`);
    if (failures.length > 20) details.push(`Additional Node failures omitted: ${failures.length - 20}.`);
}

function nodeResults(log) {
    const { counts, failures } = nodeTestResults(log);
    addNodeFailures(failures);
    return counts;
}

function jestResults(json, name) {
    const result = JSON.parse(json);
    const passed = count(result.numPassedTests);
    const failed = count(result.numFailedTests);
    const skipped = count(result.numPendingTests);
    const suitesPassed = count(result.numPassedTestSuites);
    const suitesFailed = count(result.numFailedTestSuites);
    const suitesSkipped = count(result.numPendingTestSuites);
    if (!Array.isArray(result.testResults)) throw new TypeError('Missing Jest suite results.');
    if (result.testResults.length > 0) {
        const suites = [];
        const failures = [];
        const skipped = [];
        const timings = [];
        for (const suite of result.testResults) {
            if (!suite || typeof suite.name !== 'string' || !Array.isArray(suite.assertionResults)) {
                throw new TypeError('Invalid Jest suite results.');
            }
            const suiteName = path.isAbsolute(suite.name)
                ? path.relative(process.env.GITHUB_WORKSPACE || process.cwd(), suite.name)
                : suite.name;
            const displayName = (
                suiteName.startsWith('..') ? `[external]/${path.basename(suite.name)}` : suiteName
            ).replace(/\\/g, '/');
            const tests = suite.assertionResults;
            const counts = (state) => tests.filter((test) => test.status === state).length;
            suites.push(
                `| ${cell(displayName)} | ${cell(suite.status)} | ${counts('passed')} | ${counts('failed')} | ${counts('pending')} | ${duration(suite.endTime - suite.startTime)} |`
            );
            for (const test of tests) {
                const testName = test.fullName || test.title || '(unnamed test)';
                if (Number.isFinite(test.duration) && test.duration >= 0) {
                    timings.push({ name: testName, suite: displayName, duration: test.duration });
                }
                if (test.status === 'pending' || test.status === 'todo') skipped.push(`${displayName}: ${testName}`);
                if (test.status === 'failed') {
                    const messages = Array.isArray(test.failureMessages) ? test.failureMessages.join('\n\n') : '';
                    failures.push(
                        `### ${cell(displayName)} — ${cell(testName)}\n\n${block(messages || 'Failure details unavailable.')}`
                    );
                }
            }
            if (suite.status === 'failed' && !tests.some((test) => test.status === 'failed')) {
                failures.push(
                    `### ${cell(displayName)}\n\n${block(suite.message || 'Suite failure details unavailable.')}`
                );
            }
        }
        const sections = [
            `## ${name} — test suites\n\n| Suite | Status | Passed | Failed | Skipped | Duration |\n| --- | --- | ---: | ---: | ---: | ---: |\n${suites.slice(0, 200).join('\n')}`
        ];
        if (suites.length > 200) sections.push(`Additional suites omitted: ${suites.length - 200}.`);
        if (failures.length > 0) {
            sections.push(`### Failures\n\n${failures.slice(0, 20).join('\n\n')}`);
            if (failures.length > 20) sections.push(`Additional failures omitted: ${failures.length - 20}.`);
        }
        if (skipped.length > 0) {
            sections.push(
                `### Skipped and todo tests\n\n${skipped
                    .slice(0, 20)
                    .map((test) => `- ${cell(test)}`)
                    .join('\n')}`
            );
            if (skipped.length > 20) sections.push(`Additional skipped tests omitted: ${skipped.length - 20}.`);
        }
        if (timings.length > 0) {
            timings.sort((left, right) => right.duration - left.duration);
            sections.push(
                `### Slowest tests\n\n| Test | Suite | Duration |\n| --- | --- | ---: |\n${timings
                    .slice(0, 10)
                    .map((test) => `| ${cell(test.name)} | ${cell(test.suite)} | ${duration(test.duration)} |`)
                    .join('\n')}`
            );
        }
        details.push(sections.join('\n\n'));
    }
    return `${passed} passed, ${failed} failed, ${skipped} skipped; suites: ${suitesPassed} passed, ${suitesFailed} failed, ${suitesSkipped} skipped`;
}

function failureLog(name, file, outcome) {
    if (outcome !== 'failure') return;
    try {
        const lines = fs.readFileSync(path.join(directory, file), 'utf8').trim();
        details.push(`## ${name} failure\n\n${block(lines || 'Failure details unavailable.')}`);
    } catch (error) {
        if (error.code !== 'ENOENT') throw error;
        details.push(`## ${name} failure\n\nFailure details unavailable.`);
    }
}

failureLog('Dependency installation', 'ci-install.log', process.env.INSTALL_OUTCOME);
failureLog('Prettier', 'ci-prettier.log', process.env.FORMAT_OUTCOME);

const rows = [
    ['Checkout', status(process.env.CHECKOUT_OUTCOME), '—'],
    ['Change classification', status(process.env.CHANGES_OUTCOME), '—'],
    ['Node setup', status(process.env.NODE_SETUP_OUTCOME), '—'],
    ['Dependency installation', status(process.env.INSTALL_OUTCOME), '—'],
    [
        'Node contracts',
        status(process.env.NODE_OUTCOME),
        readResult('Node', 'ci-node-tests.log', process.env.NODE_OUTCOME, nodeResults, 'ci-node-tests.log')
    ],
    [
        'Dependency report Jest',
        status(process.env.DEPENDENCY_OUTCOME, process.env.DEPENDENCY_REQUIRED),
        readResult(
            'Dependency Jest',
            'ci-dependency-jest.json',
            process.env.DEPENDENCY_OUTCOME,
            (json) => jestResults(json, 'Dependency report Jest'),
            'ci-dependency-jest.log'
        )
    ],
    [
        'LWC Jest',
        status(process.env.LWC_OUTCOME, process.env.LWC_REQUIRED),
        readResult(
            'LWC Jest',
            'ci-lwc-jest.json',
            process.env.LWC_OUTCOME,
            (json) => jestResults(json, 'LWC Jest'),
            'ci-lwc-jest.log'
        )
    ],
    ['Prettier', status(process.env.FORMAT_OUTCOME), '—']
];

const overall =
    rows.some((row) => row[1] === 'Failed') || errors.length > 0
        ? '❌ Failed'
        : rows.some((row) => ['Cancelled', 'Not run'].includes(row[1]))
          ? '⚠️ Incomplete'
          : '✅ Passed';

fs.appendFileSync(
    summary,
    `# PR fast checks — ${overall}\n\n| Check | Status | Results |\n| --- | --- | --- |\n${rows
        .map((row) => `| ${row.join(' | ')} |`)
        .join('\n')}\n\n${details.join('\n\n')}\n`
);

for (const warning of warnings) console.warn(warning);
if (errors.length > 0) {
    for (const error of errors) console.error(error);
    process.exitCode = 1;
}
