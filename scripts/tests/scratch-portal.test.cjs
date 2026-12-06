const assert = require('node:assert/strict');
const { test } = require('node:test');
const {
    DECORATOR_ROUTE,
    failureMessage,
    handleDecoratorRoute,
    installDecoratorRoute,
    openPortalInBrowser,
    portalSitePath,
    portalSwitchUrl
} = require('../scratch-portal.cjs');

const SCRATCH_SITE = 'https://agility-nosoftware-6487.scratch.my.site.com';

function fakeRoute({ method = 'GET', origin, requestHeaders = {} } = {}) {
    const calls = { fetched: 0, fulfilled: [] };
    const upstream = { headers: () => ({ 'content-type': 'text/html', vary: 'Origin' }) };
    const route = {
        request: () => ({
            method: () => method,
            headers: () => ({ ...(origin ? { origin } : {}), ...requestHeaders })
        }),
        fetch: async () => {
            calls.fetched += 1;
            return upstream;
        },
        fulfill: async (options) => calls.fulfilled.push(options)
    };
    return { route, calls, upstream };
}

test('the decorator response is readable from a scratch Experience Cloud site', async () => {
    const { route, calls, upstream } = fakeRoute({ origin: SCRATCH_SITE });
    await handleDecoratorRoute(route);

    assert.equal(calls.fetched, 1);
    const [fulfilled] = calls.fulfilled;
    assert.equal(fulfilled.response, upstream);
    assert.equal(fulfilled.headers['access-control-allow-origin'], SCRATCH_SITE);
    assert.equal(fulfilled.headers['access-control-allow-credentials'], 'true');
    assert.equal(fulfilled.headers['content-type'], 'text/html');
});

for (const origin of [undefined, 'https://evil.example', 'https://x.scratch.my.site.com.evil.example']) {
    test(`the decorator response is passed through unchanged for origin ${origin}`, async () => {
        const { route, calls } = fakeRoute({ origin });
        await handleDecoratorRoute(route);

        assert.equal(calls.fetched, 1);
        assert.equal(calls.fulfilled[0].headers['access-control-allow-origin'], undefined);
    });
}

test('a preflight from a scratch site is answered without contacting the decorator', async () => {
    const { route, calls } = fakeRoute({
        method: 'OPTIONS',
        origin: SCRATCH_SITE,
        requestHeaders: { 'access-control-request-method': 'GET', 'access-control-request-headers': 'x-trace' }
    });
    await handleDecoratorRoute(route);

    assert.equal(calls.fetched, 0);
    const [fulfilled] = calls.fulfilled;
    assert.equal(fulfilled.status, 204);
    assert.equal(fulfilled.headers['access-control-allow-origin'], SCRATCH_SITE);
    assert.equal(fulfilled.headers['access-control-allow-headers'], 'x-trace');
});

test('a decorator request that cannot complete is aborted instead of failing the page', async () => {
    const { route, calls } = fakeRoute({ origin: SCRATCH_SITE });
    const aborted = [];
    route.fetch = async () => {
        throw new Error('route.fetch: Test ended.');
    };
    route.abort = async () => {
        aborted.push(true);
        throw new Error('Target closed');
    };

    await handleDecoratorRoute(route);

    assert.equal(aborted.length, 1);
    assert.deepEqual(calls.fulfilled, []);
});

test('the route is limited to the dev decorator host', async () => {
    const routes = [];
    await installDecoratorRoute({ route: async (pattern, handler) => routes.push({ pattern, handler }) });

    assert.deepEqual(
        routes.map(({ pattern }) => pattern),
        [DECORATOR_ROUTE]
    );
    assert.equal(DECORATOR_ROUTE, 'https://dekoratoren.ekstern.dev.nav.no/**');
    assert.equal(routes[0].handler, handleDecoratorRoute);
});

test('the portal switch URL logs in as the seeded portal user', () => {
    const url = new URL(
        portalSwitchUrl('https://example.scratch.my.salesforce.com', {
            orgId: 'org',
            networkId: 'network',
            portalUserId: 'user'
        })
    );

    assert.equal(url.origin + url.pathname, 'https://example.scratch.my.salesforce.com/servlet/servlet.su');
    assert.deepEqual(Object.fromEntries(url.searchParams), {
        oid: 'org',
        retURL: '/user',
        sunetworkid: 'network',
        sunetworkuserid: 'user'
    });
});

test('only paths on the Aa-registeret site can be opened', () => {
    assert.equal(portalSitePath(undefined), '/aaregisteret/s/');
    assert.equal(portalSitePath('/aaregisteret/s/min-profil'), '/aaregisteret/s/min-profil');
    for (const path of [
        'https://evil.example/',
        '//evil.example/aaregisteret/s/',
        '/other/s/',
        '/aaregisteret/../secur/logout.jsp',
        '/aaregisteret/%2e%2e/secur/logout.jsp',
        '/aaregisteret\\..\\secur/logout.jsp'
    ]) {
        assert.throws(() => portalSitePath(path), /STOP/);
    }
});

test('a failed navigation is reported without the session in the frontdoor URL', () => {
    const error = new Error(
        'page.goto: Timeout 90000ms exceeded.\nnavigating to "https://example.scratch.my.salesforce.com/secur/frontdoor.jsp?sid=SECRET_SESSION", waiting until "domcontentloaded"'
    );

    const message = failureMessage(error);

    assert.doesNotMatch(message, /SECRET_SESSION/);
    assert.match(message, /https:\/\/example\.scratch\.my\.salesforce\.com\/secur\/frontdoor\.jsp\?\[redacted\]/);
});

test('the browser is closed when opening the portal fails', async () => {
    let closed = 0;
    const page = {
        goto: async () => {
            throw new Error('navigation failed');
        }
    };
    const browser = {
        newContext: async () => ({ route: async () => {}, newPage: async () => page }),
        on: () => {},
        close: async () => {
            closed += 1;
        }
    };

    await assert.rejects(
        openPortalInBrowser(async () => browser, {
            frontdoor: 'https://example.scratch.my.salesforce.com/secur/frontdoor.jsp?sid=SECRET_SESSION',
            switchContext: { orgId: '00D', networkId: '0DB', portalUserId: '005' },
            sitePath: '/aaregisteret/s/',
            log: () => {}
        }),
        /navigation failed/
    );
    assert.equal(closed, 1);
});
