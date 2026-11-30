#!/usr/bin/env node
'use strict';

const fs = require('node:fs');
const path = require('node:path');

const SOURCE_BUNDLE = path.resolve(__dirname, '../force-app/unpackagable-with-auto-deploy/experiences/Aa_registret1');
const NAV_COMPONENT = 'c:aaregPortalNav';
const ENTRY_COMPONENT = 'c:aaregEntryPortal';
const LEGACY_HOME_COMPONENT = 'c:aareg_home';
const NAV_PAGES = [
    'mineSøknader',
    'mineAvtaler',
    'mineMeldinger',
    'nyMelding',
    'nySøknadAaRegistret',
    'applicationDetailFlex',
    'agreementDetailFlex',
    'threadDetailFlex'
];
const NEW_PAGES = ['arbeidsgiver', 'minProfil', 'privatperson', 'samarbeidspartner'];
const USAGE = [
    'Bruk:',
    '  node scripts/experience-patch.cjs --target <backup av Aa_registret1> --out <ny mappe>',
    '',
    'Legg kontaktmodell-endringane frå repoet inn i ein henta ExperienceBundle utan å overskrive resten av oppsettet.'
].join('\n');

function isLayoutComponent(name) {
    return (
        !name ||
        /Header$|Footer$/.test(name) ||
        name === 'c:mainContent' ||
        name.startsWith('forceCommunity:') ||
        name.startsWith('siteforce:')
    );
}

function findComponent(node, predicate) {
    if (Array.isArray(node)) {
        for (let index = 0; index < node.length; index++) {
            if (node[index] && predicate(node[index])) {
                return { list: node, index, component: node[index] };
            }
            const nested = findComponent(node[index], predicate);
            if (nested) {
                return nested;
            }
        }
    } else if (node && typeof node === 'object') {
        for (const value of Object.values(node)) {
            const nested = findComponent(value, predicate);
            if (nested) {
                return nested;
            }
        }
    }
    return null;
}

function forEachComponent(node, callback) {
    if (Array.isArray(node)) {
        node.forEach((child) => {
            if (child && child.componentName) {
                callback(child);
            }
            forEachComponent(child, callback);
        });
    } else if (node && typeof node === 'object') {
        Object.values(node).forEach((value) => forEachComponent(value, callback));
    }
}

function byName(name) {
    return (component) => component.componentName === name;
}

function resolveFile(directory, name) {
    const match = fs.readdirSync(directory).find((file) => file.normalize('NFC') === `${name}.json`.normalize('NFC'));
    return match ? path.join(directory, match) : null;
}

function readJson(file) {
    return JSON.parse(fs.readFileSync(file, 'utf8'));
}

function writeJson(file, value) {
    fs.writeFileSync(file, `${JSON.stringify(value, null, 2)}\n`);
}

function requireFile(directory, name) {
    const file = resolveFile(directory, name);
    if (!file) {
        throw new Error(`Manglar ${path.join(path.basename(directory), name)}.json`);
    }
    return file;
}

function patchHome(targetViews, sourceViews) {
    const file = requireFile(targetViews, 'home');
    const view = readJson(file);
    if (findComponent(view, byName(ENTRY_COMPONENT))) {
        return 'home: har allereie aaregEntryPortal';
    }
    const legacy = findComponent(view, byName(LEGACY_HOME_COMPONENT));
    if (!legacy) {
        throw new Error(`home: fann verken ${ENTRY_COMPONENT} eller ${LEGACY_HOME_COMPONENT}`);
    }
    const entry = findComponent(readJson(requireFile(sourceViews, 'home')), byName(ENTRY_COMPONENT));
    legacy.list[legacy.index] = structuredClone(entry.component);
    writeJson(file, view);
    return `home: ${LEGACY_HOME_COMPONENT} bytt ut med ${ENTRY_COMPONENT}`;
}

function addNavigation(targetViews, sourceViews, page) {
    const file = requireFile(targetViews, page);
    const view = readJson(file);
    if (findComponent(view, byName(NAV_COMPONENT))) {
        return `${page}: har allereie aaregPortalNav`;
    }
    const content = findComponent(view, (component) => !isLayoutComponent(component.componentName));
    if (!content) {
        throw new Error(`${page}: fann ingen innhaldskomponent å setje navigasjonen framfor`);
    }
    const navigation = findComponent(readJson(requireFile(sourceViews, page)), byName(NAV_COMPONENT));
    content.list.splice(content.index, 0, structuredClone(navigation.component));
    writeJson(file, view);
    return `${page}: aaregPortalNav sett inn før ${content.component.componentName}`;
}

function siteChrome(targetViews) {
    const chrome = {};
    forEachComponent(readJson(requireFile(targetViews, 'home')), (component) => {
        if (/Header$/.test(component.componentName) && !chrome.header) {
            chrome.header = component;
        }
        if (/Footer$/.test(component.componentName) && !chrome.footer) {
            chrome.footer = component;
        }
    });
    if (!chrome.header || !chrome.footer) {
        throw new Error('home: fann ikkje header og footer å bruke på dei nye sidene');
    }
    return chrome;
}

function addPage(target, page, chrome) {
    const sourceRoute = readJson(requireFile(path.join(SOURCE_BUNDLE, 'routes'), page));
    const routes = path.join(target, 'routes');
    for (const file of fs.readdirSync(routes)) {
        const route = readJson(path.join(routes, file));
        if (route.urlPrefix === sourceRoute.urlPrefix && route.id !== sourceRoute.id) {
            throw new Error(`${page}: URL-en /${sourceRoute.urlPrefix} er allereie i bruk av ${file}`);
        }
    }
    if (resolveFile(routes, page)) {
        return `${page}: finst allereie`;
    }
    const view = readJson(requireFile(path.join(SOURCE_BUNDLE, 'views'), page));
    forEachComponent(view, (component) => {
        const replacement = /Header$/.test(component.componentName)
            ? chrome.header
            : /Footer$/.test(component.componentName)
              ? chrome.footer
              : null;
        if (replacement && replacement.componentName !== component.componentName) {
            component.componentName = replacement.componentName;
            component.componentAttributes = structuredClone(replacement.componentAttributes || {});
        }
    });
    writeJson(path.join(routes, `${page}.json`), sourceRoute);
    writeJson(path.join(target, 'views', `${page}.json`), view);
    return `${page}: ny rute /${sourceRoute.urlPrefix} med ${chrome.header.componentName}`;
}

function patchBundle({ target, out, source = SOURCE_BUNDLE }) {
    if (fs.existsSync(out)) {
        throw new Error(`${out} finst allereie. Vel ei ny mappe, så backupen blir halden urørd.`);
    }
    fs.cpSync(target, out, { recursive: true });
    const targetViews = path.join(out, 'views');
    const sourceViews = path.join(source, 'views');
    const report = [patchHome(targetViews, sourceViews)];
    NAV_PAGES.forEach((page) => report.push(addNavigation(targetViews, sourceViews, page)));
    const chrome = siteChrome(targetViews);
    NEW_PAGES.forEach((page) => report.push(addPage(out, page, chrome)));
    return report;
}

function main(argv) {
    const index = (flag) => argv.indexOf(flag);
    const target = index('--target') >= 0 ? argv[index('--target') + 1] : null;
    const out = index('--out') >= 0 ? argv[index('--out') + 1] : null;
    if (!target || !out) {
        console.error(USAGE);
        return 1;
    }
    try {
        patchBundle({ target: path.resolve(target), out: path.resolve(out) }).forEach((line) => console.log(line));
        return 0;
    } catch (error) {
        console.error(`Feil: ${error.message}`);
        return 1;
    }
}

module.exports = { patchBundle, NAV_PAGES, NEW_PAGES };

if (require.main === module) {
    process.exitCode = main(process.argv.slice(2));
}
