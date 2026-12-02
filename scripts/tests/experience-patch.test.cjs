'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');

const { patchBundle, NAV_PAGES } = require('../experience-patch.cjs');

const component = (componentName, componentAttributes = {}) => ({
    componentName,
    componentAttributes,
    id: `${componentName}-id`,
    type: 'component'
});
const page = (...components) => ({ regions: [{ components }] });

function names(view) {
    const result = [];
    (function walk(node) {
        if (Array.isArray(node)) {
            node.forEach((child) => {
                if (child && child.componentName) {
                    result.push(child.componentName);
                }
                walk(child);
            });
        } else if (node && typeof node === 'object') {
            Object.values(node).forEach(walk);
        }
    })(view);
    return result;
}

function writeBundle(root, views, routes = {}) {
    fs.mkdirSync(path.join(root, 'views'), { recursive: true });
    fs.mkdirSync(path.join(root, 'routes'), { recursive: true });
    Object.entries(views).forEach(([name, view]) =>
        fs.writeFileSync(path.join(root, 'views', `${name}.json`), JSON.stringify(view))
    );
    Object.entries(routes).forEach(([name, route]) =>
        fs.writeFileSync(path.join(root, 'routes', `${name}.json`), JSON.stringify(route))
    );
}

function orgBundle(root, routes) {
    const chrome = (content) =>
        page(component('c:decoratorHeader', { area: 'org' }), component(content), component('c:decoratorFooter'));
    const views = { home: chrome('c:aareg_home') };
    NAV_PAGES.forEach((name) => {
        views[name] = chrome(`c:content_${name}`);
    });
    writeBundle(root, views, routes);
}

function readView(root, name) {
    return JSON.parse(fs.readFileSync(path.join(root, 'views', `${name}.json`), 'utf8'));
}

test('patches an org-specific bundle without replacing its own header, footer or content', (t) => {
    const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'experience-patch-'));
    t.after(() => fs.rmSync(directory, { recursive: true, force: true }));
    const target = path.join(directory, 'backup');
    const out = path.join(directory, 'patched');
    orgBundle(target, { home: { id: 'home-route', urlPrefix: '' } });

    const report = patchBundle({ target, out });

    assert.equal(report.length, 13);
    assert.deepEqual(names(readView(out, 'home')), ['c:decoratorHeader', 'c:aaregEntryPortal', 'c:decoratorFooter']);
    assert.deepEqual(names(readView(out, 'mineAvtaler')), [
        'c:decoratorHeader',
        'c:aaregPortalNav',
        'c:content_mineAvtaler',
        'c:decoratorFooter'
    ]);
    const newPage = names(readView(out, 'minProfil'));
    assert.ok(newPage.includes('c:decoratorHeader') && newPage.includes('c:decoratorFooter'));
    assert.ok(!newPage.some((name) => name.startsWith('c:globalCommunity')));
    assert.deepEqual(names(readView(target, 'home')), ['c:decoratorHeader', 'c:aareg_home', 'c:decoratorFooter']);
});

test('gives new pages the header and footer attributes of the target org', (t) => {
    const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'experience-patch-'));
    t.after(() => fs.rmSync(directory, { recursive: true, force: true }));
    const target = path.join(directory, 'backup');
    const out = path.join(directory, 'patched');
    orgBundle(target, {});

    patchBundle({ target, out });

    const components = readView(out, 'minProfil').regions.flatMap(function flatten(region) {
        return (region.components || []).flatMap((child) => [child, ...(child.regions || []).flatMap(flatten)]);
    });
    const header = components.find((child) => child.componentName === 'c:decoratorHeader');
    const footer = components.find((child) => child.componentName === 'c:decoratorFooter');
    assert.deepEqual(header.componentAttributes, { area: 'org' });
    assert.deepEqual(footer.componentAttributes, {});
});

test('is idempotent when the bundle already contains the changes', (t) => {
    const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'experience-patch-'));
    t.after(() => fs.rmSync(directory, { recursive: true, force: true }));
    const target = path.join(directory, 'backup');
    orgBundle(target, {});
    const first = path.join(directory, 'first');
    patchBundle({ target, out: first });

    const second = path.join(directory, 'second');
    patchBundle({ target: first, out: second });

    assert.deepEqual(names(readView(second, 'nyMelding')), names(readView(first, 'nyMelding')));
});

test('refuses a new page whose URL is already used by another route', (t) => {
    const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'experience-patch-'));
    t.after(() => fs.rmSync(directory, { recursive: true, force: true }));
    const target = path.join(directory, 'backup');
    orgBundle(target, { existing: { id: 'other-route', urlPrefix: 'min-profil' } });

    assert.throws(() => patchBundle({ target, out: path.join(directory, 'patched') }), /min-profil.*i bruk/);
});
