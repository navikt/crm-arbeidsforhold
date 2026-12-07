import { LightningElement, track, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import Id from '@salesforce/user/Id';
import getUsersAgreements from '@salesforce/apex/AAREG_MyAgreementsController.getUsersAgreements';
import endAgreement from '@salesforce/apex/AAREG_MyAgreementsController.endAgreement';
import getDecisionPDF from '@salesforce/apex/AAREG_MyAgreementsController.getDecisionPDF';
import getAgreementLetterUrls from '@salesforce/apex/AAREG_MyAgreementsController.getAgreementLetterUrls';
import isCustomerLetterCopiesEnabled from '@salesforce/apex/AAREG_MyAgreementsController.isCustomerLetterCopiesEnabled';

import { refreshApex } from '@salesforce/apex';

const COLUMNS = [
    { label: 'Avtalenummer', fieldName: 'avtaleNummer', type: 'text', hideDefaultActions: true },
    { label: 'Avtale dato', fieldName: 'avtaleDato', type: 'date', hideDefaultActions: true },
    { label: 'Status', fieldName: 'status', type: 'text', hideDefaultActions: true },
    {
        type: 'button',
        fixedWidth: 200,
        typeAttributes: {
            label: 'Last ned vedtak',
            title: 'Last ned vedtak',
            name: 'LastNedVedtak',
            variant: 'brand',
            iconName: 'utility:download',
            iconPosition: 'right',
            iconAlternativeText: 'Last ned',
            disabled: { fieldName: 'disableDownloadDecision' }
        }
    },
    {
        type: 'button',
        fixedWidth: 190,
        typeAttributes: {
            label: 'Last ned avtale',
            title: 'Last ned avtale',
            name: 'LastNedAvtale',
            variant: 'brand-outline',
            iconName: 'utility:download',
            iconPosition: 'right',
            iconAlternativeText: 'Last ned',
            disabled: { fieldName: 'disableAgreementCopy' }
        }
    },
    {
        type: 'button',
        fixedWidth: 210,
        typeAttributes: {
            label: 'Last ned avslutning',
            title: 'Last ned avslutning',
            name: 'LastNedAvslutning',
            variant: 'brand-outline',
            iconName: 'utility:download',
            iconPosition: 'right',
            iconAlternativeText: 'Last ned',
            disabled: { fieldName: 'disableTerminationCopy' }
        }
    },
    {
        type: 'button',
        fixedWidth: 180,
        typeAttributes: {
            label: 'Avslutt avtale',
            title: 'Avslutt avtale',
            name: 'AvsluttAvtale',
            variant: 'brand-outline',
            iconName: 'utility:close',
            iconAlternativeText: 'Avslutt avtale',
            iconPosition: 'right',
            disabled: { fieldName: 'disableEndAgreement' }
        }
    },
    {
        type: 'button',
        fixedWidth: 300,
        typeAttributes: {
            label: 'Kontaktpersoner',
            title: 'Kontaktpersoner',
            name: 'Kontaktpersoner',
            variant: 'brand-outline',
            iconName: 'utility:edit',
            iconAlternativeText: 'Rediger',
            iconPosition: 'right',
            disabled: { fieldName: 'disableEndAgreement' }
        }
    }
];
const CUSTOMER_COPY_ACTIONS = new Set(['LastNedAvtale', 'LastNedAvslutning']);

async function loadLetterUrls(rows) {
    const agreementIds = rows.map((row) => row.avtaleId).filter(Boolean);
    if (agreementIds.length === 0) {
        return new Map();
    }
    try {
        const letters = (await getAgreementLetterUrls({ agreementIds })) || [];
        return new Map(letters.map((letter) => [letter.agreementId, letter]));
    } catch (err) {
        return new Map();
    }
}

export default class Aareg_myAgreements extends NavigationMixin(LightningElement) {
    @track agreements;
    customerLetterCopiesEnabled = false;
    agreementLoadSequence = 0;
    currentUser = Id;
    error;
    selectedStatusFilter = 'ALL';
    statusFilterOptions = [{ label: 'Alle statuser', value: 'ALL' }];
    wiredResult; // holder hele wire-resultatet for refreshApex
    selectedAgreement = {}; // raden modalene jobber mot
    siteURL = '';

    breadcrumbs = [
        { label: 'Min side', href: '' },
        { label: 'Mine avtaler', href: 'mine-avtaler' },
        { label: 'Kontaktpersoner', href: 'kontaktpersoner' }
    ];

    get isMobile() {
        return window.screen.width < 576;
    }

    get hasAgreements() {
        return Array.isArray(this.agreements) && this.agreements.length > 0;
    }

    get columns() {
        return this.customerLetterCopiesEnabled
            ? COLUMNS
            : COLUMNS.filter((column) => !CUSTOMER_COPY_ACTIONS.has(column.typeAttributes?.name));
    }

    get filteredAgreements() {
        if (!Array.isArray(this.agreements)) {
            return [];
        }
        if (this.selectedStatusFilter === 'ALL') {
            return this.agreements;
        }
        return this.agreements.filter((row) => row.status === this.selectedStatusFilter);
    }

    get hasFilteredAgreements() {
        return this.filteredAgreements.length > 0;
    }

    get showNoFilteredResults() {
        return this.hasAgreements && !this.hasFilteredAgreements;
    }

    connectedCallback() {
        console.log('parent host tabindex:', this.template.host?.tabIndex);
        this.removeHostTabindex();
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

    renderedCallback() {
        console.log('parent renderedCallback');
        this.removeHostTabindex();
    }

    removeHostTabindex() {
        const host = this.template.host;
        if (host?.getAttribute('tabindex') === '-1') {
            host.removeAttribute('tabindex');
        }
    }

    @wire(getUsersAgreements, { userId: '$currentUser' })
    agreementList(result) {
        this.wiredResult = result;
        if (result.data) {
            this.processAgreements(result.data);
            this.error = undefined;
        } else if (result.error) {
            console.error(result.error);
            this.error = result.error;
            this.agreements = undefined;
        }
    }

    async processAgreements(data) {
        const loadSequence = ++this.agreementLoadSequence;
        const rows = data || [];

        this.updateStatusFilterOptions(rows);

        this.agreements = rows.map((row) => ({
            ...row,
            disableEndAgreement: (row.status ?? '').trim() === 'Avsluttet',
            disableDownloadDecision: true,
            disableAgreementCopy: true,
            disableTerminationCopy: true
        }));

        const lettersById = await loadLetterUrls(rows);
        if (loadSequence !== this.agreementLoadSequence) {
            return;
        }

        const agreementsWithPdfStatus = await Promise.all(
            rows.map(async (row) => {
                const normalizedStatus = (row.status ?? '').trim();
                let hasPdf = false;
                try {
                    const pdfUrl = await getDecisionPDF({ agreementId: row.avtaleId });
                    hasPdf = !!pdfUrl;
                } catch (err) {
                    // Ingen PDF funnet, hold hasPdf som false
                    hasPdf = false;
                }
                const letters = lettersById.get(row.avtaleId) || {};
                return {
                    ...row,
                    agreementUrl: letters.agreementUrl || null,
                    terminationUrl: letters.terminationUrl || null,
                    disableEndAgreement: normalizedStatus === 'Avsluttet',
                    disableDownloadDecision: !hasPdf || normalizedStatus === 'Avsluttet',
                    disableAgreementCopy: !letters.agreementUrl,
                    disableTerminationCopy: !letters.terminationUrl
                };
            })
        );
        if (loadSequence === this.agreementLoadSequence) {
            this.agreements = agreementsWithPdfStatus;
        }
    }

    updateStatusFilterOptions(rows) {
        const uniqueStatuses = [
            ...new Set(
                (rows || [])
                    .map((row) => row.status)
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

    /* ----------------- Row actions ----------------- */
    handleRowAction(event) {
        this.selectedAgreement = event.detail.row;

        if (event.detail.action.name === 'LastNedVedtak') {
            this.downloadDecision(event);
        } else if (event.detail.action.name === 'LastNedAvtale') {
            this.navigateToFile(event.detail.row?.agreementUrl);
        } else if (event.detail.action.name === 'LastNedAvslutning') {
            this.navigateToFile(event.detail.row?.terminationUrl);
        } else if (event.detail.action.name === 'AvsluttAvtale') {
            this.openEndAgreementModal();
        } else if (event.detail.action.name === 'Kontaktpersoner') {
            this.navigateToContactPersons(event.detail.row);
        }
    }

    /* ----------------- Modal helpers ----------------- */
    openEndAgreementModal() {
        this.template.querySelector('c-aareg_modal.end-agreement-modal')?.toggle();
    }

    closeEndAgreementModal() {
        this.template.querySelector('c-aareg_modal.end-agreement-modal')?.toggle();
    }

    /* Avslutt avtale */
    async handleConfirmEndAgreement() {
        if (!this.selectedAgreement || !this.selectedAgreement.avtaleId) {
            console.error('Mangler valgt avtale ved avslutting av avtale.', this.selectedAgreement);
            return;
        }

        try {
            await endAgreement({ agreementId: this.selectedAgreement.avtaleId });
            await refreshApex(this.wiredResult);
            this.closeEndAgreementModal();
        } catch (err) {
            console.error('Kunne ikke avslutte avtale:', err);
        }
    }

    navigateToContactPersons(row) {
        this[NavigationMixin.Navigate]({
            type: 'comm__namedPage',
            attributes: {
                name: 'mine_kontaktpersoner__c'
            },
            state: {
                c__agreementId: row?.avtaleId,
                c__agreementNumber: row?.avtaleNummer
            }
        });
    }

    navigateToFile(urlPath) {
        if (!urlPath) {
            return;
        }
        const siteOrigin = window.location.origin;
        const prefix = siteOrigin === 'https://navdialog--sit2.sandbox.my.site.com' ? '/aaregisteret' : '';
        this[NavigationMixin.Navigate]({
            type: 'standard__webPage',
            attributes: { url: siteOrigin + prefix + urlPath }
        });
    }

    /* ----------------- Last ned vedtak (PDF) ----------------- */
    downloadDecision(event) {
        const row = event.detail.row;
        const agreementId = row?.avtaleId;

        if (!agreementId) {
            console.error('Mangler avtaleId i valgt rad ved nedlasting av vedtak.', row);
            return;
        }

        getDecisionPDF({ agreementId })
            .then((url) => {
                let fullUrl = '';
                if (url) {
                    // Prepend the domain to the URL
                    const siteOrigin = window.location.origin;
                    if (siteOrigin === 'https://navdialog--sit2.sandbox.my.site.com') {
                        fullUrl = siteOrigin + '/aaregisteret' + url;
                    } else {
                        fullUrl = siteOrigin + url;
                    }

                    // Use NavigationMixin to navigate to the URL
                    this[NavigationMixin.Navigate]({
                        type: 'standard__webPage',
                        attributes: {
                            url: fullUrl
                        }
                    });
                } else {
                    console.error('No PDF found for the given Application Decision.');
                }
            })
            .catch((error) => {
                console.error('Error retrieving the PDF:', error);
            });
    }
}
