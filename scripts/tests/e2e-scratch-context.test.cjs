const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const { sfInvocation } = require('../p360-scratch-contract.cjs');
const { createFileQuery } = require('../sf-query-file.cjs');
const { collectScratchContext } = require('../../e2e/contact-model/scratch-context.cjs');

const TARGET = 'scratch@example.com';

function fakeTarget({ platform = 'win32', fail } = {}) {
    const queries = [];
    const files = [];
    const runOnTarget = (args) => {
        sfInvocation(platform, args, TARGET);
        assert.deepEqual(args.slice(0, 4), ['data', 'query', '--target-org', TARGET]);
        assert.equal(args.includes('--query'), false);
        const file = args[args.indexOf('--file') + 1];
        files.push(file);
        const soql = fs.readFileSync(file, 'utf8');
        queries.push(soql);
        if (fail && soql.includes(fail)) return { status: 1, message: 'Synthetic failure' };
        if (soql.includes('FROM Organization')) return { status: 0, result: { records: [{ Id: 'org' }] } };
        if (soql.includes('FROM User')) return { status: 0, result: { records: [{ Id: 'portal-user' }] } };
        if (soql.includes('FROM Thread__Share')) return { status: 0, result: { records: [{ ParentId: 'thread' }] } };
        if (soql.includes('FROM Report')) {
            return { status: 0, result: { records: [{ Id: 'report', DeveloperName: 'AAREG_CM_A', Name: 'A' }] } };
        }
        return { status: 0, result: { records: [] } };
    };
    return { runOnTarget, queries, files };
}

for (const platform of ['win32', 'darwin']) {
    test(`the complete E2E setup query sequence passes Salesforce CLI validation on ${platform}`, () => {
        const target = fakeTarget({ platform });
        const context = collectScratchContext(createFileQuery(target.runOnTarget, TARGET));

        assert.equal(target.queries.length, 10);
        assert.ok(target.queries.some((soql) => soql.includes("LIKE 'AAREG_CM_%'")));
        assert.ok(target.queries.some((soql) => soql.includes('Contact_Point__c != null')));
        assert.ok(target.queries.some((soql) => soql.includes("LIKE 'aareg.community.test.%@example.invalid'")));
        assert.equal(context.orgId, 'org');
        assert.equal(context.portalUserId, 'portal-user');
        assert.equal(context.threadId, 'thread');
        assert.deepEqual(context.reports, [{ id: 'report', developerName: 'AAREG_CM_A', name: 'A' }]);
        for (const file of target.files) assert.equal(fs.existsSync(path.dirname(file)), false);
    });
}

test('a failed query stops setup with the CLI message and removes the query file', () => {
    const target = fakeTarget({ fail: 'FROM Report' });
    assert.throws(
        () => collectScratchContext(createFileQuery(target.runOnTarget, TARGET)),
        /Query failed: Synthetic failure/
    );
    for (const file of target.files) assert.equal(fs.existsSync(path.dirname(file)), false);
});

test('Playwright global setup reads its queries through query files', () => {
    const source = fs.readFileSync(path.join(__dirname, '../../e2e/contact-model/global-setup.ts'), 'utf8');
    assert.doesNotMatch(source, /'--query'/);
    assert.match(source, /createFileQuery/);
});
