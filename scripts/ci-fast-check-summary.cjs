const fs = require('node:fs');
const path = require('node:path');

const directory = process.env.RUNNER_TEMP;
const summary = process.env.GITHUB_STEP_SUMMARY;
if (!directory || !summary) throw new Error('RUNNER_TEMP and GITHUB_STEP_SUMMARY are required.');

const errors = [];
const warnings = [];

function status(outcome, required = 'true') {
    if (outcome === 'success') return 'Passed';
    if (outcome === 'failure') return 'Failed';
    if (outcome === 'cancelled') return 'Cancelled';
    if (outcome === 'skipped' && required === 'false') return 'Not required';
    return 'Not run';
}

function readResult(name, file, outcome, parse) {
    if (!['success', 'failure'].includes(outcome)) return '—';
    let data;
    try {
        data = fs.readFileSync(path.join(directory, file), 'utf8');
    } catch (error) {
        if (error.code !== 'ENOENT') throw error;
        const message = `${name} result unavailable; see the job log.`;
        if (outcome === 'success') errors.push(message);
        else warnings.push(message);
        return message;
    }
    try {
        return parse(data);
    } catch (error) {
        if (!(error instanceof SyntaxError) && !(error instanceof TypeError)) throw error;
        const message = `${name} result unavailable or invalid; see the job log.`;
        if (outcome === 'success') errors.push(message);
        else warnings.push(message);
        return message;
    }
}

function count(value) {
    if (!Number.isSafeInteger(value) || value < 0) throw new TypeError('Invalid test count.');
    return value;
}

function nodeResults(log) {
    const values = {};
    for (const key of ['tests', 'pass', 'fail', 'skipped']) {
        const matches = [...log.matchAll(new RegExp(`^# ${key} (\\d+)\\s*$`, 'gm'))];
        if (matches.length === 0) throw new TypeError('Missing Node test count.');
        values[key] = count(Number(matches.at(-1)[1]));
    }
    return `${values.pass} passed, ${values.fail} failed, ${values.skipped} skipped (${values.tests} total)`;
}

function jestResults(json) {
    const result = JSON.parse(json);
    const passed = count(result.numPassedTests);
    const failed = count(result.numFailedTests);
    const skipped = count(result.numPendingTests);
    const suitesPassed = count(result.numPassedTestSuites);
    const suitesFailed = count(result.numFailedTestSuites);
    const suitesSkipped = count(result.numPendingTestSuites);
    return `${passed} passed, ${failed} failed, ${skipped} skipped; suites: ${suitesPassed} passed, ${suitesFailed} failed, ${suitesSkipped} skipped`;
}

const rows = [
    ['Checkout', status(process.env.CHECKOUT_OUTCOME), 'See the job log for details.'],
    ['Change classification', status(process.env.CHANGES_OUTCOME), 'See the job log for details.'],
    ['Node setup', status(process.env.NODE_SETUP_OUTCOME), 'See the job log for details.'],
    ['Dependency installation', status(process.env.INSTALL_OUTCOME), 'See the job log for details.'],
    [
        'Node contracts',
        status(process.env.NODE_OUTCOME),
        readResult('Node', 'ci-node-tests.log', process.env.NODE_OUTCOME, nodeResults)
    ],
    [
        'Dependency report Jest',
        status(process.env.DEPENDENCY_OUTCOME, process.env.DEPENDENCY_REQUIRED),
        readResult('Dependency Jest', 'ci-dependency-jest.json', process.env.DEPENDENCY_OUTCOME, jestResults)
    ],
    [
        'LWC Jest',
        status(process.env.LWC_OUTCOME, process.env.LWC_REQUIRED),
        readResult('LWC Jest', 'ci-lwc-jest.json', process.env.LWC_OUTCOME, jestResults)
    ],
    ['Prettier', status(process.env.FORMAT_OUTCOME), 'See the job log for details.']
];

fs.appendFileSync(
    summary,
    `## PR fast checks\n\n| Check | Status | Results |\n| --- | --- | --- |\n${rows
        .map((row) => `| ${row.join(' | ')} |`)
        .join('\n')}\n\n`
);

for (const warning of warnings) console.warn(warning);
if (errors.length > 0) {
    for (const error of errors) console.error(error);
    process.exitCode = 1;
}
