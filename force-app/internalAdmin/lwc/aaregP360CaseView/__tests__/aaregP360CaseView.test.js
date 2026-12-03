import { createElement } from 'lwc';
import AaregP360CaseView from 'c/aaregP360CaseView';
import getCaseView from '@salesforce/apex/AAREG_P360CaseViewController.getCaseView';
import downloadFile from '@salesforce/apex/AAREG_P360CaseViewController.downloadFile';

jest.mock('@salesforce/apex/AAREG_P360CaseViewController.getCaseView', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_P360CaseViewController.downloadFile', () => ({ default: jest.fn() }), {
    virtual: true
});

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

const LIVE_VIEW = {
    source: 'P360',
    caseNumber: '26/00042',
    title: 'Tilgang til Aa-registeret',
    canDownload: true,
    documents: [
        {
            documentNumber: '26/00042-1',
            title: 'Søknad',
            origin: 'Søknad',
            createdBySalesforce: true,
            contacts: ['Avsendar: Testverksemd AS'],
            files: [{ recno: '310992', title: 'Søknad', format: 'PDF', version: 1, relationType: 'Hovuddokument' }]
        },
        {
            documentNumber: '26/00042-9',
            title: 'Notat',
            origin: 'Oppretta utanfor Salesforce',
            createdBySalesforce: false,
            files: []
        }
    ],
    jobs: []
};

function mount() {
    const element = createElement('c-aareg-p360-case-view', { is: AaregP360CaseView });
    element.recordId = 'a0eXX0000000001';
    document.body.appendChild(element);
    return element;
}

describe('c-aareg-p360-case-view', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows a spinner while P360 is loading', () => {
        getCaseView.mockReturnValue(new Promise(() => {}));
        const element = mount();

        expect(element.shadowRoot.querySelector('lightning-spinner')).not.toBeNull();
    });

    it('shows the case, documents, origin and files from P360', async () => {
        getCaseView.mockResolvedValue(LIVE_VIEW);
        const element = mount();
        await flush();

        expect(getCaseView).toHaveBeenCalledWith({ recordId: 'a0eXX0000000001' });
        expect(element.shadowRoot.querySelector('[data-id="case"]').textContent).toContain('26/00042');
        const origins = [...element.shadowRoot.querySelectorAll('[data-id="origin"]')].map((node) => node.textContent);
        expect(origins).toEqual(['Søknad', 'Oppretta utanfor Salesforce']);
        expect(element.shadowRoot.querySelectorAll('[data-id="file"]')).toHaveLength(1);
        expect(element.shadowRoot.querySelector('[data-id="fallback"]')).toBeNull();
    });

    it('shows stored data with the reason when P360 does not answer', async () => {
        getCaseView.mockResolvedValue({
            source: 'SALESFORCE',
            fallbackReason: 'P360 svarte ikkje i tide. Viser lagra data frå Salesforce.',
            storedAt: '2026-12-03T13:02:00.000Z',
            caseNumber: '26/00042',
            documents: [{ documentNumber: '26/00042-1', origin: 'Søknad', createdBySalesforce: true, files: [] }],
            jobs: [{ name: 'PAJ-000001', eventType: 'ApplicationDocument', status: 'Succeeded' }]
        });
        const element = mount();
        await flush();

        expect(element.shadowRoot.querySelector('[data-id="fallback"]').textContent).toContain(
            'P360 svarte ikkje i tide.'
        );
        expect(element.shadowRoot.querySelector('[data-id="jobs"]').textContent).toContain('PAJ-000001');
    });

    it('shows access denied without data', async () => {
        getCaseView.mockRejectedValue({ body: { message: 'Du har ikkje tilgang til P360-saka.' } });
        const element = mount();
        await flush();

        expect(element.shadowRoot.querySelector('[data-id="access-denied"]')).not.toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="case"]')).toBeNull();
    });

    it('hides the download button without the download permission', async () => {
        getCaseView.mockResolvedValue({ ...LIVE_VIEW, canDownload: false });
        const element = mount();
        await flush();

        expect(element.shadowRoot.querySelector('lightning-button-icon')).toBeNull();
    });

    it('downloads a file through a blob URL', async () => {
        getCaseView.mockResolvedValue(LIVE_VIEW);
        downloadFile.mockResolvedValue({
            fileName: 'Søknad.pdf',
            contentType: 'application/pdf',
            base64Data: 'JVBERg=='
        });
        URL.createObjectURL = jest.fn(() => 'blob:p360');
        URL.revokeObjectURL = jest.fn();
        const anchorClick = jest.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {});
        const element = mount();
        await flush();

        element.shadowRoot.querySelector('lightning-button-icon').click();
        await flush();

        expect(downloadFile).toHaveBeenCalledWith({
            recordId: 'a0eXX0000000001',
            documentNumber: '26/00042-1',
            fileRecno: '310992'
        });
        expect(URL.createObjectURL).toHaveBeenCalled();
        expect(URL.revokeObjectURL).toHaveBeenCalledWith('blob:p360');
        expect(anchorClick).toHaveBeenCalled();
        anchorClick.mockRestore();
    });

    it('shows the reason when a download is refused', async () => {
        getCaseView.mockResolvedValue(LIVE_VIEW);
        downloadFile.mockResolvedValue({ errorMessage: 'Dokumentet høyrer ikkje til saka.' });
        const element = mount();
        await flush();

        element.shadowRoot.querySelector('lightning-button-icon').click();
        await flush();

        expect(element.shadowRoot.querySelector('[data-id="download-error"]').textContent).toContain(
            'Dokumentet høyrer ikkje til saka.'
        );
    });
});
