import { createElement } from 'lwc';
import Overview from 'c/aaregAccessRequestOverview';
import getAvailability from '@salesforce/apex/AAREG_RequestOverviewController.getAvailability';
import getOverview from '@salesforce/apex/AAREG_RequestOverviewController.getOverview';

jest.mock('@salesforce/apex/AAREG_RequestOverviewController.getAvailability', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_RequestOverviewController.getOverview', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/customPermission/AAREG_Access_Request_Overview', () => ({ __esModule: true, default: true }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_P360CaseViewController.getCaseView', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_P360CaseViewController.downloadFile', () => ({ default: jest.fn() }), {
    virtual: true
});

const flush = async () => {
    for (let index = 0; index < 6; index++) {
        await Promise.resolve();
    }
};

function render(section = 'overview') {
    const element = createElement('c-aareg-access-request-overview', { is: Overview });
    element.recordId = 'request-1';
    element.section = section;
    document.body.appendChild(element);
    return element;
}

describe('Access Request record page', () => {
    beforeEach(() => {
        getAvailability.mockResolvedValue({ enabled: true, canViewP360: true });
    });

    afterEach(() => {
        document.body.replaceChildren();
        jest.resetAllMocks();
    });

    it('does not fetch data or mount the P360 view while switched off', async () => {
        getAvailability.mockResolvedValue({ enabled: false, canViewP360: false });
        const overview = render();
        const archive = render('p360');
        await flush();
        expect(getOverview).not.toHaveBeenCalled();
        expect(overview.shadowRoot.querySelector('section')).toBeNull();
        expect(archive.shadowRoot.querySelector('c-aareg-p360-case-view')).toBeNull();
    });

    it('does not instantiate the P360 component without its separate permission', async () => {
        getAvailability.mockResolvedValue({ enabled: true, canViewP360: false });
        const { shadowRoot } = render('p360');
        await flush();
        expect(shadowRoot.querySelector('c-aareg-p360-case-view')).toBeNull();
        expect(shadowRoot.textContent).toContain('AAREG_RequestOverview_Hidden');
    });

    it('distinguishes a missing agreement from a decision hidden by access', async () => {
        getOverview.mockResolvedValue({
            organizationName: 'Testverksemd',
            application: { name: 'S-1', status: 'Submitted', legalBasis: ['Test basis'] },
            decisionHidden: true
        });
        const { shadowRoot } = render();
        await flush();
        expect(shadowRoot.textContent).toContain('Testverksemd');
        expect(shadowRoot.textContent).toContain('Submitted');
        expect(shadowRoot.textContent).toContain('Test basis');
        expect(shadowRoot.textContent).toContain('AAREG_RequestOverview_Hidden');
        expect(shadowRoot.textContent).toContain('AAREG_RequestOverview_NoAgreement');
    });

    it('shows all empty cards for an Access Request without related records', async () => {
        getOverview.mockResolvedValue({});
        const { shadowRoot } = render();
        await flush();
        expect(shadowRoot.querySelector('[role="alert"]')).toBeNull();
        expect(shadowRoot.textContent).toContain('AAREG_RequestOverview_NoApplication');
        expect(shadowRoot.textContent).toContain('AAREG_RequestOverview_NoDecision');
        expect(shadowRoot.textContent).toContain('AAREG_RequestOverview_NoAgreement');
    });

    it('shows all summary cards and preserves unknown values as unknown', async () => {
        getOverview.mockResolvedValue({
            organizationNumber: '999999999',
            caseHandlerName: 'Test Handler',
            p360CaseNumber: 'CASE-001',
            application: { status: 'Approved', submittedDate: '2026-01-01', deadline: '2026-01-10' },
            decision: { result: 'Granted', releasedToP360: false },
            agreement: { status: 'Terminated', apiAccess: true, terminatedDate: '2026-06-01' }
        });
        const { shadowRoot } = render();
        await flush();
        expect(shadowRoot.textContent).toContain('CASE-001');
        expect(shadowRoot.textContent).toContain('Test Handler');
        expect(shadowRoot.textContent).toContain('Granted');
        expect(shadowRoot.textContent).toContain('Terminated');
        expect(shadowRoot.textContent).toContain('AAREG_RequestOverview_ApiAccess');
        expect(shadowRoot.textContent).toContain('AAREG_RequestOverview_Unknown');
        expect(shadowRoot.querySelectorAll('lightning-formatted-date-time')).toHaveLength(3);
    });

    it('does not expose server error details', async () => {
        getOverview.mockRejectedValue({ body: { message: 'Sensitive result' } });
        const { shadowRoot } = render();
        await flush();
        expect(shadowRoot.querySelector('[role="alert"]').textContent).toContain('AAREG_RequestOverview_Unavailable');
        expect(shadowRoot.textContent).not.toContain('Sensitive result');
    });

    it('clears the previous record and ignores a stale response after navigating', async () => {
        let finishFirst;
        getOverview
            .mockReturnValueOnce(new Promise((resolve) => (finishFirst = resolve)))
            .mockResolvedValueOnce({ organizationName: 'Second organisation' });
        const element = render();
        await flush();
        element.recordId = 'request-2';
        await flush();
        finishFirst({ organizationName: 'First organisation' });
        await flush();
        expect(element.shadowRoot.textContent).toContain('Second organisation');
        expect(element.shadowRoot.textContent).not.toContain('First organisation');
    });

    it('passes the record to the existing P360 view without loading overview data', async () => {
        const { shadowRoot } = render('p360');
        await flush();
        expect(shadowRoot.querySelector('c-aareg-p360-case-view').recordId).toBe('request-1');
        expect(getOverview).not.toHaveBeenCalled();
    });
});
