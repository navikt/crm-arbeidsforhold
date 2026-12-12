const credentialKey = String.raw`(?:access[_-]?token|refresh[_-]?token|client[_-]?secret|consumer[_-]?secret|password|(?:sfdx[_-]?)?auth[_-]?url|authorization|api[_-]?key|token|secret)`;
const credentialAssignment = String.raw`(?:(["'])\b${credentialKey}\b\1|\b${credentialKey}\b)\s*[:=]`;
const credentialPrefix = new RegExp(`${credentialAssignment}\\s*`, 'iy');
const credentialInText = new RegExp(credentialAssignment, 'i');
const authUrl = /\b(?:force|sfdx):\/\/[^\s"'<>]+/iy;
const authUrlInText = /\b(?:force|sfdx):\/\//i;

function quotedEnd(value, start) {
    const quote = value[start];
    let escaped = false;
    for (let index = start + 1; index < value.length; index++) {
        if (escaped) escaped = false;
        else if (value[index] === '\\') escaped = true;
        else if (
            value[index] === quote &&
            !(quote === "'" && /[a-z0-9_]/i.test(value[index - 1]) && /[a-z0-9_]/i.test(value[index + 1] ?? ''))
        )
            return index + 1;
    }
    return value.length;
}

function containerEnd(value, start) {
    const stack = [value[start] === '{' ? '}' : ']'];
    let index = start + 1;
    while (index < value.length) {
        const character = value[index];
        if (character === '"' || character === "'") {
            index = quotedEnd(value, index);
            continue;
        }
        if (character === '{' || character === '[') stack.push(character === '{' ? '}' : ']');
        else if (character === '}' || character === ']') {
            if (stack.pop() !== character) return value.length;
            if (stack.length === 0) return index + 1;
        }
        index++;
    }
    return value.length;
}

function credentialValueEnd(value, start) {
    if (value[start] === '"' || value[start] === "'") return quotedEnd(value, start);
    let structured = value[start] === '{' || value[start] === '[';
    let index = start;
    let schemeAllowed = true;
    while (index < value.length) {
        if (schemeAllowed) {
            const scheme = /^(?:Bearer|Basic)\s+/i.exec(value.slice(index));
            if (scheme) index += scheme[0].length;
            schemeAllowed = false;
        }
        const character = value[index];
        credentialPrefix.lastIndex = index;
        const nested = credentialPrefix.exec(value);
        if (nested) {
            index = credentialPrefix.lastIndex;
            schemeAllowed = true;
            structured = false;
            continue;
        }
        if (structured && index > start && /[}\]"']/.test(character)) break;
        if (character === '"' || character === "'") {
            index = quotedEnd(value, index);
        } else if (character === '{' || character === '[') {
            index = containerEnd(value, index);
        } else if (/[\s,]/.test(character)) {
            break;
        } else index++;
    }
    return index;
}

function redactPlainCredentialAssignments(value) {
    let result = '';
    let cursor = 0;
    let index = 0;

    while (index < value.length) {
        authUrl.lastIndex = index;
        const url = authUrl.exec(value);
        if (url) {
            result += `${value.slice(cursor, index)}[redacted Salesforce auth URL]`;
            cursor = authUrl.lastIndex;
            index = cursor;
            continue;
        }
        credentialPrefix.lastIndex = index;
        const match = credentialPrefix.exec(value);
        if (match) {
            const start = credentialPrefix.lastIndex;
            const end = credentialValueEnd(value, start);
            if (end > start) {
                result += `${value.slice(cursor, index)}${match[0]}"[redacted]"`;
                cursor = end;
                index = end;
                continue;
            }
        }
        const character = value[index];
        if (character === '"' || (character === "'" && !/[a-z0-9_]/i.test(value[index - 1] ?? ''))) {
            const end = quotedEnd(value, index);
            const quoted = value.slice(index, end);
            if (credentialInText.test(quoted) || authUrlInText.test(quoted)) {
                result += `${value.slice(cursor, index)}"[redacted]"`;
                cursor = end;
            }
            index = end;
        } else index++;
    }
    return result + value.slice(cursor);
}

function redactStandaloneTokens(value) {
    const token =
        /(?<![A-Za-z0-9_-])(?:eyJ[A-Za-z0-9_-]{5,}\.[A-Za-z0-9_-]{2,}|[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,})\.[A-Za-z0-9_-]{20,}(?![A-Za-z0-9_-])/g;
    const redacted = value.replace(token, '[redacted token]');
    const joined = redacted.replace(/\r?\n[ \t]*/g, '');
    return token.test(joined) ? '[redacted multiline token diagnostic]' : redacted;
}

function decodeDiagnostic(value) {
    let decoded = value;
    for (let pass = 0; pass < 16; pass++) {
        const next = decoded.replace(
            /\\(?:u([0-9a-f]{4})|x([0-9a-f]{2})|(["'\\/]))|%([0-9a-f]{2})/gi,
            (match, unicode, hex, escaped, percent) =>
                escaped || String.fromCharCode(parseInt(unicode || hex || percent, 16))
        );
        if (next === decoded) return { decoded, exhausted: false };
        decoded = next;
    }
    return { decoded, exhausted: true };
}

function redactEncodedUnit(value, secrets) {
    const { decoded, exhausted } = decodeDiagnostic(value);
    if (
        decoded !== value &&
        (exhausted ||
            credentialInText.test(decoded) ||
            authUrlInText.test(decoded) ||
            redactStandaloneTokens(redactPlainCredentialAssignments(decoded)) !== decoded ||
            secrets.some((secret) => decoded.includes(secret)))
    ) {
        return '[redacted encoded diagnostic]';
    }
    return value;
}

function redactEncodedCredentials(value, secrets = []) {
    const { decoded } = decodeDiagnostic(value);
    const multilineAssignment = new RegExp(
        `${credentialAssignment}[ \\t]*(?:\\r?\\n|"[^"\\r\\n]*\\r?\\n|'[^'\\r\\n]*\\r?\\n)`,
        'i'
    );
    const joined = decoded.replace(/\r?\n[ \t]*/g, '');
    const remaining = decoded
        .split(/\r?\n/)
        .map((line, index) =>
            secrets.reduce((text, secret) => text.split(secret).join('[redacted]'), index ? line.trimStart() : line)
        )
        .join('');
    const joinedRemaining = decodeDiagnostic(remaining).decoded;
    if (
        secrets.some((secret) => joinedRemaining.includes(secret)) ||
        (decoded !== value &&
            (multilineAssignment.test(decoded) ||
                (credentialInText.test(joined) && !decoded.split('\n').some((line) => credentialInText.test(line))) ||
                (authUrlInText.test(joined) && !authUrlInText.test(decoded))))
    ) {
        return '[redacted multiline encoded diagnostic]';
    }
    const lines = value.split('\n').map((line) => redactEncodedUnit(line, secrets));
    return redactEncodedUnit(lines.join('\n'), secrets);
}

function redactCredentialAssignments(value) {
    return redactEncodedCredentials(redactPlainCredentialAssignments(value));
}

module.exports = { redactCredentialAssignments, redactEncodedCredentials, redactStandaloneTokens };
