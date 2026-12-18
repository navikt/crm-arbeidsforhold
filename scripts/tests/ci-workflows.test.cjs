const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');
const { scratchFingerprint } = require('../ci-scratch-plan.cjs');

const directory = path.resolve(__dirname, '../../.github/workflows');
const readWorkflow = (name) => fs.readFileSync(path.join(directory, name), 'utf8').replace(/\r\n/g, '\n');
const readScript = (name) => fs.readFileSync(path.resolve(__dirname, '..', name), 'utf8').replace(/\r\n/g, '\n');

test('package creation runs on main for metadata and package configuration changes', () => {
    const source = readWorkflow('push_create-package1.yml');
    assert.match(source, /workflow_dispatch:/);
    assert.match(source, /branches:\s*\n\s*- main\b/);
    assert.doesNotMatch(source, /- master\b/);
    for (const file of ['force-app/**', 'sfdx-project.json', '.forceignore']) {
        assert.ok(source.includes(`'${file}'`) || source.includes(`"${file}"`), `Missing package trigger: ${file}`);
    }
});

test('direct dev deployment builds the CLI and verifies its sandbox before updating dependencies', () => {
    const source = readWorkflow('push_deploy-to-dev1.yml');
    assert.match(source, /workflow_dispatch:/);
    assert.doesNotMatch(source, /^\s+push:/m);
    const install = source.indexOf('npm ci --prefix tools/salesforce-project-cli');
    const build = source.indexOf('npm --prefix tools/salesforce-project-cli run build:core');
    const verify = source.indexOf(
        'sf data query --target-org dev --query "SELECT IsSandbox FROM Organization" --json | node scripts/ci-verify-sandbox.cjs'
    );
    const update = source.indexOf(
        'node tools/salesforce-project-cli/dist/cli.js packages update --target-org dev --confirm-mutation "MUTATE packages.update dev"'
    );
    assert.ok(install >= 0 && install < build && build < verify && verify < update);
    assert.doesNotMatch(source, /--skip-version-check/);
    assert.match(source, /PACKAGE_INSTALL_KEY: \$\{\{ secrets\.CRM_PACKAGE_KEY \}\}/);
    assert.match(
        source,
        /sf project deploy start --source-dir force-app --target-org dev --test-level RunLocalTests --wait 60/
    );
    assert.doesNotMatch(source, /\bsfdx\b|sfpowerkit|install-keys|GITHUB_OUTPUT/);
    assert.match(source, /persist-credentials: false/);
    assert.match(source, /node-version: '22'/);
});

test('sandbox verification fails closed for production and invalid Salesforce responses', () => {
    const verifier = path.resolve(__dirname, '../ci-verify-sandbox.cjs');
    const response = (record) => JSON.stringify({ status: 0, result: { totalSize: 1, records: [record] } });
    for (const [input, expected] of [
        [response({ IsSandbox: true }), 0],
        [response({ IsSandbox: false }), 1],
        [response({}), 1],
        [JSON.stringify({ status: 1, result: { totalSize: 1, records: [{ IsSandbox: true }] } }), 1],
        ['not json', 1]
    ]) {
        const result = spawnSync(process.execPath, [verifier], { input, encoding: 'utf8' });
        assert.equal(result.status, expected, `Unexpected verifier result for ${input}`);
    }
});

for (const lineEnding of ['\n', '\r\n']) {
    test(`credential-bearing dev deployment only runs for main with ${JSON.stringify(lineEnding)} line endings`, () => {
        const source = readWorkflow('push_deploy-to-dev1.yml').replace(/\r?\n/g, lineEnding);
        assert.match(source, /deploy-metadata:\r?\n\s+if: github\.ref == 'refs\/heads\/main'\r?\n/);
    });
}

for (const name of ['pull_request-validation1.yml', 'pull_request-lwc-validation.yml']) {
    test(`${name} validates PRs targeting nested branch names too`, () => {
        assert.match(readWorkflow(name), /branches:\s*\n\s*- '\*\*'/);
    });
}

test('PR validation serializes each PR without cancelling an active run and grants only read permissions', () => {
    const source = readWorkflow('pull_request-validation1.yml');
    assert.match(source, /^permissions:\n {4}contents: read\n {4}pull-requests: read\n {4}actions: read$/m);
    assert.match(
        source,
        /^concurrency:\n {4}group: pr-validation-\$\{\{ github\.event\.pull_request\.number \}\}\n {4}cancel-in-progress: false$/m
    );
    assert.match(source, /uses: \.\/\.github\/workflows\/salesforce-validation\.yml/);
    assert.match(source, /CRM_PROD_SFDX_URL: \$\{\{ secrets\.CRM_PROD_SFDX_URL \}\}/);
    assert.match(source, /CRM_PACKAGE_KEY: \$\{\{ secrets\.CRM_PACKAGE_KEY \}\}/);
    assert.doesNotMatch(source, /secrets: inherit/);
});

test('the ci:fresh-org label validates the PR on a new scratch org without unverified runs', () => {
    const caller = readWorkflow('pull_request-validation1.yml');
    assert.match(caller, /types:[\s\S]*?- labeled\n/);
    const labelGate = "(github.event.action != 'labeled' || github.event.label.name == 'ci:fresh-org')";
    for (const job of ['verify-pr', 'run-pr-validation']) {
        assert.ok(jobSection(caller, job).includes(labelGate), job);
    }
    assert.match(
        jobSection(caller, 'run-pr-validation'),
        /with:\n {12}force_fresh: \$\{\{ contains\(github\.event\.pull_request\.labels\.\*\.name, 'ci:fresh-org'\) \}\}/
    );

    const salesforceWorkflow = readWorkflow('salesforce-validation.yml');
    const definition = salesforceWorkflow.slice(0, salesforceWorkflow.indexOf('\njobs:'));
    assert.match(
        definition,
        /inputs:\n {12}force_fresh:\n {16}type: boolean\n {16}required: false\n {16}default: false/
    );
    assert.match(jobSection(salesforceWorkflow, 'salesforce'), /force_fresh: \$\{\{ inputs\.force_fresh \}\}/);
});

test('passes the CI scratch-org auth secret through both reusable workflow boundaries', () => {
    const prValidation = jobSection(readWorkflow('pull_request-validation1.yml'), 'run-pr-validation');
    const salesforceWorkflow = readWorkflow('salesforce-validation.yml');
    const salesforceDefinition = salesforceWorkflow.slice(0, salesforceWorkflow.indexOf('\njobs:'));
    const salesforceCall = jobSection(salesforceWorkflow, 'salesforce');
    const reusableWorkflow = readWorkflow('ci-reusable-scratch-org.yml');
    const reusableDefinition = reusableWorkflow.slice(0, reusableWorkflow.indexOf('\njobs:'));

    assert.match(prValidation, /CI_SCRATCH_ORG_AUTH_URL: \$\{\{ secrets\.CI_SCRATCH_ORG_AUTH_URL \}\}/);
    assert.match(salesforceDefinition, /CI_SCRATCH_ORG_AUTH_URL:\n {16}required: false/);
    assert.match(salesforceCall, /CI_SCRATCH_ORG_AUTH_URL: \$\{\{ secrets\.CI_SCRATCH_ORG_AUTH_URL \}\}/);
    assert.match(reusableDefinition, /CI_SCRATCH_ORG_AUTH_URL:\n {16}required: false/);
});

test('Salesforce validation calls the local workflow only for same-repository Salesforce PRs to main', () => {
    const source = readWorkflow('salesforce-validation.yml');
    assert.match(source, /^permissions:\n {4}contents: read\n {4}pull-requests: read\n {4}actions: read$/m);
    assert.match(source, /workflow_call:\n[\s\S]*?\n {8}secrets:\n {12}CRM_PROD_SFDX_URL:\n {16}required: true/);
    assert.match(source, /CRM_PACKAGE_KEY:\n {16}required: false/);
    assert.match(source, /name: Compile Metadata/);
    assert.match(source, /name: Run Apex Tests/);
    assert.match(source, /name: Validate 85% Code Coverage/);
    assert.doesNotMatch(source, /crm-workflows-base|secrets: inherit/);

    const validation = jobSection(source, 'salesforce');
    assert.match(validation, /needs\.changes\.outputs\.salesforce == 'true'/);
    assert.match(validation, /github\.event\.pull_request\.base\.ref == 'main'/);
    assert.match(validation, /github\.event\.pull_request\.head\.repo\.full_name == github\.repository/);
    assert.match(validation, /uses: \.\/\.github\/workflows\/ci-reusable-scratch-org\.yml/);
    assert.match(validation, /pull_number: \$\{\{ github\.event\.pull_request\.number \}\}/);
    assert.match(validation, /head_sha: \$\{\{ github\.event\.pull_request\.head\.sha \}\}/);
    assert.match(validation, /base_sha: \$\{\{ github\.event\.pull_request\.base\.sha \}\}/);
    assert.match(validation, /merge_sha: \$\{\{ github\.sha \}\}/);
    assert.match(validation, /CRM_PROD_SFDX_URL: \$\{\{ secrets\.CRM_PROD_SFDX_URL \}\}/);
    assert.match(validation, /CRM_PACKAGE_KEY: \$\{\{ secrets\.CRM_PACKAGE_KEY \}\}/);
    assert.doesNotMatch(validation, /secrets: inherit/);

    const compile = stepScript(
        jobSection(source, 'compile'),
        'Require successful or unnecessary Salesforce validation'
    );
    assert.match(compile, /BASE_REF/);
    assert.match(compile, /HEAD_REPOSITORY/);
    assert.match(compile, /BASE_REF.*main/);
    assert.match(compile, /HEAD_REPOSITORY.*REPOSITORY/);
    assert.match(compile, /GITHUB_STEP_SUMMARY/);
    assert.match(compile, /blocked by the Salesforce validation job/i);
    const runGate = (values) =>
        spawnSync('/bin/bash', ['-c', compile], {
            encoding: 'utf8',
            env: {
                ...process.env,
                CHANGES_RESULT: 'success',
                RELEVANT: 'true',
                VALIDATION_RESULT: 'success',
                BASE_REF: 'main',
                HEAD_REPOSITORY: 'example/repository',
                REPOSITORY: 'example/repository',
                ...values,
                GITHUB_STEP_SUMMARY: ''
            }
        });
    if (process.platform !== 'win32') {
        assert.equal(runGate({ RELEVANT: 'false', VALIDATION_RESULT: 'skipped' }).status, 0);
        assert.notEqual(runGate({ BASE_REF: 'release', VALIDATION_RESULT: 'skipped' }).status, 0);
        assert.notEqual(runGate({ HEAD_REPOSITORY: 'contributor/repository', VALIDATION_RESULT: 'skipped' }).status, 0);
    }
    assert.notEqual(runGate({ VALIDATION_RESULT: 'skipped' }).status, 0);
});

test('offline CI runs cross-platform for script changes while every PR runs the workflow contracts', () => {
    const source = readWorkflow('scratch-org-offline.yml');
    for (const pattern of [
        'scripts/*.cjs',
        'scripts/tests/**',
        'tools/salesforce-project-cli/**',
        '.github/workflows/scratch-org-offline.yml'
    ]) {
        assert.ok(source.includes(`'${pattern}'`), pattern);
    }
    assert.match(source, /push:\n {8}branches: \[main\]\n {4}workflow_dispatch:/);
    assert.doesNotMatch(source, /'\.github\/workflows\/\*\*'/);
    assert.match(readWorkflow('pull_request-lwc-validation.yml'), /run: npm run test:node/);
});

test('fast checks always report real outcomes and preserve test failure exits', () => {
    const source = readWorkflow('pull_request-lwc-validation.yml');
    assert.match(source, /id: node-tests[\s\S]*?shell: bash[\s\S]*?npm run test:node.*tee/);
    assert.match(source, /id: install[\s\S]*?shell: bash[\s\S]*?npm ci.*tee/);
    assert.match(source, /id: cli-install[\s\S]*?npm ci --prefix tools\/salesforce-project-cli/);
    assert.match(
        source,
        /id: dependency-tests[\s\S]*?shell: bash[\s\S]*?npm run test:dependency-report -- --reporter=json --outputFile=.*tee/
    );
    assert.match(source, /id: lwc-tests[\s\S]*?shell: bash[\s\S]*?npm run test:unit -- -- --json --outputFile=.*tee/);
    assert.match(source, /id: formatting[\s\S]*?shell: bash[\s\S]*?ci-prettier\.log/);
    assert.match(source, /name: Summarize fast checks\n\s+if: always\(\)/);
    for (const id of ['node-tests', 'cli-install', 'dependency-tests', 'lwc-tests', 'formatting']) {
        assert.ok(source.includes(`steps.${id}.outcome`), id);
    }
    assert.match(source, /node scripts\/ci-fast-check-summary\.cjs/);
    assert.doesNotMatch(source, /continue-on-error/);
});

const workflowNames = () => fs.readdirSync(directory).filter((name) => name.endsWith('.yml'));
const runnerJobs = (source) => {
    const jobs = source.slice(source.indexOf('\njobs:\n') + '\njobs:\n'.length);
    const indent = jobs.match(/^( +)[a-z]/m)[1];
    return jobs
        .split(new RegExp(`\\n(?=${indent}[a-z][a-z0-9_-]*:\\n)`))
        .filter((section) => /\n\s+runs-on:/.test(section));
};

test('every runner job has a timeout so a hung job cannot hold a runner for six hours', () => {
    for (const name of workflowNames()) {
        for (const section of runnerJobs(readWorkflow(name))) {
            assert.match(section, /\n\s+timeout-minutes: \d+\n/, `${name}: ${section.trim().split('\n')[0]}`);
        }
    }
});

test('workflows do not start runners only to print inputs', () => {
    for (const name of workflowNames()) {
        assert.doesNotMatch(readWorkflow(name), /name: Debug Information/, name);
    }
});

test('the broken shared scratch-org helper is removed in favour of the local and CI org flows', () => {
    assert.equal(fs.existsSync(path.join(directory, 'helper_create-scratch-org1.yml')), false);
    assert.equal(fs.existsSync(path.join(directory, 'documentation')), false);
    for (const name of workflowNames()) {
        assert.doesNotMatch(readWorkflow(name), /createScratchOrg\.yml/, name);
    }
});

test('cheap checks cancel superseded runs per PR or branch without cancelling Salesforce validation', () => {
    const newestWins =
        /^concurrency:\n {2,4}group: \S+-\$\{\{ github\.event\.pull_request\.number \|\| github\.ref \}\}\n {2,4}cancel-in-progress: true$/m;
    for (const name of ['pull_request-lwc-validation.yml', 'docs-pages.yml']) {
        assert.match(readWorkflow(name), newestWins, name);
    }
    for (const name of ['pull_request-validation1.yml', 'salesforce-validation.yml', 'ci-reusable-scratch-org.yml']) {
        assert.doesNotMatch(readWorkflow(name), /cancel-in-progress: (true|\$\{\{)/, name);
    }
});

test('offline runs do not cancel earlier runs or queue a replacement', () => {
    const source = readWorkflow('scratch-org-offline.yml');
    assert.doesNotMatch(source.slice(0, source.indexOf('\njobs:')), /^concurrency:/m);
});

test('Linux offline PR tests do not duplicate the required Node contracts while push and manual runs retain them', () => {
    const source = readWorkflow('scratch-org-offline.yml');
    const linux = jobSection(source, 'bash');
    assert.match(linux, /if: github\.event_name != 'pull_request'\n\s+shell: bash\n\s+run: npm run test:node/);
    assert.match(linux, /run: bash bin\/tests\/create-scratch-org\.test\.sh/);
    assert.match(jobSection(source, 'windows'), /npm run test:node.*Tee-Object/);
    assert.ok(source.includes("'package-lock.json'"));
});

test('offline regressions retain Windows, Ubuntu and macOS shell coverage', () => {
    const source = readWorkflow('scratch-org-offline.yml');
    const windows = jobSection(source, 'windows');
    const ubuntu = jobSection(source, 'bash');
    const macos = jobSection(source, 'macos-bash32');
    assert.match(windows, /runs-on: windows-2025/);
    assert.match(windows, /create-scratch-org\.Tests\.ps1 -RequireWindows/);
    assert.match(windows, /post-package-coverage-check\.Tests\.ps1 -RequireWindows/);
    assert.match(ubuntu, /runs-on: ubuntu-24\.04/);
    assert.match(ubuntu, /bash bin\/tests\/create-scratch-org\.test\.sh/);
    assert.match(macos, /runs-on: macos-15/);
    assert.match(macos, /shell: \/bin\/bash -e -o pipefail \{0\}/);
    assert.match(macos, /\/bin\/bash bin\/tests\/create-scratch-org\.test\.sh/);
});

const assertCopilotActions = (source) =>
    assert.deepEqual(
        [...source.matchAll(/^[ \t]*(?:-[ \t]*)?uses:[ \t]+([^\s#]+)/gm)].map(
            (match) => match[1].replace(/^(["'])(.*?)\1$/, '$2').split('@')[0]
        ),
        ['actions/checkout', 'actions/setup-node']
    );

test('Copilot setup rejects additional named and local actions', () => {
    const source = readWorkflow('copilot-setup-steps.yml');
    assertCopilotActions(
        source.replace('- uses: actions/checkout@', '- name: Checkout\n        uses: actions/checkout@')
    );
    for (const step of [
        '      - name: Extra action\n        uses: example/action@v1\n',
        '      - name: Local action\n        uses: ./.github/actions/local\n',
        '      - uses: ./.github/actions/local\n',
        "      - name: Quoted local action\n        uses: './.github/actions/local'\n"
    ]) {
        assert.throws(() => assertCopilotActions(`${source}\n${step}`), assert.AssertionError, step);
    }
});

test('Copilot setup only provides read-only dependency setup', () => {
    const source = readWorkflow('copilot-setup-steps.yml');
    assert.match(source, /^permissions:\n {2}contents: read$/m);
    assert.match(source, /^  copilot-setup-steps:\n    runs-on: ubuntu-latest\n    timeout-minutes: 30/m);
    assert.match(source, /    permissions:\n      contents: read\n/);
    assert.match(source, /node-version: '22'/);
    assert.match(source, /- run: npm ci/);
    assertCopilotActions(source);
    assert.deepEqual(
        [...source.matchAll(/^\s*(?:-\s*)?run: (.*)$/gm)].map((match) => match[1]),
        ['npm ci']
    );
    assert.match(source, /workflow_dispatch:/);
    assert.match(source, /push:\n {4}paths:\n {6}- \.github\/workflows\/copilot-setup-steps\.yml/);
    assert.match(source, /pull_request:\n {4}paths:\n {6}- \.github\/workflows\/copilot-setup-steps\.yml/);
    assert.doesNotMatch(source, /:\s*write\b|\bsecrets:|sf org|sf project|deploy/i);
});

test('post-merge review audit runs per merge with only the permissions it needs', () => {
    const source = readWorkflow('post-merge-review-audit.yml');
    const audit = jobSection(source, 'audit');
    assert.match(source, /push:\n {8}branches: \[main\]/);
    assert.match(source, /workflow_dispatch:\n {8}inputs:\n {12}sha:/);
    assert.match(source, /^permissions:\n {4}contents: read$/m);
    assert.match(source, /cancel-in-progress: false/);
    assert.match(audit, /permissions:\n {12}contents: read\n {12}pull-requests: read\n {12}issues: write\n {8}steps:/);
    assert.match(audit, /run: node scripts\/post-merge-review-audit\.cjs/);
    assert.doesNotMatch(audit, /actions: write|contents: write|pull-requests: write|secrets: inherit/);
});

test('offline jobs always publish summaries and preserve test failures', () => {
    const source = readWorkflow('scratch-org-offline.yml');
    for (const job of ['windows', 'bash', 'macos-bash32']) {
        const section = jobSection(source, job);
        assert.match(section, /name: Summarize offline regression\n\s+if: always\(\)/, job);
        assert.match(section, /node scripts\/ci-offline-summary\.cjs/, job);
        assert.match(section, /steps\.shell-tests\.outcome/, job);
        assert.match(section, /offline-shell\.log/, job);
    }
    assert.match(jobSection(source, 'windows'), /if \(\$LASTEXITCODE -ne 0\) \{ exit \$LASTEXITCODE \}/);
    assert.match(jobSection(source, 'macos-bash32'), /shell: \/bin\/bash -e -o pipefail \{0\}/);
    assert.match(jobSection(source, 'changes'), /name: Summarize offline classification\n\s+if: always\(\)/);
});

test('offline jobs build and test sf-project before launcher contracts', () => {
    const source = readWorkflow('scratch-org-offline.yml');
    for (const job of ['windows', 'bash', 'macos-bash32']) {
        const section = jobSection(source, job);
        const install = section.indexOf('npm --prefix tools/salesforce-project-cli ci');
        const tests = section.indexOf('npm --prefix tools/salesforce-project-cli run check');
        const shellTests = section.indexOf('id: shell-tests');
        assert.ok(install >= 0 && install < tests, `${job}: CLI dependencies installed before tests`);
        assert.ok(tests < shellTests, `${job}: complete CLI checks precede launcher contracts`);
    }
});

test(
    'offline classification summary distinguishes required, unnecessary and unavailable runs',
    { skip: process.platform === 'win32' },
    (t) => {
        const root = fs.mkdtempSync(path.join(os.tmpdir(), 'offline-classification-summary-'));
        t.after(() => fs.rmSync(root, { recursive: true, force: true }));
        const summary = path.join(root, 'summary.md');
        const script = stepScript(
            jobSection(readWorkflow('scratch-org-offline.yml'), 'changes'),
            'Summarize offline classification'
        );
        for (const [required, expected] of [
            ['true', /regression is required/i],
            ['false', /regression jobs are not required/i],
            ['', /classification unavailable/i]
        ]) {
            fs.writeFileSync(summary, '');
            const run = spawnSync('bash', ['-e', '-c', script], {
                encoding: 'utf8',
                env: {
                    ...process.env,
                    GITHUB_STEP_SUMMARY: summary,
                    CHECKOUT_OUTCOME: 'success',
                    CLASSIFY_OUTCOME: required ? 'success' : 'failure',
                    OFFLINE_REQUIRED: required
                }
            });
            assert.equal(run.status, 0, run.stderr);
            assert.match(fs.readFileSync(summary, 'utf8'), expected);
        }
    }
);

test('production deployment waits for local main-only approval and never cancels active deployments', () => {
    const source = readWorkflow('helper_deploy_to_production.yml');
    assert.match(source, /group: crm-arbeidsforhold-production-deploy/);
    assert.match(source, /cancel-in-progress: false/);
    assert.match(source, /queue: max/);
    assert.match(source, /if: github\.ref == 'refs\/heads\/main'/);
    assert.match(source, /environment: production/);
    assert.match(source, /needs: approve-production/);
    assert.match(source, /uses: navikt\/crm-workflows-base\/\.github\/workflows\/deployPackage\.yml@[a-f0-9]{40}/);
    assert.match(source, /PACKAGE_ID: \$\{\{ inputs\.packageId \}\}/);
    assert.doesNotMatch(source, /sf org|sf package|sf project/);
});

test(
    'production deployment rejects malformed package IDs before the shared workflow',
    { skip: process.platform === 'win32' ? 'The workflow runs on Ubuntu with Bash.' : false },
    () => {
        const source = readWorkflow('helper_deploy_to_production.yml');
        const step = source.slice(source.indexOf('- name: Validate package ID format'));
        const script = step.match(/\n {8}run: \|\n((?: {10}.+\n)+)/)?.[1].replace(/^ {10}/gm, '');
        assert.ok(script, 'Missing package ID validation step');

        for (const [packageId, valid] of [
            ['a'.repeat(15), true],
            ['a'.repeat(18), true],
            ['', false],
            ['a'.repeat(14), false],
            ['a'.repeat(16), false],
            ['a'.repeat(19), false],
            ['a'.repeat(14) + ';', false]
        ]) {
            const result = spawnSync('/bin/bash', ['-e', '-c', script], {
                encoding: 'utf8',
                env: { ...process.env, PACKAGE_ID: packageId }
            });
            assert.equal(result.status, valid ? 0 : 1, JSON.stringify(packageId));
        }
    }
);

const reusableWorkflow = () => readWorkflow('ci-reusable-scratch-org.yml');
const jobSection = (workflow, job) => {
    const start = workflow.indexOf(`\n    ${job}:\n`);
    assert.ok(start >= 0, `Missing job ${job}`);
    const next = workflow.slice(start + 1).search(/\n {4}[a-z0-9_-]+:\n/);
    return next < 0 ? workflow.slice(start) : workflow.slice(start, start + 1 + next + 1);
};

test(
    'offline main filtering retains untested tooling across unrelated pushes and fails closed on API errors',
    { skip: process.platform === 'win32' },
    (t) => {
        const root = fs.mkdtempSync(path.join(os.tmpdir(), 'offline-main-changes-'));
        t.after(() => fs.rmSync(root, { recursive: true, force: true }));
        const git = (...args) =>
            require('node:child_process')
                .execFileSync(
                    'git',
                    [
                        '-c',
                        `core.hooksPath=${path.join(root, 'no-hooks')}`,
                        '-c',
                        'user.name=CI',
                        '-c',
                        'user.email=ci@example.invalid',
                        ...args
                    ],
                    { cwd: root, encoding: 'utf8' }
                )
                .trim();
        git('init', '--quiet');
        fs.mkdirSync(path.join(root, 'bin'));
        fs.writeFileSync(path.join(root, 'bin/tool.sh'), 'published');
        git('add', '.');
        git('commit', '--quiet', '-m', 'baseline');
        const baseline = git('rev-parse', 'HEAD');
        fs.writeFileSync(path.join(root, 'bin/tool.sh'), 'untested');
        git('add', '.');
        git('commit', '--quiet', '-m', 'tool');
        const tooling = git('rev-parse', 'HEAD');
        fs.writeFileSync(path.join(root, 'source.cls'), 'unrelated');
        git('add', '.');
        git('commit', '--quiet', '-m', 'source');
        const head = git('rev-parse', 'HEAD');
        const mock = path.join(root, 'gh');
        fs.writeFileSync(mock, '#!/bin/sh\nprintf "%s\\n" "$LAST_SUCCESSFUL_SHA"\n', { mode: 0o755 });
        const script = stepScript(
            jobSection(readWorkflow('scratch-org-offline.yml'), 'changes'),
            'Classify changes since the last successful main run'
        );
        const output = path.join(root, 'output');
        const run = (previous) => {
            fs.writeFileSync(output, '');
            return spawnSync('bash', ['-e', '-o', 'pipefail', '-c', script], {
                cwd: root,
                encoding: 'utf8',
                env: {
                    ...process.env,
                    PATH: `${root}${path.delimiter}${process.env.PATH}`,
                    LAST_SUCCESSFUL_SHA: previous,
                    GITHUB_OUTPUT: output,
                    GITHUB_REPOSITORY: 'example/repository',
                    HEAD_SHA: head,
                    GITHUB_STEP_SUMMARY: ''
                }
            });
        };
        for (const [previous, relevant] of [
            [baseline, true],
            [tooling, false],
            ['', true]
        ]) {
            const result = run(previous);
            assert.equal(result.status, 0, result.stderr);
            assert.equal(fs.readFileSync(output, 'utf8'), `offline=${relevant}\n`);
        }
        fs.writeFileSync(mock, '#!/bin/sh\nexit 1\n');
        assert.notEqual(run(baseline).status, 0);
        assert.equal(fs.readFileSync(output, 'utf8'), '');
    }
);
const stepScript = (section, name) => {
    const start = section.indexOf(`- name: ${name}`);
    assert.ok(start >= 0, `Missing step ${name}`);
    const rest = section.slice(start + 1);
    const end = rest.search(/\n {12}- (name|uses):/);
    const step = end < 0 ? rest : rest.slice(0, end + 1);
    const script = step.match(/\n {14}run: \|\n((?: {18}.*\n)+)/)?.[1].replace(/^ {18}/gm, '');
    assert.ok(script, `Missing script for ${name}`);
    return script;
};

test('the PR pilot is removed and required CI does not call it', () => {
    assert.equal(fs.existsSync(path.join(directory, 'ci-reusable-pr-pilot.yml')), false);
    assert.equal(fs.existsSync(path.resolve(__dirname, '../ci-pr-pilot.cjs')), false);
    for (const name of fs.readdirSync(directory).filter((name) => name.endsWith('.yml'))) {
        assert.doesNotMatch(readWorkflow(name), /ci-reusable-pr-pilot|ci-pr-pilot\.cjs|baseline_run_id/, name);
    }
});

test('only the reusable org job is locked and protected; the new-org job runs without the lock', () => {
    const source = reusableWorkflow();
    const prepare = jobSection(source, 'prepare');
    const reuse = jobSection(source, 'reuse');
    const fresh = jobSection(source, 'fresh');
    assert.doesNotMatch(source.slice(0, source.indexOf('\njobs:')), /concurrency:/);
    assert.match(source, /^permissions:\n {4}contents: read\n {4}pull-requests: read\n {4}actions: read$/m);
    assert.doesNotMatch(source, /pull-requests: write|contents: write|actions: write|secrets: inherit/);
    assert.doesNotMatch(source, /pull_request:|pull_request_target:|repo_only/);
    assert.doesNotMatch(prepare, /environment:|concurrency:|secrets\./);
    assert.match(reuse, /needs: prepare\n {8}if: needs\.prepare\.outputs\.route == 'reuse'/);
    assert.match(reuse, /\n {8}environment: ci-scratch-org\n/);
    assert.match(
        reuse,
        /\n {8}concurrency:\n {12}group: crm-arbeidsforhold-reusable-scratch-org\n {12}cancel-in-progress: false\n {12}queue: max\n/
    );
    assert.match(reuse, /fallback: \$\{\{ steps\.route\.outputs\.fallback \}\}/);
    assert.doesNotMatch(fresh, /environment:|concurrency:|CI_SCRATCH_ORG_AUTH_URL/);
    assert.match(fresh, /needs: \[prepare, reuse\]/);
    assert.match(fresh, /if: >-\n\s+!cancelled\(\) &&\n\s+needs\.prepare\.result == 'success' &&/);
    for (const job of ['reuse', 'fresh']) {
        assert.match(
            stepScript(
                jobSection(source, job),
                job === 'reuse' ? 'List changed Apex sources' : 'Enforce repository Apex coverage in fresh org'
            ),
            /--diff-filter=AMR /
        );
        assert.match(
            stepScript(jobSection(source, job), 'Save minimal PR test and package evidence'),
            /evidence\.json" \$\{changed\[@\]\+"\$\{changed\[@\]\}"\}/
        );
    }
    assert.match(fresh, /needs\.prepare\.outputs\.route == 'fresh' \|\|/);
    assert.match(fresh, /needs\.reuse\.result == 'success' && needs\.reuse\.outputs\.fallback == 'true'/);
    assert.match(
        fresh,
        /- name: Delete one-time scratch org\n {14}if: always\(\) && steps\.create-fresh\.outputs\.created == 'true'/
    );
});

test(
    'one-time scratch org creation and cleanup surface CLI failures',
    { skip: process.platform === 'win32' ? 'The workflow runs on Ubuntu with Bash.' : false },
    (context) => {
        const temporaryDirectory = fs.mkdtempSync(path.join(os.tmpdir(), 'ci-scratch-cleanup-'));
        context.after(() => fs.rmSync(temporaryDirectory, { recursive: true, force: true }));
        const trace = path.join(temporaryDirectory, 'calls');
        fs.writeFileSync(
            path.join(temporaryDirectory, 'sf'),
            '#!/bin/sh\nprintf "%s\\n" "$*" >> "$TEST_TRACE"\nexit "$TEST_EXIT"\n',
            { mode: 0o755 }
        );
        const fresh = jobSection(reusableWorkflow(), 'fresh');
        const create = stepScript(fresh, 'Create one-time scratch org');
        const cleanup = stepScript(fresh, 'Delete one-time scratch org');
        const output = path.join(temporaryDirectory, 'output');
        const requestNames = new Set();

        for (const status of [0, 17]) {
            fs.writeFileSync(trace, '');
            fs.writeFileSync(output, '');
            const env = {
                ...process.env,
                PATH: temporaryDirectory + path.delimiter + process.env.PATH,
                GITHUB_OUTPUT: output,
                TEST_TRACE: trace,
                TEST_EXIT: String(status)
            };
            const creation = spawnSync('/bin/bash', ['-c', create], { encoding: 'utf8', env });
            assert.equal(creation.status, status, creation.stderr);
            assert.equal(fs.readFileSync(output, 'utf8'), status === 0 ? 'created=true\n' : '');
            const createArguments = fs.readFileSync(trace, 'utf8');
            const requestName = createArguments.match(/--name (ci-fresh-[a-f0-9-]{36})\b/)?.[1];
            assert.ok(requestName, 'The creation request must have a unique name');
            assert.ok(!requestNames.has(requestName), 'Creation attempts must use different names');
            requestNames.add(requestName);
            assert.ok(creation.stdout.includes(requestName), 'The request name must be visible to operators');
            if (status !== 0) {
                assert.match(creation.stdout, /::error title=Scratch org creation unconfirmed::/);
                assert.match(creation.stdout, /Dev Hub.*delayed creation/i);
                assert.match(creation.stdout, /authorised operator/i);
            }

            fs.writeFileSync(trace, '');
            const result = spawnSync('/bin/bash', ['-c', cleanup], {
                encoding: 'utf8',
                env
            });
            assert.equal(result.status, status, result.stderr);
            assert.equal(fs.readFileSync(trace, 'utf8'), 'org delete scratch --target-org ci-fresh --no-prompt\n');
        }
    }
);

test('scheduled scratch-org maintenance keeps the validation lock and only notifies owners when replacement is needed', () => {
    const source = readWorkflow('ci-maintain-scratch-org.yml');
    assert.match(source, /schedule:\n {8}- cron: '0 5 \* \* \*'/);
    assert.match(source, /workflow_dispatch:/);
    assert.match(source, /github\.ref == 'refs\/heads\/main'/);
    assert.match(source, /environment: ci-scratch-org/);
    assert.match(
        source,
        /concurrency:\n {12}group: crm-arbeidsforhold-reusable-scratch-org\n {12}cancel-in-progress: false\n {12}queue: max/
    );
    assert.match(source, /^permissions:\n {4}contents: read\n {4}issues: write$/m);
    assert.match(source, /ci-scratch-org-maintenance\.cjs/);
    assert.match(source, /--dev-hub ci-devhub/);
    assert.doesNotMatch(
        source,
        /target-dev-hub|sf org create scratch|sf org delete scratch|show-sfdx-auth-url|HANDOFF_PUBLIC_KEY/
    );
    assert.doesNotMatch(source, /actions: write|contents: write|pull-requests: write|secrets: inherit/);
    assert.match(source, /GITHUB_STEP_SUMMARY/);
    assert.match(source, /Action needed:.*\$reason/);

    const notice = readScript('ci-scratch-org-maintenance.cjs');
    assert.match(notice, /@navikt\/crm-arbeidsforhold-admin/);
    assert.match(notice, /reusable-scratch-org-validation\.md/);
});

test('PR checks run from trusted base scripts before any Salesforce credential is used', () => {
    const source = reusableWorkflow();
    const prepare = jobSection(source, 'prepare');
    const caller = readWorkflow('pull_request-validation1.yml');
    const verify = jobSection(caller, 'verify-pr');
    const validationCall = jobSection(caller, 'run-pr-validation');
    assert.match(verify, /github\.event\.pull_request\.draft == false/);
    assert.match(verify, /github\.event\.pull_request\.base\.ref == 'main'/);
    assert.match(verify, /github\.event\.pull_request\.head\.repo\.full_name == github\.repository/);
    assert.match(verify, /ref: \$\{\{ github\.event\.pull_request\.base\.sha \}\}/);
    assert.match(verify, /MERGE_SHA: \$\{\{ github\.sha \}\}/);
    assert.match(verify, /ci-pr-guard\.cjs" verify-required/);
    assert.match(validationCall, /needs: verify-pr/);
    assert.match(validationCall, /!cancelled\(\)/);
    assert.match(validationCall, /needs\.verify-pr\.result == 'success'/);
    assert.match(validationCall, /needs\.verify-pr\.result == 'skipped'/);

    const order = [
        '- name: Reject unsupported PR source',
        '- name: Checkout trusted workflow scripts',
        'ci-pr-guard.cjs" verify-current',
        'ci-pr-guard.cjs" queue'
    ].map((marker) => prepare.indexOf(marker));
    assert.ok(
        order.every((index, position) => index >= 0 && (position === 0 || index > order[position - 1])),
        order.join()
    );
    assert.doesNotMatch(prepare, /verify-required/);
    assert.match(prepare, /github\.event\.pull_request\.base\.ref != 'main'/);
    assert.match(prepare, /github\.event\.pull_request\.head\.repo\.full_name != github\.repository/);
    for (const job of ['prepare', 'reuse', 'fresh']) {
        assert.match(
            jobSection(source, job),
            /ref: \$\{\{ github\.event_name == 'pull_request' && github\.event\.pull_request\.base\.sha \|\| github\.sha \}\}[\s\S]*?path: trusted/,
            job
        );
    }
    for (const job of ['reuse', 'fresh']) {
        const section = jobSection(source, job);
        const current = section.indexOf('ci-pr-guard.cjs" verify-current');
        const candidate = section.indexOf('path: candidate');
        const snapshot = section.indexOf('ci-pr-guard.cjs" verify-snapshot');
        const devHub = section.indexOf('- name: Authenticate scratch-org Dev Hub');
        assert.ok(current >= 0 && current < candidate && candidate < snapshot && snapshot < devHub, job);
        assert.match(section, /ref: \$\{\{ inputs\.merge_sha \|\| github\.sha \}\}[\s\S]*?path: candidate/);
        assert.match(
            section,
            /\$TRUSTED_ROOT\/tools\/salesforce-project-cli\/dist\/cli\.js" --no-color dependencies check/
        );
    }
});

test(
    'the prepare job chooses a route from force_fresh and the CI org queue',
    { skip: process.platform === 'win32' ? 'The workflow runs on Ubuntu with Bash.' : false },
    (context) => {
        const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'ci-prepare-route-'));
        context.after(() => fs.rmSync(directory, { recursive: true, force: true }));
        const trusted = path.join(directory, 'trusted', 'scripts');
        fs.mkdirSync(trusted, { recursive: true });
        fs.copyFileSync(path.resolve(__dirname, '../ci-pr-guard.cjs'), path.join(trusted, 'ci-pr-guard.cjs'));
        const mock = path.join(directory, 'mock-gh.cjs');
        fs.writeFileSync(
            mock,
            `const child = require('node:child_process');
const original = child.execFileSync;
child.execFileSync = (command, args, options) => {
    if (command !== 'gh') return original(command, args, options);
    if (args[1].includes('/jobs?')) return JSON.stringify([{ jobs: [{ name: 'Validate PR / Validate on reusable org', status: 'waiting' }] }]);
    const status = args[1].includes('status=queued') ? 'queued' : 'in_progress';
    return JSON.stringify([{ workflow_runs: JSON.parse(process.env.MOCK_RUNS).filter((run) => run.status === status) }]);
};`
        );
        const script = stepScript(
            jobSection(reusableWorkflow(), 'prepare'),
            'Choose reusable org or fresh scratch org'
        );
        const output = path.join(directory, 'output');
        const summary = path.join(directory, 'summary');
        const run = (overrides) => {
            fs.writeFileSync(output, '');
            fs.writeFileSync(summary, '');
            const result = spawnSync('/bin/bash', ['-c', script], {
                encoding: 'utf8',
                env: {
                    ...process.env,
                    GITHUB_WORKSPACE: directory,
                    GITHUB_REPOSITORY: 'example/repository',
                    GITHUB_RUN_ID: '99',
                    GITHUB_OUTPUT: output,
                    GITHUB_STEP_SUMMARY: summary,
                    NODE_OPTIONS: `--require=${mock}`,
                    EVENT_NAME: 'pull_request',
                    FORCE_FRESH: 'false',
                    PR_NUMBER: '42',
                    HEAD_REF: 'feature/42',
                    MOCK_RUNS: '[]',
                    ...overrides
                }
            });
            assert.equal(result.status, 0, result.stderr);
            return { result, output: fs.readFileSync(output, 'utf8'), summary: fs.readFileSync(summary, 'utf8') };
        };
        assert.match(run({}).output, /route=reuse\n/);
        const queued = run({
            MOCK_RUNS: JSON.stringify([
                { id: 1, status: 'queued', pull_requests: [{ number: 7 }] },
                { id: 2, status: 'in_progress', pull_requests: [{ number: 8 }] }
            ])
        });
        assert.match(
            queued.output,
            /route=fresh\nreason=2 other PRs are waiting for the CI scratch org\.\nwaiting=2\n/
        );
        assert.match(queued.summary, /🆕 New scratch org/);
        assert.match(run({ FORCE_FRESH: 'true' }).output, /route=fresh\nreason=Fresh-org validation was requested\./);
        const dispatch = run({ EVENT_NAME: 'workflow_dispatch', PR_NUMBER: '', HEAD_REF: '' });
        assert.match(dispatch.output, /route=reuse\n/);
        assert.match(dispatch.summary, /♻️ Reusable CI org/);
    }
);

test('PR-controlled Salesforce output cannot issue GitHub workflow commands', () => {
    const source = reusableWorkflow();
    for (const [job, name] of [
        ['reuse', 'Resolve and validate exact package versions'],
        ['reuse', 'Validate reusable org with tests and coverage'],
        ['fresh', 'Resolve and validate exact package versions for the new org'],
        ['fresh', 'Create one-time scratch org'],
        ['fresh', 'Install the exact validated package plan'],
        ['fresh', 'Deploy source to fresh org'],
        ['fresh', 'Delete one-time scratch org']
    ]) {
        const script = stepScript(jobSection(source, job), name);
        assert.ok(script.indexOf('::stop-commands::$command_token') >= 0, name);
        assert.ok(script.indexOf('::stop-commands::$command_token') < script.indexOf('::$command_token::'), name);
    }
});

test('scratch-org automation builds the trusted TypeScript CLI before recursive dependency checks', () => {
    const maintenance = readWorkflow('ci-maintain-scratch-org.yml');
    const maintainBuild = maintenance.indexOf('- name: Test and build sf-project CLI');
    const maintainAuth = maintenance.indexOf('- name: Authenticate package-plan Dev Hub');
    const maintainCheckStart = maintenance.indexOf('- name: Resolve current package plan');
    const maintainCheckEnd = maintenance.indexOf('- name: Reconcile installed package versions', maintainCheckStart);
    const maintainCheck = maintenance.slice(maintainCheckStart, maintainCheckEnd);
    assert.ok(maintainBuild >= 0 && maintainBuild < maintainAuth);
    assert.match(
        maintenance.slice(maintainBuild, maintainAuth),
        /npm ci[\s\S]*npm run test:core[\s\S]*npm run build:core/
    );
    assert.match(maintainCheck, /tools\/salesforce-project-cli\/dist\/cli\.js --no-color dependencies check/);
    assert.match(maintainCheck, /--include-unreleased --dev-hub ci-devhub/);

    const reusable = reusableWorkflow();
    for (const [job, name] of [
        ['reuse', 'Resolve and validate exact package versions'],
        ['fresh', 'Resolve and validate exact package versions for the new org']
    ]) {
        const section = jobSection(reusable, job);
        const build = section.indexOf('- name: Test and build trusted sf-project CLI');
        const auth = section.indexOf('- name: Authenticate scratch-org Dev Hub');
        const check = stepScript(section, name);
        assert.ok(build >= 0 && build < auth, job);
        assert.match(section.slice(build, auth), /working-directory: trusted\/tools\/salesforce-project-cli/);
        assert.match(section.slice(build, auth), /npm ci[\s\S]*npm run test:core[\s\S]*npm run build:core/);
        assert.match(
            check,
            /if dependency_help="\$\(node "\$TRUSTED_ROOT\/tools\/salesforce-project-cli\/dist\/cli\.js" --no-color dependencies --help 2>\/dev\/null\)"/
        );
        assert.match(check, /grep -Eq .*check/);
        assert.match(check, /else[\s\S]*::notice title=Validation compatibility/);
        assert.match(
            check,
            /node "\$TRUSTED_ROOT\/bin\/package-dependencies\.js" --project-file "\$GITHUB_WORKSPACE\/candidate\/sfdx-project\.json"/
        );
        assert.match(check, /--include-unreleased --dev-hub ci-devhub --plan-file "\$RUNNER_TEMP\/package-plan\.json"/);
        assert.match(check, /--report "\$RUNNER_TEMP\/package-dependencies-report\.md"/);
        assert.match(check, /--project-dir "\$GITHUB_WORKSPACE\/candidate"/);
    }
});

test('criteria sharing rules stay in the auto-deploy source folder', () => {
    const repository = path.resolve(__dirname, '../..');
    for (const objectName of ['Agreement__c', 'Application__c', 'Inquiry__c']) {
        const sourceFile = path.join(
            repository,
            'force-app',
            'internalAdmin',
            'sharingRules',
            `${objectName}.sharingRules-meta.xml`
        );
        const deploymentFile = path.join(
            repository,
            'force-app',
            'unpackagable-with-auto-deploy',
            'sharingRules',
            `${objectName}.sharingRules-meta.xml`
        );
        assert.equal(fs.existsSync(sourceFile), false, `${objectName} must not be under internalAdmin`);
        assert.equal(fs.existsSync(deploymentFile), true, `${objectName} must remain deployable from source`);
    }
});

test('both routes exclude only non-deployable sources before validation', () => {
    const source = reusableWorkflow();
    for (const [job, exclude, validate] of [
        ['reuse', 'Filter sources for reusable-org validation', 'Validate reusable org with tests and coverage'],
        ['fresh', 'Filter sources for fresh-org deployment', 'Deploy source to fresh org']
    ]) {
        const section = jobSection(source, job);
        const script = stepScript(section, exclude);
        for (const directory of ['unpackagable', 'scratch-org']) {
            assert.ok(script.includes(`rm -rf ./force-app/${directory}\n`), `${job}: ${directory}`);
        }
        assert.ok(
            script.includes('rm -rf ./force-app/unpackagable-with-auto-deploy/experiences\n'),
            `${job}: Experience Cloud metadata`
        );
        assert.doesNotMatch(script, /rm -rf \.\/force-app\/unpackagable-with-auto-deploy(?:\s|$)/);
        assert.ok(section.indexOf(`- name: ${exclude}`) < section.indexOf(`- name: ${validate}`), job);
    }
});

test('maintenance always validates recovered package plans without persisting metadata', () => {
    const source = readWorkflow('ci-maintain-scratch-org.yml');
    const smokeStart = source.indexOf('- name: Smoke-test updated registered org');
    const smokeEnd = source.indexOf('- name: Notify repository owners', smokeStart);
    assert.ok(smokeStart >= 0 && smokeEnd > smokeStart);
    const smoke = source.slice(smokeStart, smokeEnd);
    const mappingMarkers = [
        'sf data query --target-org ci-devhub --use-tooling-api',
        'ci-scratch-plan.cjs map-package-ids',
        'sf package installed list --target-org ci-reuse'
    ].map((marker) => source.indexOf(marker));
    assert.ok(
        mappingMarkers.every(
            (index, position) => index >= 0 && (position === 0 || index > mappingMarkers[position - 1])
        ),
        mappingMarkers.join()
    );
    assert.match(source, /SELECT Id, SubscriberPackageId FROM Package2/);
    assert.match(
        source,
        /if: steps\.plan\.outputs\.needs_replacement == 'false' && steps\.reconcile\.outcome == 'success' && steps\.reconcile\.outputs\.needs_replacement == 'false'/
    );
    assert.doesNotMatch(smoke, /packages_changed/);
    assert.match(smoke, /sf project deploy start --dry-run/);
    assert.match(smoke, /--test-level RunSpecifiedTests/);
    assert.match(smoke, /test_arguments\+=\(--tests "\$test_class"\)/);
    assert.match(smoke, /--coverage-formatters json/);
    assert.match(smoke, /ci-scratch-plan\.cjs coverage/);
    assert.doesNotMatch(smoke, /sf apex run test/);
    assert.match(source, /SMOKE_OUTCOME.*steps\.smoke\.outcome/);
});

test('maintenance exposes scratch credentials only to the authentication step', () => {
    const source = readWorkflow('ci-maintain-scratch-org.yml');
    const planStart = source.indexOf('- name: Resolve current package plan');
    const planEnd = source.indexOf('- name: Reconcile installed package versions', planStart);
    assert.ok(planStart >= 0 && planEnd > planStart);
    const secretAssignment = 'CI_SCRATCH_ORG_AUTH_URL: ${{ secrets.CI_SCRATCH_ORG_AUTH_URL }}';
    assert.equal(source.split(secretAssignment).length - 1, 1);
    assert.ok(source.slice(planStart, planEnd).includes(secretAssignment));
});

test(
    'maintenance closes an existing notice only after explicit successful checks',
    { skip: process.platform === 'win32' ? 'The workflow runs on Ubuntu with Bash.' : false },
    (context) => {
        const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'ci-maintenance-notice-'));
        context.after(() => fs.rmSync(directory, { recursive: true, force: true }));
        const node = path.join(directory, 'node');
        fs.writeFileSync(node, '#!/bin/sh\nprintf "%s\\n" "$2" > "$NOTICE_ACTION"\n', { mode: 0o755 });
        const script = stepScript(readWorkflow('ci-maintain-scratch-org.yml'), 'Notify repository owners');
        const normal = {
            INSPECT_OUTCOME: 'success',
            INSPECT_NEEDS_REPLACEMENT: 'false',
            RECONCILE_OUTCOME: 'success',
            RECONCILE_NEEDS_REPLACEMENT: 'false',
            SMOKE_OUTCOME: 'success',
            SMOKE_NEEDS_REPLACEMENT: 'false'
        };
        const cases = [
            [{}, 'resolve'],
            [{ SMOKE_OUTCOME: 'cancelled', SMOKE_NEEDS_REPLACEMENT: '' }, 'ensure'],
            [{ SMOKE_OUTCOME: 'skipped', SMOKE_NEEDS_REPLACEMENT: '' }, 'ensure'],
            [{ RECONCILE_OUTCOME: 'skipped', RECONCILE_NEEDS_REPLACEMENT: '' }, 'ensure'],
            [{ INSPECT_NEEDS_REPLACEMENT: '' }, 'ensure'],
            [{ SMOKE_NEEDS_REPLACEMENT: '' }, 'ensure']
        ];
        for (const [changes, expected] of cases) {
            const actionFile = path.join(directory, 'action');
            const summaryFile = path.join(directory, 'summary');
            fs.writeFileSync(summaryFile, '');
            const result = spawnSync('/bin/bash', ['-c', script], {
                encoding: 'utf8',
                env: {
                    ...process.env,
                    ...normal,
                    ...changes,
                    PATH: `${directory}:${process.env.PATH}`,
                    NOTICE_ACTION: actionFile,
                    GITHUB_STEP_SUMMARY: summaryFile,
                    INSPECT_REASON: '',
                    RECONCILE_REASON: '',
                    SMOKE_REASON: 'Smoke check needs attention.',
                    GITHUB_SERVER_URL: 'https://github.com',
                    GITHUB_REPOSITORY: 'example/repo',
                    GITHUB_RUN_ID: '1'
                }
            });
            assert.equal(result.status, 0, result.stderr);
            assert.equal(fs.readFileSync(actionFile, 'utf8').trim(), expected, JSON.stringify(changes));
            const summary = fs.readFileSync(summaryFile, 'utf8');
            if (expected === 'ensure') {
                assert.match(summary, /\*\*Action needed:\*\*/);
                if (changes.SMOKE_OUTCOME === 'cancelled') {
                    assert.match(summary, /Smoke check needs attention\./);
                }
            } else {
                assert.match(summary, /inspection, package reconciliation and smoke test passed/i);
            }
        }
    }
);

test(
    'both routes run exactly the repository test classes and enforce 85% coverage',
    { skip: process.platform === 'win32' ? 'The workflow runs on Ubuntu with Bash.' : false },
    async (context) => {
        const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'ci-repo-tests-'));
        context.after(() => fs.rmSync(directory, { recursive: true, force: true }));
        const classes = path.join(directory, 'force-app', 'classes');
        fs.mkdirSync(classes, { recursive: true });
        fs.writeFileSync(path.join(classes, 'Service.cls'), 'public class Service {}');
        fs.writeFileSync(
            path.join(classes, 'ServiceTrigger.trigger'),
            'trigger ServiceTrigger on Account (after insert) {}'
        );
        fs.writeFileSync(path.join(classes, 'RepoAlphaTest.cls'), '@IsTest class RepoAlphaTest {}');
        fs.writeFileSync(path.join(classes, 'RepoBetaTest.cls'), '@IsTest class RepoBetaTest {}');
        const trace = path.join(directory, 'sf-args.txt');
        fs.writeFileSync(
            path.join(directory, 'sf'),
            `#!/usr/bin/env node
const fs = require('node:fs');
const args = process.argv.slice(2);
if (
  (args[0] === 'project' && args[1] === 'deploy' && args[2] === 'start') ||
  (args[0] === 'apex' && args[1] === 'run')
) {
  fs.writeFileSync(process.env.TEST_TRACE, args.join('\\n'));
}
const requested = JSON.parse(process.env.TEST_RESPONSE);
if (args[0] === 'project' && args[1] === 'deploy' && args[2] === 'start') {
  process.stdout.write(JSON.stringify({ status: 0, result: { id: '0Af000000000001' } }));
} else if (args[0] === 'project' && args[1] === 'deploy' && args[2] === 'report') {
  const details = requested.result?.details ?? { runTestResult: {} };
  details.runTestResult.numTestsRun ??= '2';
  details.runTestResult.numFailures ??= '0';
  process.stdout.write(JSON.stringify({
    status: 0,
    result: {
      id: '0Af000000000001',
      done: true,
      status: 'Succeeded',
      success: true,
      numberComponentsTotal: 1,
      numberComponentsDeployed: 1,
      numberComponentErrors: 0,
      numberTestsTotal: 2,
      numberTestsCompleted: 2,
      numberTestErrors: 0,
      details
    }
  }));
} else if (args[0] === 'apex' && args[1] === 'run') {
  process.stdout.write(JSON.stringify({ status: 0, result: { testRunId: '707000000000001' } }));
} else if (args[0] === 'data' && args[1] === 'query') {
  process.stdout.write(JSON.stringify({
    status: 0,
    result: {
      records: [{
        Status: 'Completed',
        ClassesCompleted: 2,
        ClassesEnqueued: 2,
        MethodsCompleted: 2,
        MethodsEnqueued: 2,
        MethodsFailed: 0
      }]
    }
  }));
} else if (args.includes('--result-format') && args[args.indexOf('--result-format') + 1] === 'junit') {
  process.stdout.write('<testsuite tests="2" failures="0"/>');
} else {
  process.stdout.write(JSON.stringify({
    status: 0,
    result: {
      summary: { outcome: 'Passed', testsRan: 2, passing: 2, failing: 0, skipped: 0 },
      tests: []
    }
  }));
}
`,
            {
                mode: 0o755
            }
        );
        const source = reusableWorkflow();
        const script = stepScript(jobSection(source, 'reuse'), 'Validate reusable org with tests and coverage');
        const freshScript = stepScript(jobSection(source, 'fresh'), 'Run repository Apex tests in fresh org');
        const freshBashAvailable = spawnSync('bash', ['-c', 'type mapfile >/dev/null 2>&1']).status === 0;
        const runnerSummary = path.join(directory, 'runner-summary.md');
        fs.writeFileSync(runnerSummary, 'existing runner summary\n');
        const env = {
            ...process.env,
            PATH: directory + path.delimiter + process.env.PATH,
            RUNNER_TEMP: directory,
            TRUSTED_ROOT: path.resolve(__dirname, '../..'),
            TEST_TRACE: trace,
            GITHUB_STEP_SUMMARY: runnerSummary
        };
        const run = (coverage = [{ name: 'Service', numLocations: 100, numLocationsNotCovered: 10 }], changed) => {
            fs.writeFileSync(trace, '');
            fs.rmSync(path.join(directory, 'changed-apex.txt'), { force: true });
            if (changed) fs.writeFileSync(path.join(directory, 'changed-apex.txt'), changed);
            const result = spawnSync('/bin/bash', ['-c', script], {
                cwd: directory,
                encoding: 'utf8',
                env: {
                    ...env,
                    GITHUB_STEP_SUMMARY: '',
                    TEST_RESPONSE: JSON.stringify({
                        result: { details: { runTestResult: { codeCoverage: coverage } } }
                    })
                }
            });
            return { result, args: fs.readFileSync(trace, 'utf8').trim().split('\n') };
        };
        const runFresh = () => {
            fs.writeFileSync(trace, '');
            const result = spawnSync('bash', ['-c', freshScript], {
                cwd: directory,
                encoding: 'utf8',
                env: { ...env, GITHUB_STEP_SUMMARY: '', TEST_RESPONSE: '{}' }
            });
            return { result, args: fs.readFileSync(trace, 'utf8').trim().split('\n') };
        };
        const namesFromArgs = (args) =>
            args.flatMap((argument, index) => (argument === '--tests' ? [args[index + 1]] : []));

        const selected = run();
        assert.equal(selected.result.status, 0, selected.result.stderr);
        assert.equal(selected.args[selected.args.indexOf('--test-level') + 1], 'RunSpecifiedTests');
        assert.deepEqual(namesFromArgs(selected.args), ['RepoAlphaTest', 'RepoBetaTest']);
        assert.ok(selected.args.includes('--dry-run'));
        assert.equal(fs.readFileSync(runnerSummary, 'utf8'), 'existing runner summary\n');
        await context.test(
            'the new-org route receives the same repository classes',
            { skip: freshBashAvailable ? false : 'The Ubuntu workflow requires Bash 4 or newer.' },
            () => {
                const fresh = runFresh();
                assert.equal(fresh.result.status, 0, fresh.result.stderr);
                assert.deepEqual(namesFromArgs(fresh.args), namesFromArgs(selected.args));
            }
        );

        assert.equal(run([{ name: 'Service', numLocations: 100, numLocationsNotCovered: 15 }]).result.status, 0);
        const lowCoverage = run([{ name: 'Service', numLocations: 100, numLocationsNotCovered: 16 }]);
        assert.notEqual(lowCoverage.result.status, 0);
        assert.match(lowCoverage.result.stderr, /84\.00% is below 85%/);
        const lowTrigger = run([
            { name: 'Service', numLocations: 100, numLocationsNotCovered: 10 },
            { name: 'ServiceTrigger', numLocations: 100, numLocationsNotCovered: 100 }
        ]);
        assert.notEqual(lowTrigger.result.status, 0);
        assert.match(lowTrigger.result.stderr, /45\.00% is below 85%/);

        fs.writeFileSync(
            path.join(classes, 'NewService.cls'),
            'public class NewService {\n' + '    x = 1;\n'.repeat(20) + '}'
        );
        const uncovered = run(
            [{ name: 'Service', numLocations: 100, numLocationsNotCovered: 10 }],
            'force-app/classes/NewService.cls\n'
        );
        assert.notEqual(uncovered.result.status, 0);
        assert.match(uncovered.result.stderr, /ingen dekningsdata: force-app\/classes\/NewService\.cls/);
        assert.match(uncovered.result.stderr, /75\.00% is below 85%/);
        fs.unlinkSync(path.join(classes, 'NewService.cls'));

        fs.unlinkSync(path.join(classes, 'RepoAlphaTest.cls'));
        fs.unlinkSync(path.join(classes, 'RepoBetaTest.cls'));
        const empty = run();
        assert.notEqual(empty.result.status, 0);
        assert.match(empty.result.stderr, /no repository apex test classes/i);
        assert.equal(fs.readFileSync(trace, 'utf8'), '');
        await context.test(
            'the new-org route also fails when no repository tests are found',
            { skip: freshBashAvailable ? false : 'The Ubuntu workflow requires Bash 4 or newer.' },
            () => {
                const emptyFresh = runFresh();
                assert.notEqual(emptyFresh.result.status, 0);
                assert.match(emptyFresh.result.stderr, /no repository apex test classes/i);
                assert.equal(fs.readFileSync(trace, 'utf8'), '');
            }
        );
    }
);

test('validation streams Salesforce progress and always creates sanitized reports', () => {
    const source = reusableWorkflow();
    const reuse = jobSection(source, 'reuse');
    const fresh = jobSection(source, 'fresh');
    const reuseValidation = stepScript(reuse, 'Validate reusable org with tests and coverage');
    assert.match(
        reuseValidation,
        /if \[\[ -f "\$TRUSTED_ROOT\/scripts\/ci-salesforce-progress\.cjs" \]\]; then[\s\S]*ci-salesforce-progress\.cjs" deploy[\s\S]*--poll-seconds 30[\s\S]*sf project deploy start/
    );
    assert.match(
        reuseValidation,
        /if \(\(status != 0\)\); then\s+if \[\[ -s "\$result_file" \]\]; then\s+node "\$TRUSTED_ROOT\/scripts\/ci-scratch-plan\.cjs" diagnostics deployment "\$result_file" \|\| true\s+fi\s+echo "::\$command_token::"\s+exit "\$status"\s+fi\s+echo "::\$command_token::"/
    );
    assert.match(
        stepScript(fresh, 'Deploy source to fresh org'),
        /if \[\[ -f "\$TRUSTED_ROOT\/scripts\/ci-salesforce-progress\.cjs" \]\]; then[\s\S]*ci-salesforce-progress\.cjs" deploy[\s\S]*--poll-seconds 30[\s\S]*sf project deploy start/
    );
    assert.match(
        stepScript(fresh, 'Run repository Apex tests in fresh org'),
        /if \[\[ -f "\$TRUSTED_ROOT\/scripts\/ci-salesforce-progress\.cjs" \]\]; then[\s\S]*ci-salesforce-progress\.cjs" apex[\s\S]*--poll-seconds 15[\s\S]*sf apex run test/
    );
    for (const job of ['reuse', 'fresh']) {
        const section = jobSection(source, job);
        assert.match(section, /- name: Create Salesforce validation report\n\s+if: always\(\)/);
        assert.match(section, /ci-validation-report\.cjs/);
        assert.match(section, /--summary "\$GITHUB_STEP_SUMMARY"/);
        assert.match(section, /runner\.temp \}\}\/pr-evidence/);
    }
});

test(
    'trusted-main bootstrap validates normally when the progress helper does not exist yet',
    { skip: process.platform === 'win32' ? 'The workflow runs on Ubuntu with Bash.' : false },
    (context) => {
        const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'ci-bootstrap-validation-'));
        context.after(() => fs.rmSync(directory, { recursive: true, force: true }));
        const trusted = path.join(directory, 'trusted');
        const scripts = path.join(trusted, 'scripts');
        const classes = path.join(directory, 'force-app', 'classes');
        fs.mkdirSync(scripts, { recursive: true });
        fs.mkdirSync(classes, { recursive: true });
        fs.copyFileSync(path.resolve(__dirname, '../ci-scratch-plan.cjs'), path.join(scripts, 'ci-scratch-plan.cjs'));
        fs.writeFileSync(path.join(classes, 'Service.cls'), 'public class Service {}');
        fs.writeFileSync(path.join(classes, 'RepoTest.cls'), '@IsTest class RepoTest {}');
        const trace = path.join(directory, 'sf-args.txt');
        fs.writeFileSync(
            path.join(directory, 'sf'),
            '#!/bin/sh\nprintf "%s\\n" "$@" > "$TEST_TRACE"\nprintf "%s" "$TEST_RESPONSE"\n',
            { mode: 0o755 }
        );
        const script = stepScript(
            jobSection(reusableWorkflow(), 'reuse'),
            'Validate reusable org with tests and coverage'
        );
        const result = spawnSync('/bin/bash', ['-c', script], {
            cwd: directory,
            encoding: 'utf8',
            env: {
                ...process.env,
                PATH: directory + path.delimiter + process.env.PATH,
                RUNNER_TEMP: directory,
                TRUSTED_ROOT: trusted,
                TEST_TRACE: trace,
                GITHUB_STEP_SUMMARY: '',
                TEST_RESPONSE: JSON.stringify({
                    status: 0,
                    result: {
                        details: {
                            runTestResult: {
                                numTestsRun: '1',
                                numFailures: '0',
                                codeCoverage: [{ name: 'Service', numLocations: 100, numLocationsNotCovered: 10 }]
                            }
                        }
                    }
                })
            }
        });

        assert.equal(result.status, 0, result.stderr);
        const args = fs.readFileSync(trace, 'utf8').trim().split('\n');
        assert.equal(args[args.indexOf('--wait') + 1], '60');
        assert.ok(args.includes('--dry-run'));
        assert.ok(args.includes('RepoTest'));
        assert.match(result.stdout, /Validation compatibility/);
    }
);

test(
    'reuse validation failures remain failures and cannot trigger the new-org route',
    { skip: process.platform === 'win32' ? 'The workflow runs on Ubuntu with Bash.' : false },
    (context) => {
        const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'ci-reuse-failure-'));
        context.after(() => fs.rmSync(directory, { recursive: true, force: true }));
        const classes = path.join(directory, 'force-app', 'classes');
        fs.mkdirSync(classes, { recursive: true });
        fs.writeFileSync(path.join(classes, 'RepoTest.cls'), '@IsTest class RepoTest {}');
        fs.writeFileSync(
            path.join(directory, 'sf'),
            `#!/usr/bin/env node
const args = process.argv.slice(2);
if (args[0] === 'project' && args[1] === 'deploy' && args[2] === 'start') {
  process.stdout.write(JSON.stringify({ status: 0, result: { id: '0Af000000000001' } }));
} else {
  const requested = JSON.parse(process.env.TEST_RESPONSE);
  process.stdout.write(JSON.stringify({
    status: 1,
    result: {
      id: '0Af000000000001',
      done: true,
      status: 'Failed',
      success: false,
      numberComponentsTotal: 1,
      numberComponentsDeployed: 0,
      numberComponentErrors: 1,
      numberTestsTotal: 1,
      numberTestsCompleted: 0,
      numberTestErrors: 1,
      details: requested.result.details
    }
  }));
  process.exitCode = 19;
}
`,
            { mode: 0o755 }
        );
        const reuse = jobSection(reusableWorkflow(), 'reuse');
        const script = stepScript(reuse, 'Validate reusable org with tests and coverage');
        assert.doesNotMatch(reuse, /continue-on-error/);
        assert.doesNotMatch(script, /fallback|CI_VALIDATION_ROUTE=fresh/);

        for (const { diagnostic, expected } of [
            {
                diagnostic: { componentFailures: [{ problem: 'Metadata compilation failed' }] },
                expected: 'Metadata compilation failed'
            },
            {
                diagnostic: { runTestResult: { failures: [{ message: '::error::Apex test failed' }] } },
                expected: 'Apex test failed'
            },
            {
                diagnostic: {
                    runTestResult: { codeCoverageWarnings: { name: 'Service', message: 'Coverage is 74%' } }
                },
                expected: 'Service: Coverage is 74%'
            },
            {
                diagnostic: {
                    runTestResult: { codeCoverageWarnings: [{ name: 'ServiceTrigger', message: 'Coverage is 50%' }] }
                },
                expected: 'ServiceTrigger: Coverage is 50%'
            }
        ]) {
            const result = spawnSync('/bin/bash', ['-c', script], {
                cwd: directory,
                encoding: 'utf8',
                env: {
                    ...process.env,
                    PATH: directory + path.delimiter + process.env.PATH,
                    RUNNER_TEMP: directory,
                    TRUSTED_ROOT: path.resolve(__dirname, '../..'),
                    GITHUB_STEP_SUMMARY: '',
                    TEST_RESPONSE: JSON.stringify({ result: { details: diagnostic } })
                }
            });
            assert.equal(result.status, 1, result.stderr);
            const token = result.stdout.match(/::stop-commands::([a-f0-9-]+)/)?.[1];
            assert.ok(token);
            assert.ok(result.stdout.includes(`::${token}::`));
            assert.ok(result.stdout.includes(expected), result.stdout);
            assert.doesNotMatch(result.stdout, /::error::Apex test failed/);
        }
    }
);

test('checks active scratch status and matching org identity before querying installed packages', () => {
    const source = stepScript(jobSection(reusableWorkflow(), 'reuse'), 'Check the registered CI org');
    const markers = [
        'sf data query',
        'ci-scratch-plan.cjs" verify-scratch',
        'sf org login sfdx-url --sfdx-url-file "$auth_file" --alias ci-reuse',
        'jq -e --arg expected "$CI_SCRATCH_ORG_ID"',
        'sf package installed list --target-org ci-reuse'
    ].map((marker) => source.indexOf(marker));
    assert.ok(
        markers.every((index, position) => index >= 0 && (position === 0 || index > markers[position - 1])),
        markers.join()
    );
    assert.match(source, /ScratchOrgInfo/);
    assert.match(source, /CI_SCRATCH_ORG_ID.*=~ \^\[a-zA-Z0-9\]/);
});

test(
    'routes the actual reusable-org check safely with a simulated Salesforce CLI',
    { skip: process.platform === 'win32' ? 'The workflow runs on Ubuntu with Bash.' : false },
    (context) => {
        const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'ci-scratch-route-'));
        context.after(() => fs.rmSync(directory, { recursive: true, force: true }));
        for (const subdirectory of ['bin', 'config', 'scripts']) fs.mkdirSync(path.join(directory, subdirectory));

        const projectFile = path.join(directory, 'sfdx-project.json');
        const definitionFile = path.join(directory, 'config/project-scratch-def.json');
        const traceFile = path.join(directory, 'sf-calls.txt');
        const githubEnv = path.join(directory, 'github-env.txt');
        fs.writeFileSync(
            projectFile,
            JSON.stringify({
                sourceApiVersion: '67.0',
                packageDirectories: [{ dependencies: [{ package: 'base' }] }]
            })
        );
        fs.writeFileSync(definitionFile, '{}');
        fs.writeFileSync(
            path.join(directory, 'package-plan.json'),
            JSON.stringify({ base: { SubscriberPackageVersionId: 'planned-version' } })
        );
        fs.copyFileSync(
            path.resolve(__dirname, '../ci-scratch-plan.cjs'),
            path.join(directory, 'scripts/ci-scratch-plan.cjs')
        );
        const cliFile = path.join(directory, 'fake-cli.cjs');
        fs.writeFileSync(
            cliFile,
            `
            const fs = require('node:fs');
            const args = process.argv.slice(2);
            fs.appendFileSync(process.env.TEST_TRACE, args.slice(0, 3).join(' ') + '\\n');
            const scenario = process.env.TEST_SCENARIO;
            if (args[0] === 'data' && args[1] === 'query') {
                if (scenario === 'query-failed') process.exit(1);
                const records = scenario === 'inactive' ? [] : [{
                    ScratchOrg: process.env.CI_SCRATCH_ORG_ID.slice(0, 15),
                    Status: 'Active',
                    ExpirationDate: process.env.CI_SCRATCH_ORG_EXPIRATION
                }];
                console.log(JSON.stringify({ result: { records } }));
            } else if (args[0] === 'org' && args[1] === 'login') {
                process.exit(0);
            } else if (args[0] === 'org' && args[1] === 'display') {
                const id = scenario === 'wrong-org' ? 'B'.repeat(15) + 'XYZ' : process.env.CI_SCRATCH_ORG_ID;
                console.log(JSON.stringify({ result: { id } }));
            } else if (args[0] === 'package' && args[1] === 'installed') {
                const id = scenario === 'old-package' ? 'old-version' : 'planned-version';
                console.log(JSON.stringify({ result: [{ SubscriberPackageVersionId: id }] }));
            } else {
                process.exit(2);
            }
        `
        );
        const quote = (value) => `'${value.replaceAll("'", "'\\''")}'`;
        fs.writeFileSync(
            path.join(directory, 'bin/sf'),
            `#!/bin/sh\nexec ${quote(process.execPath)} ${quote(cliFile)} "$@"\n`,
            { mode: 0o755 }
        );

        const script = stepScript(jobSection(reusableWorkflow(), 'reuse'), 'Check the registered CI org');
        const githubOutput = path.join(directory, 'github-output.txt');
        const all = ['data query', 'org login', 'org display', 'package installed'];
        const scenarios = [
            { name: 'ready', route: 'reuse', calls: all },
            { name: 'inactive', route: 'fresh', calls: ['data query'] },
            { name: 'query-failed', route: 'fresh', calls: ['data query'] },
            { name: 'old-package', route: 'fresh', calls: all },
            {
                name: 'wrong-org',
                route: 'fresh',
                reason: /registration is incomplete/,
                calls: ['data query', 'org login', 'org display']
            },
            { name: 'invalid-id', route: 'fresh', reason: /registration is incomplete/, calls: [] },
            { name: 'unregistered', route: 'fresh', reason: /No CI scratch org is registered/, calls: [] }
        ];
        for (const scenario of scenarios) {
            fs.writeFileSync(traceFile, '');
            fs.writeFileSync(githubEnv, '');
            fs.writeFileSync(githubOutput, '');
            const result = spawnSync('/bin/bash', ['-c', script], {
                cwd: directory,
                encoding: 'utf8',
                env: {
                    ...process.env,
                    PATH: path.join(directory, 'bin') + path.delimiter + process.env.PATH,
                    TRUSTED_ROOT: directory,
                    RUNNER_TEMP: directory,
                    GITHUB_ENV: githubEnv,
                    GITHUB_OUTPUT: githubOutput,
                    GITHUB_STEP_SUMMARY: path.join(directory, 'summary.md'),
                    TEST_TRACE: traceFile,
                    TEST_SCENARIO: scenario.name,
                    CI_SCRATCH_ORG_AUTH_URL: scenario.name === 'unregistered' ? '' : 'placeholder',
                    CI_SCRATCH_ORG_ID:
                        scenario.name === 'invalid-id' ? "invalid' OR Status='Active" : 'A'.repeat(15) + 'XYZ',
                    CI_SCRATCH_ORG_EXPIRATION: '2099-12-01',
                    CI_SCRATCH_ORG_CONFIG_SHA256: scratchFingerprint(projectFile, definitionFile)
                }
            });
            assert.equal(result.status, 0, `${scenario.name}: ${result.stderr}`);
            assert.match(
                fs.readFileSync(githubEnv, 'utf8'),
                new RegExp(`CI_VALIDATION_ROUTE=${scenario.route}`),
                scenario.name
            );
            const output = fs.readFileSync(githubOutput, 'utf8');
            assert.match(output, new RegExp(`fallback=${scenario.route === 'fresh'}`), scenario.name);
            if (scenario.reason) assert.match(output, scenario.reason, scenario.name);
            const calls = fs.readFileSync(traceFile, 'utf8').trim();
            assert.deepEqual(
                calls ? calls.split('\n').map((line) => line.split(' ').slice(0, 2).join(' ')) : [],
                scenario.calls,
                scenario.name
            );
            assert.equal(fs.existsSync(path.join(directory, 'reuse-auth.txt')), false, scenario.name);
        }
    }
);

test('promotion helper uses the local reusable workflow', () => {
    const caller = readWorkflow('helper_promotion1.yml');
    assert.match(caller, /uses: \.\/\.github\/workflows\/package-promotion\.yml/);
    assert.match(caller, /packageId: \$\{\{ inputs\.packageId \}\}/);
    assert.match(caller, /comment: \$\{\{ inputs\.comment \}\}/);
    assert.match(caller, /if: github\.ref == 'refs\/heads\/main'/);
    assert.match(
        caller,
        /run-package-promotion:[\s\S]*?permissions:\s*\n\s+contents: write\s*\n\s+pull-requests: write\s*\n\s+actions: write/
    );
    assert.match(caller, /CRM_PROD_SFDX_URL: \$\{\{ secrets\.CRM_PROD_SFDX_URL \}\}/);
    assert.match(caller, /CRM_PREPROD_SFDX_URL: \$\{\{ secrets\.CRM_PREPROD_SFDX_URL \}\}/);
    assert.match(caller, /CRM_UAT_SFDX_URL: \$\{\{ secrets\.CRM_UAT_SFDX_URL \}\}/);
    assert.match(caller, /CRM_PACKAGE_KEY: \$\{\{ secrets\.CRM_PACKAGE_KEY \}\}/);
    assert.doesNotMatch(caller, /secrets: inherit|CRM_DEPLOYMENT_PAT/);
    assert.doesNotMatch(caller, /crm-workflows-base\/\.github\/workflows\/packagePromotion\.yml/);

    const promotion = readWorkflow('package-promotion.yml');
    assert.match(promotion, /workflow_call:/);
    assert.match(promotion, /validate-inputs:[\s\S]*?PACKAGE_ID: \$\{\{ inputs\.packageId \}\}/);
    assert.match(promotion, /\[\[ ! "\$PACKAGE_ID" =~ \^\(\[A-Za-z0-9\]\{15\}\|\[A-Za-z0-9\]\{18\}\)\$ \]\]/);
    assert.match(
        promotion,
        /install-package-preprod:[\s\S]*?needs: \[validate-inputs\][\s\S]*?uses: \.\/\.github\/workflows\/package-install\.yml/
    );
    assert.match(
        promotion,
        /install-package-uat:[\s\S]*?needs: \[validate-inputs\][\s\S]*?uses: \.\/\.github\/workflows\/package-install\.yml/
    );
    assert.match(promotion, /promote-package:[\s\S]*?needs: \[validate-inputs, install-package-preprod\]/);
    assert.match(promotion, /promote-package:\n\s+name: [^\n]+\n\s+environment: production\n/);
    assert.match(promotion, /create-release:\n\s+name: [^\n]+\n\s+environment: production\n/);
    assert.match(promotion, /sf package version promote/);
    assert.match(promotion, /packageMinorVersionUpdater@/);
    assert.match(promotion, /create-pull-request@/);
    assert.match(promotion, /gh pr merge .*--auto .*--match-head-commit/);
    assert.match(
        promotion,
        /Wait for version-update PR to merge[\s\S]*?gh pr view[\s\S]*?gh workflow run push_create-package1\.yml --ref "\$dispatch_ref"/
    );
    assert.match(
        promotion,
        /gh pr view .*--json state,mergedAt,headRefOid,mergedBy,mergeCommit[\s\S]*?merged_by=\$\(jq -r '\.mergedBy\.login \/\/ empty'[\s\S]*?if \[\[ "\$merged_by" != "app\/github-actions" && "\$merged_by" != "github-actions\[bot\]" \]\]; then[\s\S]*?gh api "repos\/\$GITHUB_REPOSITORY\/actions\/workflows\/push_create-package1\.yml\/runs\?head_sha=\$merge_sha[\s\S]*?gh workflow run/
    );
    assert.match(promotion, /dispatch_ref="package-create-\$\{GITHUB_RUN_ID\}-\$\{GITHUB_RUN_ATTEMPT\}"/);
    assert.match(
        promotion,
        /gh api -X POST "repos\/\$GITHUB_REPOSITORY\/git\/refs" -f ref="refs\/tags\/\$dispatch_ref" -f sha="\$merge_sha"[\s\S]*?trap cleanup_dispatch_tag EXIT[\s\S]*?gh workflow run push_create-package1\.yml --ref "\$dispatch_ref"/
    );
    assert.match(
        promotion,
        /cleanup_dispatch_tag\(\) \{[\s\S]*?gh api -X DELETE "repos\/\$GITHUB_REPOSITORY\/git\/refs\/tags\/\$dispatch_ref"[\s\S]*?exit "\$dispatch_status"/
    );
    assert.match(
        promotion,
        /push-new-version-number:[\s\S]*?permissions:\s*\n\s+contents: write\s*\n\s+pull-requests: write\s*\n\s+actions: write/
    );
    assert.match(promotion, /create-release:[\s\S]*?softprops\/action-gh-release@/);
    assert.match(promotion, /target_commitish: \$\{\{ github\.sha \}\}/);
    assert.doesNotMatch(promotion, /CRM_DEPLOYMENT_PAT|merge-pull-request-action|--admin/);
    assert.doesNotMatch(
        promotion,
        /navikt\/crm-workflows-base\/.*(?:@master|@main)|(?:actions|peter-evans|metcalfc|softprops)\/.*@(?![a-f0-9]{40}\b)[^\s]+/
    );
    assert.equal(fs.existsSync(path.join(directory, 'promotion-auto-merge.yml')), false);
});

test('bot-merged promotion PRs dispatch the review audit for the exact merge commit', () => {
    const audit = readWorkflow('post-merge-review-audit.yml');
    assert.match(audit, /workflow_dispatch:\s*\n\s+inputs:\s*\n\s+sha:/);
    assert.match(audit, /AUDIT_SHA: \$\{\{ inputs\.sha \|\| github\.sha \}\}/);

    const promotion = readWorkflow('package-promotion.yml');
    assert.match(
        promotion,
        /echo "bot-merge-sha=\$merge_sha" >> "\$GITHUB_OUTPUT"[\s\S]*?gh workflow run push_create-package1\.yml[\s\S]*?if: always\(\) && steps\.wait-for-merge\.outputs\.bot-merge-sha != ''[\s\S]*?gh workflow run post-merge-review-audit\.yml --ref main --repo "\$GITHUB_REPOSITORY" -f sha="\$MERGE_SHA"/
    );
});

test('audit concurrency is keyed by the SHA being audited', () => {
    const audit = readWorkflow('post-merge-review-audit.yml');
    assert.match(audit, /group: post-merge-review-audit-\$\{\{ inputs\.sha \|\| github\.sha \}\}/);
});

test('sandbox installation inherits only its explicitly passed secrets', () => {
    const promotion = readWorkflow('package-promotion.yml');
    for (const [job, allowedSecret, forbiddenSecret] of [
        ['install-package-preprod', 'CRM_PREPROD_SFDX_URL', 'CRM_UAT_SFDX_URL'],
        ['install-package-uat', 'CRM_UAT_SFDX_URL', 'CRM_PREPROD_SFDX_URL']
    ]) {
        const section = promotion.match(new RegExp(`^    ${job}:\\n([\\s\\S]*?)(?=^    [\\w-]+:|$(?![\\s\\S]))`, 'm'));
        assert.ok(section, `Missing ${job}`);
        assert.match(section[1], new RegExp(`${allowedSecret}: \\$\\{\\{ secrets\\.${allowedSecret} \\}\\}`));
        assert.match(section[1], /CRM_PACKAGE_KEY: \$\{\{ secrets\.CRM_PACKAGE_KEY \}\}/);
        assert.doesNotMatch(section[1], new RegExp(`${forbiddenSecret}|CRM_PROD_SFDX_URL|secrets: inherit`));
    }

    const installer = readWorkflow('package-install.yml');
    assert.match(installer, /workflow_call:/);
    assert.match(installer, /CRM_PREPROD_SFDX_URL:\s*\n\s+required: false/);
    assert.match(installer, /CRM_UAT_SFDX_URL:\s*\n\s+required: false/);
    assert.match(installer, /CRM_PACKAGE_KEY:\s*\n\s+required: true/);
    assert.doesNotMatch(installer, /CRM_PROD_SFDX_URL|CRM_DEPLOYMENT_PAT/);
    assert.match(installer, /uses: navikt\/crm-workflows-base\/\.github\/workflows\/deployPackage\.yml@[a-f0-9]{40}/);
    assert.match(installer, /secrets: inherit/);
});

for (const name of fs.readdirSync(directory).filter((name) => name.endsWith('.yml'))) {
    test(`${name} declares token permissions and pins external actions`, () => {
        const source = readWorkflow(name);
        assert.match(source, /^permissions:\s*\n\s+contents: read\b/m);
        for (const [, reference] of source.matchAll(/\buses: ([^\s]+)/g)) {
            if (!reference.startsWith('./')) {
                assert.match(reference, /@[a-f0-9]{40}$/, reference);
            }
        }
    });

    test(`${name} does not interpolate inputs or actors directly into shell scripts`, () => {
        const source = readWorkflow(name);
        assert.doesNotMatch(source, /(?:echo|run:).*\$\{\{\s*(?:inputs\.|github\.event\.inputs\.|github\.actor)/);
    });
}
