const path = require('node:path');
const {
    decodeDiagnostic,
    redactCredentialAssignments,
    redactKnownSecrets,
    redactStandaloneTokens
} = require('./ci-credential-redaction.cjs');

const url = /https?:\/\/[^\s<>"']+/gi;
const email = /\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/gi;
const wrappedWord = /(?<![^\s<>"'])[^\s<>"']+(?:\r?\n[ \t]*[^\s<>"']+)+/g;

function redactWrappedEncodedContacts(text) {
    return text.replace(wrappedWord, (fragment, offset) => {
        if (!fragment.includes('%')) return fragment;
        const parts = fragment.split(/\r?\n[ \t]*/);
        const joined = parts.join('');
        const { decoded, exhausted } = decodeDiagnostic(joined);
        if (exhausted) return '[redacted encoded diagnostic]';
        if (decoded === joined) return fragment;

        const pattern = decoded.search(url) !== -1 ? url : email;
        if (decoded.search(pattern) === -1) return fragment;
        const last = parts.pop();
        const prefixMatches = decodeDiagnostic(parts.join('')).decoded.search(pattern) !== -1;
        const lastMatches = decodeDiagnostic(last).decoded.search(pattern) !== -1;
        const continuesAddress =
            /^[/?&#]|%[0-9a-f]{2}/i.test(last) || /^[ \t]*(?:\r?\n|$)/.test(text.slice(offset + fragment.length));
        if (!lastMatches && (!prefixMatches || continuesAddress)) return '[redacted encoded diagnostic]';
        if (prefixMatches && parts.length > 1) {
            const lastBreak = fragment.lastIndexOf('\n');
            const breakStart = fragment[lastBreak - 1] === '\r' ? lastBreak - 1 : lastBreak;
            return `[redacted encoded diagnostic]${fragment.slice(breakStart)}`;
        }
        return fragment;
    });
}

function redactEncodedContact(line) {
    const { decoded, exhausted } = decodeDiagnostic(line);
    if (exhausted || (decoded !== line && (decoded.search(url) !== -1 || decoded.search(email) !== -1))) {
        return '[redacted encoded diagnostic]';
    }
    return line;
}

function sanitize(value) {
    let text = String(value ?? '')
        .replace(/\x1b\[[0-?]*[ -/]*[@-~]/g, '')
        .replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/g, '');
    text = redactWrappedEncodedContacts(text).replace(url, '[REDACTED URL]');
    text = redactKnownSecrets(text);
    const workspace = process.env.GITHUB_WORKSPACE || process.cwd();
    text = text.split(`${workspace}${path.sep}`).join('');
    return redactStandaloneTokens(redactCredentialAssignments(text))
        .split('\n')
        .map(redactEncodedContact)
        .join('\n')
        .replace(email, '[REDACTED EMAIL]')
        .replace(/\b(?:gh[pousr]_[A-Za-z0-9_]+|github_pat_[A-Za-z0-9_]+)\b/g, '[REDACTED TOKEN]')
        .replace(/\bBearer\s+[A-Za-z0-9._~+\/=-]+/gi, 'Bearer [REDACTED]')
        .replace(/\b\d{11}\b/g, '[REDACTED NUMBER]')
        .replace(/\/(?:Users|home|private|tmp|var)\/[^\s:()]+/g, '[REDACTED PATH]');
}

function escapeHtml(text) {
    return text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

function cell(value) {
    return escapeHtml(sanitize(value))
        .replace(/\|/g, '&#124;')
        .replace(/\[/g, '&#91;')
        .replace(/\]/g, '&#93;')
        .replace(/`/g, '&#96;')
        .replace(/\r?\n/g, ' ');
}

function block(value) {
    const text = sanitize(value);
    const limited = text.length > 4000 ? `${text.slice(0, 4000)}\n[Details truncated]` : text;
    return `<pre>${escapeHtml(limited)}</pre>`;
}

function nodeTestFailures(log) {
    const failures = [];
    const lines = log.split(/\r?\n/);
    for (let index = 0; index < lines.length; index += 1) {
        const match = lines[index].match(/^\s*not ok \d+ - (.+)$/);
        if (!match) continue;
        const diagnostic = [];
        for (let next = index + 1; next < lines.length; next += 1) {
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
