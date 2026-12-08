const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');

const ROOT = path.resolve(__dirname, '..', '..');
const FORCE_APP = path.join(ROOT, 'force-app');
const ADMIN = path.join(FORCE_APP, 'internalAdmin');

const ALL_TIERS = [
    'AAREG_Admin_Support',
    'AAREG_Admin_Super_User',
    'AAREG_Admin_Administrator',
    'AAREG_Admin_Full',
    'AAREG_Admin_Platforce'
];

const COMPONENTS = {
    AAREG_Admin_Viewer: { tiers: ALL_TIERS, permissions: [] },
    AAREG_Admin_P360_Read: { tiers: ALL_TIERS, permissions: ['AAREG_P360_Case_View'] },
    AAREG_Admin_P360_File_Download: { tiers: ALL_TIERS, permissions: ['AAREG_P360_File_Download'] },
    AAREG_Admin_Access_Overview: { tiers: ALL_TIERS, permissions: ['AAREG_Admin_Access_Overview'] },
    AAREG_Admin_User_Access_Manage: { tiers: ALL_TIERS, permissions: ['AAREG_Manage_Basic_Access'] },
    AAREG_Admin_Operations: {
        tiers: ALL_TIERS.slice(1),
        permissions: [
            'AAREG_P360_Job_Retry',
            'P360_Archive_Release',
            'AAREG_Change_Case_Handler',
            'AAREG_Agreement_Revision'
        ]
    },
    AAREG_Admin_Letter_Edit: {
        tiers: ALL_TIERS.slice(1),
        permissions: ['AAREG_Letter_Propose', 'AAREG_Letter_Approve']
    },
    AAREG_Admin_Settings_Edit: { tiers: ALL_TIERS.slice(2), permissions: ['AAREG_Settings_Edit'] },
    AAREG_Admin_Role_Manage: { tiers: ALL_TIERS.slice(3), permissions: ['AAREG_Manage_Admin_Roles'] },
    AAREG_Admin_Full_Tools: { tiers: ALL_TIERS.slice(3), permissions: ['AAREG_P360_Ping'] },
    AAREG_Admin_P360_Migration: { tiers: ['AAREG_Admin_Full'], permissions: ['AAREG_Migration_Run'] }
};

const GROUPS = { AAREG_Admin_Read: 'Read', AAREG_Admin_Edit: 'Edit' };
const SHARED_OBJECTS = {
    Application__c: ['AAREG_Admin_Read', 'AAREG_Admin_Edit'],
    Agreement__c: ['AAREG_Admin_Read', 'AAREG_Admin_Edit'],
    Inquiry__c: ['AAREG_Admin_Read']
};
const FORBIDDEN_USER_PERMISSIONS = [
    'ViewAllData',
    'ModifyAllData',
    'ManageUsers',
    'CustomizeApplication',
    'AuthorApex'
];

function walk(dir, suffix, found = []) {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        const full = path.join(dir, entry.name);
        if (entry.isDirectory()) walk(full, suffix, found);
        else if (entry.name.endsWith(suffix)) found.push(full);
    }
    return found;
}

function byName(suffix) {
    return new Map(walk(FORCE_APP, suffix).map((file) => [path.basename(file, suffix), fs.readFileSync(file, 'utf8')]));
}

function tagValues(xml, tag) {
    return [...xml.matchAll(new RegExp(`<${tag}>([^<]*)</${tag}>`, 'g'))].map((match) => match[1]);
}

function blocks(xml, tag) {
    return [...xml.matchAll(new RegExp(`<${tag}>([\\s\\S]*?)</${tag}>`, 'g'))].map((match) => match[1]);
}

const permissionSets = byName('.permissionset-meta.xml');
const groups = byName('.permissionsetgroup-meta.xml');
const customPermissions = byName('.customPermission-meta.xml');
const publicGroups = byName('.group-meta.xml');
const sharingRules = byName('.sharingRules-meta.xml');

test('only the dedicated Full admin component grants migration without archive-job creation access', () => {
    const grants = [...permissionSets].filter(([, xml]) =>
        blocks(xml, 'customPermissions').some(
            (block) =>
                tagValues(block, 'name')[0] === 'AAREG_Migration_Run' && tagValues(block, 'enabled')[0] === 'true'
        )
    );
    assert.deepEqual(
        grants.map(([name]) => name),
        ['AAREG_Admin_P360_Migration']
    );
    assert.equal(blocks(grants[0][1], 'objectPermissions').length, 0);
});

test('no Arbeidsforhold Admin permission set grants View All, Modify All or broad admin rights', () => {
    const adminSets = [...permissionSets].filter(([name]) => name.startsWith('AAREG_Admin_'));
    assert.ok(adminSets.length >= Object.keys(COMPONENTS).length);
    for (const [name, xml] of adminSets) {
        for (const objectBlock of blocks(xml, 'objectPermissions')) {
            for (const flag of ['viewAllRecords', 'modifyAllRecords', 'viewAllFields']) {
                assert.notEqual(tagValues(objectBlock, flag)[0], 'true', `${name} sets ${flag}`);
            }
        }
        for (const userBlock of blocks(xml, 'userPermissions')) {
            const permission = tagValues(userBlock, 'name')[0];
            const enabled = tagValues(userBlock, 'enabled')[0] === 'true';
            assert.ok(!(enabled && FORBIDDEN_USER_PERMISSIONS.includes(permission)), `${name} enables ${permission}`);
        }
    }
});

test('each component permission set grants exactly its custom permissions', () => {
    for (const [name, component] of Object.entries(COMPONENTS)) {
        const xml = permissionSets.get(name);
        assert.ok(xml, `${name} permission set is missing`);
        if (name === 'AAREG_Admin_Viewer') continue;
        const granted = blocks(xml, 'customPermissions')
            .filter((block) => tagValues(block, 'enabled')[0] === 'true')
            .map((block) => tagValues(block, 'name')[0])
            .sort();
        assert.deepEqual(granted, [...component.permissions].sort(), `${name} custom permissions`);
        for (const permission of component.permissions) {
            assert.ok(customPermissions.has(permission), `custom permission ${permission} is missing`);
        }
    }
});

test('P360 case view permission set grants controller Apex access', () => {
    const xml = permissionSets.get('AAREG_Admin_P360_Read');
    const access = blocks(xml, 'classAccesses').find(
        (block) => tagValues(block, 'apexClass')[0] === 'AAREG_P360CaseViewController'
    );

    assert.ok(access, 'AAREG_P360CaseViewController access is missing');
    assert.equal(tagValues(access, 'enabled')[0], 'true');
});

test('the five admin permission set groups contain exactly the components for their tier', () => {
    for (const tier of ALL_TIERS) {
        const xml = groups.get(tier);
        assert.ok(xml, `${tier} permission set group is missing`);
        const expected = Object.entries(COMPONENTS)
            .filter(([, component]) => component.tiers.includes(tier))
            .map(([name]) => name)
            .sort();
        assert.deepEqual(tagValues(xml, 'permissionSets').sort(), expected, `${tier} components`);
    }
    assert.deepEqual(
        tagValues(groups.get('AAREG_Admin_Platforce'), 'permissionSets').sort(),
        tagValues(groups.get('AAREG_Admin_Full'), 'permissionSets')
            .filter((name) => name !== 'AAREG_Admin_P360_Migration')
            .sort()
    );
});

test('admin public groups never include the role hierarchy', () => {
    for (const name of Object.keys(GROUPS)) {
        assert.ok(publicGroups.has(name), `public group ${name} is missing`);
    }
    for (const [name, xml] of publicGroups) {
        if (!name.startsWith('AAREG_Admin_')) continue;
        assert.equal(tagValues(xml, 'doesIncludeBosses')[0], 'false', `${name} must set doesIncludeBosses=false`);
    }
});

test('sharing rules share every private Aa-registeret record to the admin groups only', () => {
    for (const [objectName, expectedGroups] of Object.entries(SHARED_OBJECTS)) {
        const xml = sharingRules.get(objectName);
        assert.ok(xml, `${objectName} sharing rules are missing`);
        const rules = blocks(xml, 'sharingCriteriaRules');
        const sharedTo = rules.map((rule) => tagValues(rule, 'group')[0]).sort();
        assert.deepEqual(sharedTo, [...expectedGroups].sort(), `${objectName} rule targets`);
        for (const rule of rules) {
            const group = tagValues(rule, 'group')[0];
            assert.equal(tagValues(rule, 'accessLevel')[0], GROUPS[group], `${objectName} ${group} access level`);
            assert.equal(
                tagValues(rule, 'includeRecordsOwnedByAll')[0],
                'true',
                `${objectName} ${group} covers all owners`
            );
            const criteria = blocks(rule, 'criteriaItems');
            assert.equal(criteria.length, 1);
            assert.equal(tagValues(criteria[0], 'field')[0], 'Name');
            assert.equal(tagValues(criteria[0], 'operation')[0], 'notEqual');
            assert.deepEqual(tagValues(criteria[0], 'value'), [''], `${objectName} ${group} matches every Name`);
        }
    }
});

test('no sharing rule in the main package shares to a role', () => {
    for (const [objectName, xml] of sharingRules) {
        assert.doesNotMatch(
            xml,
            /<(role|roleAndSubordinates|roleAndSubordinatesInternal)>/,
            `${objectName} shares to a role`
        );
    }
});

test('every new admin permission set and group has a permission guide record', () => {
    const guides = walk(path.join(ADMIN, 'customMetadata'), '.md-meta.xml')
        .filter((file) => path.basename(file).startsWith('AAREG_Permission_Guide.'))
        .map((file) => {
            const xml = fs.readFileSync(file, 'utf8').replace(/<value xsi:type="xsd:string">/g, '<value>');
            const nameBlock = blocks(xml, 'values').find(
                (block) => tagValues(block, 'field')[0] === 'Permission_Name__c'
            );
            return nameBlock && tagValues(nameBlock, 'value')[0];
        });
    for (const name of [...Object.keys(COMPONENTS), ...ALL_TIERS]) {
        assert.ok(guides.includes(name), `permission guide for ${name} is missing`);
    }
});
