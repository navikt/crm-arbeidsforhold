import { LightningElement, wire, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import Id from '@salesforce/user/Id';
import navLogo from '@salesforce/resourceUrl/logo';
import getUsersApplications from '@salesforce/apex/AAREG_MyApplicationsController.getUsersApplications';
import getDecisionPDF from '@salesforce/apex/AAREG_MyApplicationsController.getDecisionPDF';
import getDecisionPDFs from '@salesforce/apex/AAREG_MyApplicationsController.getDecisionPDFs';
import getApplicationCopyUrls from '@salesforce/apex/AAREG_MyApplicationsController.getApplicationCopyUrls';
import isCustomerLetterCopiesEnabled from '@salesforce/apex/AAREG_MyApplicationsController.isCustomerLetterCopiesEnabled';
import {
    applyApplicationCopies,
    buildDecisionUrl,
    resolveDecisionAvailability,
    updateApplicationsWithDecisionState
} from './aareg_myApplicationsUtils';

const COLUMNS = [
    { label: 'Søknadsnummer', fieldName: 'Name', type: 'text', hideDefaultActions: true },
    { label: 'Dato innlevert', fieldName: 'ApplicationSubmittedDate__c', type: 'date', hideDefaultActions: true },
    { label: 'Forventet svar', fieldName: 'ApplicationDeadlineForReply__c', type: 'date', hideDefaultActions: true },
    { label: 'Vedtaksdato', fieldName: 'DecisionDate__c', type: 'date', hideDefaultActions: true },
    { label: 'Status', fieldName: 'Status__c', type: 'text', hideDefaultActions: true },
    {
        type: 'button',
        fixedWidth: 150,
        typeAttributes: {
            label: 'Se søknad',
            title: 'Se søknad',
            name: 'Søknad',
            variant: 'Brand Outline',
            disabled: { fieldName: 'disableApplication' }
        }
    },
    {
        type: 'button',
        fixedWidth: 190,
        typeAttributes: {
            label: 'Last ned søknad',
            title: 'Last ned søknad',
            name: 'Kopi',
            variant: 'Brand Outline',
            disabled: { fieldName: 'disableCopy' },
            iconName: 'utility:download',
            iconPosition: 'right',
            iconAlternativeText: 'Last ned'
        }
    },
    {
        type: 'button',
        fixedWidth: 190,
        typeAttributes: {
            label: 'Last ned vedtak',
            title: 'Last ned vedtak',
            name: 'Last ned',
            variant: 'Brand',
            disabled: { fieldName: 'disableButton' },
            iconName: 'utility:download',
            iconPosition: 'right',
            iconAlternativeText: 'Last ned'
        }
    }
];
const APPLICATION_COPY_ACTION = 'Kopi';

export default class Aareg_myApplications extends NavigationMixin(LightningElement) {
    initialApplications;
    @track applications;
    customerLetterCopiesEnabled = false;
    applicationCopyLookupGeneration = 0;
    currentUser = Id;
    navLogoUrl = navLogo;
    selectedStatusFilter = 'ALL';
    statusFilterOptions = [{ label: 'Alle statuser', value: 'ALL' }];
    breadcrumbs = [
        {
            label: 'Min side',
            href: ''
        },
        {
            label: 'Mine søknader',
            href: 'mine-soknader'
        }
    ];

    get isMobile() {
        return window.screen.width < 576;
    }

    get hasApplications() {
        return Array.isArray(this.applications) && this.applications.length > 0;
    }

    get columns() {
        return this.customerLetterCopiesEnabled
            ? COLUMNS
            : COLUMNS.filter((column) => column.typeAttributes?.name !== APPLICATION_COPY_ACTION);
    }

    get filteredApplications() {
        if (!Array.isArray(this.applications)) {
            return [];
        }
        if (this.selectedStatusFilter === 'ALL') {
            return this.applications;
        }
        return this.applications.filter((row) => row.Status__c === this.selectedStatusFilter);
    }

    get showNoFilteredResults() {
        return this.hasApplications && this.filteredApplications.length === 0;
    }

    connectedCallback() {
        this.loadCustomerLetterCopyFeatureFlag();
    }

    async loadCustomerLetterCopyFeatureFlag() {
        try {
            this.customerLetterCopiesEnabled = (await isCustomerLetterCopiesEnabled()) === true;
        } catch (error) {
            this.customerLetterCopiesEnabled = false;
            console.error(error);
        }
    }

    @wire(getUsersApplications, { userId: '$currentUser' })
    wiredGetUsersApplications(result) {
        if (result.data && result.data.length > 0) {
            this.initialApplications = result.data;
            const rows = JSON.parse(JSON.stringify(this.initialApplications));
            this.applications = rows.map((application) => ({
                ...application,
                decisionUrl: null,
                disableButton: true,
                copyUrl: null,
                disableCopy: true,
                disableApplication: ![
                    'Venter på svar',
                    'Utkast',
                    'Innvilget',
                    'Delvis innvilget',
                    'Avslag',
                    'Under behandling',
                    'Ny',
                    'Henlagt'
                ].includes(application.Status__c)
            }));
            this.updateStatusFilterOptions(rows);
            this.resolveDecisionStateOnLoad(rows);
            this.resolveApplicationCopiesOnLoad(rows);
        } else if (result.error) {
            console.error(result.error);
        }
    }

    async resolveDecisionStateOnLoad(rows) {
        const resolved = await resolveDecisionAvailability(rows, getDecisionPDFs);
        const resolvedById = new Map(resolved.map((row) => [row.Id, row.decisionUrl]));

        this.applications = (this.applications || []).map((application) => {
            if (application.Status__c !== 'Avslag') {
                return application;
            }

            const url = application.decisionUrl || resolvedById.get(application.Id) || null;
            return {
                ...application,
                decisionUrl: url,
                disableButton: !url
            };
        });
    }

    async resolveApplicationCopiesOnLoad(rows) {
        const lookupGeneration = ++this.applicationCopyLookupGeneration;
        const resolved = await applyApplicationCopies(rows, getApplicationCopyUrls);
        if (lookupGeneration !== this.applicationCopyLookupGeneration) {
            return;
        }
        const copyUrlById = new Map(resolved.map((row) => [row.Id, row.copyUrl]));

        this.applications = (this.applications || []).map((application) => {
            const url = copyUrlById.get(application.Id) || null;
            return { ...application, copyUrl: url, disableCopy: !url };
        });
    }

    updateStatusFilterOptions(rows) {
        const uniqueStatuses = [
            ...new Set(
                (rows || [])
                    .map((row) => row.Status__c)
                    .filter((status) => typeof status === 'string' && status.trim().length > 0)
            )
        ].sort();

        this.statusFilterOptions = [
            { label: 'Alle statuser', value: 'ALL' },
            ...uniqueStatuses.map((status) => ({ label: status, value: status }))
        ];

        const selectedExists = this.statusFilterOptions.some((opt) => opt.value === this.selectedStatusFilter);
        if (!selectedExists) {
            this.selectedStatusFilter = 'ALL';
        }
    }

    handleStatusFilterChange(event) {
        this.selectedStatusFilter = event.detail.value;
    }

    handleRowAction(event) {
        if (event.detail.action.name === 'Søknad') {
            this.viewApplication(event);
        } else if (event.detail.action.name === 'Last ned') {
            this.downloadDecision(event);
        } else if (event.detail.action.name === 'Kopi' && event.detail.row.copyUrl) {
            this.navigateToDecisionPdf(event.detail.row.copyUrl);
        }
    }

    viewApplication(event) {
        const row = event.detail.row;
        let applicationType = 'view';
        let isDraft = false;
        if (row.Status__c === 'Venter på svar' || row.Status__c === 'Utkast') {
            if (row.Status__c === 'Utkast') {
                isDraft = true;
            }
            applicationType = 'edit';
        }
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: row.Id,
                actionName: 'view'
            },
            state: {
                c__applicationType: applicationType,
                c__isDraft: isDraft
            }
        });
    }

    downloadDecision(event) {
        const row = event.detail.row;
        const applicationId = row.Id;

        if (row.decisionUrl) {
            this.navigateToDecisionPdf(row.decisionUrl);
            return;
        }

        getDecisionPDF({ applicationId })
            .then((url) => {
                if (url) {
                    this.updateDecisionState(applicationId, url);
                    this.navigateToDecisionPdf(url);
                } else {
                    this.updateDecisionState(applicationId, null);
                    console.error('No PDF found for the given Application Decision.');
                }
            })
            .catch((error) => {
                this.updateDecisionState(applicationId, null);
                console.error('Error retrieving the PDF:', error);
            });
    }

    updateDecisionState(applicationId, url) {
        this.applications = updateApplicationsWithDecisionState(this.applications, applicationId, url);
    }

    navigateToDecisionPdf(urlPath) {
        const fullUrl = buildDecisionUrl(window.location.origin, urlPath);
        this[NavigationMixin.Navigate]({
            type: 'standard__webPage',
            attributes: {
                url: fullUrl
            }
        });
    }

    navigateToNyMelding(event) {
        event.preventDefault();
        this[NavigationMixin.Navigate]({
            type: 'comm__namedPage',
            attributes: {
                name: 'Mine_Meldinger__c'
            }
        });
    }
}
