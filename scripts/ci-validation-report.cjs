const fs = require('node:fs');
const path = require('node:path');
const {
    calculateCoverage,
    changedSourcesWithoutCoverage,
    coverageRecords,
    getApexCoverageNames,
    readPlan
} = require('./ci-scratch-plan.cjs');

const identifierPattern = /^[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*){0,2}$/;

function asArray(value) {
    return value == null ? [] : Array.isArray(value) ? value : [value];
}

function sanitize(value) {
    let result = String(value ?? '');
    for (const name of ['CRM_PROD_SFDX_URL', 'CRM_PACKAGE_KEY', 'CI_SCRATCH_ORG_AUTH_URL', 'SF_ORG_API_VERSION']) {
        if (process.env[name]) result = result.replaceAll(process.env[name], '[REDACTED]');
    }
    return result
        .replace(/::(?:add-mask|debug|error|notice|warning|group|endgroup|stop-commands|[A-Za-z0-9_-]+)::/gi, ' ')
        .replace(/\b(?:https?|force):\/\/\S+/gi, '[URL REDACTED]')
        .replace(/\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/gi, '[EMAIL REDACTED]')
        .replace(
            /\b(?:access[_-]?token|refresh[_-]?token|client[_-]?secret|password|authorization)\s*[:=]\s*\S+/gi,
            '$1=[REDACTED]'
        )
        .replace(/\b\d{11}\b/g, '[REDACTED]')
        .replace(/[\x00-\x1f\x7f]/g, ' ')
        .replaceAll('::', ': :')
        .replace(/\s+/g, ' ')
        .trim()
        .slice(0, 1000);
}

function safeIdentifier(value, fallback) {
    return typeof value === 'string' && identifierPattern.test(value) ? value : fallback;
}

function failureFromDeploy(record) {
    const parts = [record?.namespace, record?.name, record?.methodName].filter(Boolean);
    return {
        className: safeIdentifier(record?.name, 'UnknownTest'),
        method: safeIdentifier(parts.join('.'), safeIdentifier(record?.methodName, 'UnknownTest.method')),
        outcome: 'Fail',
        message: sanitize(record?.message ?? 'Apex test failed.'),
        stackTrace: sanitize(record?.stackTrace ?? record?.stacktrace ?? ''),
        location: record?.lineNumber ? `line ${record.lineNumber}` : ''
    };
}

function failureFromApex(record) {
    return {
        className: safeIdentifier(String(record?.FullName ?? '').split('.')[0], 'UnknownTest'),
        method: safeIdentifier(record?.FullName, 'UnknownTest.method'),
        outcome: safeIdentifier(record?.Outcome, 'Fail'),
        message: sanitize(record?.Message ?? 'Apex test failed.'),
        stackTrace: sanitize(record?.StackTrace ?? record?.Stacktrace ?? ''),
        location: record?.LineNumber ? `line ${record.LineNumber}` : ''
    };
}

function deployTests(result) {
    const run = result?.result?.details?.runTestResult ?? {};
    const ran = Number(run.numTestsRun ?? 0);
    const failed = Number(run.numFailures ?? 0);
    const successes = asArray(run.successes).filter(Boolean);
    const failures = asArray(run.failures).filter(Boolean).map(failureFromDeploy);
    const methods = successes
        .map((record) => [record.namespace, record.name, record.methodName].filter(Boolean).join('.'))
        .filter((name) => identifierPattern.test(name));
    return {
        selectedClasses: 0,
        ran,
        passed: Math.max(0, ran - failed),
        failed,
        skipped: 0,
        durationMs: Number(run.totalTime ?? 0),
        methods,
        failures,
        slowest: successes
            .filter((record) => Number.isFinite(Number(record.time)))
            .map((record) => ({
                method: safeIdentifier(
                    [record.namespace, record.name, record.methodName].filter(Boolean).join('.'),
                    'UnknownTest.method'
                ),
                durationMs: Number(record.time),
                outcome: 'Pass'
            }))
            .sort((first, second) => second.durationMs - first.durationMs)
            .slice(0, 10)
    };
}

function apexTests(result) {
    const payload = result?.result ?? result;
    const summary = payload?.summary ?? {};
    const tests = asArray(payload?.tests);
    const failures = tests.filter((record) => ['Fail', 'CompileFail'].includes(record?.Outcome)).map(failureFromApex);
    const passed = Number(summary.passing ?? tests.filter((record) => record?.Outcome === 'Pass').length);
    const failed = Number(summary.failing ?? failures.length);
    const skipped = Number(
        summary.skipped ?? tests.filter((record) => ['Skip', 'Skipped'].includes(record?.Outcome)).length
    );
    const slowest = tests
        .filter((record) => Number.isFinite(Number(record?.RunTime)))
        .map((record) => ({
            method: safeIdentifier(record.FullName, 'UnknownTest.method'),
            durationMs: Number(record.RunTime),
            outcome: safeIdentifier(record.Outcome, 'Unknown')
        }))
        .sort((first, second) => second.durationMs - first.durationMs)
        .slice(0, 10);
    return {
        selectedClasses: 0,
        ran: Number(summary.testsRan ?? tests.length),
        passed,
        failed,
        skipped,
        durationMs: Number(summary.testExecutionTime ?? summary.testTime ?? 0),
        methods: tests.map((record) => safeIdentifier(record.FullName, 'UnknownTest.method')),
        failures,
        slowest
    };
}

function componentFailures(result) {
    return asArray(result?.result?.details?.componentFailures)
        .map((failure) => ({
            name: safeIdentifier(failure?.fullName, safeIdentifier(failure?.componentType, 'UnknownComponent')),
            type: sanitize(failure?.componentType ?? 'MetadataComponent'),
            file: sanitize(failure?.fileName ?? ''),
            line: Number.isSafeInteger(Number(failure?.lineNumber)) ? Number(failure.lineNumber) : 0,
            message: sanitize(failure?.problem ?? 'Metadata component failed.')
        }))
        .filter((failure) => failure.message);
}

function coverageDetails(records, classNames, changedFiles, sourceDirectory, sourceRoot) {
    const included = new Set(classNames);
    const normalized = records
        .filter((record) => included.has(record?.name))
        .map((record) => {
            const total = Number(record.totalLines ?? record.numLocations ?? 0);
            const covered = Number(
                record.totalCovered ?? Number(record.numLocations ?? 0) - Number(record.numLocationsNotCovered ?? 0)
            );
            return {
                name: safeIdentifier(record.name, 'UnknownClass'),
                covered,
                total,
                percentage: total > 0 ? (covered / total) * 100 : 0
            };
        });
    const ignoreFile = path.join(sourceRoot, '.forceignore');
    const ignore = fs.existsSync(ignoreFile) ? fs.readFileSync(ignoreFile, 'utf8').split(/\r?\n/) : [];
    const missing = changedFiles.length ? changedSourcesWithoutCoverage(changedFiles, records, sourceRoot, ignore) : [];
    const aggregate = calculateCoverage(records, classNames, 0, missing);
    return {
        covered: aggregate.covered,
        total: aggregate.total,
        percentage: aggregate.percentage,
        minimum: 85,
        passed: aggregate.percentage >= 85,
        missing,
        lowest: normalized.sort((first, second) => first.percentage - second.percentage).slice(0, 10)
    };
}

function buildValidationReport(options) {
    const {
        route,
        kind,
        result = {},
        progress = {},
        selectedTests = [],
        project = { packageDirectories: [] },
        plan = {},
        sourceDirectory = '',
        coverageNames,
        changedFiles = []
    } = options;
    const tests = kind === 'deploy' ? deployTests(result) : apexTests(result);
    tests.selectedClasses = selectedTests.length;
    let records = [];
    try {
        records = coverageRecords(result);
    } catch (error) {
        if (!/coverage data is missing/i.test(error.message)) throw error;
    }
    const resolvedSource = sourceDirectory ? path.resolve(sourceDirectory) : '';
    const sourceRoot = resolvedSource ? path.resolve(resolvedSource, '..') : process.cwd();
    const names = coverageNames ?? (resolvedSource ? getApexCoverageNames(resolvedSource) : []);
    const coverage =
        records.length && names.length
            ? coverageDetails(records, names, changedFiles, resolvedSource, sourceRoot)
            : null;
    const components = componentFailures(result);
    let packages = [];
    let packageWarning = '';
    try {
        packages = readPlan(project, plan)
            .map(({ name, versionId }) => ({ name: sanitize(name), versionId: sanitize(versionId) }))
            .sort((first, second) => first.name.localeCompare(second.name));
    } catch (error) {
        if (!/No package dependencies found/.test(error.message)) packageWarning = sanitize(error.message);
    }
    const responseStatus =
        kind === 'deploy' ? result?.result?.status : (result?.result?.summary?.outcome ?? result?.summary?.outcome);
    const status =
        result?.status === 0 &&
        tests.failed === 0 &&
        components.length === 0 &&
        !packageWarning &&
        (kind === 'deploy' ? responseStatus === 'Succeeded' : responseStatus === 'Passed') &&
        (coverage?.passed ?? true)
            ? 'passed'
            : 'failed';
    const stageDurationMs = Number(progress.durationMs ?? 0);
    return {
        schemaVersion: 1,
        route: route === 'fresh' ? 'fresh' : 'reuse',
        kind: kind === 'deploy' ? 'deploy' : 'apex',
        status,
        operationStatus: sanitize(progress.final?.status ?? responseStatus ?? 'Unknown'),
        durationMs: stageDurationMs,
        tests: { ...tests, durationMs: Number(tests.durationMs || stageDurationMs) },
        components,
        componentsProcessed: Number(result?.result?.numberComponentsDeployed ?? 0),
        componentsTotal: Number(result?.result?.numberComponentsTotal ?? 0),
        coverage,
        packages,
        packageWarning
    };
}

function duration(durationMs) {
    const totalSeconds = Math.max(0, Math.floor(Number(durationMs ?? 0) / 1000));
    const hours = Math.floor(totalSeconds / 3600);
    const minutes = Math.floor((totalSeconds % 3600) / 60);
    const seconds = totalSeconds % 60;
    return [hours, minutes, seconds].map((value) => String(value).padStart(2, '0')).join(':');
}

function markdownEscape(value) {
    return sanitize(value).replaceAll('|', '\\|').replaceAll('`', "'");
}

function renderMarkdown(report) {
    const testStatus =
        report.tests.failed > 0
            ? '❌ Failed'
            : report.tests.ran > 0
              ? '✅ Passed'
              : report.kind === 'apex'
                ? '❌ Failed'
                : '⏭️ Not run';
    const coverageStatus = report.coverage ? (report.coverage.passed ? '✅ Passed' : '❌ Failed') : '⏭️ Not available';
    const lines = [
        `# Salesforce validation — ${report.status === 'passed' ? '✅ Passed' : '❌ Failed'}`,
        '',
        `> Route: ${report.route === 'reuse' ? '♻️ Reusable CI scratch org' : '🆕 New scratch org'}  ` +
            `Status: ${markdownEscape(report.operationStatus)}  ` +
            `Duration: ${duration(report.durationMs)}`,
        '',
        '## Overall result',
        '',
        '| Stage | Status | Duration | Result |',
        '| --- | --- | ---: | --- |',
        `| Metadata compilation | ${report.components.length ? '❌ Failed' : '✅ Passed'} | — | ${
            report.components.length
                ? `${report.components.length} component errors`
                : report.componentsTotal
                  ? `${report.componentsProcessed}/${report.componentsTotal} components`
                  : 'No component errors'
        } |`,
        `| Apex test execution | ${testStatus} | ${duration(report.tests.durationMs)} | ${report.tests.passed} passed, ${report.tests.failed} failed, ${report.tests.skipped} skipped |`,
        `| Code coverage | ${coverageStatus} | — | ${report.coverage ? `${report.coverage.percentage.toFixed(2)}%, minimum ${report.coverage.minimum}%` : 'No coverage result'} |`,
        `| Package plan | ${report.packages.length ? '✅ Passed' : '⏭️ Not available'} | — | ${report.packages.length} exact package versions |`,
        '',
        '## Apex tests',
        '',
        `- Selected classes: ${report.tests.selectedClasses}`,
        `- Methods executed: ${report.tests.ran}`,
        `- Passed: ${report.tests.passed}`,
        `- Failed: ${report.tests.failed}`,
        `- Skipped: ${report.tests.skipped}`,
        '',
        '### Failed tests',
        ''
    ];
    if (report.tests.failures.length) {
        lines.push('| Test | Error | Location |', '| --- | --- | --- |');
        for (const failure of report.tests.failures) {
            lines.push(
                `| \`${markdownEscape(failure.method)}\` | ${markdownEscape(failure.message)} | ${markdownEscape(failure.location)} |`
            );
        }
        for (const failure of report.tests.failures.filter((entry) => entry.stackTrace)) {
            lines.push(
                '',
                `<details><summary>${markdownEscape(failure.method)} stack trace</summary>`,
                '',
                '```text',
                markdownEscape(failure.stackTrace),
                '```',
                '',
                '</details>'
            );
        }
    } else {
        lines.push('No failed tests were reported.');
    }
    lines.push('', '### Slowest tests', '');
    if (report.tests.slowest.length) {
        lines.push('| Test | Outcome | Duration |', '| --- | --- | ---: |');
        for (const test of report.tests.slowest) {
            lines.push(
                `| \`${markdownEscape(test.method)}\` | ${markdownEscape(test.outcome)} | ${duration(test.durationMs)} |`
            );
        }
    } else {
        lines.push('No per-test timing data was returned.');
    }
    if (report.components.length) {
        lines.push('', '## Metadata failures', '', '| Component | Type | Line | Error |', '| --- | --- | ---: | --- |');
        for (const component of report.components) {
            lines.push(
                `| \`${markdownEscape(component.name)}\` | ${markdownEscape(component.type)} | ${component.line || '—'} | ${markdownEscape(component.message)} |`
            );
        }
    }
    lines.push('', '## Code coverage', '');
    if (report.coverage) {
        lines.push(
            `**${coverageStatus}** — ${report.coverage.percentage.toFixed(2)}% ` +
                `(${report.coverage.covered}/${report.coverage.total} lines, minimum ${report.coverage.minimum}%).`,
            '',
            '| Class | Covered | Total | Coverage |',
            '| --- | ---: | ---: | ---: |'
        );
        for (const item of report.coverage.lowest) {
            lines.push(
                `| \`${markdownEscape(item.name)}\` | ${item.covered} | ${item.total} | ${item.percentage.toFixed(2)}% |`
            );
        }
        if (report.coverage.missing.length) {
            lines.push(
                '',
                '### Changed Apex without coverage data',
                '',
                '| File | Estimated lines |',
                '| --- | ---: |'
            );
            for (const missing of report.coverage.missing) {
                lines.push(`| \`${markdownEscape(missing.path)}\` | ${missing.lines} |`);
            }
        }
    } else {
        lines.push('No coverage result was available.');
    }
    lines.push('', '## Packages', '');
    if (report.packageWarning)
        lines.push(`⚠️ Package evidence is incomplete: ${markdownEscape(report.packageWarning)}`, '');
    else lines.push(`Validated ${report.packages.length} exact package versions.`);
    if (report.packages.length) {
        lines.push('', '| Package | Version |', '| --- | --- |');
        for (const entry of report.packages) {
            lines.push(`| \`${markdownEscape(entry.name)}\` | \`${markdownEscape(entry.versionId)}\` |`);
        }
    }
    lines.push(
        '',
        '## Next action',
        '',
        report.status === 'passed'
            ? 'No action is required. Validation completed successfully.'
            : 'Inspect the failed tests or metadata components above, run the smallest focused check, and rerun Validation CI.',
        '',
        '> Raw Salesforce JSON, authentication values, org identifiers, usernames and personal data are excluded from this summary.'
    );
    return `${lines.join('\n')}\n`;
}

function annotationValue(value) {
    return sanitize(value).replaceAll(',', ' ').replaceAll('%', '%25').replaceAll('\r', ' ').replaceAll('\n', ' ');
}

function renderAnnotations(report) {
    const annotations = [];
    for (const failure of report.tests.failures) {
        annotations.push(`::error title=Apex test failed::${annotationValue(`${failure.method}: ${failure.message}`)}`);
    }
    for (const component of report.components) {
        const properties = [];
        if (component.file) properties.push(`file=${annotationValue(component.file)}`);
        if (component.line) properties.push(`line=${component.line}`);
        properties.push('title=Metadata compilation failed');
        annotations.push(
            `::error ${properties.join(',')}::${annotationValue(`${component.name}: ${component.message}`)}`
        );
    }
    if (report.coverage && !report.coverage.passed) {
        annotations.push(
            `::error title=Code coverage::Repository coverage ${report.coverage.percentage.toFixed(2)}% is below ${report.coverage.minimum}%.`
        );
    }
    return annotations.join('\n');
}

function readJson(filename, fallback) {
    if (!filename || !fs.existsSync(filename)) return fallback;
    try {
        return JSON.parse(fs.readFileSync(filename, 'utf8'));
    } catch (error) {
        if (!(error instanceof SyntaxError)) throw error;
        process.stderr.write(
            `Could not parse ${path.basename(filename)}; the validation report will show missing data.\n`
        );
        return fallback;
    }
}

function readLines(filename) {
    return filename && fs.existsSync(filename) ? fs.readFileSync(filename, 'utf8').split(/\r?\n/).filter(Boolean) : [];
}

function parseOptions(args) {
    const options = {};
    for (let index = 0; index < args.length; index += 2) {
        if (!args[index].startsWith('--') || args[index + 1] === undefined) throw new Error('Invalid report options.');
        options[args[index].slice(2)] = args[index + 1];
    }
    return options;
}

function main(args) {
    const options = parseOptions(args);
    for (const required of ['kind', 'route', 'result', 'progress', 'output']) {
        if (!options[required]) throw new Error(`Missing --${required}.`);
    }
    const result = readJson(options.result, {});
    const report = buildValidationReport({
        route: options.route,
        kind: options.kind,
        result,
        progress: readJson(options.progress, {}),
        selectedTests: readJson(options.tests, []),
        project: readJson(options.project, { packageDirectories: [] }),
        plan: readJson(options.plan, {}),
        sourceDirectory: options.source,
        changedFiles: readLines(options.changed)
    });
    fs.mkdirSync(options.output, { recursive: true });
    const markdown = renderMarkdown(report);
    const annotations = renderAnnotations(report);
    fs.writeFileSync(path.join(options.output, 'report.json'), `${JSON.stringify(report, null, 2)}\n`, { mode: 0o600 });
    fs.writeFileSync(path.join(options.output, 'summary.md'), markdown, { mode: 0o600 });
    fs.writeFileSync(path.join(options.output, 'annotations.txt'), annotations ? `${annotations}\n` : '', {
        mode: 0o600
    });
    if (options.summary) fs.appendFileSync(options.summary, markdown);
    if (annotations) process.stdout.write(`${annotations}\n`);
}

if (require.main === module) {
    try {
        main(process.argv.slice(2));
    } catch (error) {
        console.error(error.message);
        process.exitCode = 1;
    }
}

module.exports = {
    buildValidationReport,
    renderAnnotations,
    renderMarkdown,
    sanitize
};
