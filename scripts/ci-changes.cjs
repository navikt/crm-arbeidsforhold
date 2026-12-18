const { execFileSync } = require('node:child_process');
const { appendFileSync } = require('node:fs');
const { isDeepStrictEqual } = require('node:util');

function isPackageVersionOnlyChange(baseProject, headSource) {
    let headProject;
    try {
        headProject = JSON.parse(headSource);
    } catch (error) {
        if (!(error instanceof SyntaxError)) {
            throw error;
        }
        console.warn('Invalid head sfdx-project.json; full validation is required.');
        return false;
    }
    const index = baseProject.packageDirectories.findIndex(
        (directory) => directory.path === 'force-app' && directory.package === 'crm-arbeidsforhold'
    );
    const baseDirectory = baseProject.packageDirectories[index];
    const headDirectory = headProject?.packageDirectories?.[index];
    const versionPattern = /^\d+\.\d+\.\d+\.NEXT$/;
    if (
        !baseDirectory ||
        !headDirectory ||
        typeof baseDirectory.versionNumber !== 'string' ||
        typeof headDirectory.versionNumber !== 'string' ||
        !versionPattern.test(baseDirectory.versionNumber) ||
        !versionPattern.test(headDirectory.versionNumber) ||
        baseDirectory.versionNumber === headDirectory.versionNumber
    ) {
        return false;
    }
    headDirectory.versionNumber = baseDirectory.versionNumber;
    return isDeepStrictEqual(baseProject, headProject);
}

function classifyChanges(files, packageDirectories) {
    if (!Array.isArray(packageDirectories) || packageDirectories.length === 0) {
        throw new Error('Expected non-empty packageDirectories in sfdx-project.json.');
    }
    const packagePaths = packageDirectories.map((directory) => {
        if (typeof directory.path !== 'string' || !directory.path.trim()) {
            throw new Error('Invalid package directory path in sfdx-project.json.');
        }
        return `${directory.path.replace(/\/+$/, '')}/`;
    });
    const sharedFiles = new Set([
        'sfdx-project.json',
        'scripts/ci-changes.cjs',
        'scripts/tests/ci-changes.test.cjs',
        'scripts/ci-pr-guard.cjs',
        'scripts/ci-scratch-plan.cjs',
        'scripts/ci-pr-evidence.cjs',
        'scripts/ci-salesforce-progress.cjs',
        'scripts/ci-credential-redaction.cjs',
        'bin/package-dependencies.js',
        '.github/workflows/pull_request-validation1.yml',
        '.github/workflows/salesforce-validation.yml',
        '.github/workflows/ci-reusable-scratch-org.yml'
    ]);
    const isShared = (file) => sharedFiles.has(file) || packagePaths.some((directory) => file.startsWith(directory));
    const shared = files.some(isShared);
    const salesforceFiles = files.filter((file) => !/\.md$/i.test(file) || /(?:^|\/)staticresources\//i.test(file));
    const lwcFiles = new Set([
        'package.json',
        'package-lock.json',
        'jest.config.js',
        'jest-sa11y-setup.js',
        '.github/workflows/pull_request-lwc-validation.yml'
    ]);
    return {
        salesforce: salesforceFiles.some(
            (file) =>
                isShared(file) ||
                file === '.forceignore' ||
                file.startsWith('config/') ||
                file.startsWith('manifest/') ||
                file.startsWith('scripts/apex/')
        ),
        lwc: shared || files.some((file) => lwcFiles.has(file))
    };
}

if (require.main === module) {
    const [base, head] = process.argv.slice(2);
    if (!base || !head || !process.env.GITHUB_OUTPUT) {
        throw new Error('Usage: node scripts/ci-changes.cjs <base-sha> <head-sha> with GITHUB_OUTPUT set.');
    }
    const files = execFileSync('git', ['diff', '--name-only', '--no-renames', '-z', `${base}...${head}`, '--'], {
        encoding: 'utf8',
        maxBuffer: 64 * 1024 * 1024
    })
        .split('\0')
        .filter(Boolean);
    const baseProject = JSON.parse(execFileSync('git', ['show', `${base}:sfdx-project.json`], { encoding: 'utf8' }));
    const changes = classifyChanges(files, baseProject.packageDirectories);
    const packageVersionOnly =
        files.length === 1 &&
        files[0] === 'sfdx-project.json' &&
        isPackageVersionOnlyChange(
            baseProject,
            execFileSync('git', ['show', `${head}:sfdx-project.json`], { encoding: 'utf8' })
        );
    if (packageVersionOnly) {
        changes.salesforce = false;
    }
    changes.package_version_only = packageVersionOnly;
    const reportFiles = new Set([
        'package.json',
        'package-lock.json',
        'sfdx-project.json',
        'sf-project.config.json',
        'bin/package-dependencies.js',
        'bin/tests/package-dependencies.test.js',
        'scripts/ci-changes.cjs',
        'scripts/tests/ci-changes.test.cjs',
        '.github/workflows/pull_request-lwc-validation.yml'
    ]);
    changes.dependency_report = files.some(
        (file) => reportFiles.has(file) || file.startsWith('tools/salesforce-project-cli/')
    );
    appendFileSync(
        process.env.GITHUB_OUTPUT,
        Object.entries(changes)
            .map(([name, relevant]) => `${name}=${relevant}\n`)
            .join('')
    );
    console.log(`Salesforce validation: ${changes.salesforce}; LWC tests: ${changes.lwc}`);
}

module.exports = { classifyChanges };
