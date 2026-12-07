import { LightningElement, api } from 'lwc';
import getCaseView from '@salesforce/apex/AAREG_P360CaseViewController.getCaseView';
import downloadFile from '@salesforce/apex/AAREG_P360CaseViewController.downloadFile';

const ACCESS_DENIED = 'Du har ikkje tilgang til P360-saka.';

function errorMessage(error) {
    return error?.body?.message || 'Kunne ikkje vise P360-saka. Prøv igjen seinare.';
}

function base64ToBlob(base64Data) {
    const bytes = atob(base64Data);
    const buffer = new Uint8Array(bytes.length);
    for (let index = 0; index < bytes.length; index++) {
        buffer[index] = bytes.charCodeAt(index);
    }
    return new Blob([buffer], { type: 'application/octet-stream' });
}

export default class AaregP360CaseView extends LightningElement {
    _recordId;
    view;
    error;
    downloadError;
    loading = true;
    downloading = false;
    loadSequence = 0;
    downloadSequence = 0;

    @api
    get recordId() {
        return this._recordId;
    }

    set recordId(value) {
        if (value !== this._recordId) {
            this._recordId = value;
            if (this.isConnected) {
                this.load();
            }
        }
    }

    connectedCallback() {
        this.load();
    }

    async load() {
        const sequence = ++this.loadSequence;
        this.downloadSequence++;
        const recordId = this.recordId;
        this.loading = true;
        this.error = undefined;
        this.downloadError = undefined;
        this.downloading = false;
        this.view = undefined;
        if (!recordId) {
            this.loading = false;
            return;
        }
        try {
            const view = await getCaseView({ recordId });
            if (sequence === this.loadSequence && recordId === this.recordId) {
                this.view = view;
            }
        } catch (error) {
            if (sequence === this.loadSequence && recordId === this.recordId) {
                this.error = errorMessage(error);
            }
        } finally {
            if (sequence === this.loadSequence && recordId === this.recordId) {
                this.loading = false;
            }
        }
    }

    handleRefresh() {
        this.load();
    }

    async handleDownload(event) {
        if (this.downloading) {
            return;
        }
        const { documentNumber, recno } = event.currentTarget.dataset;
        const recordId = this.recordId;
        const loadSequence = this.loadSequence;
        const downloadSequence = ++this.downloadSequence;
        const isCurrentDownload = () =>
            recordId === this.recordId &&
            loadSequence === this.loadSequence &&
            downloadSequence === this.downloadSequence;
        this.downloadError = undefined;
        this.downloading = true;
        try {
            const file = await downloadFile({ recordId, documentNumber, fileRecno: recno });
            if (!isCurrentDownload()) {
                return;
            }
            if (file.errorMessage) {
                this.downloadError = file.errorMessage;
                return;
            }
            const url = URL.createObjectURL(base64ToBlob(file.base64Data));
            const link = document.createElement('a');
            link.href = url;
            link.download = file.fileName;
            link.click();
            URL.revokeObjectURL(url);
        } catch (error) {
            if (isCurrentDownload()) {
                this.downloadError = errorMessage(error);
            }
        } finally {
            if (isCurrentDownload()) {
                this.downloading = false;
            }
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
                isDownloading: this.downloading
            }))
        }));
    }

    get jobs() {
        return (this.view?.jobs || []).map((job) => ({ ...job, key: job.name }));
    }
}
