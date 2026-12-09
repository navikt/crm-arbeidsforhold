const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');

const permissionSetPath = path.join(
    __dirname,
    '../../force-app/main/default/permissionsets/AAREG_CommunityPermission.permissionset-meta.xml'
);
const permissionSet = readFileSync(permissionSetPath, 'utf8');

test('makes the AAREG thread record type available to community users', () => {
    assert.match(
        permissionSet,
        /<recordTypeVisibilities>\s*<recordType>Thread__c\.AAREG_Thread<\/recordType>\s*<visible>true<\/visible>\s*<\/recordTypeVisibilities>/
    );
});
