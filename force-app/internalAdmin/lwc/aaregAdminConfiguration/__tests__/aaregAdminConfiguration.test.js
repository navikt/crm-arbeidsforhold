import { createElement } from 'lwc';
import AaregAdminConfiguration from 'c/aaregAdminConfiguration';
import getConfiguration from '@salesforce/apex/AAREG_AdminConfigurationController.getConfiguration';
import getCenter from '@salesforce/apex/AAREG_AdminP360CenterController.getCenter';
import getArchiveJobs from '@salesforce/apex/AAREG_AdminP360CenterController.getArchiveJobs';

jest.mock('@salesforce/apex/AAREG_AdminConfigurationController.getConfiguration', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_AdminP360CenterController.getCenter', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_AdminP360CenterController.getArchiveJobs', () => ({ default: jest.fn() }), {
    virtual: true
});

const SECTIONS = [
    {
        key: 'p360',
        title: 'P360-arkivering',
        setupUrl: '/lightning/setup/CustomSettings/home',
        items: [
            { label: 'Mock-transport', value: 'På', state: 'success', explanation: 'Ingen data går til P360.' },
            { label: 'Named Credential', value: 'X (finst ikkje i orga)', state: 'warning', explanation: 'Namn.' }
        ]
    }
];

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

function mount() {
    const element = createElement('c-aareg-admin-configuration', { is: AaregAdminConfiguration });
    document.body.appendChild(element);
    return element;
}

describe('c-aareg-admin-configuration', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows each value with its explanation and a Setup link', async () => {
        getConfiguration.mockResolvedValue(SECTIONS);
        const element = mount();
        await flush();

        const text = element.shadowRoot.textContent;
        expect(text).toContain('Mock-transport');
        expect(text).toContain('Ingen data går til P360.');
        const link = element.shadowRoot.querySelector('a[data-key="p360"]');
        expect(link.getAttribute('href')).toBe('/lightning/setup/CustomSettings/home');
    });

    it('marks warning values so they stand out', async () => {
        getConfiguration.mockResolvedValue(SECTIONS);
        const element = mount();
        await flush();

        const warnings = element.shadowRoot.querySelectorAll('[data-state="warning"]');
        expect(warnings).toHaveLength(1);
        expect(warnings[0].textContent).toContain('finst ikkje');
    });

    it('explains errors instead of failing silently', async () => {
        getConfiguration.mockRejectedValue({ body: { message: 'Ingen tilgang' } });
        const element = mount();
        await flush();

        expect(element.shadowRoot.textContent).toContain('Ingen tilgang');
    });

    it('refreshes the P360 snapshot and keeps the selected archive job filter', async () => {
        getConfiguration.mockResolvedValue(SECTIONS);
        getCenter
            .mockResolvedValueOnce({
                enabled: true,
                jobsAvailable: true,
                statusCounts: [{ status: 'Failed', live: 1, migration: 0 }]
            })
            .mockResolvedValueOnce({
                enabled: true,
                jobsAvailable: true,
                statusCounts: [{ status: 'Failed', live: 2, migration: 0 }],
                stoppedChains: [{ id: 'chain', name: 'Ny stoppa kjede' }],
                jobs: [{ id: 'pending', name: 'Jobb med annan status', status: 'Pending' }]
            });
        const element = mount();
        await flush();
        const center = element.shadowRoot.querySelector('c-aareg-admin-p360-center').shadowRoot;
        getArchiveJobs
            .mockResolvedValueOnce([{ id: 'failed', name: 'Tidlegare feil', status: 'Failed' }])
            .mockResolvedValueOnce([{ id: 'new-failure', name: 'Ny feil', status: 'Failed' }]);
        center
            .querySelector('lightning-combobox')
            .dispatchEvent(new CustomEvent('change', { detail: { value: 'Failed' } }));
        await flush();
        expect(center.textContent).toContain('Tidlegare feil');

        element.shadowRoot.querySelector('lightning-button').click();
        await flush();

        expect(getConfiguration).toHaveBeenCalledTimes(2);
        expect(center.textContent).toContain('2 andre jobbar');
        expect(center.textContent).toContain('Ny stoppa kjede');
        expect(center.textContent).toContain('Ny feil');
        expect(center.textContent).not.toContain('Jobb med annan status');
        expect(center.querySelector('lightning-combobox').value).toBe('Failed');
    });
});
