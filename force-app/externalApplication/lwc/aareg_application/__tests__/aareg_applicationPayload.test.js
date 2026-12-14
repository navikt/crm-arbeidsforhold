import { createApplicationPayload } from '../aareg_applicationPayload';

describe('createApplicationPayload', () => {
    it('omits UI-only properties and empty contacts before calling Apex', () => {
        expect(
            createApplicationPayload(
                { Id: 'application-id', Email__c: 'applicant@example.invalid', organizationName: 'Display name' },
                [{ uuid: 'basis-row', LegalBasisMunicipality__c: 'legal-basis-value' }],
                [
                    { uuid: 'contact-row', Name: 'Contact' },
                    { uuid: 'empty-row' },
                    { uuid: 'null-name-row', Name: null },
                    { uuid: 'blank-name-row', Name: '' }
                ]
            )
        ).toEqual({
            application: { Id: 'application-id', Email__c: 'applicant@example.invalid' },
            basisCode: [{ LegalBasisMunicipality__c: 'legal-basis-value' }],
            relatedContacts: [{ Name: 'Contact' }]
        });
    });
});
