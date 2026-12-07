const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const { ADMIN_SOURCES, ADMIN_TESTS, TESTLAB_SCENARIOS, main } = require('../aareg-admin-scratch.cjs');

const SCRATCH = {
    alias: 'crm-arbeidsforhold',
    isScratchOrg: true,
    isDevHub: false,
    isExpired: false,
    instanceUrl: 'https://example-1.scratch.my.salesforce.com',
    username: 'scratch@example.com',
    orgId: 'synthetic-scratch-identity'
};

function fakeSf({
    scratchOrgs = [SCRATCH],
    aliases = [{ alias: SCRATCH.alias, value: SCRATCH.username }],
    isSandbox = true,
    testsPass = true,
    deploysPass = true,
    apexResult
} = {}) {
    const calls = [];
    const options = [];
    const scripts = [];
    const permissionSetDeployments = [];
    const runSf = (args, invocationOptions) => {
        calls.push(args);
        options.push(invocationOptions);
        const command = args.slice(0, 3).join(' ');
        if (args[0] === 'alias' && args[1] === 'list') return { status: 0, result: aliases };
        if (command === 'org list auth') return { status: 0, result: scratchOrgs };
        if (command.startsWith('data query')) {
            return { status: 0, result: { records: [{ Id: SCRATCH.orgId, IsSandbox: isSandbox }] } };
        }
        if (command === 'org assign permset') return { status: 0, result: { successes: [{}], failures: [] } };
        if (command === 'project deploy start') {
            const metadataDir = args[args.indexOf('--metadata-dir') + 1];
            const permissionSet = path.join(metadataDir, 'permissionsets', 'AAREG_Admin_P360_Read.permissionset');
            if (metadataDir && fs.existsSync(permissionSet)) {
                permissionSetDeployments.push(fs.readFileSync(permissionSet, 'utf8'));
            }
            return deploysPass
                ? { status: 0, result: { success: true } }
                : {
                      status: 1,
                      result: { success: false, details: { componentFailures: [{ problem: 'missing principal' }] } }
                  };
        }
        if (command === 'apex run test') {
            return testsPass
                ? { status: 0, result: { summary: { outcome: 'Passed' }, tests: [] } }
                : { status: 1, result: { summary: { outcome: 'Failed' }, tests: [] } };
        }
        if (command.startsWith('apex run --target-org')) {
            const file = args[args.indexOf('--file') + 1];
            scripts.push(require('node:fs').readFileSync(file, 'utf8'));
            return apexResult;
        }
        throw new Error(`Unexpected sf call: ${args.join(' ')}`);
    };
    return { calls, options, scripts, permissionSetDeployments, runSf };
}

function apexOk(result) {
    return {
        status: 0,
        result: {
            compiled: true,
            success: true,
            logs: `12:00:00.0|USER_DEBUG|[1]|INFO|AAREG_TESTLAB_RESULT=${JSON.stringify(result)}`
        }
    };
}

function run(mode, sf, scenario, expectedOrgId = SCRATCH.orgId) {
    const output = [];
    const code = main({
        mode,
        scenario,
        runSf: sf.runSf,
        expectedOrgId,
        log: (line) => output.push(line),
        logError: (line) => output.push(line)
    });
    return { code, output: output.join('\n') };
}

test('verify uses cached authorizations instead of querying a Dev Hub', () => {
    const sf = fakeSf();
    const { code, output } = run('verify', sf);

    assert.equal(code, 0, output);
    assert.deepEqual(sf.calls.slice(0, 2), [
        ['alias', 'list', '--json'],
        ['org', 'list', 'auth', '--json']
    ]);
    assert.ok(!sf.calls.some((args) => args.slice(0, 3).join(' ') === 'org list --skip-connection-status'));
});

test('refuses an org that is not the identified crm-arbeidsforhold scratch org', () => {
    const sf = fakeSf({ scratchOrgs: [{ ...SCRATCH, instanceUrl: 'https://nav.my.salesforce.com' }] });

    const { code, output } = run('verify', sf);

    assert.equal(code, 1);
    assert.match(output, /STOP/);
    assert.equal(sf.calls.length, 2, 'nothing may run after a refused target');
});

test('refuses a colliding username alias before the admin runner contacts an org', () => {
    const sf = fakeSf({
        aliases: [
            { alias: SCRATCH.alias, value: SCRATCH.username },
            { alias: SCRATCH.username, value: 'another-org@example.com' }
        ]
    });

    assert.equal(run('verify', sf).code, 1);
    assert.ok(!sf.calls.some((args) => args[0] === 'data' || args[0] === 'project'));
});

test('refuses an org that does not confirm IsSandbox', () => {
    const sf = fakeSf({ isSandbox: false });

    const { code } = run('verify', sf);

    assert.equal(code, 1);
    assert.ok(!sf.calls.some((args) => args[0] === 'project'), 'no deploy after a refused target');
});

test('verify previews before deploying, assigns the viewer, then runs the admin tests', () => {
    const sf = fakeSf();

    const { code } = run('verify', sf);

    assert.equal(code, 0);
    const deploys = sf.calls.filter((args) => args[0] === 'project');
    assert.equal(deploys.length, 2);
    assert.ok(deploys[0].includes('--dry-run'), 'first deploy must be a preview');
    assert.ok(!deploys[1].includes('--dry-run'));
    for (const source of ADMIN_SOURCES) assert.ok(deploys[1].includes(source), `deploys ${source}`);
    for (const args of [...deploys, ...sf.calls.filter((a) => a[0] === 'apex' || a[1] === 'assign')]) {
        assert.equal(args[args.indexOf('--target-org') + 1], SCRATCH.username, 'always targets the verified username');
    }
    sf.calls.forEach((args, index) => {
        if (args.includes('--target-org')) assert.equal(sf.options[index]?.target, SCRATCH.username);
    });
    const permsets = sf.calls.filter((args) => args[1] === 'assign').map((args) => args[args.indexOf('--name') + 1]);
    assert.deepEqual(permsets, ['AAREG_Admin_Viewer']);
    const testRun = sf.calls.find((args) => args.slice(0, 3).join(' ') === 'apex run test');
    for (const name of ADMIN_TESTS) assert.ok(testRun.includes(name), `runs ${name}`);
});

test('verify requests only admin test classes available in this checkout', () => {
    const sf = fakeSf();
    const { code, output } = run('verify', sf);
    assert.equal(code, 0, output);

    const testRun = sf.calls.find((args) => args.slice(0, 3).join(' ') === 'apex run test');
    const requested = testRun.flatMap((arg, index) => (arg === '--tests' ? [testRun[index + 1]] : []));
    const missing = requested.filter(
        (name) => !fs.existsSync(path.resolve(__dirname, '../../force-app/tests/classes/internalAdmin', `${name}.cls`))
    );
    assert.deepEqual(missing, [], 'The runner must not request admin tests that are not in the checkout');
    const missingSources = ADMIN_SOURCES.filter((source) => !fs.existsSync(path.resolve(__dirname, '../..', source)));
    assert.deepEqual(missingSources, [], 'The runner must not deploy sources that are not in the checkout');
});

test('verify fails when the admin tests fail', () => {
    const { code, output } = run('verify', fakeSf({ testsPass: false }));

    assert.equal(code, 1);
    assert.match(output, /Apex tests did not pass/);
});

test('unknown modes are rejected without touching an org', () => {
    const sf = fakeSf();

    const { code } = run('production', sf);

    assert.equal(code, 2);
    assert.equal(sf.calls.length, 0);
});

test('p360-principal grants the org-specific principal to the admin case-view permission set', () => {
    const sf = fakeSf();

    const { code, output } = run('p360-principal', sf);

    assert.equal(code, 0, output);
    const deploys = sf.calls.filter((args) => args.slice(0, 3).join(' ') === 'project deploy start');
    assert.equal(deploys.length, 2);
    assert.ok(deploys[0].includes('--dry-run'), 'first deploy must be a preview');
    assert.ok(!deploys[1].includes('--dry-run'));
    for (const args of deploys) {
        assert.ok(args.includes('--metadata-dir'));
        assert.equal(args[args.indexOf('--target-org') + 1], SCRATCH.username);
        assert.equal(args[args.indexOf('--test-level') + 1], 'NoTestRun');
    }
    assert.equal(sf.permissionSetDeployments.length, 2);
    for (const metadata of sf.permissionSetDeployments) {
        assert.match(metadata, /<apexClass>AAREG_P360CaseViewController<\/apexClass>/);
        assert.match(metadata, /<name>AAREG_P360_Case_View<\/name>/);
        assert.match(
            metadata,
            /<externalCredentialPrincipal>P360AaregIntegration-P360 AAREG System<\/externalCredentialPrincipal>/
        );
    }
    assert.ok(!sf.calls.some((args) => args.slice(0, 2).join(' ') === 'org assign'));
    assert.ok(!sf.calls.some((args) => args.slice(0, 2).join(' ') === 'apex run'));
});

test('p360-principal stops after a failed preview when the credential principal is missing', () => {
    const sf = fakeSf({ deploysPass: false });

    const { code, output } = run('p360-principal', sf);

    assert.equal(code, 1);
    assert.match(output, /confirm the P360 External Credential principal exists/i);
    assert.equal(sf.calls.filter((args) => args[0] === 'project').length, 1);
});

test('seed rejects an unknown scenario before touching an org', () => {
    const sf = fakeSf();

    const { code, output } = run('seed', sf, "x'); delete [SELECT Id FROM Account]; //");

    assert.equal(code, 2);
    assert.match(output, new RegExp(TESTLAB_SCENARIOS[0]));
    assert.equal(sf.calls.length, 0);
});

test('seed refuses a target that does not confirm IsSandbox and writes nothing', () => {
    const sf = fakeSf({ isSandbox: false, apexResult: apexOk({ callouts: 0 }) });

    const { code } = run('seed', sf, TESTLAB_SCENARIOS[0]);

    assert.equal(code, 1);
    assert.ok(!sf.calls.some((args) => args[0] === 'apex' || args[0] === 'project'));
});

test('testlab deploys and tests the lab without creating persistent scenario data', () => {
    const sf = fakeSf();

    const { code, output } = run('testlab', sf);

    assert.equal(code, 0, output);
    const deploys = sf.calls.filter((args) => args.slice(0, 3).join(' ') === 'project deploy start');
    assert.equal(deploys.length, 2);
    assert.ok(deploys[0].includes('--dry-run'));
    assert.ok(deploys.every((args) => args.includes('--metadata-dir')));
    const tests = sf.calls.filter((args) => args.slice(0, 3).join(' ') === 'apex run test');
    assert.equal(tests.length, 1);
    assert.ok(tests[0].includes('AAREG_AdminTestLabTest'));
    assert.ok(!sf.calls.some((args) => args.slice(0, 2).join(' ') === 'apex run' && args[2] !== 'test'));
});

test('testlab reports a failing Apex test without creating scenario data', () => {
    const sf = fakeSf({ testsPass: false });

    const { code, output } = run('testlab', sf);

    assert.equal(code, 1);
    assert.match(output, /Apex tests did not pass/);
    assert.ok(!sf.calls.some((args) => args.slice(0, 2).join(' ') === 'apex run' && args[2] !== 'test'));
});

test('seed deploys the scratch-only test lab, then runs the named scenario against the verified username', () => {
    const sf = fakeSf({ apexResult: apexOk({ scenario: 'p360-feila', applicationName: 'S-1', callouts: 0 }) });

    const { code, output } = run('seed', sf, 'p360-feila');

    assert.equal(code, 0);
    const deploys = sf.calls.filter((args) => args[0] === 'project');
    assert.equal(deploys.length, 2);
    assert.ok(deploys[0].includes('--dry-run'));
    assert.ok(
        deploys.every((args) => args.includes('--metadata-dir')),
        'the test lab is deployed as unpackaged metadata'
    );
    const apexRuns = sf.calls.filter((args) => args.slice(0, 2).join(' ') === 'apex run' && args[2] !== 'test');
    assert.equal(apexRuns.length, 1);
    assert.equal(apexRuns[0][apexRuns[0].indexOf('--target-org') + 1], SCRATCH.username);
    assert.match(sf.scripts[0], /AAREG_AdminTestLab\.seed\('p360-feila'\)/);
    assert.match(output, /S-1/);
});

test('seed fails when the scenario made a callout', () => {
    const sf = fakeSf({ apexResult: apexOk({ scenario: 'p360-feila', callouts: 1 }) });

    const { code, output } = run('seed', sf, 'p360-feila');

    assert.equal(code, 1);
    assert.match(output, /callout/i);
});

test('reset runs only through the verified scratch target', () => {
    const sf = fakeSf({ apexResult: apexOk({ callouts: 0, deleted: {} }) });
    const { code, output } = run('reset', sf);
    assert.equal(code, 0, output);
    assert.match(sf.scripts[0], /AAREG_AdminTestLab\.reset\(\)/);
    assert.ok(
        sf.calls.every(
            (args, index) => !args.includes('--target-org') || sf.options[index]?.target === SCRATCH.username
        )
    );
});

test('reset refuses a target that does not confirm IsSandbox and makes no Apex call', () => {
    const sf = fakeSf({ isSandbox: false });

    const { code } = run('reset', sf);

    assert.equal(code, 1);
    assert.ok(!sf.calls.some((args) => args[0] === 'apex'));
});

test('inspect runs the matching test lab operation', () => {
    const sf = fakeSf({ apexResult: apexOk({ callouts: 0, applications: [] }) });
    const { code } = run('inspect', sf);
    assert.equal(code, 0);
    assert.match(sf.scripts[0], /AAREG_AdminTestLab\.inspect\(\)/);
});
