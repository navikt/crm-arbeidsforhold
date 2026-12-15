const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const fs = require('node:fs/promises');
const path = require('node:path');
const { chromium } = require('@playwright/test');

const root = path.resolve(process.env.DOCS_SITE_DIR || 'site');
let browser;
let server;
let baseUrl;

before(async () => {
    server = http.createServer(async (request, response) => {
        try {
            const pathname = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
            let file = path.resolve(root, `.${pathname}`);
            if (file !== root && !file.startsWith(`${root}${path.sep}`)) {
                response.writeHead(403).end();
                return;
            }
            if ((await fs.stat(file)).isDirectory()) file = path.join(file, 'index.html');
            const extension = path.extname(file);
            const contentType =
                {
                    '.html': 'text/html',
                    '.js': 'application/javascript',
                    '.css': 'text/css',
                    '.svg': 'image/svg+xml',
                    '.json': 'application/json'
                }[extension] || 'application/octet-stream';
            response.writeHead(200, { 'Content-Type': contentType }).end(await fs.readFile(file));
        } catch (error) {
            response.writeHead(error.code === 'ENOENT' ? 404 : 500).end();
        }
    });
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
    baseUrl = `http://127.0.0.1:${server.address().port}`;
    browser = await chromium.launch({ headless: true });
});

after(async () => {
    if (browser) await browser.close();
    if (server) await new Promise((resolve) => server.close(resolve));
});

for (const pagePath of ['/architecture/pakkeavhengigheiter/', '/architecture/pakkeoversikt.mmd/']) {
    test(`diagrammet kan forstørrast og nullstillast: ${pagePath}`, async () => {
        const page = await browser.newPage();
        try {
            await page.goto(`${baseUrl}${pagePath}`);
            const viewport = page.getByRole('region', { name: /diagram/i }).first();
            const diagram = viewport.locator('svg');
            await diagram.waitFor({ state: 'visible', timeout: 15000 });
            const initialWidth = await diagram.evaluate((element) => element.getBoundingClientRect().width);
            const controls = page.getByRole('group', { name: 'Diagramkontrollar' }).first();
            await controls.getByRole('button', { name: 'Zoom inn' }).focus();
            await page.keyboard.press('Enter');
            const zoomedWidth = await diagram.evaluate((element) => element.getBoundingClientRect().width);
            assert.ok(zoomedWidth > initialWidth);
            await controls.getByRole('button', { name: 'Zoom ut' }).click();
            const reducedWidth = await diagram.evaluate((element) => element.getBoundingClientRect().width);
            assert.ok(reducedWidth < zoomedWidth);
            await controls.getByRole('button', { name: 'Zoom inn' }).click();
            await controls.getByRole('button', { name: 'Nullstill zoom' }).click();
            const resetWidth = await diagram.evaluate((element) => element.getBoundingClientRect().width);
            assert.ok(Math.abs(resetWidth - initialWidth) < 1);
        } finally {
            await page.close();
        }
    });
}

test('frittståande diagram lenkjer til forklaringane', async () => {
    const page = await browser.newPage();
    try {
        await page.goto(`${baseUrl}/architecture/pakkeoversikt.mmd/`);
        await page.getByRole('link', { name: 'Diagramoversikt og forklaringar' }).click();
        assert.equal(new URL(page.url()).pathname, '/diagramoversikt/');
        await page.locator('h1#diagramoversikt').waitFor({ state: 'visible' });
    } finally {
        await page.close();
    }
});

test('mobilvising har zoom og rullbar diagramflate', async () => {
    const page = await browser.newPage({ viewport: { width: 375, height: 812 }, hasTouch: true });
    try {
        await page.goto(`${baseUrl}/architecture/pakkeavhengigheiter/`);
        const viewport = page.getByRole('region', { name: /diagram/i }).first();
        await viewport.locator('svg').waitFor({ state: 'visible', timeout: 15000 });
        const zoom = page.getByRole('group', { name: 'Diagramkontrollar' }).first().getByRole('button', {
            name: 'Zoom inn'
        });
        await zoom.tap();
        await zoom.tap();
        assert.ok(await viewport.evaluate((element) => element.scrollWidth > element.clientWidth));
        await viewport.focus();
        await page.keyboard.press('ArrowRight');
        await page.waitForFunction((element) => element.scrollLeft > 0, await viewport.elementHandle());
    } finally {
        await page.close();
    }
});

test('store diagram kan zoomast til minst naturleg breidd på mobil', async () => {
    const page = await browser.newPage({ viewport: { width: 375, height: 812 }, hasTouch: true });
    try {
        await page.goto(`${baseUrl}/arbeidsflyt-og-dokumentasjon/`);
        const viewport = page.getByRole('region', { name: /diagram/i }).first();
        const diagram = viewport.locator('svg');
        await diagram.waitFor({ state: 'visible', timeout: 15000 });
        const naturalWidth = await diagram.evaluate((element) => element.viewBox.baseVal.width);
        const initialWidth = await diagram.evaluate((element) => element.getBoundingClientRect().width);
        assert.ok(naturalWidth > initialWidth * 4);
        const zoom = page.getByRole('group', { name: 'Diagramkontrollar' }).first().getByRole('button', {
            name: 'Zoom inn'
        });
        for (let attempt = 0; attempt < 30; attempt++) {
            if ((await diagram.evaluate((element) => element.getBoundingClientRect().width)) >= naturalWidth) break;
            assert.equal(await zoom.isDisabled(), false, 'Zoom stoppa før diagrammet nådde naturleg breidd');
            await zoom.tap();
        }
        assert.ok((await diagram.evaluate((element) => element.getBoundingClientRect().width)) >= naturalWidth);
    } finally {
        await page.close();
    }
});

test('diagram kan opnast i fullskjerm, zoomast og flyttast med mus', async () => {
    const page = await browser.newPage({ viewport: { width: 900, height: 700 } });
    try {
        await page.goto(`${baseUrl}/arbeidsflyt-og-dokumentasjon/`);
        const viewport = page.getByRole('region', { name: /diagram/i }).first();
        const diagram = viewport.locator('svg');
        await diagram.waitFor({ state: 'visible', timeout: 15000 });
        const controls = page.getByRole('group', { name: 'Diagramkontrollar' }).first();
        await controls.getByRole('button', { name: 'Fullskjerm', exact: true }).click();
        await page.waitForFunction(() => document.fullscreenElement !== null);
        await controls.getByRole('button', { name: 'Avslutt fullskjerm' }).waitFor({ state: 'visible' });
        assert.equal(await viewport.evaluate((element) => document.fullscreenElement.contains(element)), true);
        const zoom = controls.getByRole('button', { name: 'Zoom inn' });
        while (await viewport.evaluate((element) => element.scrollWidth <= element.clientWidth + 100)) {
            assert.equal(await zoom.isDisabled(), false);
            await zoom.click();
        }
        const bounds = await viewport.boundingBox();
        await page.mouse.move(bounds.x + bounds.width * 0.75, bounds.y + bounds.height / 2);
        await page.mouse.down();
        await page.mouse.move(bounds.x + bounds.width * 0.25, bounds.y + bounds.height / 2, { steps: 5 });
        await page.mouse.up();
        assert.ok(await viewport.evaluate((element) => element.scrollLeft > 0));
        await viewport.evaluate((element) => element.scrollTo(0, 0));
        await viewport.focus();
        await page.keyboard.press('ArrowRight');
        await page.waitForFunction((element) => element.scrollLeft > 0, await viewport.elementHandle());
        await page.keyboard.press('Escape');
        await page.waitForFunction(() => document.fullscreenElement === null);
        assert.equal(await controls.getByRole('button', { name: 'Fullskjerm', exact: true }).count(), 1);
    } finally {
        await page.close();
    }
});

test('fullskjermfeil blir vist for brukaren', async () => {
    const page = await browser.newPage();
    try {
        await page.addInitScript(() => {
            Element.prototype.requestFullscreen = () => Promise.reject(new Error('Fullskjerm er blokkert'));
        });
        await page.goto(`${baseUrl}/architecture/pakkeavhengigheiter/`);
        const controls = page.getByRole('group', { name: 'Diagramkontrollar' }).first();
        await controls.getByRole('button', { name: 'Fullskjerm', exact: true }).click();
        assert.match(await controls.getByRole('alert').textContent(), /fullskjerm/i);
    } finally {
        await page.close();
    }
});

test('nettlesarar utan fullskjerm-API får ei zoombar vindaugsvising', async () => {
    const page = await browser.newPage({ viewport: { width: 375, height: 812 }, hasTouch: true });
    try {
        await page.addInitScript(() => {
            Element.prototype.requestFullscreen = undefined;
        });
        await page.goto(`${baseUrl}/arbeidsflyt-og-dokumentasjon/`);
        const viewport = page.getByRole('region', { name: /diagram/i }).first();
        await viewport.locator('svg').waitFor({ state: 'visible', timeout: 15000 });
        const controls = page.getByRole('group', { name: 'Diagramkontrollar' }).first();
        await controls.getByRole('button', { name: 'Fullskjerm', exact: true }).tap();
        const dialog = page.getByRole('dialog', { name: 'Diagram i vindaugsvising' });
        await dialog.waitFor({ state: 'visible', timeout: 2000 });
        assert.match(await controls.getByRole('alert').textContent(), /vindaug/i);
        const diagram = viewport.locator('svg');
        const initialWidth = await diagram.evaluate((element) => element.getBoundingClientRect().width);
        await controls.getByRole('button', { name: 'Zoom inn' }).tap();
        assert.ok((await diagram.evaluate((element) => element.getBoundingClientRect().width)) > initialWidth);
        await controls.getByRole('button', { name: 'Zoom inn' }).tap();
        const bounds = await viewport.boundingBox();
        const session = await page.context().newCDPSession(page);
        await session.send('Input.dispatchTouchEvent', {
            type: 'touchStart',
            touchPoints: [{ x: bounds.x + bounds.width * 0.8, y: bounds.y + bounds.height / 2 }]
        });
        await session.send('Input.dispatchTouchEvent', {
            type: 'touchMove',
            touchPoints: [{ x: bounds.x + bounds.width * 0.2, y: bounds.y + bounds.height / 2 }]
        });
        await session.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
        assert.ok(await viewport.evaluate((element) => element.scrollLeft > 0));
        await page.keyboard.press('Escape');
        await dialog.waitFor({ state: 'hidden' });
        await controls.getByRole('button', { name: 'Fullskjerm', exact: true }).waitFor({ state: 'visible' });
        assert.equal(await viewport.isVisible(), true);
    } finally {
        await page.close();
    }
});

test('diagram kan flyttast med berøring i fullskjerm', async () => {
    const page = await browser.newPage({ viewport: { width: 375, height: 812 }, hasTouch: true });
    try {
        await page.goto(`${baseUrl}/arbeidsflyt-og-dokumentasjon/`);
        const viewport = page.getByRole('region', { name: /diagram/i }).first();
        await viewport.locator('svg').waitFor({ state: 'visible', timeout: 15000 });
        const controls = page.getByRole('group', { name: 'Diagramkontrollar' }).first();
        await controls.getByRole('button', { name: 'Fullskjerm', exact: true }).tap();
        await page.waitForFunction(() => document.fullscreenElement !== null);
        await controls.getByRole('button', { name: 'Avslutt fullskjerm' }).waitFor({ state: 'visible' });
        const zoom = controls.getByRole('button', { name: 'Zoom inn' });
        while (await viewport.evaluate((element) => element.scrollWidth <= element.clientWidth + 100)) {
            assert.equal(await zoom.isDisabled(), false);
            await zoom.tap();
        }
        const bounds = await viewport.boundingBox();
        const session = await page.context().newCDPSession(page);
        await session.send('Input.dispatchTouchEvent', {
            type: 'touchStart',
            touchPoints: [{ x: bounds.x + bounds.width * 0.8, y: bounds.y + bounds.height / 2 }]
        });
        await session.send('Input.dispatchTouchEvent', {
            type: 'touchMove',
            touchPoints: [{ x: bounds.x + bounds.width * 0.2, y: bounds.y + bounds.height / 2 }]
        });
        await session.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
        assert.ok(await viewport.evaluate((element) => element.scrollLeft > 0));
        await controls.getByRole('button', { name: 'Avslutt fullskjerm' }).tap();
        await page.waitForFunction(() => document.fullscreenElement === null);
    } finally {
        await page.close();
    }
});

test('fleire diagram på same side blir viste og kan zoomast uavhengig', async () => {
    const page = await browser.newPage();
    try {
        await page.goto(`${baseUrl}/architecture/aareg-flow-diagrammer/`);
        await page.waitForFunction(
            () => {
                const diagrams = [...document.querySelectorAll('.mermaid')];
                return diagrams.length > 1 && diagrams.every((diagram) => diagram.querySelector('svg'));
            },
            null,
            { timeout: 15000 }
        );
        const viewports = page.getByRole('region', { name: /diagram/i });
        const controls = page.getByRole('group', { name: 'Diagramkontrollar' });
        assert.ok((await viewports.count()) > 1);
        assert.equal(await controls.count(), await viewports.count());
        const first = viewports.nth(0).locator('svg');
        const second = viewports.nth(1).locator('svg');
        const firstWidth = await first.evaluate((element) => element.getBoundingClientRect().width);
        const secondWidth = await second.evaluate((element) => element.getBoundingClientRect().width);
        await controls.nth(0).getByRole('button', { name: 'Zoom inn' }).click();
        assert.ok((await first.evaluate((element) => element.getBoundingClientRect().width)) > firstWidth);
        assert.equal(await second.evaluate((element) => element.getBoundingClientRect().width), secondWidth);
    } finally {
        await page.close();
    }
});

test('framsida leier nye utviklarar til ei samla rettleiing', async () => {
    const page = await browser.newPage();
    try {
        await page.goto(baseUrl);
        await page.getByRole('link', { name: 'sf-project steg for steg' }).first().click();
        assert.match(page.url(), /\/sf-project-kom-i-gang\/$/);
        await page.getByRole('heading', { name: /Kom i gang med sf-project/ }).waitFor({ state: 'visible' });
        assert.equal(await page.getByRole('heading', { name: /Kom i gang med sf-project/ }).count(), 1);
        const code = (await page.locator('pre').allTextContents()).join('\n');
        for (const command of ['cd tools/salesforce-project-cli', 'npm run setup', 'cd ../..', 'sf-project --help']) {
            assert.ok(code.includes(command), `Mangler kommandoen: ${command}`);
        }
        await page.getByRole('link', { name: 'Alle kommandoar og alternativ' }).click();
        assert.match(page.url(), /\/sf-project\/docs\/cli-reference\/$/);
    } finally {
        await page.close();
    }
});

test('gamle avsnittslenkjer viser veg til arkivert og oppdelt innhald', async () => {
    const page = await browser.newPage();
    try {
        await page.goto(`${baseUrl}/integrations/altinn/implementation-plan/#summary`);
        await page.locator('a[href*="implementation-plan-2026-10"][href$="#summary"]').click();
        assert.match(page.url(), /\/archive\/altinn\/implementation-plan-2026-10\/#summary$/);
        assert.equal(await page.locator('#summary').count(), 1);

        await page.goto(
            `${baseUrl}/integrations/p360/scratch-brukarguide/#manuell-tilbakefylling-av-eldre-kvitteringar`
        );
        await page
            .locator('a[href*="scratch-test-steg"][href$="#manuell-tilbakefylling-av-eldre-kvitteringar"]')
            .click();
        assert.match(page.url(), /\/scratch-test-steg\/#manuell-tilbakefylling-av-eldre-kvitteringar$/);
        assert.equal(await page.locator('#manuell-tilbakefylling-av-eldre-kvitteringar').count(), 1);
    } finally {
        await page.close();
    }
});
