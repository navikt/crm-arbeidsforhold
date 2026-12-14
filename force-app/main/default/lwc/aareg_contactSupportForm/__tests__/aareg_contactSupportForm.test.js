import { createElement } from 'lwc';
import ContactSupportForm from 'c/aareg_contactSupportForm';
import { getObjectInfo, getPicklistValues } from 'lightning/uiObjectInfoApi';
import initDraftRecord from '@salesforce/apex/AAREG_contactSupportController.initDraftRecord';
import initBoundDraftRecord from '@salesforce/apex/AAREG_contactSupportController.initBoundDraftRecord';
import updateDraftRecord from '@salesforce/apex/AAREG_contactSupportController.updateDraftRecord';
import createFinalInquiry from '@salesforce/apex/AAREG_contactSupportController.createFinalInquiry';
import enrichUploadedFiles from '@salesforce/apex/AAREG_contactSupportController.enrichUploadedFiles';
import createThreadForApplication from '@salesforce/apex/AAREG_contactSupportController.createThreadForApplication';
import isL1SupportSubmissionEnabled from '@salesforce/apex/AAREG_contactSupportController.isL1SupportSubmissionEnabled';
import submitL1SupportInquiry from '@salesforce/apex/AAREG_contactSupportController.submitL1SupportInquiry';
import getUsersApplications from '@salesforce/apex/AAREG_MyApplicationsController.getUsersApplications';
import { readContext } from 'c/aaregPortalContext';
import deleteFiles from '@salesforce/apex/AAREG_contactSupportController.deleteFiles';

jest.mock('@salesforce/user/Id', () => ({ default: 'test-user' }), { virtual: true });
jest.mock(
    'c/button',
    () => {
        const { LightningElement, registerDecorators } = require('lwc');
        class Button extends LightningElement {}
        registerDecorators(Button, { publicProps: { buttonLabel: { config: 0 }, buttonStyling: { config: 0 } } });
        return Button;
    },
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/AAREG_MyApplicationsController.getUsersApplications',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/wire-service-jest-util');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/AAREG_contactSupportController.initDraftRecord', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_contactSupportController.initBoundDraftRecord', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_contactSupportController.updateDraftRecord', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_contactSupportController.createFinalInquiry', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_contactSupportController.enrichUploadedFiles', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock(
    '@salesforce/apex/AAREG_contactSupportController.createThreadForApplication',
    () => ({ default: jest.fn() }),
    {
        virtual: true
    }
);
jest.mock(
    '@salesforce/apex/AAREG_contactSupportController.isL1SupportSubmissionEnabled',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock('@salesforce/apex/AAREG_contactSupportController.submitL1SupportInquiry', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock(
    'c/aaregPortalContext',
    () => ({ readContext: jest.fn(() => ({ roleKey: 'Employer', organizationNumber: '910000001' })) }),
    { virtual: true }
);
jest.mock('@salesforce/apex/AAREG_contactSupportController.deleteFiles', () => ({ default: jest.fn() }), {
    virtual: true
});

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

async function setValue(element, field, value) {
    const input = element.shadowRoot.querySelector(`[data-id="${field}"]`);
    input.value = value;
    input.dispatchEvent(new CustomEvent('change'));
    await flush();
}

async function mount() {
    const element = createElement('c-aareg-contact-support-form', { is: ContactSupportForm });
    document.body.appendChild(element);
    getObjectInfo.emit({ defaultRecordTypeId: 'test-record-type' });
    await flush();
    getPicklistValues.emit({
        values: [
            { label: 'Generelt spørsmål', value: 'Generelt spørsmål' },
            { label: 'Søknad under behandling', value: 'Søknad under behandling' }
        ]
    });
    await flush();
    return element;
}

async function fillGeneralInquiry(element) {
    await setValue(element, 'TypeOfInquiry__c', 'Generelt spørsmål');
    await setValue(element, 'Email__c', 'sender@example.invalid');
    await setValue(element, 'Subject__c', 'Synthetic subject');
    await setValue(element, 'InquiryDescription__c', 'Synthetic message');
}

async function fillApplicationInquiry(element) {
    getUsersApplications.emit([{ Id: 'test-application', Name: 'Synthetic application', Status__c: 'In Progress' }]);
    await flush();
    await setValue(element, 'TypeOfInquiry__c', 'Søknad under behandling');
    const applicationSelect = element.shadowRoot.querySelector('[data-id="relatedApplication"]');
    applicationSelect.value = 'test-application';
    applicationSelect.dispatchEvent(new CustomEvent('change'));
    await setValue(element, 'Subject__c', 'Synthetic subject');
    await setValue(element, 'InquiryDescription__c', 'Synthetic message');
}

describe('contact support form transitions', () => {
    beforeEach(() => {
        initDraftRecord.mockResolvedValue('test-draft');
        initBoundDraftRecord.mockResolvedValue('test-bound-draft');
        updateDraftRecord.mockResolvedValue('test-draft');
        createFinalInquiry.mockResolvedValue('test-final');
        isL1SupportSubmissionEnabled.mockResolvedValue(false);
        submitL1SupportInquiry.mockResolvedValue();
        readContext.mockReturnValue({ roleKey: 'Employer', organizationNumber: '910000001' });
        enrichUploadedFiles.mockResolvedValue();
        jest.spyOn(window, 'scrollTo').mockImplementation(() => {});
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.restoreAllMocks();
        jest.resetAllMocks();
    });

    it('submits a general inquiry without attachments and shows confirmation', async () => {
        const element = await mount();
        await fillGeneralInquiry(element);
        element.shadowRoot.querySelector('button').click();
        await flush();

        expect(createFinalInquiry).toHaveBeenCalledWith(
            expect.objectContaining({ draftId: 'test-draft', userId: 'test-user' })
        );
        expect(JSON.parse(createFinalInquiry.mock.calls[0][0].metadataJson)).toEqual({
            TypeOfInquiry__c: 'Generelt spørsmål',
            Email__c: 'sender@example.invalid',
            Subject__c: 'Synthetic subject',
            InquiryDescription__c: 'Synthetic message'
        });
        expect(enrichUploadedFiles).not.toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('.submission-success')).not.toBeNull();
    });

    it('uses the bound text-only endpoint when the L1 pilot is enabled', async () => {
        isL1SupportSubmissionEnabled.mockResolvedValueOnce(true);
        const element = await mount();
        await fillGeneralInquiry(element);

        expect(initBoundDraftRecord).toHaveBeenCalledWith({
            roleKey: 'Employer',
            organizationNumber: '910000001'
        });
        expect(element.shadowRoot.querySelector('lightning-file-upload')).toBeNull();

        element.shadowRoot.querySelector('button').click();
        await flush();

        expect(submitL1SupportInquiry).toHaveBeenCalledWith(
            expect.objectContaining({ draftId: 'test-bound-draft', relatedApplicationId: null })
        );
        expect(JSON.parse(submitL1SupportInquiry.mock.calls[0][0].metadataJson)).toEqual({
            TypeOfInquiry__c: 'Generelt spørsmål',
            Email__c: 'sender@example.invalid',
            Subject__c: 'Synthetic subject',
            InquiryDescription__c: 'Synthetic message'
        });
        expect(createFinalInquiry).not.toHaveBeenCalled();
        expect(enrichUploadedFiles).not.toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('.submission-success')).not.toBeNull();
    });

    it('submits an application inquiry through the L1 boundary with the selected application', async () => {
        isL1SupportSubmissionEnabled.mockResolvedValueOnce(true);
        const element = await mount();
        await fillApplicationInquiry(element);
        const applicationSelect = element.shadowRoot.querySelector('[data-id="relatedApplication"]');
        expect(applicationSelect).not.toBeNull();
        element.shadowRoot.querySelector('button').click();
        await flush();

        expect(submitL1SupportInquiry).toHaveBeenCalledWith(
            expect.objectContaining({
                draftId: 'test-bound-draft',
                relatedApplicationId: 'test-application'
            })
        );
        expect(createThreadForApplication).not.toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('.submission-success')).not.toBeNull();
    });

    it('fails closed when the submission mode cannot be checked', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        isL1SupportSubmissionEnabled.mockRejectedValueOnce(new Error('Synthetic gate failure'));
        const element = await mount();
        await fillGeneralInquiry(element);

        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain(
            'Vi kunne ikke kontrollere om innsending er tilgjengelig'
        );
        expect(element.shadowRoot.querySelector('lightning-file-upload')).toBeNull();
        expect(element.shadowRoot.querySelector('button').disabled).toBe(true);
        expect(initDraftRecord).not.toHaveBeenCalled();
        expect(initBoundDraftRecord).not.toHaveBeenCalled();
    });

    it('shows an accessible error when L1 submission is rejected', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        isL1SupportSubmissionEnabled.mockResolvedValueOnce(true);
        submitL1SupportInquiry.mockRejectedValueOnce(new Error('Synthetic submission rejection'));
        const element = await mount();
        await fillGeneralInquiry(element);
        element.shadowRoot.querySelector('button').click();
        await flush();

        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain(
            'Vi kunne ikke sende henvendelsen'
        );
        expect(element.shadowRoot.querySelector('.submission-success')).toBeNull();
    });

    it('keeps file upload disabled when draft creation is rejected', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        initDraftRecord.mockRejectedValueOnce(new Error('Synthetic access rejection'));
        const element = await mount();
        await setValue(element, 'TypeOfInquiry__c', 'Generelt spørsmål');

        expect(element.shadowRoot.querySelector('lightning-file-upload').disabled).toBe(true);
    });

    it('shows an accessible error when draft creation is rejected', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        initDraftRecord.mockRejectedValueOnce(new Error('Synthetic access rejection'));
        const element = await mount();
        await setValue(element, 'TypeOfInquiry__c', 'Generelt spørsmål');

        const alert = element.shadowRoot.querySelector('[role="alert"]');
        expect(alert).not.toBeNull();
        expect(alert.textContent.trim()).not.toBe('');
    });

    it('does not send a general inquiry after draft creation fails and permits retry', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        initDraftRecord.mockRejectedValueOnce(new Error('Synthetic access rejection'));
        const element = await mount();
        await fillGeneralInquiry(element);
        const submit = [...element.shadowRoot.querySelectorAll('button')].find((button) =>
            button.textContent.includes('Send inn')
        );

        expect(submit.disabled).toBe(true);
        submit.click();
        expect(createFinalInquiry).not.toHaveBeenCalled();

        element.shadowRoot.querySelector('[data-id="retry-draft"]').click();
        await flush();
        expect(element.shadowRoot.querySelector('button').disabled).toBe(false);
    });

    it('preserves application-related submission when the unrelated draft cannot be created', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        initDraftRecord.mockRejectedValueOnce(new Error('Synthetic access rejection'));
        createThreadForApplication.mockResolvedValueOnce('test-thread');
        const element = await mount();
        await fillApplicationInquiry(element);
        const submit = [...element.shadowRoot.querySelectorAll('button')].find((button) =>
            button.textContent.includes('Send inn')
        );

        expect(submit.disabled).toBe(false);
        submit.click();
        await flush();
        expect(createThreadForApplication).toHaveBeenCalledTimes(1);
        expect(createFinalInquiry).not.toHaveBeenCalled();
    });

    it('reports an invalid draft response and keeps file upload disabled', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        initDraftRecord.mockResolvedValueOnce(null);
        const element = await mount();
        await setValue(element, 'TypeOfInquiry__c', 'Generelt spørsmål');

        expect(element.shadowRoot.querySelector('[role="alert"]')).not.toBeNull();
        expect(element.shadowRoot.querySelector('lightning-file-upload').disabled).toBe(true);
    });

    it('retries a rejected draft without losing the entered details', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        initDraftRecord.mockRejectedValueOnce(new Error('Synthetic access rejection'));
        const element = await mount();
        await setValue(element, 'TypeOfInquiry__c', 'Generelt spørsmål');
        await setValue(element, 'Subject__c', 'Saved for retry');

        expect(initDraftRecord).toHaveBeenCalledTimes(1);
        element.shadowRoot.querySelector('[data-id="retry-draft"]').click();
        await flush();

        expect(initDraftRecord).toHaveBeenCalledTimes(2);
        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
        expect(element.shadowRoot.querySelector('lightning-file-upload').disabled).toBe(false);
        expect(element.shadowRoot.querySelector('lightning-file-upload').recordId).toBe('test-draft');
        expect(JSON.parse(updateDraftRecord.mock.calls[0][0].metadataJson)).toMatchObject({
            TypeOfInquiry__c: 'Generelt spørsmål',
            Subject__c: 'Saved for retry'
        });
    });

    it('keeps upload disabled and creates only one draft while the first request is pending', async () => {
        let resolveDraft;
        initDraftRecord.mockReturnValueOnce(new Promise((resolve) => (resolveDraft = resolve)));
        const element = await mount();
        await setValue(element, 'TypeOfInquiry__c', 'Generelt spørsmål');
        await setValue(element, 'Subject__c', 'Latest subject');

        expect(initDraftRecord).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.querySelector('lightning-file-upload').disabled).toBe(true);

        resolveDraft('test-draft');
        await flush();
        expect(element.shadowRoot.querySelector('lightning-file-upload').recordId).toBe('test-draft');
        expect(element.shadowRoot.querySelector('lightning-file-upload').disabled).toBe(false);
        expect(JSON.parse(updateDraftRecord.mock.calls[0][0].metadataJson)).toMatchObject({
            Subject__c: 'Latest subject'
        });
    });

    it('does not allow submission while the draft is being created', async () => {
        let resolveDraft;
        initDraftRecord.mockReturnValueOnce(new Promise((resolve) => (resolveDraft = resolve)));
        const element = await mount();
        await fillGeneralInquiry(element);

        const submit = element.shadowRoot.querySelector('button');
        expect(submit.disabled).toBe(true);
        submit.click();
        expect(createFinalInquiry).not.toHaveBeenCalled();

        resolveDraft('test-draft');
        await flush();
        expect(submit.disabled).toBe(false);
    });

    it('prevents duplicate general submissions while saving and linking attachments', async () => {
        let resolveSubmission;
        let resolveLink;
        createFinalInquiry.mockReturnValueOnce(new Promise((resolve) => (resolveSubmission = resolve)));
        enrichUploadedFiles.mockReturnValueOnce(new Promise((resolve) => (resolveLink = resolve)));
        const element = await mount();
        await fillGeneralInquiry(element);
        element.shadowRoot.querySelector('lightning-file-upload').dispatchEvent(
            new CustomEvent('uploadfinished', {
                detail: { files: [{ documentId: 'test-document', name: 'synthetic.pdf' }] }
            })
        );
        await flush();
        const submit = element.shadowRoot.querySelector('button');
        submit.click();
        submit.click();
        await flush();

        expect(createFinalInquiry).toHaveBeenCalledTimes(1);
        expect(submit.disabled).toBe(true);

        resolveSubmission('test-final');
        await flush();
        expect(enrichUploadedFiles).toHaveBeenCalledTimes(1);
        expect(submit.disabled).toBe(true);
        submit.click();
        expect(createFinalInquiry).toHaveBeenCalledTimes(1);

        resolveLink();
        await flush();
        expect(element.shadowRoot.querySelector('.submission-success')).not.toBeNull();
    });

    it('prevents attachment changes during submission and restores them after failure', async () => {
        let rejectSubmission;
        jest.spyOn(console, 'error').mockImplementation(() => {});
        createFinalInquiry.mockReturnValueOnce(new Promise((resolve, reject) => (rejectSubmission = reject)));
        deleteFiles.mockResolvedValueOnce();
        const element = await mount();
        await fillGeneralInquiry(element);
        element.shadowRoot.querySelector('lightning-file-upload').dispatchEvent(
            new CustomEvent('uploadfinished', {
                detail: { files: [{ documentId: 'test-document', name: 'synthetic.pdf' }] }
            })
        );
        await flush();
        const upload = element.shadowRoot.querySelector('lightning-file-upload');
        const remove = element.shadowRoot.querySelector('lightning-button-icon');
        element.shadowRoot.querySelector('button').click();
        remove.click();
        await flush();

        expect(deleteFiles).not.toHaveBeenCalled();
        expect(upload.disabled).toBe(true);
        expect(remove.disabled).toBe(true);

        rejectSubmission(new Error('Synthetic submission rejection'));
        await flush();
        expect(upload.disabled).toBe(false);
        expect(remove.disabled).toBe(false);
        remove.click();
        await flush();
        expect(deleteFiles).toHaveBeenCalledWith({ documentIds: ['test-document'] });
    });

    it('waits for attachment removal before permitting submission', async () => {
        let resolveRemoval;
        deleteFiles.mockReturnValueOnce(new Promise((resolve) => (resolveRemoval = resolve)));
        const element = await mount();
        await fillGeneralInquiry(element);
        element.shadowRoot.querySelector('lightning-file-upload').dispatchEvent(
            new CustomEvent('uploadfinished', {
                detail: { files: [{ documentId: 'test-document', name: 'synthetic.pdf' }] }
            })
        );
        await flush();
        const submit = element.shadowRoot.querySelector('button');
        element.shadowRoot.querySelector('lightning-button-icon').click();
        submit.click();
        await flush();

        expect(deleteFiles).toHaveBeenCalledTimes(1);
        expect(createFinalInquiry).not.toHaveBeenCalled();
        expect(submit.disabled).toBe(true);

        resolveRemoval();
        await flush();
        expect(submit.disabled).toBe(false);
        submit.click();
        await flush();
        expect(createFinalInquiry).toHaveBeenCalledTimes(1);
        expect(enrichUploadedFiles).not.toHaveBeenCalled();
    });

    it('keeps an attachment available when removal fails', async () => {
        const error = new Error('Synthetic removal failure');
        const log = jest.spyOn(console, 'error').mockImplementation(() => {});
        deleteFiles.mockRejectedValueOnce(error);
        const element = await mount();
        await fillGeneralInquiry(element);
        element.shadowRoot.querySelector('lightning-file-upload').dispatchEvent(
            new CustomEvent('uploadfinished', {
                detail: { files: [{ documentId: 'test-document', name: 'synthetic.pdf' }] }
            })
        );
        await flush();
        element.shadowRoot.querySelector('lightning-button-icon').click();
        await flush();

        expect(log).toHaveBeenCalledWith('Error removing uploaded file:', error);
        expect(element.shadowRoot.querySelector('lightning-button-icon')).not.toBeNull();
        expect(element.shadowRoot.querySelector('button').disabled).toBe(false);
    });

    it('waits for excess attachment cleanup before allowing submission', async () => {
        let resolveCleanup;
        deleteFiles.mockReturnValueOnce(new Promise((resolve) => (resolveCleanup = resolve)));
        const element = await mount();
        await fillGeneralInquiry(element);
        const files = Array.from({ length: 11 }, (_, i) => ({
            documentId: `test-document-${i}`,
            name: `synthetic-${i}.pdf`
        }));
        element.shadowRoot
            .querySelector('lightning-file-upload')
            .dispatchEvent(new CustomEvent('uploadfinished', { detail: { files } }));
        const submit = element.shadowRoot.querySelector('button');
        submit.click();
        await flush();

        expect(deleteFiles).toHaveBeenCalledWith({ documentIds: ['test-document-10'] });
        expect(createFinalInquiry).not.toHaveBeenCalled();
        expect(submit.disabled).toBe(true);

        resolveCleanup();
        await flush();
        expect(submit.disabled).toBe(false);
    });

    it('keeps excess attachments visible and blocks submission if cleanup fails', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        deleteFiles.mockRejectedValueOnce(new Error('Synthetic cleanup failure')).mockResolvedValueOnce();
        const element = await mount();
        await fillGeneralInquiry(element);
        const files = Array.from({ length: 11 }, (_, i) => ({
            documentId: `test-document-${i}`,
            name: `synthetic-${i}.pdf`
        }));
        element.shadowRoot
            .querySelector('lightning-file-upload')
            .dispatchEvent(new CustomEvent('uploadfinished', { detail: { files } }));
        await flush();

        const submit = element.shadowRoot.querySelector('button');
        expect(submit.disabled).toBe(true);
        expect(element.shadowRoot.querySelectorAll('lightning-button-icon')).toHaveLength(11);
        element.shadowRoot.querySelectorAll('lightning-button-icon')[10].click();
        await flush();
        expect(deleteFiles).toHaveBeenLastCalledWith({ documentIds: ['test-document-10'] });
        expect(submit.disabled).toBe(false);
    });

    it('waits for all overlapping excess attachment cleanups', async () => {
        let resolveFirst;
        let resolveSecond;
        deleteFiles
            .mockReturnValueOnce(new Promise((resolve) => (resolveFirst = resolve)))
            .mockReturnValueOnce(new Promise((resolve) => (resolveSecond = resolve)));
        const element = await mount();
        await fillGeneralInquiry(element);
        const upload = element.shadowRoot.querySelector('lightning-file-upload');
        const files = Array.from({ length: 11 }, (_, i) => ({
            documentId: `test-document-${i}`,
            name: `synthetic-${i}.pdf`
        }));
        upload.dispatchEvent(new CustomEvent('uploadfinished', { detail: { files } }));
        upload.dispatchEvent(
            new CustomEvent('uploadfinished', {
                detail: { files: [{ documentId: 'test-document-11', name: 'synthetic-11.pdf' }] }
            })
        );
        resolveFirst();
        await flush();
        expect(element.shadowRoot.querySelector('button').disabled).toBe(true);

        resolveSecond();
        await flush();
        expect(deleteFiles).toHaveBeenCalledTimes(2);
        expect(element.shadowRoot.querySelector('button').disabled).toBe(false);
    });

    it('allows another application submission after a pending attempt fails', async () => {
        let rejectSubmission;
        jest.spyOn(console, 'error').mockImplementation(() => {});
        createThreadForApplication.mockReturnValueOnce(new Promise((resolve, reject) => (rejectSubmission = reject)));
        const element = await mount();
        await fillApplicationInquiry(element);
        const submit = element.shadowRoot.querySelector('button');
        submit.click();
        submit.click();
        await flush();

        expect(createThreadForApplication).toHaveBeenCalledTimes(1);
        expect(submit.disabled).toBe(true);

        rejectSubmission(new Error('Synthetic submission rejection'));
        await flush();
        expect(submit.disabled).toBe(false);
    });

    it('waits for the uploaded attachment to be linked before showing confirmation', async () => {
        let resolveLink;
        enrichUploadedFiles.mockReturnValueOnce(new Promise((resolve) => (resolveLink = resolve)));
        const element = await mount();
        await fillGeneralInquiry(element);
        element.shadowRoot.querySelector('lightning-file-upload').dispatchEvent(
            new CustomEvent('uploadfinished', {
                detail: { files: [{ documentId: 'test-document', name: 'synthetic.pdf' }] }
            })
        );
        await flush();
        element.shadowRoot.querySelector('button').click();
        await flush();

        expect(enrichUploadedFiles).toHaveBeenCalledWith({
            documentIds: ['test-document'],
            recordId: 'test-final'
        });
        expect(element.shadowRoot.querySelector('.submission-success')).toBeNull();

        resolveLink();
        await flush();
        expect(element.shadowRoot.querySelector('.submission-success')).not.toBeNull();
    });

    it('does not show confirmation when attachment linking fails', async () => {
        const error = new Error('Synthetic attachment error');
        const log = jest.spyOn(console, 'error').mockImplementation(() => {});
        enrichUploadedFiles.mockRejectedValueOnce(error);
        const element = await mount();
        await fillGeneralInquiry(element);
        element.shadowRoot.querySelector('lightning-file-upload').dispatchEvent(
            new CustomEvent('uploadfinished', {
                detail: { files: [{ documentId: 'test-document', name: 'synthetic.pdf' }] }
            })
        );
        await flush();
        element.shadowRoot.querySelector('button').click();
        await flush();

        expect(log).toHaveBeenCalledWith(error);
        expect(element.shadowRoot.querySelector('.submission-success')).toBeNull();
        expect(element.shadowRoot.querySelector('form')).not.toBeNull();
        log.mockRestore();
    });

    it('does not link attachments or show confirmation when submission is rejected', async () => {
        const error = new Error('Synthetic submission rejection');
        const log = jest.spyOn(console, 'error').mockImplementation(() => {});
        createFinalInquiry.mockRejectedValueOnce(error);
        const element = await mount();
        await fillGeneralInquiry(element);
        element.shadowRoot.querySelector('lightning-file-upload').dispatchEvent(
            new CustomEvent('uploadfinished', {
                detail: { files: [{ documentId: 'test-document', name: 'synthetic.pdf' }] }
            })
        );
        await flush();
        element.shadowRoot.querySelector('button').click();
        await flush();

        expect(enrichUploadedFiles).not.toHaveBeenCalled();
        expect(log).toHaveBeenCalledWith(error);
        expect(element.shadowRoot.querySelector('.submission-success')).toBeNull();
        expect(element.shadowRoot.querySelector('form')).not.toBeNull();
        log.mockRestore();
    });

    it('keeps the form open when an application-related submission is rejected', async () => {
        const error = new Error('Synthetic application error');
        const log = jest.spyOn(console, 'error').mockImplementation(() => {});
        createThreadForApplication.mockRejectedValueOnce(error);
        const element = await mount();
        await fillApplicationInquiry(element);
        element.shadowRoot.querySelector('button').click();
        await flush();

        expect(createThreadForApplication).toHaveBeenCalledWith(
            expect.objectContaining({
                userId: 'test-user',
                subject: 'Synthetic subject',
                description: 'Synthetic message'
            })
        );
        expect(createFinalInquiry).not.toHaveBeenCalled();
        expect(log).toHaveBeenCalledWith(error);
        expect(element.shadowRoot.querySelector('.submission-success')).toBeNull();
        expect(element.shadowRoot.querySelector('form')).not.toBeNull();
        log.mockRestore();
    });
});
