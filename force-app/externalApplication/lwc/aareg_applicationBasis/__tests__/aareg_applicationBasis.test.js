import { createElement } from 'lwc';
import Aareg_applicationBasis from 'c/aareg_applicationBasis';
import { getObjectInfo, getPicklistValuesByRecordType } from 'lightning/uiObjectInfoApi';

const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

describe('c-aareg-application-basis', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('disables access type checkboxes when the form is read-only', () => {
        const element = createElement('c-aareg-application-basis', {
            is: Aareg_applicationBasis
        });

        element.record = {
            uuid: 'test-uuid',
            API_Access__c: true,
            Extraction_Access__c: false,
            Online_Access__c: false,
            PurposeMunicipality__c: 'Test formål',
            LegalBasisMunicipality__c: 'Test hjemmel'
        };
        element.readOnly = true;
        element.organizationType = 'Municipality';

        document.body.appendChild(element);

        const apiCheckbox = element.shadowRoot.querySelector('[data-id="API_Access__c"]');
        const onlineCheckbox = element.shadowRoot.querySelector('[data-id="Online_Access__c"]');

        expect(apiCheckbox.disabled).toBe(true);
        expect(onlineCheckbox.disabled).toBe(true);
    });

    it('renders picklist labels and values from Salesforce picklist metadata', async () => {
        const element = createElement('c-aareg-application-basis', {
            is: Aareg_applicationBasis
        });

        element.record = {
            uuid: 'test-uuid',
            LegalBasisMunicipality__c: 'legal-basis-value',
            PurposeMunicipality__c: 'purpose-value'
        };
        element.organizationType = 'Municipality';
        document.body.appendChild(element);

        getObjectInfo.emit({ defaultRecordTypeId: '012000000000000AAA' });
        await flushPromises();
        getPicklistValuesByRecordType.emit({
            picklistFieldValues: {
                LegalBasisMunicipality__c: {
                    values: [{ label: 'Legal basis label', value: 'legal-basis-value' }]
                },
                PurposeMunicipality__c: {
                    controllerValues: { 'legal-basis-value': 0 },
                    values: [{ label: 'Purpose label', value: 'purpose-value', validFor: [0] }]
                }
            }
        });
        await flushPromises();

        const legalBasis = element.shadowRoot.querySelector('[data-id="legal-basis"]');
        const purpose = element.shadowRoot.querySelector('[data-id="purpose"]');

        expect(legalBasis.options[0].value).toBe('legal-basis-value');
        expect(legalBasis.options[0].textContent).toBe('Legal basis label');
        expect(purpose.options[0].value).toBe('purpose-value');
        expect(purpose.options[0].textContent).toBe('Purpose label');
    });
});
