const path = require('node:path');
const {
    redactCredentialAssignments,
    redactEncodedCredentials,
    redactStandaloneTokens
} = require('./ci-credential-redaction.cjs');

function sanitize(value) {
    let text = String(value ?? '')
        .replace(/\x1b\[[0-?]*[ -/]*[@-~]/g, '')
        .replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/g, '');
    const secrets = Object.entries(process.env)
        .filter(
            ([name, secret]) =>
                /(?:SECRET|TOKEN|PASSWORD|AUTH_URL|(?:API|PACKAGE|INSTALLATION)_?KEY|CREDENTIAL)/i.test(name) &&
                secret?.length >= 8
        )
        .map(([, secret]) => secret);
    for (const secret of secrets) {
        text = text.split(secret).join('[REDACTED]');
    }
    text = redactEncodedCredentials(redactCredentialAssignments(text), secrets);
    const joined = text.replace(/\r?\n[ \t]*/g, '');
    if (secrets.some((secret) => joined.includes(secret))) text = '[REDACTED MULTILINE DIAGNOSTIC]';
    const workspace = process.env.GITHUB_WORKSPACE || process.cwd();
    text = text.split(`${workspace}${path.sep}`).join('');
    return redactStandaloneTokens(redactCredentialAssignments(text))
        .replace(/https?:\/\/[^\s<>"']+/gi, '[REDACTED URL]')
        .replace(/\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/gi, '[REDACTED EMAIL]')
        .replace(/\b(?:gh[pousr]_[A-Za-z0-9_]+|github_pat_[A-Za-z0-9_]+)\b/g, '[REDACTED TOKEN]')
        .replace(/\bBearer\s+[A-Za-z0-9._~+\/=-]+/gi, 'Bearer [REDACTED]')
        .replace(/\b\d{11}\b/g, '[REDACTED NUMBER]')
        .replace(/\/(?:Users|home|private|tmp|var)\/[^\s:()]+/g, '[REDACTED PATH]');
}

function html(value) {
    return sanitize(value).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

function cell(value) {
    return html(value)
        .replace(/\|/g, '&#124;')
        .replace(/\[/g, '&#91;')
        .replace(/\]/g, '&#93;')
        .replace(/`/g, '&#96;')
        .replace(/\r?\n/g, ' ');
}

function block(value) {
    const text = sanitize(value);
    const limited = text.length > 4000 ? `${text.slice(0, 4000)}\n[Details truncated]` : text;
    return `<pre>${html(limited)}</pre>`;
}

function nodeTestFailures(log) {
    const failures = [];
    const lines = log.split(/\r?\n/);
    for (let index = 0; index < lines.length; index += 1) {
        const match = lines[index].match(/^\s*not ok \d+ - (.+)$/);
        if (!match) continue;
        const diagnostic = [];
        for (let next = index + 1; next < lines.length && next <= index + 35; next += 1) {
            if (/^\s*\.\.\.\s*$/.test(lines[next])) break;
            if (/^\s*(?:not )?ok \d+ - /.test(lines[next])) break;
            diagnostic.push(lines[next]);
        }
        failures.push(
            `### ${cell(match[1])}\n\n${block(diagnostic.join('\n').trim() || 'Failure details unavailable.')}`
        );
    }
    return failures;
}

function nodeTestResults(log) {
    const values = {};
    for (const key of ['tests', 'pass', 'fail', 'skipped']) {
        const matches = [...log.matchAll(new RegExp(`^# ${key} (\\d+)\\s*$`, 'gm'))];
        if (matches.length === 0) throw new TypeError('Missing Node test count.');
        values[key] = Number(matches.at(-1)[1]);
        if (!Number.isSafeInteger(values[key])) throw new TypeError('Invalid Node test count.');
    }
    return {
        counts: `${values.pass} passed, ${values.fail} failed, ${values.skipped} skipped (${values.tests} total)`,
        failures: nodeTestFailures(log)
    };
}

module.exports = { cell, block, nodeTestFailures, nodeTestResults };
