import { createElement } from 'lwc';
import Aareg_application from 'c/aareg_application';
import getLastUsedOrganizationInformation from '@salesforce/apex/AAREG_ApplicationController.getLastUsedOrganizationInformation';
import getUserRights from '@salesforce/apex/AAREG_CommunityUtils.getUserRights';
import isApplicationBasisBehaviorEnabled from '@salesforce/apex/AAREG_ContactModelPortalController.isApplicationBasisBehaviorEnabled';

jest.mock(
    '@salesforce/apex/AAREG_ApplicationController.getLastUsedOrganizationInformation',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock('@salesforce/apex/AAREG_CommunityUtils.getUserRights', () => ({ default: jest.fn() }), { virtual: true });
jest.mock(
    '@salesforce/apex/AAREG_ContactModelPortalController.isApplicationBasisBehaviorEnabled',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    'c/alertdialog',
    () => ({ default: class Alertdialog extends jest.requireActual('lwc').LightningElement {} }),
    { virtual: true }
);
jest.mock(
    'c/aaregLegacyBreadcrumbs',
    () => ({ default: class LegacyBreadcrumbs extends jest.requireActual('lwc').LightningElement {} }),
    { virtual: true }
);
jest.mock(
    'c/aareg_applicationBasis',
    () => ({ default: class ApplicationBasis extends jest.requireActual('lwc').LightningElement {} }),
    { virtual: true }
);
jest.mock(
    'c/aareg_applicationContact',
    () => ({ default: class ApplicationContact extends jest.requireActual('lwc').LightningElement {} }),
    { virtual: true }
);
jest.mock(
    'c/recordFilesWithSharing',
    () => ({ default: class RecordFilesWithSharing extends jest.requireActual('lwc').LightningElement {} }),
    { virtual: true }
);
jest.mock('c/button', () => ({ default: class Button extends jest.requireActual('lwc').LightningElement {} }), {
    virtual: true
});
jest.mock(
    'c/aareg_missingAccess',
    () => ({ default: class MissingAccess extends jest.requireActual('lwc').LightningElement {} }),
    { virtual: true }
);

const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

describe('c-aareg-application', () => {
    beforeEach(() => {
        isApplicationBasisBehaviorEnabled.mockResolvedValue(false);
    });

    afterEach(() => {
        document.body.innerHTML = '';
        jest.clearAllMocks();
        jest.restoreAllMocks();
    });

    it('keeps the loading state until access rights are available', async () => {
        let resolveRights;
        getLastUsedOrganizationInformation.mockResolvedValue({
            Id: 'account-id',
            Name: 'Example organization',
            AAREG_OrganizationCategory__c: 'Municipality',
            INT_OrganizationNumber__c: '123456789'
        });
        getUserRights.mockReturnValue(
            new Promise((resolve) => {
                resolveRights = resolve;
            })
        );
        const element = createElement('c-aareg-application', { is: Aareg_application });

        document.body.appendChild(element);
        await flushPromises();
        await flushPromises();

        expect(element.shadowRoot.querySelector('lightning-spinner')).not.toBeNull();

        resolveRights({ success: true, rights: [] });
        await flushPromises();
        await flushPromises();

        expect(element.shadowRoot.querySelector('lightning-spinner')).toBeNull();
    });

    it('requests application-basis settings without blocking form initialization', async () => {
        isApplicationBasisBehaviorEnabled.mockResolvedValue(true);
        getLastUsedOrganizationInformation.mockResolvedValue({
            Id: 'account-id',
            Name: 'Example organization',
            AAREG_OrganizationCategory__c: 'Municipality',
            INT_OrganizationNumber__c: '123456789'
        });
        getUserRights.mockResolvedValue({ success: true, rights: [] });
        const element = createElement('c-aareg-application', { is: Aareg_application });

        document.body.appendChild(element);
        await flushPromises();
        await flushPromises();

        expect(isApplicationBasisBehaviorEnabled).toHaveBeenCalledTimes(1);
        expect(getLastUsedOrganizationInformation).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.querySelector('lightning-spinner')).toBeNull();
    });

    it('continues initialization when application-basis settings are unavailable', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        isApplicationBasisBehaviorEnabled.mockRejectedValue(new Error('settings unavailable'));
        getLastUsedOrganizationInformation.mockResolvedValue({
            Id: 'account-id',
            Name: 'Example organization',
            AAREG_OrganizationCategory__c: 'Municipality',
            INT_OrganizationNumber__c: '123456789'
        });
        getUserRights.mockResolvedValue({ success: true, rights: [] });
        const element = createElement('c-aareg-application', { is: Aareg_application });

        document.body.appendChild(element);
        await flushPromises();
        await flushPromises();

        expect(isApplicationBasisBehaviorEnabled).toHaveBeenCalledTimes(1);
        expect(getLastUsedOrganizationInformation).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.querySelector('lightning-spinner')).toBeNull();
    });
});
