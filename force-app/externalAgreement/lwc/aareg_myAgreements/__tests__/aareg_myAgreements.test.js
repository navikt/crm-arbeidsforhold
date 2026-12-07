import { createElement } from 'lwc';
import { getNavigateCalls, resetNavigateCalls } from 'lightning/navigation';
import Aareg_myAgreements from 'c/aareg_myAgreements';
import getUsersAgreements from '@salesforce/apex/AAREG_MyAgreementsController.getUsersAgreements';
import getDecisionPDF from '@salesforce/apex/AAREG_MyAgreementsController.getDecisionPDF';
import getAgreementLetterUrls from '@salesforce/apex/AAREG_MyAgreementsController.getAgreementLetterUrls';
import isCustomerLetterCopiesEnabled from '@salesforce/apex/AAREG_MyAgreementsController.isCustomerLetterCopiesEnabled';

jest.mock(
    '@salesforce/apex/AAREG_MyAgreementsController.getUsersAgreements',
    () => {
        const { createApexTestWireAdapter } = jest.requireActual('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/AAREG_MyAgreementsController.endAgreement', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_MyAgreementsController.getDecisionPDF', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_MyAgreementsController.getAgreementLetterUrls', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock(
    '@salesforce/apex/AAREG_MyAgreementsController.isCustomerLetterCopiesEnabled',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock('c/aaregPortalFlag', () => ({ getPortalEnabled: jest.fn().mockResolvedValue(false) }), { virtual: true });
jest.mock('c/aaregAkselStyles', () => ({ loadAkselStyles: jest.fn() }), { virtual: true });

const agreementsAdapter = getUsersAgreements;
const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

function mount() {
    const element = createElement('c-aareg-my-agreements', { is: Aareg_myAgreements });
    document.body.appendChild(element);
    return element;
}

describe('c-aareg-my-agreements', () => {
    afterEach(() => {
        document.body.innerHTML = '';
        jest.clearAllMocks();
        jest.restoreAllMocks();
        resetNavigateCalls();
    });

    it('hides customer-copy actions from the rendered table when the feature flag is off', async () => {
        isCustomerLetterCopiesEnabled.mockResolvedValue(false);
        getAgreementLetterUrls.mockResolvedValue([]);
        const element = mount();
        agreementsAdapter.emit([{ avtaleId: 'agreement-1', avtaleNummer: 'A1', status: 'Aktiv' }]);
        await flushPromises();
        await flushPromises();

        const table = element.shadowRoot.querySelector('lightning-datatable');
        expect(
            table.columns.some((column) => ['LastNedAvtale', 'LastNedAvslutning'].includes(column.typeAttributes?.name))
        ).toBe(false);
    });

    it('renders enabled customer-copy actions and navigates to the selected letter', async () => {
        isCustomerLetterCopiesEnabled.mockResolvedValue(true);
        getAgreementLetterUrls.mockResolvedValue([
            { agreementId: 'agreement-1', agreementUrl: '/sfc/agreement-copy', terminationUrl: null }
        ]);
        getDecisionPDF.mockResolvedValue(null);
        const element = mount();
        agreementsAdapter.emit([{ avtaleId: 'agreement-1', avtaleNummer: 'A1', status: 'Aktiv' }]);
        await flushPromises();
        await flushPromises();

        const table = element.shadowRoot.querySelector('lightning-datatable');
        expect(table.columns.some((column) => column.typeAttributes?.name === 'LastNedAvtale')).toBe(true);
        expect(table.data[0].agreementUrl).toBe('/sfc/agreement-copy');

        table.dispatchEvent(
            new CustomEvent('rowaction', {
                detail: { action: { name: 'LastNedAvtale' }, row: table.data[0] },
                bubbles: true,
                composed: true
            })
        );

        expect(getNavigateCalls()).toContainEqual({
            type: 'standard__webPage',
            attributes: { url: window.location.origin + '/sfc/agreement-copy' }
        });
    });

    it('keeps download disabled when PDF is missing or lookup fails, and for ended agreements, but allows under-revision agreements with a PDF', async () => {
        getDecisionPDF.mockImplementation(({ agreementId }) => {
            if (agreementId === 'missingPdf') {
                return Promise.resolve(null);
            }
            if (agreementId === 'pdfLookupFails') {
                return Promise.reject(new Error('lookup failed'));
            }
            return Promise.resolve('/sfc/example.pdf');
        });

        const context = {
            agreementLoadSequence: 0,
            selectedStatusFilter: 'Aktiv',
            statusFilterOptions: [],
            agreements: [],
            updateStatusFilterOptions: Aareg_myAgreements.prototype.updateStatusFilterOptions
        };

        await Aareg_myAgreements.prototype.processAgreements.call(context, [
            { avtaleId: 'missingPdf', avtaleNummer: 'A1', status: 'Aktiv' },
            { avtaleId: 'pdfLookupFails', avtaleNummer: 'A2', status: 'Aktiv' },
            { avtaleId: 'endedWithPdf', avtaleNummer: 'A3', status: 'Avsluttet' },
            { avtaleId: 'underRevisionWithPdf', avtaleNummer: 'A4', status: 'Avtalepartner er under revisjon' }
        ]);

        const agreementById = new Map(context.agreements.map((agreement) => [agreement.avtaleId, agreement]));
        expect(agreementById.get('missingPdf').disableDownloadDecision).toBe(true);
        expect(agreementById.get('pdfLookupFails').disableDownloadDecision).toBe(true);
        expect(agreementById.get('endedWithPdf').disableDownloadDecision).toBe(true);
        expect(agreementById.get('underRevisionWithPdf').disableDownloadDecision).toBe(false);
    });

    it('offers the stored agreement and termination letters, also for ended agreements', async () => {
        getDecisionPDF.mockResolvedValue(null);
        getAgreementLetterUrls.mockResolvedValue([
            { agreementId: 'active', agreementUrl: '/sfc/agreement-active', terminationUrl: null },
            { agreementId: 'ended', agreementUrl: '/sfc/agreement-ended', terminationUrl: '/sfc/termination-ended' }
        ]);
        const context = {
            agreementLoadSequence: 0,
            selectedStatusFilter: 'ALL',
            statusFilterOptions: [],
            agreements: [],
            updateStatusFilterOptions: Aareg_myAgreements.prototype.updateStatusFilterOptions
        };

        await Aareg_myAgreements.prototype.processAgreements.call(context, [
            { avtaleId: 'active', avtaleNummer: 'A1', status: 'Aktiv' },
            { avtaleId: 'ended', avtaleNummer: 'A2', status: 'Avsluttet' },
            { avtaleId: 'noCopy', avtaleNummer: 'A3', status: 'Aktiv' }
        ]);

        expect(getAgreementLetterUrls).toHaveBeenCalledTimes(1);
        expect(getAgreementLetterUrls).toHaveBeenCalledWith({ agreementIds: ['active', 'ended', 'noCopy'] });
        const agreementById = new Map(context.agreements.map((agreement) => [agreement.avtaleId, agreement]));
        expect(agreementById.get('active')).toMatchObject({
            agreementUrl: '/sfc/agreement-active',
            disableAgreementCopy: false,
            disableTerminationCopy: true
        });
        expect(agreementById.get('ended')).toMatchObject({
            agreementUrl: '/sfc/agreement-ended',
            terminationUrl: '/sfc/termination-ended',
            disableAgreementCopy: false,
            disableTerminationCopy: false
        });
        expect(agreementById.get('noCopy')).toMatchObject({ disableAgreementCopy: true, disableTerminationCopy: true });
    });

    it('keeps letter downloads disabled when the copy lookup fails', async () => {
        getDecisionPDF.mockResolvedValue(null);
        getAgreementLetterUrls.mockRejectedValue(new Error('lookup failed'));
        const context = {
            agreementLoadSequence: 0,
            selectedStatusFilter: 'ALL',
            statusFilterOptions: [],
            agreements: [],
            updateStatusFilterOptions: Aareg_myAgreements.prototype.updateStatusFilterOptions
        };

        await Aareg_myAgreements.prototype.processAgreements.call(context, [
            { avtaleId: 'active', avtaleNummer: 'A1', status: 'Aktiv' }
        ]);

        expect(context.agreements[0]).toMatchObject({ disableAgreementCopy: true, disableTerminationCopy: true });
    });

    it('hides customer-copy actions when customer letter copies are disabled', () => {
        const getColumns = Object.getOwnPropertyDescriptor(Aareg_myAgreements.prototype, 'columns').get;

        const columns = getColumns.call({ customerLetterCopiesEnabled: false });

        expect(
            columns.some((column) => ['LastNedAvtale', 'LastNedAvslutning'].includes(column.typeAttributes?.name))
        ).toBe(false);
    });

    it('uses the feature flag response to decide whether to show agreement-copy actions', async () => {
        isCustomerLetterCopiesEnabled.mockResolvedValue(false);
        const context = {
            customerLetterCopiesEnabled: true
        };

        await Aareg_myAgreements.prototype.loadCustomerLetterCopyFeatureFlag.call(context);

        const getColumns = Object.getOwnPropertyDescriptor(Aareg_myAgreements.prototype, 'columns').get;
        const hasCopyAction = () =>
            getColumns
                .call(context)
                .some((column) => ['LastNedAvtale', 'LastNedAvslutning'].includes(column.typeAttributes?.name));
        expect(hasCopyAction()).toBe(false);

        isCustomerLetterCopiesEnabled.mockResolvedValue(true);
        await Aareg_myAgreements.prototype.loadCustomerLetterCopyFeatureFlag.call(context);
        expect(hasCopyAction()).toBe(true);
    });

    it('keeps the newest agreement-copy lookup when an older lookup resolves last', async () => {
        let resolveOldLookup;
        let resolveNewLookup;
        getAgreementLetterUrls
            .mockReturnValueOnce(
                new Promise((resolve) => {
                    resolveOldLookup = resolve;
                })
            )
            .mockReturnValueOnce(
                new Promise((resolve) => {
                    resolveNewLookup = resolve;
                })
            );
        getDecisionPDF.mockResolvedValue(null);
        const context = {
            agreementLoadSequence: 0,
            agreements: [],
            selectedStatusFilter: 'ALL',
            statusFilterOptions: [],
            updateStatusFilterOptions: Aareg_myAgreements.prototype.updateStatusFilterOptions
        };

        const oldLoad = Aareg_myAgreements.prototype.processAgreements.call(context, [
            { avtaleId: 'old', avtaleNummer: 'A1', status: 'Aktiv' }
        ]);
        const newLoad = Aareg_myAgreements.prototype.processAgreements.call(context, [
            { avtaleId: 'new', avtaleNummer: 'A2', status: 'Aktiv' }
        ]);

        resolveNewLookup([{ agreementId: 'new', agreementUrl: '/sfc/new-copy' }]);
        await newLoad;
        resolveOldLookup([{ agreementId: 'old', agreementUrl: '/sfc/old-copy' }]);
        await oldLoad;

        expect(context.agreements).toEqual([
            expect.objectContaining({
                avtaleId: 'new',
                agreementUrl: '/sfc/new-copy',
                disableAgreementCopy: false
            })
        ]);
    });
});
