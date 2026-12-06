import Aareg_myApplications from 'c/aareg_myApplications';
import getApplicationCopyUrls from '@salesforce/apex/AAREG_MyApplicationsController.getApplicationCopyUrls';
import isCustomerLetterCopiesEnabled from '@salesforce/apex/AAREG_MyApplicationsController.isCustomerLetterCopiesEnabled';

jest.mock('@salesforce/apex/AAREG_MyApplicationsController.getUsersApplications', () => ({ default: jest.fn() }), {
    virtual: true
});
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

function deferred() {
    let resolve;
    const promise = new Promise((resolvePromise) => {
        resolve = resolvePromise;
    });
    return { promise, resolve };
}

describe('c-aareg-my-applications', () => {
    afterEach(() => {
        jest.clearAllMocks();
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
