import { describe, expect, it, vi } from 'vitest';
import { resolvePackageInstallKey } from '../../src/infrastructure/package-install-key.js';

describe('package installation key resolution', () => {
    it('prefers a non-empty environment value without consulting Keychain', async () => {
        const readKeychain = vi.fn();
        await expect(
            resolvePackageInstallKey({
                environmentVariable: 'PACKAGE_KEY',
                environment: { PACKAGE_KEY: 'environment-key' },
                keychain: { service: 'example' },
                platform: 'darwin',
                readKeychain
            })
        ).resolves.toBe('environment-key');
        expect(readKeychain).not.toHaveBeenCalled();
    });

    it('consults Keychain only when configured and the environment value is empty', async () => {
        const readKeychain = vi.fn().mockResolvedValue('keychain-key');
        await expect(
            resolvePackageInstallKey({
                environmentVariable: 'PACKAGE_KEY',
                environment: { PACKAGE_KEY: '' },
                keychain: { service: 'example', account: 'test-account' },
                platform: 'darwin',
                readKeychain
            })
        ).resolves.toBe('keychain-key');
        expect(readKeychain).toHaveBeenCalledOnce();
        expect(readKeychain).toHaveBeenCalledWith({ service: 'example', account: 'test-account' });
        await expect(
            resolvePackageInstallKey({ environmentVariable: 'PACKAGE_KEY', environment: {}, readKeychain })
        ).resolves.toBeUndefined();
        expect(readKeychain).toHaveBeenCalledOnce();
    });

    it('fails safely on other platforms and suppresses credential-provider diagnostics', async () => {
        const readKeychain = vi.fn().mockRejectedValue(new Error('private provider output'));
        const options = {
            environmentVariable: 'PACKAGE_KEY',
            environment: {},
            keychain: { service: 'example' },
            readKeychain
        };
        await expect(resolvePackageInstallKey({ ...options, platform: 'linux' })).rejects.toThrow('macOS');
        expect(readKeychain).not.toHaveBeenCalled();
        await expect(resolvePackageInstallKey({ ...options, platform: 'darwin' })).rejects.toThrow(
            'Keychain lookup failed'
        );
        await expect(resolvePackageInstallKey({ ...options, platform: 'darwin' })).rejects.not.toThrow(
            'private provider output'
        );
        readKeychain.mockResolvedValue('');
        await expect(resolvePackageInstallKey({ ...options, platform: 'darwin' })).rejects.toThrow(
            'Keychain lookup failed'
        );
    });
});
