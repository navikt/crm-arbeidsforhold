import { LightningElement, api } from 'lwc';
import getCaseView from '@salesforce/apex/AAREG_P360CaseViewController.getCaseView';
import downloadFile from '@salesforce/apex/AAREG_P360CaseViewController.downloadFile';

const ACCESS_DENIED = 'Du har ikkje tilgang til P360-saka.';

function errorMessage(error) {
    return error?.body?.message || 'Kunne ikkje vise P360-saka. Prøv igjen seinare.';
}

function base64ToBlob(base64Data, contentType) {
    const bytes = atob(base64Data);
    const buffer = new Uint8Array(bytes.length);
    for (let index = 0; index < bytes.length; index++) {
        buffer[index] = bytes.charCodeAt(index);
    }
    return new Blob([buffer], { type: contentType });
}

export default class AaregP360CaseView extends LightningElement {
    @api recordId;
    view;
    error;
    downloadError;
    loading = true;
    downloading;

    connectedCallback() {
        this.load();
    }

    async load() {
        this.loading = true;
        this.error = undefined;
        try {
            this.view = await getCaseView({ recordId: this.recordId });
        } catch (error) {
            this.view = undefined;
            this.error = errorMessage(error);
        } finally {
            this.loading = false;
        }
    }

    handleRefresh() {
        this.load();
    }

    async handleDownload(event) {
        const { documentNumber, recno } = event.currentTarget.dataset;
        this.downloadError = undefined;
        this.downloading = recno;
        try {
            const file = await downloadFile({ recordId: this.recordId, documentNumber, fileRecno: recno });
            if (file.errorMessage) {
                this.downloadError = file.errorMessage;
                return;
            }
            const url = URL.createObjectURL(base64ToBlob(file.base64Data, file.contentType));
            const link = document.createElement('a');
            link.href = url;
            link.download = file.fileName;
            link.click();
            URL.revokeObjectURL(url);
        } catch (error) {
            this.downloadError = errorMessage(error);
        } finally {
            this.downloading = undefined;
        }
    }

    get accessDenied() {
        return this.error === ACCESS_DENIED;
    }

    get failed() {
        return Boolean(this.error) && !this.accessDenied;
    }

    get isFallback() {
        return this.view?.source === 'SALESFORCE';
    }

    get hasDocuments() {
        return this.documents.length > 0;
    }

    get hasJobs() {
        return (this.view?.jobs || []).length > 0;
    }

    get documents() {
        const canDownload = this.view?.canDownload === true;
        return (this.view?.documents || []).map((item) => ({
            ...item,
            key: item.documentNumber,
            contactsText: (item.contacts || []).join(', '),
            originClass: item.createdBySalesforce ? 'slds-badge' : 'slds-badge slds-theme_warning',
            files: (item.files || []).map((file) => ({
                ...file,
                key: `${item.documentNumber}-${file.recno}`,
                versionText: file.version ? `v${file.version}` : '',
                canDownload,
                downloadLabel: `Last ned ${file.title || 'fil'}`,
                isDownloading: this.downloading === file.recno
            }))
        }));
    }

    get jobs() {
        return (this.view?.jobs || []).map((job) => ({ ...job, key: job.name }));
    }
}
