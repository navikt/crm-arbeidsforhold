import SUMMARY from '@salesforce/label/c.AAREG_AdminAction_Summary';
import FAILURE_CODES from '@salesforce/label/c.AAREG_AdminAction_FailureCodes';
import ERROR from '@salesforce/label/c.AAREG_AdminAction_Error';

const format = (template, ...values) =>
    values.reduce((text, value, index) => text.replace(`{${index}}`, value), template);

/**
 * Turns action results into one message and an alert variant.
 *
 * @param {Array<{outcome: string, code?: string}>} results One result per target.
 * @returns {{text: string, variant: string}} The message.
 */
export function summarize(results) {
    const list = Array.isArray(results) ? results : [results].filter(Boolean);
    const count = (outcome) => list.filter((result) => result.outcome === outcome).length;
    const succeeded = count('Succeeded');
    const failed = count('Failed');
    const denied = count('Denied');
    const codes = [...new Set(list.filter((result) => result.code).map((result) => result.code))];
    let text = format(SUMMARY, succeeded, failed, denied);
    if (codes.length > 0) {
        text += ' ' + format(FAILURE_CODES, codes.join(', '));
    }
    return { text, variant: failed + denied > 0 ? 'warning' : 'success' };
}

/**
 * Turns a rejected request into a message.
 *
 * @param {object} error The Apex error.
 * @returns {{text: string, variant: string}} The message.
 */
export function describeError(error) {
    return { text: format(ERROR, error?.body?.message ?? error?.message ?? ''), variant: 'error' };
}
