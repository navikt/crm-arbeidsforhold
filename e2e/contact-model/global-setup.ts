import { chromium } from '@playwright/test';
import fs from 'node:fs';
import path from 'node:path';

// eslint-disable-next-line @typescript-eslint/no-require-imports
const { sfInvocation } = require('../../scripts/p360-scratch-contract.cjs');
// eslint-disable-next-line @typescript-eslint/no-require-imports
const { verifyScratchTarget } = require('../../scripts/scratch-target.cjs');
// eslint-disable-next-line @typescript-eslint/no-require-imports
const { createFileQuery } = require('../../scripts/sf-query-file.cjs');
// eslint-disable-next-line @typescript-eslint/no-require-imports
const { collectScratchContext } = require('./scratch-context.cjs');
// eslint-disable-next-line @typescript-eslint/no-require-imports
const { spawnSync } = require('node:child_process');

const AUTH_DIRECTORY = path.join(__dirname, '.auth');

type SfResult = { status: number; result?: any; message?: string };

function runSf(args: string[], options: { target?: string } = {}): SfResult {
    const invocation = sfInvocation(process.platform, args, options.target);
    const result = spawnSync(invocation.command, invocation.args, {
        encoding: 'utf8',
        shell: invocation.shell,
        env: invocation.env,
        maxBuffer: 64 * 1024 * 1024
    });
    const start = (result.stdout ?? '').indexOf('{');
    if (start < 0) {
        throw new Error(`The Salesforce CLI returned no JSON for "sf ${args.slice(0, 2).join(' ')}".`);
    }
    return JSON.parse(result.stdout.slice(start));
}

/**
 * Verifies the scratch target, signs the admin in through frontdoor and stores the record Ids the specs use.
 * The frontdoor URL contains a session and is never logged or written to disk.
 */
export default async function globalSetup(): Promise<void> {
    const { target, runSf: runOnTarget } = verifyScratchTarget(runSf, () => undefined);

    const context = collectScratchContext(createFileQuery(runOnTarget, target));

    // The frontdoor token is short-lived, so create it only after the slow record queries.
    const opened = runOnTarget(['org', 'open', '--target-org', target, '--url-only', '--json']);
    const frontdoor: string | undefined = opened.result?.url;
    if (opened.status !== 0 || !frontdoor) {
        throw new Error('Could not create a frontdoor URL for the scratch org.');
    }
    context.instanceUrl = new URL(frontdoor).origin;

    fs.mkdirSync(AUTH_DIRECTORY, { recursive: true });
    fs.writeFileSync(path.join(AUTH_DIRECTORY, 'context.json'), JSON.stringify(context, null, 2));

    const browser = await chromium.launch();
    try {
        const page = await browser.newPage();
        await page.goto(frontdoor, { waitUntil: 'domcontentloaded', timeout: 90_000 });
        await page.waitForURL(/\/lightning\//, { timeout: 90_000 });
        await page.context().storageState({ path: path.join(AUTH_DIRECTORY, 'admin.json') });
    } finally {
        await browser.close();
    }
}
