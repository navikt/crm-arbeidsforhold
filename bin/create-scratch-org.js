const fs = require('node:fs');
const { spawnSync } = require('node:child_process');
const path = require('node:path');

function getLauncher(_platform, forwardedArgs) {
    const packageDirectory = path.resolve(__dirname, '../tools/salesforce-project-cli');
    const builtCli = path.join(packageDirectory, 'dist/cli.js');
    const tsxCli = path.join(packageDirectory, 'node_modules/tsx/dist/cli.mjs');
    const hasBuiltCli = fs.existsSync(builtCli);
    const hasTsx = fs.existsSync(tsxCli);
    const args = hasBuiltCli
        ? [builtCli, 'compat', 'scratch-org', ...forwardedArgs]
        : [tsxCli, path.join(packageDirectory, 'src/cli.ts'), 'compat', 'scratch-org', ...forwardedArgs];
    return {
        command: process.execPath,
        args,
        available: hasBuiltCli || hasTsx
    };
}

function main({
    platform = process.platform,
    forwardedArgs = process.argv.slice(2),
    resolveLauncher = getLauncher,
    spawn = spawnSync,
    writeError = console.error,
    setExitCode = (code) => {
        process.exitCode = code;
    }
} = {}) {
    const launcher = resolveLauncher(platform, forwardedArgs);
    if (!launcher.available) {
        writeError('sf-project is not built. Run npm --prefix tools/salesforce-project-cli run build:core first.');
        setExitCode(127);
        return 127;
    }
    const result = spawn(launcher.command, launcher.args, { stdio: 'inherit' });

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

if (require.main === module) {
    main();
}

module.exports = { getLauncher, main };
