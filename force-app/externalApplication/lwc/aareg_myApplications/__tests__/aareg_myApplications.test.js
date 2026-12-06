import { createElement } from 'lwc';
import { getNavigateCalls, resetNavigateCalls } from 'lightning/navigation';
import Aareg_myApplications from 'c/aareg_myApplications';
import getUsersApplications from '@salesforce/apex/AAREG_MyApplicationsController.getUsersApplications';
import getApplicationCopyUrls from '@salesforce/apex/AAREG_MyApplicationsController.getApplicationCopyUrls';
import isCustomerLetterCopiesEnabled from '@salesforce/apex/AAREG_MyApplicationsController.isCustomerLetterCopiesEnabled';

jest.mock(
    '@salesforce/apex/AAREG_MyApplicationsController.getUsersApplications',
    () => {
        const { createApexTestWireAdapter } = jest.requireActual('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/AAREG_MyApplicationsController.getDecisionPDF', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_MyApplicationsController.getDecisionPDFs', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_MyApplicationsController.getApplicationCopyUrls', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock(
    '@salesforce/apex/AAREG_MyApplicationsController.isCustomerLetterCopiesEnabled',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock('c/aaregPortalFlag', () => ({ getPortalEnabled: jest.fn().mockResolvedValue(false) }), { virtual: true });
jest.mock('c/aaregAkselStyles', () => ({ loadAkselStyles: jest.fn() }), { virtual: true });

function deferred() {
    let resolve;
    const promise = new Promise((resolvePromise) => {
        resolve = resolvePromise;
    });
    return { promise, resolve };
}

const applicationsAdapter = getUsersApplications;
const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

function mount() {
    const element = createElement('c-aareg-my-applications', { is: Aareg_myApplications });
    document.body.appendChild(element);
    return element;
}

describe('c-aareg-my-applications', () => {
    afterEach(() => {
        document.body.innerHTML = '';
        jest.clearAllMocks();
        jest.restoreAllMocks();
        resetNavigateCalls();
    });

    it('hides the copy action from the rendered table when the feature flag is off', async () => {
        isCustomerLetterCopiesEnabled.mockResolvedValue(false);
        getApplicationCopyUrls.mockResolvedValue({});
        const element = mount();
        applicationsAdapter.emit([{ Id: 'application-1', Name: 'S-1', Status__c: 'Ny' }]);
        await flushPromises();
        await flushPromises();

        const table = element.shadowRoot.querySelector('lightning-datatable');
        expect(table.columns.some((column) => column.typeAttributes?.name === 'Kopi')).toBe(false);
    });

    it('renders the enabled copy action and navigates to its resolved download URL', async () => {
        isCustomerLetterCopiesEnabled.mockResolvedValue(true);
        getApplicationCopyUrls.mockResolvedValue({ 'application-1': '/sfc/application-copy' });
        const element = mount();
        applicationsAdapter.emit([{ Id: 'application-1', Name: 'S-1', Status__c: 'Ny' }]);
        await flushPromises();
        await flushPromises();

        const table = element.shadowRoot.querySelector('lightning-datatable');
        expect(table.columns.some((column) => column.typeAttributes?.name === 'Kopi')).toBe(true);
        expect(table.data[0].copyUrl).toBe('/sfc/application-copy');

        table.dispatchEvent(
            new CustomEvent('rowaction', {
                detail: { action: { name: 'Kopi' }, row: table.data[0] },
                bubbles: true,
                composed: true
            })
        );

        expect(getNavigateCalls()).toContainEqual({
            type: 'standard__webPage',
            attributes: { url: window.location.origin + '/sfc/application-copy' }
        });
    });

    it('hides the application-copy action when customer letter copies are disabled', () => {
        const getColumns = Object.getOwnPropertyDescriptor(Aareg_myApplications.prototype, 'columns').get;

        const columns = getColumns.call({ customerLetterCopiesEnabled: false });

        expect(columns.some((column) => column.typeAttributes?.name === 'Kopi')).toBe(false);
    });

    it('uses the feature flag response to decide whether to show the application-copy action', async () => {
        isCustomerLetterCopiesEnabled.mockResolvedValue(false);
        const context = {
            customerLetterCopiesEnabled: true
        };

        await Aareg_myApplications.prototype.loadCustomerLetterCopyFeatureFlag.call(context);

        const getColumns = Object.getOwnPropertyDescriptor(Aareg_myApplications.prototype, 'columns').get;
        expect(getColumns.call(context).some((column) => column.typeAttributes?.name === 'Kopi')).toBe(false);

        isCustomerLetterCopiesEnabled.mockResolvedValue(true);
        await Aareg_myApplications.prototype.loadCustomerLetterCopyFeatureFlag.call(context);
        expect(getColumns.call(context).some((column) => column.typeAttributes?.name === 'Kopi')).toBe(true);
    });

    it('keeps the newest application-copy lookup when an older lookup resolves last', async () => {
        const olderLookup = deferred();
        const newerLookup = deferred();
        getApplicationCopyUrls.mockReturnValueOnce(olderLookup.promise).mockReturnValueOnce(newerLookup.promise);
        const context = {
            applications: [{ Id: 'newer', Status__c: 'Ny' }],
            applicationCopyLookupGeneration: 0
        };

        const oldLoad = Aareg_myApplications.prototype.resolveApplicationCopiesOnLoad.call(context, [
            { Id: 'older', Status__c: 'Ny' }
        ]);
        const newLoad = Aareg_myApplications.prototype.resolveApplicationCopiesOnLoad.call(context, [
            { Id: 'newer', Status__c: 'Ny' }
        ]);

        newerLookup.resolve({ newer: '/sfc/newer-copy' });
        await newLoad;
        olderLookup.resolve({ older: '/sfc/older-copy' });
        await oldLoad;

        expect(context.applications).toEqual([
            { Id: 'newer', Status__c: 'Ny', copyUrl: '/sfc/newer-copy', disableCopy: false }
        ]);
    });
});
