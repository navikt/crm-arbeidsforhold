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
    const jwt = String.raw`eyJ[A-Za-z0-9_-]{5,}\.[A-Za-z0-9_-]{2,}`;
    const signature = String.raw`\.[A-Za-z0-9_-]{20,}(?![A-Za-z0-9_-])`;
    const token = new RegExp(
        String.raw`(?<![A-Za-z0-9_-])(?:${jwt}|[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,})${signature}`,
        'g'
    );
    const redacted = value.replace(token, '[redacted token]');
    const lines = redacted.split(/\r?\n[ \t]*/);
    if (lines.length === 1) return redacted;

    const joined = lines.join('');
    const marker = '[redacted multiline token diagnostic]';
    if (token.test(joined)) return marker;

    const jwtAtLineStart = new RegExp(`${jwt}${signature}`, 'y');
    let offset = 0;
    for (const line of lines.slice(0, -1)) {
        offset += line.length;
        jwtAtLineStart.lastIndex = offset;
        if (jwtAtLineStart.test(joined)) return marker;
    }
    return redacted;
}

function decodePercentBytes(value) {
    let result = '';
    for (let index = 0; index < value.length;) {
        const first = Number.parseInt(value.slice(index + 1, index + 3), 16);
        const length =
            first < 0x80
                ? 1
                : first >= 0xc2 && first <= 0xdf
                  ? 2
                  : first >= 0xe0 && first <= 0xef
                    ? 3
                    : first >= 0xf0 && first <= 0xf4
                      ? 4
                      : 0;
        const encoded = value.slice(index, index + length * 3);
        if (length > 0 && encoded.length === length * 3) {
            const bytes = Buffer.from(encoded.replace(/%/g, ''), 'hex');
            const text = bytes.toString('utf8');
            if (Buffer.from(text, 'utf8').equals(bytes)) {
                result += text;
                index += length * 3;
                continue;
            }
        }
        result += value.slice(index, index + 3);
        index += 3;
    }
    return result;
}

function decodeDiagnostic(value) {
    let decoded = value;
    for (let pass = 0; pass < 16; pass++) {
        const next = decoded
            .replace(
                /\\(?:u([0-9a-f]{4})|x([0-9a-f]{2})|(["'\\/]))/gi,
                (match, unicode, hex, escaped) => escaped || String.fromCharCode(parseInt(unicode || hex, 16))
            )
            .replace(/(?:%[0-9a-f]{2})+/gi, decodePercentBytes);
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
        .flatMap(([, secret]) => [
            secret,
            ...(secret.includes('\n') ? secret.split(/\r?\n/).filter((line) => line.length >= 8) : [])
        ])
        .sort((left, right) => right.length - left.length);
    if (secrets.length === 0) return value;
    let text = value;
    for (const secret of secrets) {
        if (!secret.includes('\n')) continue;
        text = text.split(secret).join('[REDACTED]');
        text = text.split(secret.replace(/\r\n/g, '\n')).join('[REDACTED]');
    }
    const { decoded } = decodeDiagnostic(text);
    const lines = decoded.split(/\r?\n/);
    if (
        secrets.some((secret) => {
            const remaining = lines
                .map((line, index) => (index ? line.trimStart() : line).split(secret).join('[redacted]'))
                .join('');
            return decodeDiagnostic(remaining).decoded.includes(secret);
        })
    ) {
        return '[REDACTED MULTILINE DIAGNOSTIC]';
    }
    return text
        .split('\n')
        .map((line) => {
            const result = decodeDiagnostic(line);
            if (
                result.exhausted ||
                (result.decoded !== line && secrets.some((secret) => result.decoded.includes(secret)))
            ) {
                return '[redacted encoded diagnostic]';
            }
            return secrets.reduce((text, secret) => text.split(secret).join('[REDACTED]'), line);
        })
        .join('\n');
}

module.exports = { decodeDiagnostic, redactCredentialAssignments, redactKnownSecrets, redactStandaloneTokens };
