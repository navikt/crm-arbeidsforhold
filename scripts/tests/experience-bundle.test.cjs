'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');

const ROOT = path.resolve(__dirname, '../..');
const BUNDLE = 'force-app/unpackagable-with-auto-deploy/experiences/Aa_registeret1';
const VIEWS = path.join(ROOT, BUNDLE, 'views');

function findList(node, name) {
    if (Array.isArray(node)) {
        const index = node.findIndex((child) => child && child.componentName === name);
        if (index >= 0) {
            return { list: node, index };
        }
        for (const child of node) {
            const nested = findList(child, name);
            if (nested) {
                return nested;
            }
        }
    } else if (node && typeof node === 'object') {
        for (const value of Object.values(node)) {
            const nested = findList(value, name);
            if (nested) {
                return nested;
            }
        }
    }
    return null;
}

const decoratedViews = fs
    .readdirSync(VIEWS)
    .filter((file) => file.endsWith('.json'))
    .map((file) => ({ file, view: JSON.parse(fs.readFileSync(path.join(VIEWS, file), 'utf8')) }))
    .filter(({ view }) => findList(view, 'c:decoratorHeader'));

test('the bundle has views with the Nav decorator', () => {
    assert.ok(decoratedViews.length > 0);
});

test('every view with the decorator has Main content directly before the header', () => {
    const missing = decoratedViews
        .filter(({ view }) => {
            const header = findList(view, 'c:decoratorHeader');
            return header.index === 0 || header.list[header.index - 1].componentName !== 'c:mainContent';
        })
        .map(({ file }) => file);
    assert.deepEqual(missing, []);
});

test('every view with the decorator switches to the production decorator on PROD deploy', () => {
    const project = JSON.parse(fs.readFileSync(path.join(ROOT, 'sfdx-project.json'), 'utf8'));
    const replaced = new Set(
        project.replacements
            .filter((replacement) => replacement.replaceWithEnv === 'HEADER_ENV_REPLACER')
            .map((replacement) => replacement.filename.normalize('NFC'))
    );
    const missing = decoratedViews
        .map(({ file }) => `${BUNDLE}/views/${file}`.normalize('NFC'))
        .filter((file) => !replaced.has(file));
    assert.deepEqual(missing, []);
});

test('every replacement targets a file that exists', () => {
    const project = JSON.parse(fs.readFileSync(path.join(ROOT, 'sfdx-project.json'), 'utf8'));
    const missing = project.replacements
        .map((replacement) => replacement.filename)
        .filter((filename) => !fs.existsSync(path.join(ROOT, filename)));
    assert.deepEqual(missing, []);
});

test('the scratch setup publishes the community defined in the Network metadata', () => {
    const config = JSON.parse(fs.readFileSync(path.join(ROOT, 'sf-project.config.json'), 'utf8'));
    const networks = fs
        .readdirSync(path.join(ROOT, 'force-app/unpackagable/networks'))
        .filter((file) => file.endsWith('.network-meta.xml'))
        .map((file) => file.replace('.network-meta.xml', ''));

    assert.ok(networks.includes(config.communityName), `${config.communityName} is not one of ${networks.join(', ')}`);
});
