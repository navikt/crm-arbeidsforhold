'use strict';

const { runSfProcess } = require('./p360-scratch-contract.cjs');
const { ScratchTargetError, verifyScratchTarget } = require('./scratch-target.cjs');
const { createFileQuery } = require('./sf-query-file.cjs');
const { collectPortalContext } = require('../e2e/contact-model/scratch-context.cjs');

// The dev decorator only allows CORS from *.nav.no, localhost and named sandboxes, never from scratch sites.
const DECORATOR_ROUTE = 'https://dekoratoren.ekstern.dev.nav.no/**';
const SCRATCH_SITE_ORIGIN = /^https:\/\/[a-z0-9-]+(?:\.[a-z0-9-]+)*\.scratch\.my\.site\.com$/i;
const DEFAULT_SITE_PATH = '/aaregisteret/s/';

/** Fetches decorator requests outside the browser and lets a scratch Experience Cloud site read the response. */
async function handleDecoratorRoute(route) {
    const request = route.request();
    const headers = request.headers();
    const allowed = SCRATCH_SITE_ORIGIN.test(headers.origin ?? '');
    const cors = allowed
        ? { 'access-control-allow-origin': headers.origin, 'access-control-allow-credentials': 'true', vary: 'Origin' }
        : {};
    if (allowed && request.method() === 'OPTIONS' && headers['access-control-request-method']) {
        await route.fulfill({
            status: 204,
            headers: {
                ...cors,
                'access-control-allow-methods': 'GET,HEAD,OPTIONS,POST,PUT',
                ...(headers['access-control-request-headers']
                    ? { 'access-control-allow-headers': headers['access-control-request-headers'] }
                    : {})
            }
        });
        return;
    }
    try {
        const response = await route.fetch();
        await route.fulfill({ response, headers: { ...response.headers(), ...cors } });
    } catch {
        // The page or test can close while the decorator is still loading.
        await route.abort().catch(() => {});
    }
}

async function installDecoratorRoute(context) {
    await context.route(DECORATOR_ROUTE, handleDecoratorRoute);
}

function portalSwitchUrl(instanceUrl, { orgId, networkId, portalUserId }) {
    const parameters = new URLSearchParams({
        oid: orgId,
        retURL: `/${portalUserId}`,
        sunetworkid: networkId,
        sunetworkuserid: portalUserId
    });
    return `${instanceUrl}/servlet/servlet.su?${parameters}`;
}

function portalSitePath(value) {
    const base = 'https://site.invalid';
    // The browser normalises dot segments, encoded dots and backslashes, so check the normalised path.
    const url = new URL(value ?? DEFAULT_SITE_PATH, base);
    if (url.origin !== base || !url.pathname.startsWith('/aaregisteret/')) {
        throw new ScratchTargetError('STOP: The path must be on the Aa-registeret site, for example /aaregisteret/s/.');
    }
    return `${url.pathname}${url.search}${url.hash}`;
}

// Playwright errors include the navigation URL; the frontdoor query string carries a session.
function failureMessage(error) {
    if (error instanceof ScratchTargetError) {
        return error.message;
    }
    const text = error?.stack ?? String(error);
    return text.replace(/(https?:\/\/[^\s?#"']+)\?[^\s"']*/g, '$1?[redacted]');
}

/** Owns the Chromium lifecycle and closes it when the user closes the window or navigation fails. */
async function openPortalInBrowser(launch, { frontdoor, switchContext, sitePath, log }) {
    const browser = await launch();
    try {
        const disconnected = new Promise((resolve) => browser.on('disconnected', resolve));
        const context = await browser.newContext({ viewport: null, locale: 'nb-NO' });
        await installDecoratorRoute(context);
        const page = await context.newPage();
        await page.goto(frontdoor, { waitUntil: 'domcontentloaded', timeout: 90_000 });
        await page.waitForURL(/\/lightning\//, { timeout: 90_000 });
        await page.goto(portalSwitchUrl(new URL(frontdoor).origin, switchContext));
        await page.waitForURL(/\.site\.com\//, { timeout: 90_000 });
        await page.goto(`${new URL(page.url()).origin}${sitePath}`);

        log('The site is open with the NAV decorator. Close the browser window to finish.');
        await disconnected;
    } finally {
        await browser.close().catch(() => {});
    }
}

/**
 * Opens the Aa-registeret site in the verified scratch org as the seeded portal user, with the NAV decorator.
 * The frontdoor URL contains a session and is never logged.
 */
async function main({ argv = process.argv.slice(2), log = console.log, logError = console.error } = {}) {
    try {
        const sitePath = portalSitePath(argv[0]);
        const { target, runSf: runOnTarget } = verifyScratchTarget(runSfProcess, log);
        const query = createFileQuery(runOnTarget, target);
        const orgId = query('SELECT Id FROM Organization')[0]?.Id;
        const { networkId, portalUserId } = collectPortalContext(query);
        if (!networkId || !portalUserId) {
            throw new ScratchTargetError(
                'STOP: The Aa-registeret site or the seeded portal user is missing. Run the community and altinn-scenario-users post-steps.'
            );
        }

        const opened = runOnTarget(['org', 'open', '--target-org', target, '--url-only', '--json']);
        const frontdoor = opened.result?.url;
        if (opened.status !== 0 || !frontdoor) {
            throw new ScratchTargetError('STOP: Could not create a frontdoor URL for the scratch org.');
        }

        const { chromium } = require('@playwright/test');
        await openPortalInBrowser(() => chromium.launch({ headless: false }), {
            frontdoor,
            switchContext: { orgId, networkId, portalUserId },
            sitePath,
            log
        });
        return 0;
    } catch (error) {
        logError(failureMessage(error));
        return 1;
    }
}

if (require.main === module) {
    main().then((code) => {
        process.exitCode = code;
    });
}

module.exports = {
    DECORATOR_ROUTE,
    failureMessage,
    handleDecoratorRoute,
    installDecoratorRoute,
    main,
    openPortalInBrowser,
    portalSitePath,
    portalSwitchUrl
};
