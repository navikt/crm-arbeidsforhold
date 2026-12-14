const fs = require('node:fs');
const path = require('node:path');
const { cell, block, nodeTestFailures, nodeTestResults } = require('./ci-summary-format.cjs');

const directory = process.env.RUNNER_TEMP;
const summary = process.env.GITHUB_STEP_SUMMARY;
const platform = process.env.OFFLINE_PLATFORM;
if (!directory || !summary || !['windows', 'ubuntu', 'macos'].includes(platform)) {
    throw new Error('RUNNER_TEMP, GITHUB_STEP_SUMMARY and a supported OFFLINE_PLATFORM are required.');
}

const details = [];
const errors = [];
const names = { windows: 'Windows / PowerShell 7 LTS', ubuntu: 'Ubuntu / Bash', macos: 'macOS / Bash 3.2' };

function status(outcome, unnecessary = false) {
    if (outcome === 'success') return 'Passed';
    if (outcome === 'failure') return 'Failed';
    if (outcome === 'cancelled') return 'Cancelled';
    if (outcome === 'skipped' && unnecessary) return 'Not required';
    return 'Not run';
}

function shellResults(log, kind) {
    let match;
    if (kind === 'powershell') {
        match = [...log.matchAll(/^Passed: (\d+)(?:; failed: (\d+)(?:; skipped groups: (\d+))?)?\s*$/gim)].at(-1);
    } else if (kind === 'bash' && !/^FAIL(?::|\s*\[)/m.test(log) && /^Bash launcher tests passed\.\s*$/m.test(log)) {
        return 'Bash launcher tests passed';
    } else {
        const passed = [...log.matchAll(/^Passed assertions: (\d+)\s*$/gm)].at(-1);
        const failed = [...log.matchAll(/^Failed assertions: (\d+)\s*$/gm)].at(-1);
        if (passed && failed) match = [null, passed[1], failed[1], String((log.match(/^SKIP\s+\[/gm) || []).length)];
    }
    if (!match) throw new TypeError('Missing assertion counts.');
    const skipped = match[3] === undefined ? '' : `, ${Number(match[3])} skipped groups`;
    return `${Number(match[1])} passed, ${Number(match[2] ?? 0)} failed${skipped} (assertions)`;
}

function failureDetails(name, log) {
    const lines = log.split(/\r?\n/);
    const failures = [];
    for (let index = 0; index < lines.length; index += 1) {
        if (!/^FAIL(?::|\s*\[)/.test(lines[index])) continue;
        const diagnostic = [lines[index]];
        for (let next = index + 1; next < lines.length; next += 1) {
            if (/^(?:PASS:|FAIL(?::|\s*\[)|SKIP|Passed:|Passed assertions:|Failed assertions:)/.test(lines[next]))
                break;
            diagnostic.push(lines[next]);
        }
        failures.push(block(diagnostic.join('\n').trim()));
    }
    if (failures.length === 0) failures.push(block(log.trim() || 'Failure details unavailable.'));
    details.push(`## ${name} failure details\n\n${failures.slice(0, 20).join('\n\n')}`);
    if (failures.length > 20) details.push(`Additional failures omitted: ${failures.length - 20}.`);
}

function addNodeFailures(failures) {
    details.push(`## Node contract failures\n\n${failures.slice(0, 20).join('\n\n')}`);
    if (failures.length > 20) details.push(`Additional failures omitted: ${failures.length - 20}.`);
}

function readResult(name, file, outcome, parse) {
    if (!['success', 'failure'].includes(outcome)) return '—';
    let log;
    try {
        log = fs.readFileSync(path.join(directory, file), 'utf8').replace(/^\uFEFF/, '');
    } catch (error) {
        if (error.code !== 'ENOENT') throw error;
        if (outcome === 'success') errors.push(`${name} result unavailable.`);
        return 'Result unavailable; no result file was produced.';
    }
    try {
        const result = parse(log);
        const skips = log.split(/\r?\n/).filter((line) => /^SKIP(?::|\s*\[)/.test(line));
        if (skips.length > 0) {
            details.push(
                `## ${name} skipped checks\n\n${skips
                    .slice(0, 20)
                    .map((line) => `- ${cell(line)}`)
                    .join('\n')}`
            );
            if (skips.length > 20) details.push(`Additional skipped checks omitted: ${skips.length - 20}.`);
        }
        if (outcome === 'failure' && name !== 'Node contracts') failureDetails(name, log);
        if (name === 'Node contracts' && result.failures.length > 0) {
            addNodeFailures(result.failures);
        } else if (outcome === 'failure' && name === 'Node contracts') {
            failureDetails(name, log);
        }
        return typeof result === 'string' ? result : result.counts;
    } catch (error) {
        if (!(error instanceof TypeError)) throw error;
        if (outcome === 'success') errors.push(`${name} result unavailable or invalid.`);
        else {
            const nodeFailures = name === 'Node contracts' ? nodeTestFailures(log) : [];
            if (nodeFailures.length > 0) addNodeFailures(nodeFailures);
            else failureDetails(name, log);
        }
        return 'Result unavailable or invalid.';
    }
}

function stageResult(name, outcome, file) {
    if (outcome !== 'failure') return '—';
    if (file) {
        try {
            const log = fs
                .readFileSync(path.join(directory, file), 'utf8')
                .replace(/^\uFEFF/, '')
                .trim();
            if (log) {
                details.push(`## ${name} failure details\n\n${block(log)}`);
                return 'Details below.';
            }
        } catch (error) {
            if (error.code !== 'ENOENT') throw error;
        }
    }
    return 'Failure details unavailable.';
}

const rows = [
    ['Checkout', status(process.env.CHECKOUT_OUTCOME), stageResult('Checkout', process.env.CHECKOUT_OUTCOME)],
    ['Node setup', status(process.env.NODE_SETUP_OUTCOME), stageResult('Node setup', process.env.NODE_SETUP_OUTCOME)]
];
if (platform !== 'ubuntu') {
    rows.push([
        platform === 'windows' ? 'PowerShell setup' : 'System Bash setup',
        status(process.env.SHELL_SETUP_OUTCOME),
        stageResult('Shell setup', process.env.SHELL_SETUP_OUTCOME, 'offline-setup.log')
    ]);
}
rows.push([
    'Runtime verification',
    status(process.env.RUNTIME_OUTCOME),
    stageResult('Runtime verification', process.env.RUNTIME_OUTCOME, 'offline-runtime.log')
]);
rows.push([
    platform === 'windows' ? 'PowerShell, CMD and npm contracts' : 'Offline Bash regression',
    status(process.env.SHELL_OUTCOME),
    readResult('Offline regression', 'offline-shell.log', process.env.SHELL_OUTCOME, (log) =>
        shellResults(log, platform === 'windows' ? 'powershell' : 'bash')
    )
]);
if (platform === 'windows') {
    rows.push([
        'Legacy coverage script contract',
        status(process.env.LEGACY_OUTCOME),
        readResult('Legacy coverage contract', 'offline-legacy.log', process.env.LEGACY_OUTCOME, (log) =>
            shellResults(log, 'powershell')
        )
    ]);
}
if (platform !== 'macos') {
    const unnecessary = platform === 'ubuntu' && process.env.GITHUB_EVENT_NAME === 'pull_request';
    rows.push([
        'Node contracts',
        status(process.env.NODE_OUTCOME, unnecessary),
        unnecessary && process.env.NODE_OUTCOME === 'skipped'
            ? 'Run in the PR fast-check job instead.'
            : readResult('Node contracts', 'offline-node.log', process.env.NODE_OUTCOME, nodeTestResults)
    ]);
}

const overall =
    rows.some((row) => row[1] === 'Failed') || errors.length > 0
        ? '❌ Failed'
        : rows.some((row) => ['Cancelled', 'Not run'].includes(row[1]))
          ? '⚠️ Incomplete'
          : '✅ Passed';
fs.appendFileSync(
    summary,
    `# Offline regression — ${names[platform]} — ${overall}\n\n| Check | Status | Results |\n| --- | --- | --- |\n${rows
        .map((row) => `| ${row.map(cell).join(' | ')} |`)
        .join('\n')}\n\n${details.join('\n\n')}\n`
);

for (const error of errors) console.error(error);
if (errors.length > 0) process.exitCode = 1;
