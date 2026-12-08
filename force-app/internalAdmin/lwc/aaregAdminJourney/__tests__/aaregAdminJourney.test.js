import { createElement } from 'lwc';
import AaregAdminJourney from 'c/aaregAdminJourney';
import getJourney from '@salesforce/apex/AAREG_AdminJourneyController.getJourney';
import getAccessRequestJourney from '@salesforce/apex/AAREG_AdminJourneyController.getAccessRequestJourney';

jest.mock('@salesforce/apex/AAREG_AdminJourneyController.getJourney', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_AdminJourneyController.getAccessRequestJourney', () => ({ default: jest.fn() }), {
    virtual: true
});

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
