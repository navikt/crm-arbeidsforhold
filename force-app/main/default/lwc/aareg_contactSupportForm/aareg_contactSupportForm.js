// Import core LWC modules and Salesforce utilities
import { LightningElement, track, wire } from 'lwc';
import { NavigationMixin, CurrentPageReference } from 'lightning/navigation';

// Import metadata APIs for object and picklist handling
import { getObjectInfo, getPicklistValues } from 'lightning/uiObjectInfoApi';

// Import schema definitions
import INQUIRY_OBJECT from '@salesforce/schema/Inquiry__c';
import TYPE_FIELD from '@salesforce/schema/Inquiry__c.TypeOfInquiry__c';

// Get current logged-in user Id
import Id from '@salesforce/user/Id';

/**
 * Apex methods for server-side operations
 * - Existing endpoints retained for backward compatibility
 * - New endpoints added for draft Inquiry__c + file relink/enrich flow
 */
import getUsersApplications from '@salesforce/apex/AAREG_MyApplicationsController.getUsersApplications';
import createThreadForApplication from '@salesforce/apex/AAREG_contactSupportController.createThreadForApplication';
import initBoundDraftRecord from '@salesforce/apex/AAREG_contactSupportController.initBoundDraftRecord';
import isL1SupportSubmissionEnabled from '@salesforce/apex/AAREG_contactSupportController.isL1SupportSubmissionEnabled';
import submitL1SupportInquiry from '@salesforce/apex/AAREG_contactSupportController.submitL1SupportInquiry';
import { readContext } from 'c/aaregPortalContext';

// New Apex endpoints for lightning-file-upload flow
import initDraftRecord from '@salesforce/apex/AAREG_contactSupportController.initDraftRecord';
import createFinalInquiry from '@salesforce/apex/AAREG_contactSupportController.createFinalInquiry';
import updateDraftRecord from '@salesforce/apex/AAREG_contactSupportController.updateDraftRecord';
import enrichUploadedFiles from '@salesforce/apex/AAREG_contactSupportController.enrichUploadedFiles';

import { validateEmail } from 'c/aareg_helperClass';
import deleteFiles from '@salesforce/apex/AAREG_contactSupportController.deleteFiles';

export default class Aareg_contactSupportForm extends NavigationMixin(LightningElement) {
    // Reactive state for inquiry form
    @track inquiry;
    // Reactive state for picklist options and user interactions
    @track inquiryTypeOptions;

    // Selected application ID for linking inquiries to existing applications, if applicable
    selectedApplicationId;

    // UI state management
    isSubmitted;
    isReadingFiles = false;
    isRemovingFile = false;
    pendingExcessFileCleanups = 0;
    isInitializingDraft = false;
    isRelinking = false;
    isUploadEnabled = false; // Enable upload only after user fills any form field
    draftCreationFailed = false;
    isL1PilotEnabled = false;
    isSubmissionModeLoaded = false;
    submissionModeCheckFailed = false;
    l1ContextUnavailable = false;
    submissionError;
    portalContext = {};
    submissionModePromise;

    // Store existing applications to determine if user has open applications and to link inquiries to them
    existingApplications = [];
    isApplicationsLoaded = false;
    applicationsLoadFailed = false;
    isLoading = false;

    // Current Logged-in User ID for associating inquiries and threads with the correct user/contact
    currentUser = Id;

    // Legacy pending files (kept for backward compatibility with commented-out uploader)
    pendingFiles = [];

    // New state for lightning-file-upload flow
    draftRecordId; // Temporary Inquiry__c to host uploads pre-submit
    finalRecordId;
    uploadedFiles = []; // [{ documentId, name }]
    acceptedFileFormats = ['.pdf', '.docx', '.xlsx', '.png', '.jpg', '.jpeg'];

    // Breadcrumbs for navigation, dynamically updated based on the user's navigation path to provide context and easy navigation back to relevant pages
    breadcrumbs = [
        {
            label: 'Min side',
            href: ''
        },
        {
            label: 'Ny melding',
            href: 'ny-melding'
        }
    ];

    // Get the current page reference to determine navigation context and adjust breadcrumbs accordingly, enhancing user experience by
    // providing relevant navigation options based on how they accessed the form
    @wire(CurrentPageReference)
    currentPageReference;

    // Lifecycle hook to initialize component state and set up breadcrumbs based on navigation context
    connectedCallback() {
        this.inquiry = {
            TypeOfInquiry__c: null,
            InquiryDescription__c: null
        };
        this.submissionModePromise = this.initializeSubmissionMode();

        // Do NOT initialize draft Inquiry__c here to prevent premature saving
        // Initialize only when needed (when user starts uploading files or submits)

        if (this.currentPageReference?.state?.c__fromPage === 'myThreads') {
            this.breadcrumbs = [
                {
                    label: 'Min side',
                    href: ''
                },
                {
                    label: 'Mine meldinger',
                    href: 'mine-meldinger'
                },
                {
                    label: 'Ny melding',
                    href: 'ny-melding'
                }
            ];
        }
    }

    async initializeSubmissionMode() {
        try {
            this.portalContext = readContext();
            this.isL1PilotEnabled = await isL1SupportSubmissionEnabled();
            this.l1ContextUnavailable =
                this.isL1PilotEnabled &&
                (this.portalContext.roleKey !== 'Employer' || !this.portalContext.organizationNumber);
        } catch (error) {
            this.submissionModeCheckFailed = true;
            console.error('Error checking support submission availability:', error);
        } finally {
            this.isSubmissionModeLoaded = true;
        }
    }

    // Fetch the user's applications to determine if they have any open applications that can be linked to the inquiry.
    // This allows users to easily associate their support requests with relevant applications, providing context for support agents
    // and streamlining the support process. The data is filtered to exclude draft applications, ensuring that only active or
    // submitted applications are available for linking.
    @wire(getUsersApplications, { userId: '$currentUser' })
    applications(result) {
        if (result.data) {
            this.existingApplications = result.data
                .map((arr) => ({ ...arr }))
                .filter((item) => item.Status__c !== 'Utkast');
            this.isApplicationsLoaded = true;
            this.applicationsLoadFailed = false;
        } else if (result.error) {
            this.existingApplications = [];
            this.isApplicationsLoaded = true;
            this.applicationsLoadFailed = true;
            console.error(result.error);
        }
    }

    // Fetch object metadata to get the default record type ID, then fetch picklist values for the
    // TypeOfInquiry__c field to populate the inquiry type options in the form.
    @wire(getObjectInfo, { objectApiName: INQUIRY_OBJECT })
    inquiryObjectInfo;

    // Fetch picklist values for the TypeOfInquiry__c field based on the default record type ID obtained from the object metadata.
    @wire(getPicklistValues, { recordTypeId: '$inquiryObjectInfo.data.defaultRecordTypeId', fieldApiName: TYPE_FIELD })
    typePicklistValues({ data, error }) {
        if (data) {
            this.inquiryTypeOptions = data.values.map((arr) => ({ ...arr }));
        } else if (error) {
            console.error(error);
        }
    }

    // Handle input changes for form fields and update the inquiry state accordingly. This method uses the data-id attribute on
    // input fields to determine which field is being updated, allowing for a generic handler that can
    // manage multiple fields without needing separate handlers for each one.
    async handleInputChange(event) {
        this.inquiry[event.target.dataset.id] = event.target.value;
        await this.submissionModePromise;
        if (this.submissionModeCheckFailed || this.l1ContextUnavailable) {
            return;
        }

        // Enable upload and create draft on first form field change
        if (!this.isUploadEnabled) {
            if (!this.isInitializingDraft && !this.draftCreationFailed) {
                await this.ensureDraftRecordExists();
            }
        } else if (this.draftRecordId) {
            // Update draft with subsequent changes
            await this.updateDraftWithFormData();
        }
    }

    // Handle changes to the related application selection, updating the selectedApplicationId state. This allows the form to
    // keep track of which application, if any, the user has chosen to link their inquiry to, providing context for support
    // agents when they review the inquiry.
    handleRelatedApplicationChange(event) {
        this.selectedApplicationId = event.target.value;
    }

    validateEmailInput() {
        const emailInput = this.template.querySelector('input[data-id="Email__c"]');
        if (emailInput && emailInput.value && validateEmail(emailInput.value)) {
            this.setErrorFor(emailInput, 'E-post må være gyldig format.');
            return true;
        }
        return false;
    }

    // Initialize a draft Inquiry__c to use as record-id for lightning-file-upload
    async initializeDraftInquiry() {
        if (this.validateEmailInput()) {
            return;
        }
        if (this.draftRecordId || this.isInitializingDraft) return;
        try {
            this.isInitializingDraft = true;
            const draftId = this.isL1PilotEnabled
                ? await initBoundDraftRecord({
                      roleKey: this.portalContext.roleKey,
                      organizationNumber: this.portalContext.organizationNumber
                  })
                : await initDraftRecord({ userId: this.currentUser });
            if (!draftId) {
                throw new Error('Draft creation returned no record identifier.');
            }
            this.draftRecordId = draftId;
            this.isUploadEnabled = true;
            this.draftCreationFailed = false;
        } catch (e) {
            this.draftCreationFailed = true;
            console.error('Error initializing draft Inquiry__c:', e);
            // Surface error to user if needed
            // console.error(e);
        } finally {
            this.isInitializingDraft = false;
        }
    }

    // Update draft Inquiry__c with current form field values to make it visible with real data
    async updateDraftWithFormData() {
        if (this.validateEmailInput()) {
            return;
        }
        if (!this.draftRecordId) return;

        try {
            const metadata = {
                TypeOfInquiry__c: this.inquiry.TypeOfInquiry__c,
                Subject__c: this.inquiry.Subject__c,
                Email__c: this.inquiry.Email__c,
                InquiryDescription__c: this.inquiry.InquiryDescription__c
            };

            await updateDraftRecord({
                draftId: this.draftRecordId,
                metadataJson: JSON.stringify(metadata)
            });
        } catch (e) {
            console.error('Error updating draft with form data:', e);
        }
    }

    // Ensure draft record exists and update with current form data
    async ensureDraftRecordExists() {
        if (!this.draftRecordId) {
            await this.initializeDraftInquiry();
        }
        await this.updateDraftWithFormData();
    }

    async handleRetryDraft() {
        await this.ensureDraftRecordExists();
    }

    // Handle completion of lightning-file-upload; capture file metadata
    // if multiple files uploaded at once, slice to max allowed and show error if over limit. This method ensures that users can only upload a maximum of 10 files,
    // preventing excessive attachments that could impact system performance or exceed storage limits.
    // If users attempt to upload more than the allowed number of files, they receive a clear error message, guiding them to adjust their file selection accordingly.
    // The method also ensures that a draft Inquiry__c is initialized to associate the uploaded files with, maintaining the integrity of the file attachments and ensuring they are properly linked to the user's inquiry.
    // Note: lightning-file-upload does not support a maxFiles attribute, so we handle this manually by slicing the input and showing an error if the user attempts to exceed the limit.
    async handleFilesUploaded(event) {
        const files = event?.detail?.files || [];

        const currentCount = Array.isArray(this.uploadedFiles) ? this.uploadedFiles.length : 0;
        const newCount = Array.isArray(files) ? files.length : 0;
        const totalFiles = currentCount + newCount;
        const remainingSlots = Math.max(0, 10 - currentCount);

        const filesToAdd = files.slice(0, remainingSlots);
        const mapped = filesToAdd.map((f) => ({ documentId: f.documentId, name: f.name }));
        this.uploadedFiles = [...(this.uploadedFiles || []), ...mapped];

        // delete excess files that exceed the limit of 10 and show error message if user attempts to upload
        // more than 10 files in total. This ensures that users receive immediate feedback about the file upload
        // limits and prevents them from attaching more files than allowed, maintaining system performance and storage constraints.
        if (totalFiles > 10) {
            const excessFiles = files.slice(remainingSlots);
            const excessDocumentIds = excessFiles.map((f) => f.documentId);
            this.pendingExcessFileCleanups++;
            try {
                await deleteFiles({ documentIds: excessDocumentIds });
            } catch (e) {
                console.error('Error removing excess file links:', e);
                this.uploadedFiles = [
                    ...this.uploadedFiles,
                    ...excessFiles.map((f) => ({ documentId: f.documentId, name: f.name }))
                ];
            } finally {
                this.pendingExcessFileCleanups--;
            }
        }
        if (totalFiles > 10) {
            this.setErrorFor(this.template.querySelector('[data-id="file-upload"]'), 'Du kan maks laste opp 10 filer.');
            return;
        }
    }

    // Disable file upload until user fills any form field (ensures draft record exists before upload)
    get isUploadDisabledUntilFormFilled() {
        return (
            !this.isUploadEnabled ||
            this.isLoading ||
            this.pendingExcessFileCleanups > 0 ||
            (this.uploadedFiles?.length || 0) >= 10
        );
    }

    get isLegacyFileFlowEnabled() {
        return this.isSubmissionModeLoaded && !this.submissionModeCheckFailed && !this.isL1PilotEnabled;
    }

    get isSubmitDisabled() {
        return (
            !this.isSubmissionModeLoaded ||
            this.submissionModeCheckFailed ||
            this.l1ContextUnavailable ||
            this.isReadingFiles ||
            this.isRemovingFile ||
            this.pendingExcessFileCleanups > 0 ||
            this.uploadedFiles.length > 10 ||
            this.isInitializingDraft ||
            this.isLoading ||
            (this.draftCreationFailed && (this.isL1PilotEnabled || !this.regardingApplicationInProcess))
        );
    }

    get isFileRemovalDisabled() {
        return this.isLoading || this.isRemovingFile || this.pendingExcessFileCleanups > 0;
    }

    // Allow removing a file uploaded to the draft Inquiry__c by unlinking
    async handleRemoveUploadedFile(event) {
        const documentId = event.currentTarget?.dataset?.docid;
        if (!documentId || !this.draftRecordId || this.isFileRemovalDisabled) return;

        this.isRemovingFile = true;
        try {
            await deleteFiles({ documentIds: [documentId] });
            this.uploadedFiles = this.uploadedFiles.filter((f) => f.documentId !== documentId);
        } catch (e) {
            console.error('Error removing uploaded file:', e);
        } finally {
            this.isRemovingFile = false;
        }
    }

    // Handle form submission, including validation and final relink/enrich of uploaded files
    async handleSubmit(event) {
        if (
            !this.isSubmissionModeLoaded ||
            this.submissionModeCheckFailed ||
            this.l1ContextUnavailable ||
            this.isLoading ||
            this.isRemovingFile ||
            this.pendingExcessFileCleanups > 0 ||
            this.uploadedFiles.length > 10 ||
            this.isInitializingDraft ||
            (this.draftCreationFailed && (this.isL1PilotEnabled || !this.regardingApplicationInProcess))
        ) {
            return;
        }
        if (this.isReadingFiles) {
            console.warn('⏳ Files are still loading, please wait');
            this.isLoading = false;
            return;
        }
        event.preventDefault();
        this.isLoading = true;
        this.submissionError = null;

        // Reset any previous error states before validating the form to ensure that users receive accurate feedback based on their current input.
        this.resetErrors();

        const form = this.template.querySelector('form');

        const emailInput = this.template.querySelector('input[data-id="Email__c"]');
        let hasValidationError = false;

        if (!form.checkValidity()) {
            let invalidInputs = form.querySelectorAll(':invalid');
            invalidInputs.forEach((element) => {
                this.setErrorFor(element, 'Obligatorisk');
            });
            this.isLoading = false;
            hasValidationError = true;
        }
        if (emailInput && emailInput.value && validateEmail(emailInput.value)) {
            this.setErrorFor(emailInput, 'E-post må være gyldig format.');
            hasValidationError = true;
        }
        if (hasValidationError) {
            this.isLoading = false;
            return;
        }

        // Scroll to top of the page to ensure that users see any validation errors or success messages that are displayed after form submission,
        // improving the user experience by providing immediate feedback in a visible area of the page.
        window.scrollTo(0, 0);

        if (this.isL1PilotEnabled) {
            const metadata = {
                TypeOfInquiry__c: this.inquiry.TypeOfInquiry__c,
                Subject__c: this.inquiry.Subject__c,
                Email__c: this.inquiry.Email__c,
                InquiryDescription__c: this.inquiry.InquiryDescription__c
            };
            try {
                await submitL1SupportInquiry({
                    draftId: this.draftRecordId,
                    relatedApplicationId: this.regardingApplicationInProcess ? this.selectedApplicationId : null,
                    metadataJson: JSON.stringify(metadata)
                });
                this.isSubmitted = true;
            } catch (error) {
                console.error('Error submitting support inquiry:', error);
                this.submissionError = 'Vi kunne ikke sende henvendelsen. Prøv igjen.';
            } finally {
                this.isLoading = false;
            }
            return;
        }

        // For lightning-file-upload flow we no longer read base64 in browser.
        // Keep legacy guard only if pendingFiles are used via the commented uploader.
        if (this.pendingFiles?.length && this.pendingFiles.some((f) => !f.base64)) {
            // console.error('❌ Some legacy files missing base64:', this.pendingFiles);
            this.isLoading = false;
            return;
        }

        if (this.regardingApplicationInProcess) {
            // If the inquiry is regarding an application in process, create a new thread linked to that application. This allows users to
            // easily associate their support requests with relevant applications, providing context for support agents and streamlining the support process.
            // The method also handles file attachments by sending the base64 content and filenames to the server, where they can be processed and linked to the appropriate records.
            // Conditional submission:
            //   - If related to application → create thread
            //   - Else → create new inquiry
            // Application-related path remains as-is; no lightning-file-upload integration here
            const filesToSend = (this.pendingFiles || []).map((f) => ({ base64: f.base64, fileName: f.name }));
            createThreadForApplication({
                userId: this.currentUser,
                relatedApplicationId: this.selectedApplicationId,
                description: this.inquiry.InquiryDescription__c,
                inquiryType: this.inquiry.TypeOfInquiry__c,
                subject: this.inquiry.Subject__c,
                files: filesToSend
            })
                .then(() => {
                    this.isSubmitted = true;
                })
                .catch((error) => {
                    console.error(error);
                    this.submissionError = 'Vi kunne ikke sende henvendelsen. Prøv igjen.';
                })
                .finally(() => {
                    this.isLoading = false;
                });
        } else {
            // New flow:
            // 1) Create/complete the final Inquiry__c from draft + form metadata
            // 2) Relink files from draft -> final parent
            // 3) Enrich ContentVersion Title/Description with form metadata
            const metadata = {
                TypeOfInquiry__c: this.inquiry.TypeOfInquiry__c,
                Subject__c: this.inquiry.Subject__c,
                Email__c: this.inquiry.Email__c,
                InquiryDescription__c: this.inquiry.InquiryDescription__c
            };

            const documentIds = (this.uploadedFiles || []).map((f) => f.documentId);

            // Fallback: support legacy base64 submission if no lightning-file-upload files present
            const hasUploadedDocs = documentIds.length > 0;

            (async () => {
                try {
                    // Create/complete final Inquiry__c (server will update draft Inquiry__c fields and return its Id)
                    this.finalRecordId = await createFinalInquiry({
                        userId: this.currentUser,
                        draftId: this.draftRecordId,
                        metadataJson: JSON.stringify(metadata)
                    });

                    // If files uploaded via lightning-file-upload, relink and enrich
                    if (hasUploadedDocs) {
                        this.isRelinking = true;
                        await enrichUploadedFiles({ documentIds, recordId: this.finalRecordId });
                    }

                    // Mark submitted and show success UI
                    this.isSubmitted = true;
                } catch (error) {
                    console.error(error);
                    this.submissionError = 'Vi kunne ikke sende henvendelsen. Prøv igjen.';
                } finally {
                    this.isRelinking = false;
                    this.isLoading = false;
                }
            })();
        }
    }

    /**
     * Displays error message under input field
     */
    /*
  setErrorFor(inputField, message) {
    this.hasErrors = true;
    let formControl = inputField.parentElement;
    let small = formControl.querySelector('small');
    small.innerText = message;
    formControl.className = 'form-control error';
  }
  */

    /**
     * Clears all error styles from form
     */
    resetErrors() {
        let formControl = this.template.querySelectorAll('.form-control');
        formControl.forEach((element) => {
            element.classList.remove('error');
        });
    }

    // Getter to determine if the inquiry is regarding an application that is currently in process, based on the selected inquiry type. This allows the form to
    // conditionally render certain fields or adjust the submission logic based on whether the inquiry is related to an active application, providing a more
    // tailored user experience and ensuring that inquiries are properly categorized and linked to relevant records in the system.
    get regardingApplicationInProcess() {
        return this.inquiry.TypeOfInquiry__c === 'Søknad under behandling';
    }

    // Remove a pending file from the list based on its unique ID. This allows users to manage their file attachments before submitting the form,
    // giving them control over which files are included with their inquiry and ensuring that they can easily correct any mistakes or changes
    // in their file selection.
    removePendingFile(event) {
        const fileId = event.currentTarget.name;
        this.pendingFiles = this.pendingFiles.filter((f) => f.id != fileId);
    }

    get hasOpenApplications() {
        return this.existingApplications.length > 0;
    }

    get applicationOptions() {
        return this.existingApplications.map((application) => ({
            ...application,
            selected: application.Id === this.selectedApplicationId
        }));
    }

    get hasNoAvailableApplications() {
        return this.isApplicationsLoaded && !this.applicationsLoadFailed && !this.hasOpenApplications;
    }

    get inquirySubmitted() {
        return this.isSubmitted;
    }

    /**
     * Navigate to "My Messages" page
     */

    navigateToMyMessages() {
        this[NavigationMixin.Navigate]({
            type: 'comm__namedPage',
            attributes: {
                name: 'Mine_Meldinger__c'
            }
        });
    }

    setErrorFor(inputField, message) {
        this.hasErrors = true;
        let formControl = inputField.parentElement;
        let small = formControl.querySelector('small');

        small.innerText = message;
        formControl.className = 'form-control error';

        // Auto-clear after 6 seconds
        setTimeout(() => {
            small.innerText = '';
            formControl.classList.remove('error');
        }, 6000);
    }
}
