import { execFile } from 'node:child_process';

export interface KeychainLocation {
    service: string;
    account?: string;
}

interface ResolvePackageInstallKeyOptions {
    environmentVariable: string;
    environment: Readonly<Record<string, string | undefined>>;
    keychain?: KeychainLocation;
    platform?: NodeJS.Platform;
    readKeychain?: (location: KeychainLocation) => Promise<string>;
}

function readKeychain(location: KeychainLocation): Promise<string> {
    const arguments_ = ['find-generic-password', '-s', location.service];
    if (location.account !== undefined) arguments_.push('-a', location.account);
    arguments_.push('-w');
    return new Promise((resolve, reject) => {
        execFile('/usr/bin/security', arguments_, { timeout: 30_000, maxBuffer: 64 * 1024 }, (error, stdout) => {
            if (error) {
                reject(new Error('Keychain lookup failed'));
                return;
            }
            resolve(stdout.replace(/\r?\n$/, ''));
        });
    });
}

export async function resolvePackageInstallKey(options: ResolvePackageInstallKeyOptions): Promise<string | undefined> {
    const environmentKey = options.environment[options.environmentVariable];
    if (environmentKey !== undefined && environmentKey.length > 0) return environmentKey;
    if (options.keychain === undefined) return undefined;
    if ((options.platform ?? process.platform) !== 'darwin') {
        throw new Error(`Keychain lookup requires macOS; set ${options.environmentVariable} on this platform.`);
    }

    let key: string;
    try {
        key = await (options.readKeychain ?? readKeychain)(options.keychain);
    } catch {
        throw new Error(`Keychain lookup failed; check the configured entry or set ${options.environmentVariable}.`);
    }
    if (key.length === 0) {
        throw new Error(`Keychain lookup failed; check the configured entry or set ${options.environmentVariable}.`);
    }
    return key;
}
