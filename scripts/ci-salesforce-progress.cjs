const { execFile } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const { promisify } = require('node:util');

const execFileAsync = promisify(execFile);
const terminalApexStatuses = new Set(['Completed', 'Failed', 'Aborted']);
const identifierPattern = /^[A-Za-z0-9]{15,18}$/;

function parseJsonOutput(output) {
    const trimmed = String(output ?? '').trim();
    if (!trimmed) throw new Error('Salesforce CLI returned no JSON response.');
    const start = trimmed.indexOf('{');
    if (start < 0) throw new Error('Salesforce CLI returned invalid JSON.');
    try {
        return JSON.parse(trimmed.slice(start));
    } catch (error) {
        if (!(error instanceof SyntaxError)) throw error;
        throw new Error('Salesforce CLI returned invalid JSON.');
    }
}

async function runSalesforce(args, { parseJson = true } = {}) {
    try {
        const { stdout } = await execFileAsync('sf', args, {
            encoding: 'utf8',
            maxBuffer: 256 * 1024 * 1024
        });
        return { status: 0, json: parseJson ? parseJsonOutput(stdout) : null };
    } catch (error) {
        if (error?.stdout != null) {
            if (!parseJson) return { status: error.code ?? 1, json: null };
            try {
                return { status: error.code ?? 1, json: parseJsonOutput(error.stdout) };
            } catch (parseError) {
                if (parseError instanceof Error) throw parseError;
                throw error;
            }
        }
        throw error;
    }
}

function optionValue(args, name) {
    const index = args.indexOf(name);
    return index >= 0 && typeof args[index + 1] === 'string' ? args[index + 1] : '';
}

function withoutOption(args, name) {
    const result = [];
    for (let index = 0; index < args.length; index++) {
        if (args[index] === name) {
            if (index + 1 < args.length && !args[index + 1].startsWith('--')) index++;
            continue;
        }
        if (args[index] === '--json' || args[index] === '--async') continue;
        result.push(args[index]);
    }
    return result;
}

function formatElapsed(durationMs) {
    const totalSeconds = Math.max(0, Math.floor(durationMs / 1000));
    const hours = Math.floor(totalSeconds / 3600);
    const minutes = Math.floor((totalSeconds % 3600) / 60);
    const seconds = totalSeconds % 60;
    return `${String(hours).padStart(2, '0')}:${String(minutes).padStart(2, '0')}:${String(seconds).padStart(2, '0')}`;
}

function numberOrZero(value) {
    const number = Number(value);
    return Number.isFinite(number) && number >= 0 ? number : 0;
}

function writeJson(filename, value) {
    fs.mkdirSync(path.dirname(filename), { recursive: true });
    fs.writeFileSync(filename, `${JSON.stringify(value, null, 2)}\n`, { mode: 0o600 });
}

function requireIdentifier(value, description) {
    if (!identifierPattern.test(value ?? '')) throw new Error(`Salesforce did not return a valid ${description}.`);
    return value;
}

const credentialKey = String.raw`(?:access[_-]?token|refresh[_-]?token|client[_-]?secret|consumer[_-]?secret|password|(?:sfdx[_-]?)?auth[_-]?url|authorization|token|secret)`;
const credentialAssignment = String.raw`(?:(["'])\b${credentialKey}\b\1|\b${credentialKey}\b)\s*[:=]`;
const credentialPrefix = new RegExp(`${credentialAssignment}\\s*`, 'iy');
const credentialInText = new RegExp(credentialAssignment, 'i');
const authUrl = /\b(?:force|sfdx):\/\/[^\s"'<>]+/iy;
const authUrlInText = /\b(?:force|sfdx):\/\//i;

function quotedEnd(value, start) {
    const quote = value[start];
    let escaped = false;
    for (let index = start + 1; index < value.length; index++) {
        if (escaped) escaped = false;
        else if (value[index] === '\\') escaped = true;
        else if (
            value[index] === quote &&
            !(quote === "'" && /[a-z0-9_]/i.test(value[index - 1]) && /[a-z0-9_]/i.test(value[index + 1] ?? ''))
        )
            return index + 1;
    }
    return value.length;
}

function containerEnd(value, start) {
    const stack = [value[start] === '{' ? '}' : ']'];
    let index = start + 1;
    while (index < value.length) {
        const character = value[index];
        if (character === '"' || character === "'") {
            index = quotedEnd(value, index);
            continue;
        }
        if (character === '{' || character === '[') stack.push(character === '{' ? '}' : ']');
        else if (character === '}' || character === ']') {
            if (stack.pop() !== character) return value.length;
            if (stack.length === 0) return index + 1;
        }
        index++;
    }
    return value.length;
}

function credentialValueEnd(value, start) {
    if (value[start] === '"' || value[start] === "'") return quotedEnd(value, start);
    let structured = value[start] === '{' || value[start] === '[';
    let index = start;
    let schemeAllowed = true;
    while (index < value.length) {
        if (schemeAllowed) {
            const scheme = /^(?:Bearer|Basic)\s+/i.exec(value.slice(index));
            if (scheme) index += scheme[0].length;
            schemeAllowed = false;
        }
        const character = value[index];
        credentialPrefix.lastIndex = index;
        const nested = credentialPrefix.exec(value);
        if (nested) {
            index = credentialPrefix.lastIndex;
            schemeAllowed = true;
            structured = false;
            continue;
        }
        if (structured && index > start && /[}\]"']/.test(character)) break;
        if (character === '"' || character === "'") {
            index = quotedEnd(value, index);
        } else if (character === '{' || character === '[') {
            index = containerEnd(value, index);
        } else if (/[\s,]/.test(character)) {
            break;
        } else index++;
    }
    return index;
}

function redactCredentialAssignments(value) {
    let result = '';
    let cursor = 0;
    let index = 0;

    while (index < value.length) {
        authUrl.lastIndex = index;
        const url = authUrl.exec(value);
        if (url) {
            result += `${value.slice(cursor, index)}[redacted Salesforce auth URL]`;
            cursor = authUrl.lastIndex;
            index = cursor;
            continue;
        }
        credentialPrefix.lastIndex = index;
        const match = credentialPrefix.exec(value);
        if (match) {
            const start = credentialPrefix.lastIndex;
            const end = credentialValueEnd(value, start);
            if (end > start) {
                result += `${value.slice(cursor, index)}${match[0]}"[redacted]"`;
                cursor = end;
                index = end;
                continue;
            }
        }
        const character = value[index];
        if (character === '"' || (character === "'" && !/[a-z0-9_]/i.test(value[index - 1] ?? ''))) {
            const end = quotedEnd(value, index);
            const quoted = value.slice(index, end);
            if (credentialInText.test(quoted) || authUrlInText.test(quoted)) {
                result += `${value.slice(cursor, index)}"[redacted]"`;
                cursor = end;
            }
            index = end;
        } else index++;
    }
    return result + value.slice(cursor);
}

function safeDiagnosticText(value) {
    if (typeof value !== 'string') return undefined;
    return redactCredentialAssignments(value)
        .replace(/\bBearer\s+\S+/gi, 'Bearer [redacted]')
        .replace(/\b[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,}\b/g, '[redacted token]')
        .slice(0, 500);
}

function deployStartDiagnostic(response) {
    const json = response?.json;
    const result = json?.result;
    const errors = [
        ...(Array.isArray(json?.errors) ? json.errors : []),
        ...(Array.isArray(result?.errors) ? result.errors : [])
    ]
        .map((error) => safeDiagnosticText(typeof error === 'string' ? error : (error?.message ?? error?.name)))
        .filter(Boolean)
        .slice(0, 3);
    return {
        processStatus: response?.status,
        cliStatus: json?.status,
        name: safeDiagnosticText(json?.name),
        message: safeDiagnosticText(json?.message),
        resultKeys: result && typeof result === 'object' ? Object.keys(result).sort() : [],
        resultStatus: safeDiagnosticText(result?.status),
        resultMessage: safeDiagnosticText(result?.message),
        errors
    };
}

function requireDeployJobId(response) {
    const jobId = response?.json?.result?.id;
    if (!identifierPattern.test(jobId ?? '')) {
        const summary = deployStartDiagnostic(response);
        throw new Error(
            `Salesforce did not return a valid deployment job ID. Salesforce CLI response summary: ${JSON.stringify(summary)}`
        );
    }
    return jobId;
}

function deployProgress(result) {
    return {
        status: result?.status ?? 'Unknown',
        done: result?.done === true,
        componentsCompleted: numberOrZero(result?.numberComponentsDeployed),
        componentsTotal: numberOrZero(result?.numberComponentsTotal),
        componentErrors: numberOrZero(result?.numberComponentErrors),
        testsCompleted: numberOrZero(result?.numberTestsCompleted),
        testsTotal: numberOrZero(result?.numberTestsTotal),
        testErrors: numberOrZero(result?.numberTestErrors)
    };
}

function apexProgress(record) {
    return {
        status: record?.Status ?? 'Queued',
        classesCompleted: numberOrZero(record?.ClassesCompleted),
        classesEnqueued: numberOrZero(record?.ClassesEnqueued),
        methodsCompleted: numberOrZero(record?.MethodsCompleted),
        methodsEnqueued: numberOrZero(record?.MethodsEnqueued),
        methodsFailed: numberOrZero(record?.MethodsFailed),
        durationMs: numberOrZero(record?.TestTime)
    };
}

function terminalDeploy(response) {
    const result = response?.json?.result;
    const status = result?.status;
    return result?.done === true || ['Succeeded', 'Failed', 'Canceled'].includes(status);
}

function progressLine(operation, progress, elapsedMs) {
    if (operation === 'deploy') {
        return (
            `Salesforce validation [${progress.status}]: ` +
            `components ${progress.componentsCompleted}/${progress.componentsTotal}, ` +
            `tests ${progress.testsCompleted}/${progress.testsTotal}, ` +
            `failed ${progress.testErrors} | elapsed ${formatElapsed(elapsedMs)}`
        );
    }
    return (
        `Apex tests [${progress.status}]: ` +
        `classes ${progress.classesCompleted}/${progress.classesEnqueued}, ` +
        `methods ${progress.methodsCompleted}/${progress.methodsEnqueued}, ` +
        `failed ${progress.methodsFailed} | elapsed ${formatElapsed(elapsedMs)}`
    );
}

function saveProgress(progressFile, value) {
    if (progressFile) writeJson(progressFile, value);
}

async function runDeployValidation(options) {
    const {
        args,
        resultFile,
        progressFile,
        pollIntervalMs = 30000,
        now = Date.now,
        sleep = (duration) => new Promise((resolve) => setTimeout(resolve, duration)),
        log = console.log,
        run = runSalesforce
    } = options;
    const targetOrg = optionValue(args, '--target-org');
    const resultsDir = optionValue(args, '--results-dir');
    if (!targetOrg) throw new Error('A target org is required for deploy validation.');
    const started = now();
    const startArgs = [
        'project',
        'deploy',
        'start',
        ...withoutOption(withoutOption(args, '--wait'), '--results-dir'),
        '--async',
        '--json'
    ];
    const start = await run(startArgs);
    const jobId = requireDeployJobId(start);
    log('Salesforce validation submitted.');
    let latest = start;
    for (;;) {
        const reportArgs = [
            'project',
            'deploy',
            'report',
            '--job-id',
            jobId,
            '--target-org',
            targetOrg,
            '--coverage-formatters',
            'json',
            '--junit'
        ];
        if (resultsDir) reportArgs.push('--results-dir', resultsDir);
        reportArgs.push('--json');
        latest = await run(reportArgs);
        if (!latest.json || typeof latest.json !== 'object') throw new Error('Deployment status response is missing.');
        const progress = deployProgress(latest.json.result);
        const durationMs = now() - started;
        log(progressLine('deploy', progress, durationMs));
        saveProgress(progressFile, {
            operation: 'deploy',
            startedAt: new Date(started).toISOString(),
            durationMs,
            final: progress
        });
        if (terminalDeploy(latest)) break;
        await sleep(pollIntervalMs);
    }
    writeJson(resultFile, latest.json);
    const result = latest.json?.result;
    const success =
        latest.status === 0 &&
        latest.json.status === 0 &&
        result?.success !== false &&
        numberOrZero(result?.numberComponentErrors) === 0 &&
        numberOrZero(result?.numberTestErrors) === 0;
    return { status: success ? 0 : 1, result: latest.json };
}

function testRunQuery(testRunId) {
    return (
        'SELECT Id, AsyncApexJobId, Status, ClassesCompleted, ClassesEnqueued, ' +
        'MethodsCompleted, MethodsEnqueued, MethodsFailed, TestTime ' +
        `FROM ApexTestRunResult WHERE AsyncApexJobId = '${testRunId}'`
    );
}

async function runApexTests(options) {
    const {
        args,
        resultFile,
        progressFile,
        pollIntervalMs = 30000,
        now = Date.now,
        sleep = (duration) => new Promise((resolve) => setTimeout(resolve, duration)),
        log = console.log,
        run = runSalesforce
    } = options;
    const targetOrg = optionValue(args, '--target-org');
    const resultsDir = optionValue(args, '--output-dir');
    if (!targetOrg) throw new Error('A target org is required for Apex tests.');
    const started = now();
    const startArgs = ['apex', 'run', 'test', ...withoutOption(args, '--wait'), '--json'];
    const start = await run(startArgs);
    const testRunId = requireIdentifier(start.json?.result?.testRunId, 'Apex test run ID');
    log('Apex test run submitted.');
    let progress;
    for (;;) {
        const poll = await run([
            'data',
            'query',
            '--target-org',
            targetOrg,
            '--use-tooling-api',
            '--query',
            testRunQuery(testRunId),
            '--json'
        ]);
        const record = poll.json?.result?.records?.[0];
        progress = apexProgress(record);
        const durationMs = now() - started;
        log(progressLine('apex', progress, durationMs));
        saveProgress(progressFile, {
            operation: 'apex',
            startedAt: new Date(started).toISOString(),
            durationMs,
            final: progress
        });
        if (terminalApexStatuses.has(progress.status)) break;
        await sleep(pollIntervalMs);
    }
    const finalArgs = [
        'apex',
        'get',
        'test',
        '--test-run-id',
        testRunId,
        '--target-org',
        targetOrg,
        '--code-coverage',
        '--result-format',
        'json'
    ];
    if (resultsDir) finalArgs.push('--output-dir', resultsDir);
    finalArgs.push('--json');
    const final = await run(finalArgs);
    if (!final.json || typeof final.json !== 'object') throw new Error('Apex test result response is missing.');
    writeJson(resultFile, final.json);
    if (resultsDir) {
        const junitDir = `${resultsDir}-junit`;
        await run(
            [
                'apex',
                'get',
                'test',
                '--test-run-id',
                testRunId,
                '--target-org',
                targetOrg,
                '--result-format',
                'junit',
                '--output-dir',
                junitDir
            ],
            { parseJson: false }
        );
    }
    const summary = final.json?.result?.summary ?? final.json?.summary;
    const outcome = String(summary?.outcome ?? progress.status).toLowerCase();
    const success = final.status === 0 && final.json.status === 0 && ['passed', 'completed'].includes(outcome);
    return { status: success ? 0 : 1, result: final.json };
}

function parseOptions(args) {
    const options = { operation: args.shift() };
    const commandArgs = [];
    let afterSeparator = false;
    for (let index = 0; index < args.length; index++) {
        const argument = args[index];
        if (argument === '--') {
            afterSeparator = true;
            continue;
        }
        if (!afterSeparator && argument === '--result-file') options.resultFile = args[++index];
        else if (!afterSeparator && argument === '--progress-file') options.progressFile = args[++index];
        else if (!afterSeparator && argument === '--poll-seconds')
            options.pollIntervalMs = Number(args[++index]) * 1000;
        else commandArgs.push(argument);
    }
    if (!options.resultFile || !options.progressFile || !Number.isFinite(options.pollIntervalMs ?? 30000)) {
        throw new Error(
            'Usage: ci-salesforce-progress.cjs deploy|apex --result-file <file> --progress-file <file> [--poll-seconds <seconds>] -- <Salesforce command options>'
        );
    }
    options.args = commandArgs;
    return options;
}

async function main(args) {
    const options = parseOptions(args);
    const run =
        options.operation === 'deploy' ? runDeployValidation : options.operation === 'apex' ? runApexTests : null;
    if (!run) throw new Error('Validation operation must be deploy or apex.');
    const outcome = await run(options);
    process.exitCode = outcome.status;
}

if (require.main === module) {
    main(process.argv.slice(2)).catch((error) => {
        console.error(error.message);
        process.exitCode = 1;
    });
}

module.exports = {
    apexProgress,
    deployProgress,
    formatElapsed,
    parseJsonOutput,
    runApexTests,
    runDeployValidation
};
