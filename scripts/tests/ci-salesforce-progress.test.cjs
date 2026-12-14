const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');
const { runApexTests, runDeployValidation } = require('../ci-salesforce-progress.cjs');

test('streams check-only deploy progress and preserves the terminal result', async (context) => {
    const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'ci-deploy-progress-'));
    context.after(() => fs.rmSync(directory, { recursive: true, force: true }));
    const calls = [];
    const messages = [];
    let polls = 0;
    const terminal = {
        status: 0,
        result: {
            id: '0Af000000000001',
            done: true,
            status: 'Succeeded',
            success: true,
            numberComponentsTotal: 2,
            numberComponentsDeployed: 2,
            numberComponentErrors: 0,
            numberTestsTotal: 2,
            numberTestsCompleted: 2,
            numberTestErrors: 0,
            details: {
                runTestResult: {
                    numTestsRun: '2',
                    numFailures: '0',
                    totalTime: 4200,
                    successes: []
                }
            }
        }
    };
    const outcome = await runDeployValidation({
        args: ['--target-org', 'ci-reuse', '--wait', '60', '--results-dir', path.join(directory, 'results')],
        resultFile: path.join(directory, 'deploy.json'),
        progressFile: path.join(directory, 'progress.json'),
        pollIntervalMs: 1,
        now: () => 1000 + polls * 1000,
        sleep: async () => {},
        log: (message) => messages.push(message),
        run: async (args) => {
            calls.push(args);
            if (args.includes('start')) return { status: 0, json: { status: 0, result: { id: terminal.result.id } } };
            polls++;
            if (polls === 1) {
                return {
                    status: 0,
                    json: {
                        status: 0,
                        result: {
                            ...terminal.result,
                            done: false,
                            status: 'InProgress',
                            numberComponentsDeployed: 1,
                            numberTestsCompleted: 1
                        }
                    }
                };
            }
            return { status: 0, json: terminal };
        }
    });

    assert.equal(outcome.status, 0);
    assert.ok(calls[0].includes('--async'));
    assert.equal(calls[0].includes('--wait'), false);
    assert.equal(calls[0].includes('--results-dir'), false);
    assert.equal(calls[0].includes(path.join(directory, 'results')), false);
    for (const report of calls.slice(1)) {
        assert.deepEqual(report.slice(0, 3), ['project', 'deploy', 'report']);
        assert.equal(report[report.indexOf('--results-dir') + 1], path.join(directory, 'results'));
        assert.equal(report[report.indexOf('--coverage-formatters') + 1], 'json');
        assert.ok(report.includes('--junit'));
    }
    assert.equal(
        messages.some((message) => /0Af000000000001/.test(message)),
        false
    );
    assert.ok(messages.some((message) => /components 1\/2.*tests 1\/2.*elapsed 00:00:01/i.test(message)));
    assert.deepEqual(JSON.parse(fs.readFileSync(path.join(directory, 'deploy.json'), 'utf8')), terminal);
    const progress = JSON.parse(fs.readFileSync(path.join(directory, 'progress.json'), 'utf8'));
    assert.equal(progress.operation, 'deploy');
    assert.equal(progress.durationMs, 2000);
    assert.equal(progress.final.status, 'Succeeded');
});

test('reports sanitized Salesforce CLI details when deploy submission has no job ID', async () => {
    const response = {
        status: 1,
        json: {
            status: 1,
            name: 'DeployStartError',
            message: 'Request failed with Bearer secret-token and accessToken=embedded-secret',
            result: {
                status: 'Failed',
                message: 'Authentication failed at force://username:secret@instance',
                errors: [{ message: 'Deployment validation was rejected.' }]
            }
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            assert.ok(error.message.includes(prefix));
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(summary.processStatus, 1);
            assert.equal(summary.cliStatus, 1);
            assert.equal(summary.name, 'DeployStartError');
            assert.equal(summary.message, 'Request failed with Bearer [redacted] and accessToken="[redacted]"');
            assert.deepEqual(summary.resultKeys, ['errors', 'message', 'status']);
            assert.equal(summary.resultStatus, 'Failed');
            assert.equal(summary.resultMessage, 'Authentication failed at [redacted Salesforce auth URL]');
            assert.deepEqual(summary.errors, ['Deployment validation was rejected.']);
            assert.doesNotMatch(error.message, /secret-token|username:secret|embedded-secret/);
            return true;
        }
    );
});

test('redacts quoted credential keys and complete quoted values', async () => {
    const response = {
        status: 1,
        json: {
            status: 1,
            message:
                '{"accessToken":"json-secret"} password="first secret-tail" clientSecret="first \\"quoted\\" secret-tail"',
            result: {}
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(
                summary.message,
                '{"accessToken":"[redacted]"} password="[redacted]" clientSecret="[redacted]"'
            );
            assert.doesNotMatch(error.message, /json-secret|secret-tail|quoted/);
            return true;
        }
    );
});

test('redacts unquoted bearer credentials in Authorization headers', async () => {
    const response = {
        status: 1,
        json: {
            status: 1,
            message: 'Authorization: Bearer opaque-token',
            result: {}
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(summary.message, 'Authorization: "[redacted]"');
            assert.doesNotMatch(error.message, /opaque-token/);
            return true;
        }
    );
});

test('redacts unquoted Basic credentials in Authorization headers', async () => {
    const response = {
        status: 1,
        json: {
            status: 1,
            message: 'Authorization: Basic dXNlcjpwYXNz',
            result: {}
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(summary.message, 'Authorization: "[redacted]"');
            assert.doesNotMatch(error.message, /dXNlcjpwYXNz/);
            return true;
        }
    );
});

test('redacts semicolons and following text in unquoted credentials', async () => {
    const response = {
        status: 1,
        json: {
            status: 1,
            message: 'password=first;secret-tail clientSecret=first;secret-tail',
            result: {}
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(summary.message, 'password="[redacted]" clientSecret="[redacted]"');
            assert.doesNotMatch(error.message, /secret-tail/);
            return true;
        }
    );
});

for (const [description, message] of [
    ['unquoted token', 'token=expired;password= PASSWORD_MARKER'],
    ['bracketed token', 'token=[expired];password= PASSWORD_MARKER'],
    ['chained assignments', 'token=expired;password= PASSWORD_MARKER;secret= SECOND_MARKER']
]) {
    test(`redacts a spaced password following ${description}`, async () => {
        await assert.rejects(
            runDeployValidation({
                args: ['--target-org', 'ci-fresh'],
                resultFile: 'unused-deploy.json',
                progressFile: 'unused-progress.json',
                run: async () => ({
                    status: 1,
                    json: {
                        status: 1,
                        message: `${message} failure`,
                        result: {}
                    }
                })
            }),
            (error) => {
                const summary = JSON.parse(error.message.split('Salesforce CLI response summary: ')[1]);
                assert.equal(summary.message, 'token="[redacted]" failure');
                assert.doesNotMatch(error.message, /PASSWORD_MARKER|SECOND_MARKER/);
                return true;
            }
        );
    });
}

for (const [description, message] of [
    ['double-quoted value', 'token=expired;password="first QUOTED_MARKER"'],
    ['single-quoted value', "token=expired;password='first QUOTED_MARKER'"],
    ['object value', 'token=expired;secret={"value": "OBJECT_MARKER"}'],
    ['array value', 'token=expired;secret=["first ARRAY_MARKER"]'],
    ['multiple assignments', 'token=expired;password="first QUOTED_MARKER";secret={"value": "OBJECT_MARKER"}']
]) {
    test(`redacts a chained ${description} completely`, async () => {
        await assert.rejects(
            runDeployValidation({
                args: ['--target-org', 'ci-fresh'],
                resultFile: 'unused-deploy.json',
                progressFile: 'unused-progress.json',
                run: async () => ({ status: 1, json: { status: 1, message: `${message} failure`, result: {} } })
            }),
            (error) => {
                const summary = JSON.parse(error.message.split('Salesforce CLI response summary: ')[1]);
                assert.equal(summary.message, 'token="[redacted]" failure');
                assert.doesNotMatch(error.message, /(?:QUOTED|OBJECT|ARRAY)_MARKER/);
                return true;
            }
        );
    });
}

for (const [description, message] of [
    ['quoted prose with an apostrophe', "Server said: 'Couldn't authenticate.' password='SECRET_MARKER'"],
    ['assignment inside a quoted note', 'token=expired;note="password= " password="SECRET_MARKER"'],
    ['chained quoted password', 'token=expired;password="first CHAIN_SECRET_MARKER" failure'],
    ['chained object', 'token=expired;secret={"value": "CHAIN_SECRET_MARKER"} failure'],
    ['chained bearer authorization', 'token=expired;Authorization=Bearer CHAIN_SECRET_MARKER'],
    ['chained quoted key', 'token=expired;"password"= "CHAIN_SECRET_MARKER" failure'],
    ['quoted key after a container', 'token=[expired];"password"= "CHAIN_SECRET_MARKER" failure'],
    ['quoted auth URL', 'note="force://client:SECRET_MARKER@instance" failure']
]) {
    test(`does not expose credentials after ${description}`, async () => {
        await assert.rejects(
            runDeployValidation({
                args: ['--target-org', 'ci-fresh'],
                resultFile: 'unused-deploy.json',
                progressFile: 'unused-progress.json',
                run: async () => ({ status: 1, json: { status: 1, message, result: {} } })
            }),
            (error) => {
                assert.doesNotMatch(error.message, /SECRET_MARKER/);
                if (description === 'assignment inside a quoted note') {
                    const summary = JSON.parse(error.message.split('Salesforce CLI response summary: ')[1]);
                    assert.equal(summary.message, 'token="[redacted]" password="[redacted]"');
                }
                return true;
            }
        );
    });
}

test('redacts nested credentials in object-valued token fields', async () => {
    const response = {
        status: 1,
        json: {
            status: 1,
            message:
                '{"token": {"accessToken": "nested-secret-marker"}, "secret": [{"password": "nested-array-secret"}], "status":"Failed"}',
            result: {}
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(summary.message, '{"token": "[redacted]", "secret": "[redacted]", "status":"Failed"}');
            assert.doesNotMatch(error.message, /nested-(?:secret|array-secret)-marker/);
            assert.doesNotMatch(error.message, /nested-array-secret/);
            return true;
        }
    );
});

test('redacts quoted credential values before scanning their contents', async () => {
    const response = {
        status: 1,
        json: {
            status: 1,
            message: 'password="token={internal}QUOTED_SUFFIX_MARKER"',
            result: {}
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(summary.message, 'password="[redacted]"');
            assert.doesNotMatch(error.message, /QUOTED_SUFFIX_MARKER/);
            return true;
        }
    );
});

test('redacts bracketed credentials and attached suffixes', async () => {
    const response = {
        status: 1,
        json: {
            status: 1,
            message: 'password=[internal]BRACKET_SUFFIX_MARKER clientSecret={internal}BRACE_SUFFIX_MARKER',
            result: {}
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(summary.message, 'password="[redacted]" clientSecret="[redacted]"');
            assert.doesNotMatch(error.message, /(?:BRACKET|BRACE)_SUFFIX_MARKER/);
            return true;
        }
    );
});

test('redacts unquoted credentials containing closing delimiters', async () => {
    const response = {
        status: 1,
        json: {
            status: 1,
            message: 'password=prefix]PASSWORD_SUFFIX_MARKER clientSecret=prefix}CLIENT_SECRET_SUFFIX_MARKER',
            result: {}
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(summary.message, 'password="[redacted]" clientSecret="[redacted]"');
            assert.doesNotMatch(error.message, /(?:PASSWORD|CLIENT_SECRET)_SUFFIX_MARKER/);
            return true;
        }
    );
});

test('does not let assignments inside quoted notes consume later credentials', async () => {
    const response = {
        status: 1,
        json: {
            status: 1,
            message: "{ note: 'token=', password: 'REGRESSION_MARKER' }",
            result: {}
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(summary.message, '{ note: "[redacted]", password: "[redacted]" }');
            assert.doesNotMatch(error.message, /REGRESSION_MARKER/);
            return true;
        }
    );
});

test('redacts quoted credentials after contractions and possessives', async () => {
    const response = {
        status: 1,
        json: {
            status: 1,
            message: "Couldn't authenticate: password='QUOTE_SECRET_MARKER'; User's password='PASSWORD_LEAK_MARKER'",
            result: {}
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(summary.message, `Couldn't authenticate: password="[redacted]"; User's password="[redacted]"`);
            assert.doesNotMatch(error.message, /(?:QUOTE_SECRET|PASSWORD_LEAK)_MARKER/);
            return true;
        }
    );
});

test('redacts full Salesforce auth URLs before credential assignments', async () => {
    const response = {
        status: 1,
        json: {
            status: 1,
            message: 'Failed force://client:password=first,AUTH_URL_MARKER@instance',
            result: {}
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(summary.message, 'Failed [redacted Salesforce auth URL]');
            assert.doesNotMatch(error.message, /AUTH_URL_MARKER/);
            return true;
        }
    );
});

test('preserves escaped quotes while redacting auth URLs in credentials', async () => {
    const quotedCredential = 'password="force://client:prefix\\"QUOTED_CREDENTIAL_SUFFIX_MARKER"';
    const nestedCredential = JSON.stringify({
        token: { value: 'force://client:prefix\\"NESTED_CREDENTIAL_SUFFIX_MARKER' }
    });
    const response = {
        status: 1,
        json: {
            status: 1,
            message: `${quotedCredential} ${nestedCredential}`,
            result: {}
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(summary.message, 'password="[redacted]" {"token":"[redacted]"}');
            assert.doesNotMatch(error.message, /(?:QUOTED|NESTED)_CREDENTIAL_SUFFIX_MARKER/);
            return true;
        }
    );
});

test('redacts enclosing credential containers before scanning nested assignments', async () => {
    const response = {
        status: 1,
        json: {
            status: 1,
            message:
                '{"token":{"label":"password=x","value":"} NESTED_OBJECT_MARKER"},"secret":[{"label":"clientSecret=y","value":"] NESTED_ARRAY_MARKER"}]}',
            result: {}
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(summary.message, '{"token":"[redacted]","secret":"[redacted]"}');
            assert.doesNotMatch(error.message, /NESTED_(?:OBJECT|ARRAY)_MARKER/);
            return true;
        }
    );
});

test('redacts a complete JWT before truncating the diagnostic message', async () => {
    const jwt = `${'headerSegmentMarker1234567890'}.${'payloadSegmentMarker1234567890'}.${'signatureSegmentMarker1234567890'}`;
    const response = {
        status: 1,
        json: {
            status: 1,
            message: `${'x'.repeat(480)}!${jwt}`,
            result: {}
        }
    };

    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => response
        }),
        (error) => {
            const prefix = 'Salesforce CLI response summary: ';
            const summary = JSON.parse(error.message.split(prefix)[1]);
            assert.equal(summary.message, `${'x'.repeat(480)}![redacted token]`);
            assert.doesNotMatch(error.message, /headerSegmentMarker|payloadSegmentMarker|signatureSegmentMarker/);
            return true;
        }
    );
});

test('redacts encoded and multiline credentials in Salesforce diagnostics', async () => {
    const messages = [
        String.raw`"{\"clientSecret\":\"fake-nested-secret\"}"`,
        String.raw`{\"clientSecret\":` + '\n' + String.raw`\"fake-multiline-secret\"}`,
        'force%252525253A%252525252F%252525252Ffake-user%252525253Afake-pass%2525252540fake-host',
        'Received: eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJmYWtlLX\nVzZXIifQ.fake_signature_segment_long_enough_123456789',
        'Authorization: Bearer fake-first-segment\n  fake-tail-segment',
        'force://fake-user:fake-first-segment\n  fake-tail-segment@fake-host',
        'force%3A%2F%2Ffake-user%3Afake-first-segment\n  fake-tail-segment%40fake-host',
        'Received: force%3\n  A%2F%2Ffake-user%3Afake-first-segment%40fake-host'
    ];
    for (const message of messages) {
        await assert.rejects(
            runDeployValidation({
                args: ['--target-org', 'ci-fresh'],
                resultFile: '/tmp/deploy.json',
                progressFile: '/tmp/progress.json',
                run: async () => ({ status: 1, json: { status: 1, message, result: {} } })
            }),
            (error) => {
                assert.doesNotMatch(
                    error.message,
                    /fake-nested-secret|fake-multiline-secret|fake-user|fake-pass|fake-first-segment|fake-tail-segment|eyJhbGci|fake_signature/
                );
                assert.match(error.message, /redacted/i);
                return true;
            }
        );
    }
});

test('redacts known environment secrets in preserved Salesforce diagnostic prefixes', async (context) => {
    const previous = process.env.TEST_SECRET;
    process.env.TEST_SECRET = 'fake/known+value';
    context.after(() => {
        if (previous === undefined) delete process.env.TEST_SECRET;
        else process.env.TEST_SECRET = previous;
    });
    await assert.rejects(
        runDeployValidation({
            args: ['--target-org', 'ci-fresh'],
            resultFile: '/tmp/deploy.json',
            progressFile: '/tmp/progress.json',
            run: async () => ({
                status: 1,
                json: {
                    status: 1,
                    message:
                        'Context: fake%2Fknown%2Bvalue\nAuthorization: Bearer fake-first-segment\n  fake-tail-segment',
                    result: {}
                }
            })
        }),
        (error) => {
            assert.doesNotMatch(error.message, /fake%2Fknown%2Bvalue|fake-first-segment|fake-tail-segment/);
            assert.match(error.message, /redacted/i);
            return true;
        }
    );
});

test('redacts UTF-8 encoded and overlapping environment secrets in Salesforce diagnostics', async (context) => {
    const previousSecret = process.env.FAKE_REVIEW_SECRET;
    const previousToken = process.env.FAKE_REVIEW_TOKEN;
    context.after(() => {
        if (previousSecret === undefined) delete process.env.FAKE_REVIEW_SECRET;
        else process.env.FAKE_REVIEW_SECRET = previousSecret;
        if (previousToken === undefined) delete process.env.FAKE_REVIEW_TOKEN;
        else process.env.FAKE_REVIEW_TOKEN = previousToken;
    });
    const cases = [
        ['fixture-private-ø-value', '', 'Received: fixture-private-%C3%B8-value', /fixture-private-%C3%B8-value/i],
        [
            'fixture-prefix',
            'fixture-prefix-private-suffix',
            'Received: fixture-prefix-private-suffix',
            /fixture-prefix|private-suffix/
        ]
    ];
    for (const [secret, token, message, leaked] of cases) {
        process.env.FAKE_REVIEW_SECRET = secret;
        process.env.FAKE_REVIEW_TOKEN = token;
        await assert.rejects(
            runDeployValidation({
                args: ['--target-org', 'ci-fresh'],
                resultFile: '/tmp/deploy.json',
                progressFile: '/tmp/progress.json',
                run: async () => ({ status: 1, json: { status: 1, message, result: {} } })
            }),
            (error) => {
                assert.doesNotMatch(error.message, leaked);
                assert.match(error.message, /redacted/i);
                return true;
            }
        );
    }
});

test('polls Apex Tooling API progress and reports class and method counts', async (context) => {
    const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'ci-apex-progress-'));
    context.after(() => fs.rmSync(directory, { recursive: true, force: true }));
    const calls = [];
    const messages = [];
    let progressPoll = 0;
    const outcome = await runApexTests({
        args: [
            '--target-org',
            'ci-fresh',
            '--tests',
            'ExampleTest',
            '--output-dir',
            path.join(directory, 'apex-results')
        ],
        resultFile: path.join(directory, 'apex.json'),
        progressFile: path.join(directory, 'progress.json'),
        pollIntervalMs: 1,
        now: () => 1000 + progressPoll * 1000,
        sleep: async () => {},
        log: (message) => messages.push(message),
        run: async (args) => {
            calls.push(args);
            if (args[0] === 'apex' && args[1] === 'run') {
                return { status: 0, json: { status: 0, result: { testRunId: '707000000000001' } } };
            }
            if (args[0] === 'data' && args[1] === 'query') {
                progressPoll++;
                return {
                    status: 0,
                    json: {
                        status: 0,
                        result: {
                            records: [
                                {
                                    Id: '05m000000000001',
                                    Status: progressPoll === 1 ? 'Processing' : 'Completed',
                                    ClassesCompleted: progressPoll === 1 ? 1 : 2,
                                    ClassesEnqueued: 2,
                                    MethodsCompleted: progressPoll === 1 ? 3 : 5,
                                    MethodsEnqueued: 5,
                                    MethodsFailed: progressPoll === 1 ? 0 : 1,
                                    TestTime: 43000
                                }
                            ]
                        }
                    }
                };
            }
            if (args.includes('json')) {
                return {
                    status: 1,
                    json: {
                        status: 1,
                        result: {
                            summary: { outcome: 'Failed', testsRan: 5, passing: 4, failing: 1, skipped: 0 },
                            tests: [
                                {
                                    FullName: 'ExampleTest.fails',
                                    Outcome: 'Fail',
                                    RunTime: 1200,
                                    Message: 'Expected one result'
                                }
                            ]
                        }
                    }
                };
            }
            return { status: 0, json: { status: 0, result: {} } };
        }
    });

    assert.equal(outcome.status, 1);
    assert.ok(calls.some((args) => args[0] === 'apex' && args[1] === 'get' && args.includes('junit')));
    assert.ok(messages.some((message) => /classes 1\/2.*methods 3\/5.*failed 0.*elapsed 00:00:01/i.test(message)));
    assert.match(fs.readFileSync(path.join(directory, 'apex.json'), 'utf8'), /Expected one result/);
});
