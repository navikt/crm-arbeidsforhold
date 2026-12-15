const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const { FLAGS, PHASES, flagRecord, main } = require('../contact-model.cjs');
const { sfInvocation } = require('../p360-scratch-contract.cjs');

const FLAG_DIRECTORY = path.join(__dirname, '../../force-app/contactModel/customMetadata');
const PILOT_FLAG = 'AAREG_ContactModel_OrgSelector';
const SCRATCH = {
    alias: 'crm-arbeidsforhold',
    isScratchOrg: true,
    isDevHub: false,
    isExpired: false,
    instanceUrl: 'https://example-1.scratch.my.salesforce.com',
    username: 'scratch@example.com',
    orgId: 'synthetic-scratch-identity'
};

function source(flag) {
    return fs.readFileSync(path.join(FLAG_DIRECTORY, `Feature_Flag.${flag}.md-meta.xml`), 'utf8');
}

function runWithFakeSf({ platform = 'win32', mode = 'status', argument, failQuery } = {}) {
    const scopes = mode === 'flags' ? Object.fromEntries(FLAGS.map((flag) => [flag, argument])) : PHASES.shadow;
    const output = [];
    const errors = [];
    const queries = [];
    const queryFiles = new Set();
    const apex = [];
    let deployments = 0;
    const runSf = (args, options) => {
        sfInvocation(platform, args, options?.target);
        const command = args.slice(0, 2).join(' ');
        if (command === 'alias list') {
            return { status: 0, result: [{ alias: SCRATCH.alias, value: SCRATCH.username }] };
        }
        if (args.slice(0, 3).join(' ') === 'org list auth') return { status: 0, result: [SCRATCH] };
        assert.equal(args[args.indexOf('--target-org') + 1], SCRATCH.username);
        assert.equal(options.target, SCRATCH.username);
        if (command === 'project deploy') {
            deployments += 1;
            return { status: 0, result: { success: true } };
        }
        if (command === 'apex run') {
            apex.push(fs.readFileSync(args[args.indexOf('--file') + 1], 'utf8'));
            return {
                status: 0,
                result: {
                    success: true,
                    logs: '|USER_DEBUG|[1]|INFO|AAREG_CONTACT_MODEL_RESULT="synthetic-run"'
                }
            };
        }
        assert.equal(command, 'data query');
        const file = args.includes('--file') ? args[args.indexOf('--file') + 1] : null;
        const soql = file ? fs.readFileSync(file, 'utf8') : args[args.indexOf('--query') + 1];
        if (file) queryFiles.add(file);
        if (soql.includes('FROM Organization')) {
            return { status: 0, result: { records: [{ Id: SCRATCH.orgId, IsSandbox: true }] } };
        }
        queries.push(soql);
        if (failQuery && soql.includes(failQuery)) return { status: 1, message: 'Synthetic query failure' };
        if (soql.includes('FROM Feature_Flag__mdt')) {
            return {
                status: 0,
                result: {
                    records: FLAGS.map((flag) => ({
                        DeveloperName: flag,
                        Is_Enabled__c: scopes[flag] === 'all',
                        Required_Custom_Permission__c: null
                    }))
                }
            };
        }
        if (soql.includes('FROM AAREG_Contact_Migration_Run__c')) {
            return {
                status: 0,
                result: {
                    records: [{ Id: 'synthetic-run', Name: 'Synthetic run', Mode__c: 'APPLY', Status__c: 'Completed' }]
                }
            };
        }
        if (soql === 'SELECT COUNT() FROM AAREG_Contact_Point__c') {
            return { status: 0, result: { totalSize: 7 } };
        }
        assert.equal(soql, 'SELECT COUNT() FROM RelatedContact__c WHERE Role__c != null');
        return { status: 0, result: { totalSize: 3 } };
    };
    const exitCode = main({
        mode,
        argument,
        runSf,
        expectedOrgId: SCRATCH.orgId,
        log: (message) => output.push(message),
        logError: (message) => errors.push(message)
    });
    for (const file of queryFiles) assert.equal(fs.existsSync(file), false, 'Temporary queries must be removed');
    return { exitCode, output: output.join('\n'), errors, queries, apex, deployments };
}

for (const platform of ['win32', 'darwin']) {
    for (const mode of ['status', 'phase', 'flags']) {
        test(`${mode} completes the entire status report on ${platform}`, () => {
            const result = runWithFakeSf({
                platform,
                mode,
                argument: mode === 'phase' ? 'shadow' : 'off'
            });
            assert.deepEqual(result.errors, []);
            assert.equal(result.exitCode, 0);
            assert.equal(result.deployments, mode === 'status' ? 0 : 1);
            assert.equal(result.queries.length, 4);
            assert.match(
                result.output,
                new RegExp(`AAREG_ContactModel_ShadowWrite\\s+${mode === 'flags' ? 'off' : 'all'}`)
            );
            assert.match(result.output, /Latest runs:\n  Synthetic run APPLY Completed/);
            assert.match(result.output, /Contact points: 7, participations with role: 3/);
        });
    }

    for (const mode of ['plan', 'apply', 'verify', 'rollback']) {
        test(`${mode} can query migration runs on ${platform}`, () => {
            const result = runWithFakeSf({ platform, mode });
            assert.deepEqual(result.errors, []);
            assert.equal(result.exitCode, 0);
            assert.match(result.output, new RegExp(`Started ${mode.toUpperCase()}: synthetic-run`));
            assert.match(result.output, /Synthetic run APPLY Completed/);
            const source = mode === 'verify' || mode === 'rollback' ? "'synthetic-run'" : 'null';
            assert.ok(result.apex[0].includes(`startRun('${mode.toUpperCase()}', ${source})`));
            assert.equal(result.queries.length, source === 'null' ? 1 : 2);
        });
    }
}

for (const failQuery of ['FROM Feature_Flag__mdt', 'FROM AAREG_Contact_Migration_Run__c', 'Role__c != null']) {
    test(`a failed status query containing ${failQuery} is reported after flag deployment`, () => {
        const result = runWithFakeSf({ mode: 'phase', argument: 'shadow', failQuery });
        assert.equal(result.exitCode, 1);
        assert.equal(result.deployments, 1);
        assert.deepEqual(result.errors, ['FAIL: Query failed: Synthetic query failure']);
        assert.match(result.output, /Contact model flags set to phase "shadow"/);
        assert.doesNotMatch(result.output, /Contact points:/);
    });
}

test('every flag ships disabled in the repository', () => {
    for (const flag of FLAGS) {
        assert.match(source(flag), /<field>Is_Enabled__c<\/field>\s*<value xsi:type="xsd:boolean">false<\/value>/);
    }
});

test('pilot scope enables the flag only for the pilot custom permission', () => {
    const record = flagRecord(source(PILOT_FLAG), 'pilot');
    assert.match(record, /<value xsi:type="xsd:boolean">true<\/value>/);
    assert.match(record, /<value xsi:type="xsd:string">AAREG_ContactModelPilot<\/value>/);
});

test('all scope enables the flag without a required permission', () => {
    const record = flagRecord(source(PILOT_FLAG), 'all');
    assert.match(record, /<value xsi:type="xsd:boolean">true<\/value>/);
    assert.doesNotMatch(record, /AAREG_ContactModelPilot/);
});

test('off scope turns a pilot flag back off', () => {
    const record = flagRecord(flagRecord(source(PILOT_FLAG), 'pilot'), 'off');
    assert.match(record, /<value xsi:type="xsd:boolean">false<\/value>/);
    assert.doesNotMatch(record, /AAREG_ContactModelPilot/);
});

test('rollout phases switch flags on in order and only turn legacy matching off last', () => {
    assert.deepEqual(Object.keys(PHASES), ['dark', 'shadow', 'pilot', 'broad', 'switch']);
    for (const phase of Object.values(PHASES)) {
        assert.deepEqual(Object.keys(phase).sort(), [...FLAGS].sort());
    }
    assert.ok(Object.values(PHASES.dark).every((scope) => scope === 'off'));
    assert.equal(PHASES.shadow.AAREG_ContactModel_Master, 'all');
    assert.equal(PHASES.shadow.AAREG_ContactModel_ShadowWrite, 'all');
    assert.equal(PHASES.shadow.AAREG_ContactModel_OrgSelector, 'off');
    assert.equal(PHASES.shadow.AAREG_ContactModel_ApplicationBasis, 'off');
    assert.equal(PHASES.pilot.AAREG_ContactModel_ContextAddress, 'pilot');
    assert.equal(PHASES.pilot.AAREG_ContactModel_ApplicationBasis, 'pilot');
    assert.equal(PHASES.broad.AAREG_ContactModel_ContextAddress, 'all');
    assert.equal(PHASES.broad.AAREG_ContactModel_ApplicationBasis, 'all');
    for (const phase of ['dark', 'shadow', 'pilot', 'broad']) {
        assert.equal(PHASES[phase].AAREG_ContactModel_LegacyMatchingOff, 'off', phase);
    }
    assert.ok(Object.values(PHASES.switch).every((scope) => scope === 'all'));
});

test('unknown mode or flag scope exits with 2 before calling Salesforce', () => {
    const runSf = () => assert.fail('Salesforce must not be called');
    const errors = [];
    const logError = (message) => errors.push(message);
    assert.equal(main({ mode: 'deploy', runSf, logError }), 2);
    assert.equal(main({ mode: 'flags', argument: 'everyone', runSf, logError }), 2);
    assert.equal(main({ mode: 'phase', argument: 'cleanup', runSf, logError }), 2);
    assert.equal(errors.length, 3);
});

test('authenticated Playwright suite disables tracing and keeps screenshots enabled', () => {
    const config = fs.readFileSync(path.join(__dirname, '../../e2e/contact-model/playwright.config.ts'), 'utf8');
    const traceSettings = [...config.matchAll(/^\s*trace\s*:\s*([^,\n]+),?\s*$/gm)].map((match) => match[1].trim());
    const screenshotSettings = [...config.matchAll(/^\s*screenshot\s*:\s*([^,\n]+),?\s*$/gm)].map((match) =>
        match[1].trim()
    );

    assert.equal(traceSettings.length, 1, 'The authenticated suite must declare one trace setting');
    assert.match(traceSettings[0], /^(['"])off\1$/, 'Authenticated traffic must not be stored in a trace');
    assert.equal(screenshotSettings.length, 1, 'The authenticated suite must declare one screenshot setting');
    assert.match(screenshotSettings[0], /^(['"])on\1$/, 'Existing screenshot evidence must remain enabled');
});

function assertProtectedContactModelPanel(page) {
    const components = [...page.matchAll(/<componentInstance>([\s\S]*?)<\/componentInstance>/g)].map(
        (match) => match[1]
    );
    const panel = components.find((component) =>
        component.includes('<componentName>aaregContactModelPanel</componentName>')
    );
    assert.ok(panel, 'The contact model panel must be present');
    assert.match(panel, /<booleanFilter>1 OR 2<\/booleanFilter>/);
    for (const permission of ['AAREG_ContactModelPilot', 'AAREG_ContactModelMigrate']) {
        assert.match(
            panel,
            new RegExp(
                `<leftValue>\\{!\\$Permission\\.CustomPermission\\.${permission}\\}</leftValue>\\s*` +
                    '<operator>EQUAL</operator>\\s*<rightValue>true</rightValue>'
            )
        );
    }
}

test('the application app opens the tailored Account and Contact pages', () => {
    const app = fs.readFileSync(
        path.join(__dirname, '../../force-app/main/default/applications/AAREG_application.app-meta.xml'),
        'utf8'
    );
    assert.match(app, /<tabs>standard-Account<\/tabs>/);
    assert.match(app, /<tabs>standard-Contact<\/tabs>/);
    assert.match(app, /<tabs>Application__c<\/tabs>\s*<tabs>Access_Request__c<\/tabs>/);
    const overrides = [...app.matchAll(/<actionOverrides>([\s\S]*?)<\/actionOverrides>/g)].map((match) => match[1]);
    const contactOverrides = overrides.filter(
        (override) =>
            override.includes('<actionName>View</actionName>') &&
            override.includes('<content>AAREG_Contact_Record_Page</content>') &&
            override.includes('<pageOrSobjectType>Contact</pageOrSobjectType>')
    );
    assert.ok(contactOverrides.some((override) => override.includes('<formFactor>Large</formFactor>')));
    assert.ok(!contactOverrides.some((override) => override.includes('<formFactor>Small</formFactor>')));
});

test('the Account page shows access requests without removing its protected contact model panel', () => {
    const page = fs.readFileSync(
        path.join(
            __dirname,
            '../../force-app/main/default/flexipages/AAREG_Account_Record_Page_Layout.flexipage-meta.xml'
        ),
        'utf8'
    );
    assert.match(page, /<name>relatedListApiName<\/name>\s*<value>Access_Requests__r<\/value>/);
    assert.match(page, /<name>sortFieldAlias<\/name>\s*<value>__DEFAULT__<\/value>/);
    assert.match(page, /<name>sortFieldOrder<\/name>\s*<value>Default<\/value>/);
    assertProtectedContactModelPanel(page);
});

test('the Contact page shows contact model data only through the protected panel', () => {
    const page = fs.readFileSync(
        path.join(__dirname, '../../force-app/main/default/flexipages/AAREG_Contact_Record_Page.flexipage-meta.xml'),
        'utf8'
    );
    assert.match(page, /<sobjectType>Contact<\/sobjectType>/);
    assertProtectedContactModelPanel(page);
    assert.doesNotMatch(page, /<value>(AAREG_Contact_Points__r|AAREG_Participations__r|RelatedAccountList)<\/value>/);
    assert.doesNotMatch(page, /<componentName>force:relatedListContainer<\/componentName>/);
    const relatedLists = [...page.matchAll(/<name>relatedListApiName<\/name>\s*<value>([^<]+)<\/value>/g)].map(
        (match) => match[1]
    );
    assert.deepEqual(relatedLists.sort(), [
        'ActivityHistories',
        'CampaignMembers',
        'Cases',
        'CombinedAttachments',
        'OpenActivities',
        'Opportunities'
    ]);
});

test('the Contact page offers a limited direct-links panel only without pilot or migration access', () => {
    const page = fs.readFileSync(
        path.join(__dirname, '../../force-app/main/default/flexipages/AAREG_Contact_Record_Page.flexipage-meta.xml'),
        'utf8'
    );
    const components = [...page.matchAll(/<componentInstance>([\s\S]*?)<\/componentInstance>/g)].map(
        (match) => match[1]
    );
    const panel = components.find((component) =>
        /<name>directLinksOnly<\/name>\s*<value>true<\/value>/.test(component)
    );
    assert.ok(panel, 'The limited panel must be present');
    assert.match(panel, /<componentName>aaregContactModelPanel<\/componentName>/);
    assert.match(panel, /<booleanFilter>1 AND 2<\/booleanFilter>/);
    for (const permission of ['AAREG_ContactModelPilot', 'AAREG_ContactModelMigrate']) {
        assert.match(
            panel,
            new RegExp(
                `<leftValue>\\{!\\$Permission\\.CustomPermission\\.${permission}\\}</leftValue>\\s*` +
                    '<operator>EQUAL</operator>\\s*<rightValue>false</rightValue>'
            )
        );
    }
});
