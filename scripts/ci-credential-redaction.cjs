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

function redactWrappedCredential(value) {
    const { decoded } = decodeDiagnostic(value);
    const lines = decoded.split(/\r?\n/);
    if (lines.length < 2) return undefined;
    const hasCredential = (line) =>
        credentialInText.test(line) || authUrlInText.test(line) || /\b(?:Bearer|Basic)\s+\S+/i.test(line);
    for (let index = 0; index < lines.length - 1; index++) {
        if (hasCredential(lines[index]) && lines.slice(index + 1).some((line) => line.trim())) {
            const originalLines = value.split(/\r?\n/);
            const prefix = originalLines.length === lines.length ? originalLines.slice(0, index).join('\n') : '';
            return `${prefix ? `${prefix}\n` : ''}[redacted multiline credential diagnostic]`;
        }
    }
    const joined = decodeDiagnostic(lines.map((line) => line.trimStart()).join('')).decoded;
    if (!lines.some(hasCredential) && hasCredential(joined)) {
        return '[redacted multiline credential diagnostic]';
    }
    return undefined;
}

function redactEncodedUnit(value) {
    const { decoded, exhausted } = decodeDiagnostic(value);
    if (
        decoded !== value &&
        (exhausted ||
            credentialInText.test(decoded) ||
            authUrlInText.test(decoded) ||
            redactStandaloneTokens(redactPlainCredentialAssignments(decoded)) !== decoded)
    ) {
        return '[redacted encoded diagnostic]';
    }
    return value;
}

function redactEncodedCredentials(value) {
    const wrapped = redactWrappedCredential(value);
    if (wrapped !== undefined) return redactEncodedCredentials(wrapped);
    const { decoded } = decodeDiagnostic(value);
    const multilineAssignment = new RegExp(
        `${credentialAssignment}[ \\t]*(?:\\r?\\n|"[^"\\r\\n]*\\r?\\n|'[^'\\r\\n]*\\r?\\n)`,
        'i'
    );
    const joined = decoded.replace(/\r?\n[ \t]*/g, '');
    if (
        decoded !== value &&
        (multilineAssignment.test(decoded) ||
            (credentialInText.test(joined) && !decoded.split('\n').some((line) => credentialInText.test(line))) ||
            (authUrlInText.test(joined) && !authUrlInText.test(decoded)))
    ) {
        return '[redacted multiline encoded diagnostic]';
    }
    const lines = value.split('\n').map((line) => redactEncodedUnit(line));
    return redactEncodedUnit(lines.join('\n'));
}

function redactCredentialAssignments(value) {
    const wrapped = redactWrappedCredential(value);
    if (wrapped !== undefined) return redactEncodedCredentials(redactPlainCredentialAssignments(wrapped));
    return redactEncodedCredentials(redactPlainCredentialAssignments(value));
}

function redactKnownSecrets(value) {
    const secrets = Object.entries(process.env)
        .filter(
            ([name, secret]) =>
                /(?:SECRET|TOKEN|PASSWORD|AUTH_URL|(?:API|PACKAGE|INSTALLATION)_?KEY|CREDENTIAL)/i.test(name) &&
                secret?.length >= 8
        )
        .map(([, secret]) => secret);
    let text = value;
    for (const secret of secrets) {
        text = text.split(secret).join('[REDACTED]');
    }
    if (secrets.length === 0) return text;
    const { decoded } = decodeDiagnostic(text);
    const remaining = decoded
        .split(/\r?\n/)
        .map((line, index) =>
            secrets.reduce((part, secret) => part.split(secret).join('[redacted]'), index ? line.trimStart() : line)
        )
        .join('');
    const joined = decodeDiagnostic(remaining).decoded;
    if (secrets.some((secret) => joined.includes(secret))) return '[REDACTED MULTILINE DIAGNOSTIC]';
    return text
        .split('\n')
        .map((line) => {
            const result = decodeDiagnostic(line);
            return result.exhausted || secrets.some((secret) => result.decoded.includes(secret))
                ? '[redacted encoded diagnostic]'
                : line;
        })
        .join('\n');
}

module.exports = { redactCredentialAssignments, redactKnownSecrets, redactStandaloneTokens };
