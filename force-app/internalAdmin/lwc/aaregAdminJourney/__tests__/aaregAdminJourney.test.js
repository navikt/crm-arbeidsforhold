import { createElement } from 'lwc';
import AaregAdminJourney from 'c/aaregAdminJourney';
import getJourney from '@salesforce/apex/AAREG_AdminJourneyController.getJourney';
import getAccessRequestJourney from '@salesforce/apex/AAREG_AdminJourneyController.getAccessRequestJourney';
import getMoreAccessRequestJourneyEvents from '@salesforce/apex/AAREG_AdminJourneyController.getMoreAccessRequestJourneyEvents';
import isAccessRequestJourneyEnabled from '@salesforce/apex/AAREG_AdminJourneyController.isAccessRequestJourneyEnabled';
import loadMoreLabel from '@salesforce/label/c.AAREG_AdminJourney_LoadMore';

jest.mock('@salesforce/label/c.AAREG_AdminJourney_LoadMore', () => ({ default: 'Load more: {0}' }), { virtual: true });
jest.mock('@salesforce/apex/AAREG_AdminJourneyController.getJourney', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_AdminJourneyController.getAccessRequestJourney', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock(
    '@salesforce/apex/AAREG_AdminJourneyController.getMoreAccessRequestJourneyEvents',
    () => ({ default: jest.fn() }),
    { virtual: true }
);

jest.mock(
    '@salesforce/apex/AAREG_AdminJourneyController.isAccessRequestJourneyEnabled',
    () => ({ default: jest.fn() }),
    { virtual: true }
);

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

const JOURNEY = {
    applicationId: 'a0A1',
    applicationName: 'APP-1',
    entries: [
        { timestamp: '2026-11-01T10:00:00Z', source: 'Application__c', title: 'Søknad oppretta', recordId: 'a0A1' },
        {
            timestamp: '2026-11-02T10:00:00Z',
            source: 'P360_Archive_Job__c',
            title: 'P360-jobb',
            detail: 'corr-1',
            recordId: 'a0J1'
        }
    ],
    missingSteps: ['Arkivert i P360'],
    hiddenCount: 2,
    notes: ['SMS blir knytt til henvendingar.']
};

function mount(recordId, objectApiName) {
    const element = createElement('c-aareg-admin-journey', { is: AaregAdminJourney });
    if (objectApiName) {
        element.objectApiName = objectApiName;
    }
    if (recordId) {
        element.recordId = recordId;
    }
    document.body.appendChild(element);
    return element;
}

describe('c-aareg-admin-journey', () => {
    beforeEach(() => {
        isAccessRequestJourneyEnabled.mockResolvedValue(true);
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.resetAllMocks();
    });

    it('loads the journey for the record page application', async () => {
        getJourney.mockResolvedValue(JOURNEY);
        const element = mount('a0A1');
        await flush();

        expect(getJourney).toHaveBeenCalledWith({ applicationId: 'a0A1' });
        const items = element.shadowRoot.querySelectorAll('li[data-source]');
        expect(items).toHaveLength(2);
        expect(element.shadowRoot.textContent).toContain('Alt som har skjedd med éin søknad');
        expect(element.shadowRoot.textContent).toContain('Ikkje registrert: Arkivert i P360');
        expect(element.shadowRoot.textContent).toContain('2 postar er skjulte');
        expect(element.shadowRoot.querySelector('c-aareg-admin-operative-actions').applicationId).toBe('a0A1');
    });

    it('refreshes the journey after an action while keeping the actions mounted', async () => {
        let finishRefresh;
        getJourney.mockResolvedValueOnce(JOURNEY).mockReturnValueOnce(
            new Promise((resolve) => {
                finishRefresh = resolve;
            })
        );
        const element = mount();
        await flush();
        element.shadowRoot
            .querySelector('lightning-record-picker')
            .dispatchEvent(new CustomEvent('change', { detail: { recordId: 'a0A1' } }));
        await flush();
        const child = element.shadowRoot.querySelector('c-aareg-admin-operative-actions');
        child.dispatchEvent(new CustomEvent('actioncomplete'));
        await flush();
        expect(getJourney).toHaveBeenCalledTimes(2);
        expect(getJourney).toHaveBeenLastCalledWith({ applicationId: 'a0A1' });
        expect(element.shadowRoot.querySelector('c-aareg-admin-operative-actions')).toBe(child);

        finishRefresh({ ...JOURNEY, entries: [{ ...JOURNEY.entries[0], title: 'Ny saksbehandlar' }] });
        await flush();
        expect(element.shadowRoot.textContent).toContain('Ny saksbehandlar');
        expect(element.shadowRoot.querySelector('c-aareg-admin-operative-actions')).toBe(child);
    });

    it('retains the action result component and shows a journey refresh failure', async () => {
        getJourney.mockResolvedValueOnce(JOURNEY).mockRejectedValueOnce(new Error('Journey refresh failed'));
        const element = mount('a0A1');
        await flush();
        const child = element.shadowRoot.querySelector('c-aareg-admin-operative-actions');
        child.dispatchEvent(new CustomEvent('actioncomplete'));
        await flush();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toBe('Journey refresh failed');
        expect(element.shadowRoot.querySelector('c-aareg-admin-operative-actions')).toBe(child);
    });

    it('loads the full journey for an Access Request record page', async () => {
        getAccessRequestJourney.mockResolvedValue({
            ...JOURNEY,
            accessRequestId: 'a0R1',
            accessRequestName: 'AAREG-0001'
        });
        const element = mount('a0R1', 'Access_Request__c');
        await flush();

        expect(getAccessRequestJourney).toHaveBeenCalledWith({ accessRequestId: 'a0R1' });
        expect(element.shadowRoot.textContent).toContain('AAREG-0001');
        expect(element.shadowRoot.textContent).toContain('søknadene under tilgangsførespurnaden');
        expect(element.shadowRoot.querySelector('c-aareg-admin-operative-actions')).toBeNull();
    });

    it('renders nothing on an Access Request record page while the timeline is switched off', async () => {
        isAccessRequestJourneyEnabled.mockResolvedValue(false);
        const element = mount('a0R1', 'Access_Request__c');
        await flush();

        expect(getAccessRequestJourney).not.toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('lightning-card')).toBeNull();
        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
    });

    it('renders nothing on an Access Request record page when the switch cannot be read', async () => {
        isAccessRequestJourneyEnabled.mockRejectedValue(new Error('no access'));
        const element = mount('a0R1', 'Access_Request__c');
        await flush();

        expect(getAccessRequestJourney).not.toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('lightning-card')).toBeNull();
    });

    it('keeps the current timeline visible when a previous record flag check resolves late', async () => {
        let resolvePreviousFlag;
        let resolveCurrentFlag;
        isAccessRequestJourneyEnabled
            .mockReturnValueOnce(
                new Promise((resolve) => {
                    resolvePreviousFlag = resolve;
                })
            )
            .mockReturnValueOnce(
                new Promise((resolve) => {
                    resolveCurrentFlag = resolve;
                })
            );
        getAccessRequestJourney.mockImplementation(({ accessRequestId }) =>
            Promise.resolve({
                ...JOURNEY,
                accessRequestId,
                accessRequestName: accessRequestId === 'a0R1' ? 'AAREG-0001' : 'AAREG-0002'
            })
        );
        const element = mount('a0R1', 'Access_Request__c');
        await flush();

        element.recordId = 'a0R2';
        await flush();
        resolveCurrentFlag(true);
        await flush();
        resolvePreviousFlag(false);
        await flush();

        expect(getAccessRequestJourney).toHaveBeenCalledTimes(1);
        expect(getAccessRequestJourney).toHaveBeenCalledWith({ accessRequestId: 'a0R2' });
        expect(element.shadowRoot.textContent).toContain('AAREG-0002');
        expect(element.shadowRoot.querySelector('lightning-card')).not.toBeNull();
    });

    it('reports no duplicate list keys for distinct history rows at the same timestamp', async () => {
        const historyEntry = {
            timestamp: '2026-11-01T10:00:00Z',
            source: 'Application__History',
            title: 'Endra Status',
            recordId: 'a0A1'
        };
        getJourney.mockResolvedValue({
            ...JOURNEY,
            entries: [
                { ...historyEntry, sourceRecordId: 'a0H1', detail: 'Draft → Submitted' },
                { ...historyEntry, sourceRecordId: 'a0H2', detail: 'Submitted → In Progress' }
            ]
        });
        const renderError = jest.spyOn(console, 'error');
        try {
            const element = mount('a0A1');
            await flush();

            expect(element.shadowRoot.querySelectorAll('li[data-source="Application__History"]')).toHaveLength(2);
            expect(renderError.mock.calls.flat().join(' ')).not.toMatch(/duplicat.*key/i);
        } finally {
            renderError.mockRestore();
        }
    });

    it('loads the next page for a truncated source', async () => {
        const continuation = {
            source: 'Task',
            afterTimestamp: '2026-11-03T10:00:00Z',
            afterRecordId: '00T1'
        };
        getAccessRequestJourney.mockResolvedValue({
            accessRequestId: 'a0R1',
            accessRequestName: 'AAREG-0001',
            entries: [{ timestamp: '2026-11-02T10:00:00Z', source: 'Task', title: 'Oppgåve 1', recordId: '00T1' }],
            continuations: [continuation],
            missingSteps: [],
            hiddenCount: 0,
            notes: []
        });
        getMoreAccessRequestJourneyEvents.mockResolvedValue({
            entries: [{ timestamp: '2026-11-04T10:00:00Z', source: 'Task', title: 'Oppgåve 2', recordId: '00T2' }],
            continuations: [],
            missingSteps: [],
            hiddenCount: 0,
            notes: []
        });
        const element = mount('a0R1', 'Access_Request__c');
        await flush();

        const nextPage = element.shadowRoot.querySelector('lightning-button[data-source="Task"]');
        expect(nextPage).not.toBeNull();
        expect(nextPage.label).toBe(loadMoreLabel.replace('{0}', 'Oppgåve'));
        nextPage.dispatchEvent(new CustomEvent('click'));
        await flush();

        expect(getMoreAccessRequestJourneyEvents).toHaveBeenCalledWith({
            accessRequestId: 'a0R1',
            source: 'Task',
            afterTimestamp: continuation.afterTimestamp,
            afterRecordId: continuation.afterRecordId
        });
        expect([...element.shadowRoot.querySelectorAll('li[data-source="Task"]')]).toHaveLength(2);
        expect(element.shadowRoot.querySelector('lightning-button[data-source="Task"]')).toBeNull();
    });

    it('shows SMS as a case-handling event with its own source label', async () => {
        getAccessRequestJourney.mockResolvedValue({
            accessRequestId: 'a0R1',
            accessRequestName: 'AAREG-0001',
            entries: [
                {
                    timestamp: '2026-11-03T10:00:00Z',
                    source: 'SMS__c',
                    title: 'SMS',
                    detail: 'Status: Sent, type: Security Alert',
                    recordId: 'a0S1'
                }
            ],
            missingSteps: [],
            hiddenCount: 0,
            notes: [],
            continuations: []
        });
        const element = mount('a0R1', 'Access_Request__c');
        await flush();

        const [item] = element.shadowRoot.querySelectorAll('li[data-source="SMS__c"]');
        expect(item.dataset.phase).toBe('CASE_HANDLING');
        const badges = [...item.querySelectorAll('.slds-badge')].map((badge) => badge.textContent);
        expect(badges).toContain('SMS');
    });

    it('filters agreement-linked files under the agreement phase', async () => {
        getAccessRequestJourney.mockResolvedValue({
            accessRequestId: 'a0R1',
            accessRequestName: 'AAREG-0001',
            entries: [
                {
                    timestamp: '2026-11-04T10:00:00Z',
                    source: 'ContentDocument',
                    phase: 'AGREEMENT',
                    title: 'Avtalevedlegg',
                    recordId: '0691'
                }
            ],
            missingSteps: [],
            hiddenCount: 0,
            notes: []
        });
        const element = mount('a0R1', 'Access_Request__c');
        await flush();

        const [phaseFilter] = element.shadowRoot.querySelectorAll('lightning-combobox');
        phaseFilter.dispatchEvent(new CustomEvent('change', { detail: { value: 'AGREEMENT' } }));
        await flush();

        const items = element.shadowRoot.querySelectorAll('li[data-source="ContentDocument"]');
        expect(items).toHaveLength(1);
        expect(items[0].dataset.phase).toBe('AGREEMENT');
    });

    it('deduplicates a file on a later page using the more specific link phase and time', async () => {
        getAccessRequestJourney.mockResolvedValue({
            accessRequestId: 'a0R1',
            accessRequestName: 'AAREG-0001',
            entries: [
                {
                    timestamp: '2026-11-04T10:00:00Z',
                    source: 'ContentDocument',
                    phase: 'DRAFT',
                    recordId: '0691'
                }
            ],
            continuations: [
                {
                    source: 'ContentDocumentLink',
                    afterTimestamp: '2026-11-04T10:00:00Z',
                    afterRecordId: '06A1'
                }
            ],
            missingSteps: [],
            hiddenCount: 0,
            notes: []
        });
        getMoreAccessRequestJourneyEvents.mockResolvedValue({
            entries: [
                {
                    timestamp: '2026-11-05T10:00:00Z',
                    source: 'ContentDocument',
                    phase: 'AGREEMENT',
                    recordId: '0691',
                    sourceRecordId: '06A2'
                }
            ],
            continuations: [],
            missingSteps: [],
            hiddenCount: 0,
            notes: []
        });
        const element = mount('a0R1', 'Access_Request__c');
        await flush();

        element.shadowRoot
            .querySelector('lightning-button[data-source="ContentDocumentLink"]')
            .dispatchEvent(new CustomEvent('click'));
        await flush();

        const files = element.shadowRoot.querySelectorAll('li[data-source="ContentDocument"]');
        expect(files).toHaveLength(1);
        expect(files[0].dataset.phase).toBe('AGREEMENT');
        expect(files[0].querySelector('lightning-formatted-date-time').value).toBe('2026-11-05T10:00:00Z');
    });

    it.each(['success', 'error'])('ignores an older %s after switching a late record context', async (outcome) => {
        let finishApplication;
        getJourney.mockReturnValueOnce(
            new Promise((resolve, reject) => {
                finishApplication = () => (outcome === 'success' ? resolve(JOURNEY) : reject(new Error('Old error')));
            })
        );
        getAccessRequestJourney.mockResolvedValue({
            accessRequestId: 'a0R1',
            accessRequestName: 'AAREG-0001',
            entries: [],
            missingSteps: [],
            hiddenCount: 0,
            notes: []
        });
        const element = mount();
        element.recordId = 'a0A1';
        element.objectApiName = 'Application__c';
        await flush();
        expect(getJourney).toHaveBeenCalledWith({ applicationId: 'a0A1' });

        element.recordId = 'a0R1';
        element.objectApiName = 'Access_Request__c';
        await flush();
        finishApplication();
        await flush();

        expect(getJourney).toHaveBeenCalledTimes(1);
        expect(getAccessRequestJourney).toHaveBeenCalledWith({ accessRequestId: 'a0R1' });
        expect(element.shadowRoot.textContent).toContain('AAREG-0001');
        expect(element.shadowRoot.textContent).not.toContain('APP-1');
        expect(element.shadowRoot.textContent).not.toContain('Old error');
    });

    it('filters timeline entries by phase and source', async () => {
        getJourney.mockResolvedValue(JOURNEY);
        const element = mount('a0A1', 'Application__c');
        await flush();

        const [phaseFilter, sourceFilter] = element.shadowRoot.querySelectorAll('lightning-combobox');
        phaseFilter.dispatchEvent(new CustomEvent('change', { detail: { value: 'ARCHIVE' } }));
        await flush();
        let items = [...element.shadowRoot.querySelectorAll('li[data-phase]')];
        expect(items.map((item) => item.dataset.phase)).toEqual(['ARCHIVE']);

        sourceFilter.dispatchEvent(new CustomEvent('change', { detail: { value: 'P360_Archive_Job__c' } }));
        await flush();
        items = [...element.shadowRoot.querySelectorAll('li[data-phase]')];
        expect(items.map((item) => item.dataset.source)).toEqual(['P360_Archive_Job__c']);
    });

    it('shows an empty state for an Access Request without events', async () => {
        getAccessRequestJourney.mockResolvedValue({
            accessRequestId: 'a0R1',
            accessRequestName: 'AAREG-0001',
            entries: [],
            missingSteps: [],
            hiddenCount: 0,
            notes: []
        });
        const element = mount('a0R1', 'Access_Request__c');
        await flush();

        expect(element.shadowRoot.textContent).toContain('Ingen hendingar passar filtreringa.');
    });

    it('explains access errors for an Access Request', async () => {
        getAccessRequestJourney.mockRejectedValue({
            body: { message: 'Du har ikkje lesetilgang til tilgangsførespurnader.' }
        });
        const element = mount('a0R1', 'Access_Request__c');
        await flush();

        expect(element.shadowRoot.textContent).toContain('Du har ikkje lesetilgang til tilgangsførespurnader.');
    });

    it('shows date-only steps without a time of day', async () => {
        getJourney.mockResolvedValue({
            ...JOURNEY,
            entries: [
                {
                    timestamp: '2026-11-01T23:59:59Z',
                    source: 'Application__c',
                    title: 'Sendt inn',
                    recordId: 'a0A1',
                    dateOnly: true
                }
            ]
        });
        const element = mount('a0A1');
        await flush();

        const date = element.shadowRoot.querySelector('li[data-source] lightning-formatted-date-time');
        expect(date.day).toBe('2-digit');
        expect(date.hour).toBeUndefined();
    });

    it('loads the journey when an application is picked', async () => {
        getJourney.mockResolvedValue(JOURNEY);
        const element = mount();
        await flush();
        expect(getJourney).not.toHaveBeenCalled();

        const picker = element.shadowRoot.querySelector('lightning-record-picker');
        picker.dispatchEvent(new CustomEvent('change', { detail: { recordId: 'a0A1' } }));
        await flush();

        expect(getJourney).toHaveBeenCalledWith({ applicationId: 'a0A1' });
    });

    it('explains access errors', async () => {
        getJourney.mockRejectedValue({ body: { message: 'Du har ikkje lesetilgang til søknader.' } });
        const element = mount('a0A1');
        await flush();

        expect(element.shadowRoot.textContent).toContain('Du har ikkje lesetilgang til søknader.');
    });
});
