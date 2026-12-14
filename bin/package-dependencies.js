const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

function optionValue(arguments_, option) {
    const index = arguments_.findIndex((argument) => argument === option);
    if (index >= 0) return arguments_[index + 1];
    const inline = arguments_.find((argument) => argument.startsWith(`${option}=`));
    return inline?.slice(option.length + 1);
}

function getLauncher({
    packageDirectory = path.resolve(__dirname, '../tools/salesforce-project-cli'),
    projectDirectory = process.cwd(),
    forwardedArgs = process.argv.slice(2),
    existsSync = fs.existsSync
} = {}) {
    const builtCli = path.join(packageDirectory, 'dist/cli.js');
    const tsxCli = path.join(packageDirectory, 'node_modules/tsx/dist/cli.mjs');
    const projectFile = optionValue(forwardedArgs, '--project-file') ?? 'sfdx-project.json';
    const hasReport = forwardedArgs.some((argument) => argument === '--report' || argument.startsWith('--report='));
    const globalOptions = forwardedArgs.filter((argument) => argument === '--color' || argument === '--no-color');
    const commandOptions = forwardedArgs.filter((argument) => argument !== '--color' && argument !== '--no-color');
    if (!hasReport && !commandOptions.includes('--help')) {
        commandOptions.push(
            '--report',
            path.join(path.dirname(path.resolve(projectDirectory, projectFile)), 'package-dependencies-report.md')
        );
    }

    const cliArguments = [...globalOptions, 'dependencies', 'check', ...commandOptions];
    if (existsSync(builtCli)) {
        return { command: process.execPath, args: [builtCli, ...cliArguments], available: true };
    }
    if (existsSync(tsxCli)) {
        return {
            command: process.execPath,
            args: [tsxCli, path.join(packageDirectory, 'src/cli.ts'), ...cliArguments],
            available: true
        };
    }
    return { command: process.execPath, args: [], available: false };
}

function main({
    packageDirectory,
    projectDirectory = process.cwd(),
    forwardedArgs = process.argv.slice(2),
    existsSync,
    spawn = spawnSync,
    writeError = console.error,
    setExitCode = (code) => {
        process.exitCode = code;
    }
} = {}) {
    const launcher = getLauncher({ packageDirectory, projectDirectory, forwardedArgs, existsSync });
    if (!launcher.available) {
        writeError('sf-project is not built. Run npm --prefix tools/salesforce-project-cli run build:core first.');
        setExitCode(127);
        return 127;
    }
    const result = spawn(launcher.command, launcher.args, { cwd: projectDirectory, stdio: 'inherit' });
    if (result.error) {
        writeError(
            `Unable to start sf-project: ${result.error.message}. Build or install tools/salesforce-project-cli first.`
        );
        setExitCode(1);
        return 1;
    }
    const exitCode = result.status ?? 1;
    setExitCode(exitCode);
    return exitCode;
}

if (require.main === module) main();

module.exports = { getLauncher, main };
