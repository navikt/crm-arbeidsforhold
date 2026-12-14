import { createElement } from 'lwc';
import AaregAdminOperativeActions from 'c/aaregAdminOperativeActions';
import getApplicationActions from '@salesforce/apex/AAREG_AdminActionController.getApplicationActions';
import getCaseHandlers from '@salesforce/apex/AAREG_AdminActionController.getCaseHandlers';
import changeCaseHandler from '@salesforce/apex/AAREG_AdminActionController.changeCaseHandler';
import releaseDecisions from '@salesforce/apex/AAREG_AdminActionController.releaseDecisions';
import endAgreementRevision from '@salesforce/apex/AAREG_AdminActionController.endAgreementRevision';

jest.mock('@salesforce/apex/AAREG_AdminActionController.getApplicationActions', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_AdminActionController.getCaseHandlers', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_AdminActionController.changeCaseHandler', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_AdminActionController.releaseDecisions', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_AdminActionController.endAgreementRevision', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/label/c.AAREG_AdminAction_Summary', () => ({ default: '{0} ok, {1} failed, {2} denied.' }), {
    virtual: true
});
jest.mock('@salesforce/label/c.AAREG_AdminAction_FailureCodes', () => ({ default: 'Reasons: {0}' }), {
    virtual: true
});
jest.mock('@salesforce/label/c.AAREG_AdminAction_Error', () => ({ default: 'Not performed: {0}' }), {
    virtual: true
});

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

const ENABLED = {
    enabled: true,
    canRetryJobs: true,
    canReleaseDecisions: true,
    canChangeCaseHandler: true,
    canEndRevision: true,
    maxRecords: 200
};

function actions(context = ENABLED) {
    return {
        context,
        caseHandlerId: '005A',
        caseHandlerName: 'Kari',
        decisions: [
            { id: 'a0D1', name: 'VED-1', released: false },
            { id: 'a0D2', name: 'VED-2', released: true }
        ],
        agreementsUnderRevision: [{ id: 'a0A1', name: 'AVT-1', lastModified: '2026-01-01T10:00:00.000Z' }]
    };
}

async function mount() {
    const element = createElement('c-aareg-admin-operative-actions', { is: AaregAdminOperativeActions });
    element.applicationId = 'a0P1';
    document.body.appendChild(element);
    await flush();
    return element;
}

async function confirm(element, justification = 'CASE_HANDLING') {
    const dialog = element.shadowRoot.querySelector('c-aareg-admin-action-dialog');
    dialog.dispatchEvent(new CustomEvent('confirm', { detail: { justification } }));
    await flush();
}

const query = (element, selector) => element.shadowRoot.querySelector(selector);

describe('c-aareg-admin-operative-actions', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('renders nothing when the feature flag is off', async () => {
        getApplicationActions.mockResolvedValue(actions({ ...ENABLED, enabled: false }));
        const element = await mount();
        expect(getApplicationActions).toHaveBeenCalledWith({ applicationId: 'a0P1' });
        expect(query(element, '[data-id="operative-actions"]')).toBeNull();
        expect(element.shadowRoot.querySelectorAll('lightning-button')).toHaveLength(0);
    });

    it('renders nothing when the user has no action permission', async () => {
        getApplicationActions.mockResolvedValue(
            actions({ enabled: true, canChangeCaseHandler: false, canReleaseDecisions: false, canEndRevision: false })
        );
        const element = await mount();
        expect(query(element, '[data-id="operative-actions"]')).toBeNull();
    });

    it('reports an initial fetch failure without exposing any actions', async () => {
        getApplicationActions.mockRejectedValue(new Error('Actions could not be loaded'));
        const element = await mount();
        expect(query(element, '[role="alert"]').textContent).toContain('Actions could not be loaded');
        expect(query(element, '[data-id="operative-actions"]')).toBeNull();
    });

    it('keeps the action result and reports a failed reload', async () => {
        getApplicationActions.mockResolvedValueOnce(actions()).mockRejectedValueOnce(new Error('Reload failed'));
        releaseDecisions.mockResolvedValue([{ targetId: 'a0D1', outcome: 'Succeeded' }]);
        const element = await mount();
        query(element, '[data-action="release"]').click();
        await flush();
        await confirm(element);
        expect(query(element, '[role="alert"]').textContent).toContain('Reload failed');
        expect(query(element, '[data-id="message"]').textContent).toBe('1 ok, 0 failed, 0 denied.');
        expect(query(element, '[data-id="operative-actions"]')).toBeNull();
    });

    it('returns focus to the button that opened a cancelled dialog', async () => {
        getApplicationActions.mockResolvedValue(actions());
        const element = await mount();
        const opener = query(element, '[data-action="end-revision"]');
        const focus = jest.spyOn(opener, 'focus');
        opener.click();
        await flush();
        query(element, 'c-aareg-admin-action-dialog').dispatchEvent(new CustomEvent('cancel'));
        await flush();
        expect(focus).toHaveBeenCalledTimes(1);
    });

    it('focuses the result if the completed action removes its opener', async () => {
        const refreshed = actions();
        refreshed.decisions[0].released = true;
        getApplicationActions.mockResolvedValueOnce(actions()).mockResolvedValueOnce(refreshed);
        releaseDecisions.mockResolvedValue([{ targetId: 'a0D1', outcome: 'Succeeded' }]);
        const element = await mount();
        query(element, '[data-action="release"]').click();
        await flush();
        await confirm(element);
        expect(query(element, '[data-action="release"]')).toBeNull();
        expect(element.shadowRoot.activeElement).toBe(query(element, '[data-id="message"]'));
    });

    it('only shows buttons for permitted actions and unreleased decisions', async () => {
        getApplicationActions.mockResolvedValue(
            actions({ ...ENABLED, canChangeCaseHandler: false, canEndRevision: false })
        );
        const element = await mount();
        expect(query(element, '[data-id="change-case-handler"]')).toBeNull();
        expect(query(element, '[data-action="end-revision"]')).toBeNull();
        const release = element.shadowRoot.querySelectorAll('[data-action="release"]');
        expect(release).toHaveLength(1);
        expect(release[0].dataset.id).toBe('a0D1');
    });

    it('changes the case handler with the chosen user and justification', async () => {
        getApplicationActions.mockResolvedValue(actions());
        getCaseHandlers.mockResolvedValue([{ label: 'Ola', value: '005B' }]);
        changeCaseHandler.mockResolvedValue({ targetId: 'a0P1', outcome: 'Succeeded' });
        const element = await mount();
        query(element, '[data-id="change-case-handler"]').click();
        await flush();
        const combobox = query(element, 'lightning-combobox[data-id="case-handler"]');
        expect(combobox.options).toEqual([{ label: 'Ola', value: '005B' }]);
        expect(query(element, 'c-aareg-admin-action-dialog').disabled).toBe(true);
        combobox.dispatchEvent(new CustomEvent('change', { detail: { value: '005B' } }));
        await flush();
        expect(query(element, 'c-aareg-admin-action-dialog').disabled).toBe(false);

        await confirm(element);
        expect(changeCaseHandler).toHaveBeenCalledWith({
            applicationId: 'a0P1',
            caseHandlerId: '005B',
            justification: 'CASE_HANDLING'
        });
        expect(query(element, 'c-aareg-admin-action-dialog')).toBeNull();
        expect(query(element, '[data-id="message"]').textContent).toBe('1 ok, 0 failed, 0 denied.');
        expect(getApplicationActions).toHaveBeenCalledTimes(2);
    });

    it('releases one decision and reports failure codes', async () => {
        getApplicationActions.mockResolvedValue(actions());
        releaseDecisions.mockResolvedValue([{ targetId: 'a0D1', outcome: 'Failed', code: 'ALREADY_RELEASED' }]);
        const element = await mount();
        query(element, '[data-action="release"]').click();
        await flush();
        await confirm(element);
        expect(releaseDecisions).toHaveBeenCalledWith({ decisionIds: ['a0D1'], justification: 'CASE_HANDLING' });
        expect(query(element, '[data-id="message"]').textContent).toBe(
            '0 ok, 1 failed, 0 denied. Reasons: ALREADY_RELEASED'
        );
    });

    it('ends a revision with the chosen outcome and the loaded timestamp', async () => {
        getApplicationActions.mockResolvedValue(actions());
        endAgreementRevision.mockResolvedValue({ targetId: 'a0A1', outcome: 'Succeeded' });
        const element = await mount();
        query(element, '[data-action="end-revision"]').click();
        await flush();
        const outcome = query(element, 'lightning-radio-group[data-id="outcome"]');
        expect(outcome.options.map((option) => option.value)).toEqual(['Continued', 'Changed']);
        outcome.dispatchEvent(new CustomEvent('change', { detail: { value: 'Changed' } }));
        await confirm(element);
        expect(endAgreementRevision).toHaveBeenCalledWith({
            agreementId: 'a0A1',
            outcome: 'Changed',
            expectedLastModified: '2026-01-01T10:00:00.000Z',
            justification: 'CASE_HANDLING'
        });
    });

    it('shows the error code when the server refuses the action', async () => {
        getApplicationActions.mockResolvedValue(actions());
        releaseDecisions.mockRejectedValue({ body: { message: 'FEATURE_OFF' } });
        const element = await mount();
        query(element, '[data-action="release"]').click();
        await flush();
        await confirm(element);
        expect(query(element, '[data-id="message"]').textContent).toBe('Not performed: FEATURE_OFF');
    });
});
