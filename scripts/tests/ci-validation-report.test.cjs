const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');
const { buildValidationReport, renderAnnotations, renderMarkdown } = require('../ci-validation-report.cjs');

test('builds a sanitized failed Apex report with coverage, failures and timings', (context) => {
    const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'ci-validation-report-'));
    context.after(() => fs.rmSync(directory, { recursive: true, force: true }));
    const source = path.join(directory, 'force-app');
    fs.mkdirSync(source);
    fs.writeFileSync(path.join(source, 'Example.cls'), 'public class Example {}');
    fs.writeFileSync(path.join(source, 'Uncovered.cls'), 'public class Uncovered { public void run() { x = 1; } }');
    const result = {
        status: 1,
        result: {
            summary: {
                outcome: 'Failed',
                testsRan: 2,
                passing: 1,
                failing: 1,
                skipped: 0,
                testExecutionTime: 42000
            },
            tests: [
                {
                    FullName: 'ExampleTest.works',
                    Outcome: 'Pass',
                    RunTime: 1000,
                    Message: ''
                },
                {
                    FullName: 'ExampleTest.fails',
                    Outcome: 'Fail',
                    RunTime: 41000,
                    Message: '::error:: Expected one https://example.invalid org user@example.invalid'
                }
            ],
            codecoverage: [{ name: 'Example', numLocations: 100, numLocationsNotCovered: 10 }]
        }
    };
    const progress = {
        operation: 'apex',
        durationMs: 45000,
        final: {
            status: 'Completed',
            classesCompleted: 2,
            classesEnqueued: 2,
            methodsCompleted: 2,
            methodsEnqueued: 2,
            methodsFailed: 1
        }
    };

    const report = buildValidationReport({
        route: 'fresh',
        kind: 'apex',
        result,
        progress,
        selectedTests: ['ExampleTest'],
        project: { packageDirectories: [{ dependencies: [{ package: 'base' }] }] },
        plan: { base: { SubscriberPackageVersionId: 'versionA' } },
        sourceDirectory: source,
        changedFiles: ['force-app/Uncovered.cls']
    });

    assert.equal(report.status, 'failed');
    assert.equal(report.tests.passed, 1);
    assert.equal(report.tests.failed, 1);
    assert.equal(report.tests.failures[0].method, 'ExampleTest.fails');
    assert.equal(report.tests.slowest[0].durationMs, 41000);
    assert.equal(report.coverage.covered, 90);
    assert.equal(report.coverage.total, 101);
    assert.equal(report.coverage.lowest[0].name, 'Example');
    const raw = JSON.stringify(report);
    assert.doesNotMatch(raw, /::error::/);
    assert.doesNotMatch(raw, /example\.invalid/);
    assert.doesNotMatch(raw, /user@example\.invalid/);

    const markdown = renderMarkdown(report);
    assert.match(markdown, /# Salesforce validation — ❌ Failed/);
    assert.match(markdown, /Apex test execution \| ❌ Failed/);
    assert.match(markdown, /1 passed, 1 failed, 0 skipped/);
    assert.match(markdown, /89\.11%.*minimum 85%/);
    assert.match(markdown, /Uncovered\.cls/);
    const annotations = renderAnnotations(report);
    assert.match(annotations, /::error title=Apex test failed::ExampleTest\.fails: Expected one/);
    assert.doesNotMatch(annotations, /::error:: Expected/);
});

test('reports successful deployment validation and the ten lowest coverage classes', () => {
    const result = {
        status: 0,
        result: {
            done: true,
            status: 'Succeeded',
            success: true,
            numberComponentsTotal: 8,
            numberComponentsDeployed: 8,
            numberComponentErrors: 0,
            details: {
                runTestResult: {
                    numTestsRun: '2',
                    numFailures: '0',
                    totalTime: 5000,
                    successes: [
                        { name: 'ExampleTest', methodName: 'one', time: 1000 },
                        { name: 'ExampleTest', methodName: 'two', time: 5000 }
                    ],
                    codeCoverage: Array.from({ length: 12 }, (_, index) => ({
                        name: `Class${index + 1}`,
                        numLocations: 100,
                        numLocationsNotCovered: index
                    }))
                }
            }
        }
    };
    const report = buildValidationReport({
        route: 'reuse',
        kind: 'deploy',
        result,
        progress: { operation: 'deploy', durationMs: 6000, final: { status: 'Succeeded' } },
        selectedTests: ['ExampleTest'],
        project: { packageDirectories: [] },
        plan: {},
        coverageNames: Array.from({ length: 12 }, (_, index) => `Class${index + 1}`),
        changedFiles: []
    });

    assert.equal(report.status, 'passed');
    assert.equal(report.tests.failed, 0);
    assert.equal(report.coverage.lowest.length, 10);
    assert.equal(report.coverage.lowest[0].name, 'Class12');
    assert.equal(report.tests.slowest[0].method, 'ExampleTest.two');
    assert.equal(report.tests.slowest[0].durationMs, 5000);
    assert.match(renderMarkdown(report), /804 components|8 of 8 components|8\/8 components/);
});

test('creates a useful report when Salesforce fails before returning test or coverage data', () => {
    const report = buildValidationReport({
        route: 'reuse',
        kind: 'deploy',
        result: {
            status: 1,
            result: {
                status: 'Failed',
                done: true,
                success: false,
                numberComponentsTotal: 1,
                numberComponentsDeployed: 0,
                details: {
                    componentFailures: [
                        {
                            fullName: 'ExampleClass',
                            componentType: 'ApexClass',
                            fileName: 'force-app/main/classes/ExampleClass.cls',
                            lineNumber: 42,
                            problem: 'Variable does not exist'
                        }
                    ]
                }
            }
        },
        progress: { operation: 'deploy', durationMs: 3000, final: { status: 'Failed' } },
        selectedTests: [],
        project: { packageDirectories: [] },
        plan: {},
        coverageNames: [],
        changedFiles: []
    });

    assert.equal(report.status, 'failed');
    assert.equal(report.coverage, null);
    assert.match(renderMarkdown(report), /Variable does not exist/);
    assert.match(renderMarkdown(report), /Apex test execution \| ⏭️ Not run/);
    assert.match(
        renderAnnotations(report),
        /::error file=force-app\/main\/classes\/ExampleClass\.cls,line=42,title=Metadata compilation failed::ExampleClass: Variable does not exist/
    );
});
