'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');
const {
    createVerificationPlan,
    getChangedFiles,
    parseArgs,
    summarizeSuccessfulTestOutput
} = require('../verify-changed.cjs');

function fixture(t) {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'verify-changed-'));
    t.after(() => fs.rmSync(root, { recursive: true, force: true }));
    return root;
}

test('collects staged, unstaged, and untracked paths without splitting unusual filenames', (t) => {
    const root = fixture(t);
    const git = (...args) => require('node:child_process').execFileSync('git', args, { cwd: root });
    git('init', '--quiet');
    git('config', 'user.name', 'Test');
    git('config', 'user.email', 'test@example.invalid');
    fs.writeFileSync(path.join(root, 'staged.md'), 'before');
    fs.writeFileSync(path.join(root, 'unstaged.md'), 'before');
    git('add', '.');
    git('commit', '--quiet', '-m', 'base');
    fs.writeFileSync(path.join(root, 'staged.md'), 'staged');
    git('add', 'staged.md');
    fs.writeFileSync(path.join(root, 'unstaged.md'), 'unstaged');
    const unusualFile = process.platform === 'win32' ? 'new file name.md' : 'new file\nname.md';
    fs.writeFileSync(path.join(root, unusualFile), 'new');

    assert.deepEqual(getChangedFiles(root).sort(), [unusualFile, 'staged.md', 'unstaged.md'].sort());
});

test('includes committed changes since an explicit base while retaining worktree changes', (t) => {
    const root = fixture(t);
    const git = (...args) =>
        require('node:child_process').execFileSync('git', args, { cwd: root, encoding: 'utf8' }).trim();
    git('init', '--quiet');
    git('config', 'user.name', 'Test');
    git('config', 'user.email', 'test@example.invalid');
    fs.writeFileSync(path.join(root, 'base.md'), 'base');
    git('add', '.');
    git('commit', '--quiet', '-m', 'base');
    const base = git('rev-parse', 'HEAD');
    git('switch', '--quiet', '-c', 'feature');
    fs.writeFileSync(path.join(root, 'committed.md'), 'committed');
    git('add', '.');
    git('commit', '--quiet', '-m', 'feature');
    fs.writeFileSync(path.join(root, 'unstaged.md'), 'unstaged');

    assert.deepEqual(getChangedFiles(root, base), ['committed.md', 'unstaged.md']);
});

test('accepts only documented CLI options', () => {
    assert.deepEqual(parseArgs(['--base', 'origin/main']), { base: 'origin/main' });
    assert.deepEqual(parseArgs(['--help']), { base: undefined, help: true });
    assert.throws(() => parseArgs(['--base']), /Unknown or incomplete argument/);
});

test('summarizes successful Node test output with pass, fail, and skipped counts', () => {
    const output = ['# tests 548', '# suites 0', '# pass 548', '# fail 0', '# cancelled 0', '# skipped 0'].join('\n');

    assert.equal(summarizeSuccessfulTestOutput(output), 'Node tests: 548 passed, 0 failed, 0 skipped (548 total).');
});

test('summarizes successful Jest output without forwarding verbose runner output', () => {
    const output = [
        'PASS force-app/main/default/lwc/example/__tests__/example.test.js',
        '  verbose test output',
        'Test Suites: 1 passed, 1 total',
        'Tests:       2 passed, 2 total',
        'Snapshots:   0 total',
        'Time:        1.2 s'
    ].join('\n');

    assert.equal(
        summarizeSuccessfulTestOutput(output),
        [
            'Jest:',
            'PASS force-app/main/default/lwc/example/__tests__/example.test.js',
            'Test Suites: 1 passed, 1 total',
            'Tests:       2 passed, 2 total',
            'Snapshots:   0 total',
            'Time:        1.2 s'
        ].join('\n')
    );
});

test('preserves successful output when it has no known test summary format', () => {
    assert.equal(summarizeSuccessfulTestOutput('  custom successful check  \n'), 'custom successful check');
});

test('maps an LWC source change to its colocated Jest test and marks org validation required', (t) => {
    const root = fixture(t);
    const testFile = 'force-app/main/default/lwc/linkPanel/__tests__/linkPanel.test.js';
    const testPath = path.join(root, testFile);
    fs.mkdirSync(path.dirname(testPath), { recursive: true });
    fs.writeFileSync(testPath, '');

    const plan = createVerificationPlan(['force-app/main/default/lwc/linkPanel/linkPanel.js'], root);

    assert.deepEqual(plan.unitTests, [testFile]);
    assert.equal(plan.requiresOrgValidation, true);
    assert.deepEqual(plan.unknownFiles, []);
});

test('requires the full Jest suite when any changed LWC bundle has no colocated test', (t) => {
    const root = fixture(t);
    const testDirectory = path.join(root, 'force-app/main/default/lwc/linkPanel/__tests__');
    fs.mkdirSync(testDirectory, { recursive: true });
    fs.writeFileSync(path.join(testDirectory, 'linkPanel.test.js'), '');

    const plan = createVerificationPlan(
        ['force-app/main/default/lwc/linkPanel/linkPanel.js', 'force-app/main/default/lwc/aareg_modal/aareg_modal.js'],
        root
    );

    assert.equal(plan.requiresAllUnitTests, true);
});

test('classifies documentation, scripts, and E2E changes separately', (t) => {
    const root = fixture(t);
    fs.mkdirSync(path.join(root, 'docs', 'development'), { recursive: true });
    fs.writeFileSync(path.join(root, 'docs', 'development', 'ki-og-agentar.md'), '');
    fs.mkdirSync(path.join(root, 'scripts'), { recursive: true });
    fs.writeFileSync(path.join(root, 'scripts', 'contact-model.cjs'), '');
    const plan = createVerificationPlan(
        ['docs/development/ki-og-agentar.md', 'scripts/contact-model.cjs', 'e2e/contact-model/admin.spec.ts'],
        root
    );

    assert.deepEqual(plan.formatFiles, ['docs/development/ki-og-agentar.md']);
    assert.equal(plan.requiresNodeTests, true);
    assert.equal(plan.requiresDocsValidation, true);
    assert.equal(plan.requiresE2EValidation, true);
    assert.equal(plan.requiresOrgValidation, true);
});

test('does not silently treat an unknown change as validated', () => {
    const plan = createVerificationPlan(['unmapped-file.bin'], process.cwd());

    assert.deepEqual(plan.unknownFiles, ['unmapped-file.bin']);
    assert.equal(plan.hasRunnableChecks, false);
});

test('reports deleted files for classification without passing them to formatters', () => {
    const plan = createVerificationPlan(['docs/deleted.md'], process.cwd());

    assert.deepEqual(plan.formatFiles, []);
    assert.equal(plan.requiresDocsValidation, true);
});
