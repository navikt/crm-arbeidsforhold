'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

function git(args, cwd) {
    const result = spawnSync('git', args, { cwd, encoding: 'utf8' });
    if (result.error) throw result.error;
    return result;
}

function parseWorktrees(output) {
    return output
        .split('\0\0')
        .filter(Boolean)
        .map((record) => {
            const worktree = { path: null, head: null, branch: null, detached: false, locked: false };
            for (const field of record.split('\0').filter(Boolean)) {
                if (field.startsWith('worktree ')) worktree.path = field.slice('worktree '.length);
                else if (field.startsWith('HEAD ')) worktree.head = field.slice('HEAD '.length);
                else if (field.startsWith('branch refs/heads/')) {
                    worktree.branch = field.slice('branch refs/heads/'.length);
                } else if (field === 'detached') worktree.detached = true;
                else if (field === 'locked' || field.startsWith('locked ')) worktree.locked = true;
            }
            return worktree;
        });
}

function resolveBase(root, requestedBase) {
    const candidates = requestedBase ? [requestedBase] : ['origin/main', 'main'];
    for (const candidate of candidates) {
        const result = git(['rev-parse', '--verify', '--end-of-options', `${candidate}^{commit}`], root);
        if (result.status === 0) return candidate;
    }
    if (requestedBase) throw new Error(`Git base reference does not exist: ${requestedBase}`);
    return null;
}

function getWorktreeReport(root = process.cwd(), requestedBase) {
    const worktreeResult = git(['worktree', 'list', '--porcelain', '-z'], root);
    if (worktreeResult.status !== 0) {
        throw new Error(worktreeResult.stderr.trim() || 'Unable to list Git worktrees.');
    }

    const currentRootResult = git(['rev-parse', '--show-toplevel'], root);
    if (currentRootResult.status !== 0) {
        throw new Error(currentRootResult.stderr.trim() || 'Run this command inside a Git repository.');
    }

    const currentRoot = path.resolve(currentRootResult.stdout.trim());
    const baseRef = resolveBase(root, requestedBase);
    const worktrees = parseWorktrees(worktreeResult.stdout).map((worktree) => {
        const exists = Boolean(worktree.path && fs.existsSync(worktree.path));
        const current = exists && path.resolve(worktree.path) === currentRoot;
        let clean = false;
        let merged = false;

        if (exists) {
            const statusResult = git(
                ['-C', worktree.path, 'status', '--porcelain=v1', '--untracked-files=all', '--ignore-submodules'],
                root
            );
            clean = statusResult.status === 0 && statusResult.stdout.length === 0;
        }

        if (exists && baseRef && worktree.head) {
            const ancestry = git(['merge-base', '--is-ancestor', worktree.head, baseRef], root);
            merged = ancestry.status === 0;
        }

        const protectedBranch = worktree.branch === 'main' || worktree.branch === 'master';
        const cleanupCandidate =
            exists &&
            !current &&
            clean &&
            merged &&
            Boolean(baseRef) &&
            Boolean(worktree.branch) &&
            !protectedBranch &&
            !worktree.locked;

        return { ...worktree, exists, current, clean, merged, cleanupCandidate };
    });

    return { baseRef, worktrees };
}

function parseArgs(args) {
    const options = { base: undefined };
    for (let index = 0; index < args.length; index += 1) {
        if (args[index] === '--help' || args[index] === '-h') return { ...options, help: true };
        if (args[index] === '--base' && args[index + 1]) {
            options.base = args[index + 1];
            index += 1;
            continue;
        }
        throw new Error(`Unknown or incomplete argument: ${args[index]}`);
    }
    return options;
}

function printReport(report) {
    console.log(`Git worktree status${report.baseRef ? ` (merged against ${report.baseRef})` : ''}`);
    if (!report.baseRef) {
        console.log('No main branch reference found; merge status and cleanup candidates are unavailable.');
    }

    for (const worktree of report.worktrees) {
        const branch = worktree.branch ?? (worktree.detached ? 'detached HEAD' : 'unknown branch');
        const state = !worktree.exists ? 'missing path' : worktree.clean ? 'clean' : 'has uncommitted changes';
        const mergeState = report.baseRef ? (worktree.merged ? 'merged' : 'not merged') : 'merge status unknown';
        const candidate = worktree.cleanupCandidate
            ? 'potential cleanup candidate — verify PR and owner before removal'
            : 'not a cleanup candidate';
        console.log(`- ${worktree.path} [${branch}; ${state}; ${mergeState}; ${candidate}]`);
    }

    console.log('\nThis report is read-only. It does not remove worktrees or branches.');
}

function main(args = process.argv.slice(2)) {
    const options = parseArgs(args);
    if (options.help) {
        console.log('Usage: npm run worktree:status -- [--base <git-ref>]');
        console.log('Lists worktrees and flags potential cleanup candidates without removing anything.');
        return 0;
    }

    const rootResult = git(['rev-parse', '--show-toplevel'], process.cwd());
    if (rootResult.status !== 0) {
        throw new Error(rootResult.stderr.trim() || 'Run this command inside a Git repository.');
    }

    printReport(getWorktreeReport(rootResult.stdout.trim(), options.base));
    return 0;
}

if (require.main === module) {
    try {
        process.exitCode = main();
    } catch (error) {
        console.error(error instanceof Error ? error.message : String(error));
        process.exitCode = 1;
    }
}

module.exports = { getWorktreeReport, parseArgs, parseWorktrees };
