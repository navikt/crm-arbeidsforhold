const fs = require('node:fs');

const input = fs.readFileSync(0, 'utf8');
let response;
try {
    response = JSON.parse(input);
} catch (error) {
    if (!(error instanceof SyntaxError)) throw error;
    console.error('Unable to verify the target sandbox: invalid Salesforce response.');
    process.exit(1);
}

if (
    response?.status !== 0 ||
    response.result?.totalSize !== 1 ||
    !Array.isArray(response.result.records) ||
    response.result.records.length !== 1 ||
    response.result.records[0]?.IsSandbox !== true
) {
    console.error('Unable to verify the target sandbox: expected one sandbox organization.');
    process.exit(1);
}
