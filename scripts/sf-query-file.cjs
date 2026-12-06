'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

/**
 * Returns a query function that sends SOQL through `sf data query --file`.
 * Windows runs `sf` through cmd.exe, which rewrites characters such as `%` and `!` in arguments.
 */
function createFileQuery(runOnTarget, target) {
    return function query(soql) {
        const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'aareg-soql-'));
        try {
            const file = path.join(directory, 'query.soql');
            fs.writeFileSync(file, soql, 'utf8');
            const response = runOnTarget(['data', 'query', '--target-org', target, '--file', file, '--json']);
            if (response.status !== 0) {
                throw new Error(`Query failed: ${response.message}`);
            }
            return response.result?.records ?? [];
        } finally {
            fs.rmSync(directory, { recursive: true, force: true });
        }
    };
}

module.exports = { createFileQuery };
