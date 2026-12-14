import { createElement } from 'lwc';
import AaregContactModelPanel from 'c/aaregContactModelPanel';
import getPanel from '@salesforce/apex/AAREG_ContactModelPanelController.getPanel';
import getDirectContactLinks from '@salesforce/apex/AAREG_ContactModelPanelController.getDirectContactLinks';

jest.mock('@salesforce/apex/AAREG_ContactModelPanelController.getPanel', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_ContactModelPanelController.getDirectContactLinks', () => ({ default: jest.fn() }), {
    virtual: true
});

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

function mount() {
    const element = createElement('c-aareg-contact-model-panel', { is: AaregContactModelPanel });
    element.recordId = '003000000000001AAA';
    document.body.appendChild(element);
    return element;
}

describe('c-aareg-contact-model-panel', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.resetAllMocks();
    });

    it('shows the summary, a table for sections with rows and an empty text otherwise', async () => {
        getPanel.mockResolvedValue({
            summary: 'Domenekontakt i Aa-registeret.',
            sections: [
                {
                    key: 'organizations',
                    title: 'Organisasjonar (ACR)',
                    emptyText: 'Ingen organisasjonstilknytingar.',
                    columns: [{ label: 'Org.nr.', fieldName: 'organizationNumber' }],
                    rows: [{ id: '001', organizationNumber: '999888777' }]
                },
                {
                    key: 'participations',
                    title: 'Roller på søknader',
                    emptyText: 'Ingen roller.',
                    columns: [],
                    rows: []
                }
            ]
        });
        const element = mount();
        await flush();

        expect(getPanel).toHaveBeenCalledWith({ recordId: '003000000000001AAA' });
        expect(element.shadowRoot.querySelector('[data-id="summary"]').textContent).toBe(
            'Domenekontakt i Aa-registeret.'
        );
        const organizations = element.shadowRoot.querySelector('[data-section="organizations"]');
        expect(organizations.querySelector('lightning-datatable').data).toHaveLength(1);
        const participations = element.shadowRoot.querySelector('[data-section="participations"]');
        expect(participations.querySelector('lightning-datatable')).toBeNull();
        expect(participations.textContent).toContain('Ingen roller.');
    });

    it('shows an error when the panel cannot be read', async () => {
        getPanel.mockRejectedValue({ body: { message: 'Ingen tilgang' } });
        const element = mount();
        await flush();

        expect(element.shadowRoot.querySelector('[data-id="error"]')).not.toBeNull();
    });

    it('loads only direct contact links in the limited view', async () => {
        getDirectContactLinks.mockResolvedValue({
            sections: [{ key: 'applications', title: 'Søknader', emptyText: '', columns: [], rows: [{ id: '001' }] }]
        });
        const element = createElement('c-aareg-contact-model-panel', { is: AaregContactModelPanel });
        element.directLinksOnly = true;
        element.recordId = '003000000000001AAA';
        document.body.appendChild(element);
        await flush();

        expect(getPanel).not.toHaveBeenCalled();
        expect(getDirectContactLinks).toHaveBeenCalledWith({ contactId: '003000000000001AAA' });
        expect(element.shadowRoot.querySelector('[data-section="applications"] lightning-datatable').data).toHaveLength(
            1
        );
    });

    it('does not display an earlier contact while the new contact is loading', async () => {
        let resolveFirst;
        getPanel.mockReturnValueOnce(new Promise((resolve) => (resolveFirst = resolve)));
        getPanel.mockResolvedValueOnce({ summary: 'Ny kontakt', sections: [] });
        const element = mount();
        await flush();
        element.recordId = '003000000000002AAA';
        await flush();
        resolveFirst({ summary: 'Gammal kontakt', sections: [] });
        await flush();

        expect(getPanel).toHaveBeenCalledTimes(2);
        expect(element.shadowRoot.querySelector('[data-id="summary"]').textContent).toBe('Ny kontakt');
    });
});
