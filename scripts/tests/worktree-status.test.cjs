'use strict';

const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');
const { getWorktreeReport, parseWorktrees } = require('../worktree-status.cjs');

function fixture(t) {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'worktree-status-'));
    t.after(() => fs.rmSync(root, { recursive: true, force: true }));
    const git = (...args) =>
        execFileSync('git', args, {
            cwd: root,
            encoding: 'utf8',
            env: { ...process.env, GIT_CONFIG_NOSYSTEM: '1' }
        }).trim();
    git('init', '--quiet', '--initial-branch=main');
    git('config', 'user.name', 'Test');
    git('config', 'user.email', 'test@example.invalid');
    fs.writeFileSync(path.join(root, 'README.md'), 'base');
    git('add', '.');
    git('commit', '--quiet', '-m', 'base');
    return { root, git };
}

test('parses NUL-delimited Git worktree records, including detached and locked worktrees', () => {
    assert.deepEqual(
        parseWorktrees(
            'worktree /repo\0HEAD abc123\0branch refs/heads/main\0\0' +
                'worktree /detached\0HEAD def456\0detached\0locked held by user\0\0'
        ),
        [
            { path: '/repo', head: 'abc123', branch: 'main', detached: false, locked: false },
            { path: '/detached', head: 'def456', branch: null, detached: true, locked: true }
        ]
    );
});

test('reports merged clean worktrees as review candidates but excludes the current and dirty worktrees', (t) => {
    const { root, git } = fixture(t);
    const featurePath = path.join(root, '..', `${path.basename(root)}-feature`);
    t.after(() => fs.rmSync(featurePath, { recursive: true, force: true }));
    git('worktree', 'add', '--quiet', '--detach', featurePath, 'main');
    git('-C', featurePath, 'switch', '--quiet', '-c', 'feature/merged');
    const resolvedFeaturePath = fs.realpathSync(featurePath);

    let report = getWorktreeReport(root);
    let feature = report.worktrees.find((worktree) => fs.realpathSync(worktree.path) === resolvedFeaturePath);
    assert.ok(feature, JSON.stringify(report));
    assert.equal(feature.clean, true);
    assert.equal(feature.merged, true);
    assert.equal(feature.cleanupCandidate, true);
    assert.equal(
        report.worktrees.find((worktree) => fs.realpathSync(worktree.path) === fs.realpathSync(root)).cleanupCandidate,
        false
    );

    fs.writeFileSync(path.join(featurePath, 'untracked.txt'), 'preserve');
    report = getWorktreeReport(root);
    feature = report.worktrees.find((worktree) => fs.realpathSync(worktree.path) === resolvedFeaturePath);
    assert.equal(feature.clean, false);
    assert.equal(feature.cleanupCandidate, false);
});

test('fails explicitly when the requested base reference does not exist', (t) => {
    const { root } = fixture(t);
    assert.throws(() => getWorktreeReport(root, 'missing-base'), /missing-base/);
});
