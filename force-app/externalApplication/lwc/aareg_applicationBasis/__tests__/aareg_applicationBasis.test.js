import { createElement } from 'lwc';
import Aareg_applicationBasis from 'c/aareg_applicationBasis';
import { getObjectInfo, getPicklistValuesByRecordType } from 'lightning/uiObjectInfoApi';
import picklistLoadingLabel from '@salesforce/label/c.AAREG_ApplicationBasis_Loading';
import picklistErrorLabel from '@salesforce/label/c.AAREG_ApplicationBasis_MetadataError';

jest.mock('@salesforce/label/c.AAREG_ApplicationBasis_Loading', () => ({ default: 'Lastar heimel og formål ...' }), {
    virtual: true
});
jest.mock(
    '@salesforce/label/c.AAREG_ApplicationBasis_MetadataError',
    () => ({ default: 'Kunne ikkje laste heimel og formål. Prøv å laste sida på nytt.' }),
    { virtual: true }
);

const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

describe('c-aareg-application-basis', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('disables access type checkboxes and picklists when the form is read-only', async () => {
        const element = createElement('c-aareg-application-basis', {
            is: Aareg_applicationBasis
        });

        element.record = {
            uuid: 'test-uuid',
            API_Access__c: true,
            Extraction_Access__c: false,
            Online_Access__c: false,
            PurposeMunicipality__c: 'purpose-value',
            LegalBasisMunicipality__c: 'legal-basis-value'
        };
        element.readOnly = true;
        element.organizationType = 'Municipality';
        element.enhancedPicklistBehavior = true;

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

        const apiCheckbox = element.shadowRoot.querySelector('[data-id="API_Access__c"]');
        const onlineCheckbox = element.shadowRoot.querySelector('[data-id="Online_Access__c"]');

        expect(apiCheckbox.disabled).toBe(true);
        expect(onlineCheckbox.disabled).toBe(true);
        expect(element.shadowRoot.querySelector('[data-id="legal-basis"]').disabled).toBe(true);
        expect(element.shadowRoot.querySelector('[data-id="purpose"]').disabled).toBe(true);
    });

    it('renders empty selections and disables picklists while metadata is loading', async () => {
        const element = createElement('c-aareg-application-basis', {
            is: Aareg_applicationBasis
        });

        element.record = { uuid: 'test-uuid' };
        element.organizationType = 'Municipality';
        element.enhancedPicklistBehavior = true;
        document.body.appendChild(element);
        await flushPromises();

        expect(element.shadowRoot.querySelector('[role="status"]')?.textContent).toContain(picklistLoadingLabel);
        expect(element.shadowRoot.querySelector('[data-id="legal-basis"]').disabled).toBe(true);
        expect(element.shadowRoot.querySelector('[data-id="purpose"]').disabled).toBe(true);
        expect(element.shadowRoot.querySelector('[data-id="legal-basis"]').options).toHaveLength(1);
        expect(element.shadowRoot.querySelector('[data-id="purpose"]').options).toHaveLength(1);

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

        expect(element.shadowRoot.querySelector('[role="status"]')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="legal-basis"]').value).toBe('');
        expect(element.shadowRoot.querySelector('[data-id="purpose"]').value).toBe('');
        expect(element.shadowRoot.querySelector('[data-id="purpose"]').options).toHaveLength(1);
    });

    it('keeps the existing picklist UI when the shared feature is off', async () => {
        const element = createElement('c-aareg-application-basis', {
            is: Aareg_applicationBasis
        });

        element.record = { uuid: 'legacy-mode' };
        element.organizationType = 'Municipality';
        document.body.appendChild(element);
        await flushPromises();

        expect(element.shadowRoot.querySelector('[role="status"]')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="legal-basis"]').disabled).toBe(false);
        expect(element.shadowRoot.querySelector('[data-id="purpose"]').disabled).toBe(false);
    });

    it('renders picklist labels and values from Salesforce picklist metadata', async () => {
        const changeEvents = [];
        const element = createElement('c-aareg-application-basis', {
            is: Aareg_applicationBasis
        });
        element.addEventListener('applicationbasischange', (event) => changeEvents.push(event.detail));

        element.record = {
            uuid: 'test-uuid',
            LegalBasisMunicipality__c: 'legal-basis-value',
            PurposeMunicipality__c: 'purpose-value'
        };
        element.organizationType = 'Municipality';
        element.enhancedPicklistBehavior = true;
        document.body.appendChild(element);

        getObjectInfo.emit({ defaultRecordTypeId: '012000000000000AAA' });
        await flushPromises();
        getPicklistValuesByRecordType.emit({
            picklistFieldValues: {
                LegalBasisMunicipality__c: {
                    values: [
                        { label: 'Legal basis label', value: 'legal-basis-value' },
                        { label: 'Other legal basis label', value: 'other-legal-basis-value' }
                    ]
                },
                PurposeMunicipality__c: {
                    controllerValues: { 'legal-basis-value': 0, 'other-legal-basis-value': 1 },
                    values: [
                        { label: 'Purpose label', value: 'purpose-value', validFor: [0] },
                        { label: 'Other purpose label', value: 'other-purpose-value', validFor: [1] }
                    ]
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

        legalBasis.value = 'other-legal-basis-value';
        legalBasis.dispatchEvent(new CustomEvent('change'));
        await flushPromises();

        expect(Array.from(purpose.options).map((option) => option.value)).toEqual(['', 'other-purpose-value']);
        expect(changeEvents[changeEvents.length - 1]).toMatchObject({
            LegalBasisMunicipality__c: 'other-legal-basis-value',
            PurposeMunicipality__c: ''
        });
    });

    it('shows a visible error when object metadata cannot be loaded', async () => {
        const element = createElement('c-aareg-application-basis', {
            is: Aareg_applicationBasis
        });

        element.record = { uuid: 'test-uuid' };
        element.organizationType = 'Municipality';
        element.enhancedPicklistBehavior = true;
        document.body.appendChild(element);

        getObjectInfo.error({ body: { message: 'Object metadata unavailable' } }, 500);
        await flushPromises();

        expect(element.shadowRoot.querySelector('[role="alert"]')?.textContent).toBe(picklistErrorLabel);
        expect(element.shadowRoot.querySelector('[role="status"]')).toBeNull();
    });

    it.each([
        ['County', 'LegalBasisCounty__c', 'PurposeCounty__c'],
        ['State', 'LegalBasisState__c', 'PurposeState__c'],
        ['Pension', 'LegalBasisPension__c', 'PurposePension__c'],
        ['Electricity Supervision', 'LegalBasisElectricitySupervision__c', 'PurposeElectricitySupervision__c']
    ])('renders and emits the applicable basis and purpose for %s', async (category, legalBasisField, purposeField) => {
        const changeEvents = [];
        const element = createElement('c-aareg-application-basis', {
            is: Aareg_applicationBasis
        });
        element.record = { uuid: 'category-test' };
        element.organizationType = category;
        element.enhancedPicklistBehavior = true;
        element.addEventListener('applicationbasischange', (event) => changeEvents.push(event.detail));
        document.body.appendChild(element);

        getObjectInfo.emit({ defaultRecordTypeId: '012000000000000AAA' });
        await flushPromises();
        getPicklistValuesByRecordType.emit({
            picklistFieldValues: {
                [legalBasisField]: {
                    values: [{ label: `${category} legal basis`, value: 'category-basis' }]
                },
                [purposeField]: {
                    controllerValues: { 'category-basis': 0 },
                    values: [{ label: `${category} purpose`, value: 'category-purpose', validFor: [0] }]
                }
            }
        });
        await flushPromises();

        const legalBasis = element.shadowRoot.querySelector('[data-id="legal-basis"]');
        expect(legalBasis.disabled).toBeFalsy();
        expect(legalBasis.options[1].textContent).toBe(`${category} legal basis`);
        legalBasis.value = 'category-basis';
        legalBasis.dispatchEvent(new CustomEvent('change'));
        await flushPromises();

        const purpose = element.shadowRoot.querySelector('[data-id="purpose"]');
        expect(purpose.options[1].textContent).toBe(`${category} purpose`);
        purpose.value = 'category-purpose';
        purpose.dispatchEvent(new CustomEvent('change'));
        await flushPromises();

        expect(changeEvents[changeEvents.length - 1]).toMatchObject({
            OrganizationType__c: category,
            [legalBasisField]: 'category-basis',
            [purposeField]: 'category-purpose'
        });
        expect(element.shadowRoot.querySelector('[data-id="other-legal-basis"]')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="other-purpose"]')).toBeNull();
    });

    it('renders and emits free text instead of picklists for Other organizations', async () => {
        const changeEvents = [];
        const element = createElement('c-aareg-application-basis', {
            is: Aareg_applicationBasis
        });

        element.record = { uuid: 'test-uuid' };
        element.organizationType = 'Other';
        element.addEventListener('applicationbasischange', (event) => changeEvents.push(event.detail));
        document.body.appendChild(element);
        await flushPromises();

        expect(element.shadowRoot.querySelector('[data-id="legal-basis"]')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="purpose"]')).toBeNull();
        expect(element.shadowRoot.querySelector('[role="status"]')).toBeNull();
        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();

        const legalBasis = element.shadowRoot.querySelector('[data-id="other-legal-basis"]');
        const purpose = element.shadowRoot.querySelector('[data-id="other-purpose"]');
        expect(legalBasis.disabled).toBeFalsy();
        expect(purpose.disabled).toBeFalsy();
        legalBasis.value = 'Synthetic legal basis';
        legalBasis.dispatchEvent(new CustomEvent('change'));
        purpose.value = 'Synthetic purpose';
        purpose.dispatchEvent(new CustomEvent('change'));
        await flushPromises();

        expect(changeEvents[changeEvents.length - 1]).toMatchObject({
            OrganizationType__c: 'Other',
            OtherLegalBasis__c: 'Synthetic legal basis',
            OtherPurpose__c: 'Synthetic purpose'
        });
    });

    it('preserves free text in read-only mode for Other organizations', async () => {
        const element = createElement('c-aareg-application-basis', {
            is: Aareg_applicationBasis
        });
        element.record = {
            uuid: 'test-uuid',
            OtherLegalBasis__c: 'Saved synthetic legal basis',
            OtherPurpose__c: 'Saved synthetic purpose'
        };
        element.organizationType = 'Other';
        element.readOnly = true;
        document.body.appendChild(element);
        await flushPromises();

        const legalBasis = element.shadowRoot.querySelector('[data-id="other-legal-basis"]');
        const purpose = element.shadowRoot.querySelector('[data-id="other-purpose"]');
        expect(legalBasis.disabled).toBe(true);
        expect(purpose.disabled).toBe(true);
        expect(legalBasis.value.trim()).toBe('Saved synthetic legal basis');
        expect(purpose.value.trim()).toBe('Saved synthetic purpose');
    });

    it('shows a visible error when picklist metadata cannot be loaded', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        const element = createElement('c-aareg-application-basis', {
            is: Aareg_applicationBasis
        });

        element.record = { uuid: 'test-uuid' };
        element.organizationType = 'Municipality';
        element.enhancedPicklistBehavior = true;
        document.body.appendChild(element);

        getPicklistValuesByRecordType.error({ body: { message: 'Metadata unavailable' } }, 500);
        await flushPromises();

        expect(element.shadowRoot.querySelector('[role="alert"]')?.textContent).toBe(picklistErrorLabel);
    });
});
