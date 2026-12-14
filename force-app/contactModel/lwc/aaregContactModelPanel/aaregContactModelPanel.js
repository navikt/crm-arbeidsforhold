import { LightningElement, api } from 'lwc';
import getPanel from '@salesforce/apex/AAREG_ContactModelPanelController.getPanel';
import getDirectContactLinks from '@salesforce/apex/AAREG_ContactModelPanelController.getDirectContactLinks';

export default class AaregContactModelPanel extends LightningElement {
    @api directLinksOnly = false;
    currentRecordId;
    requestSequence = 0;
    panel;
    error;
    loading = false;

    @api
    get recordId() {
        return this.currentRecordId;
    }

    set recordId(value) {
        if (value !== this.currentRecordId) {
            this.currentRecordId = value;
            if (this.isConnected) {
                this.loadPanel();
            }
        }
    }

    connectedCallback() {
        this.loadPanel();
    }

    disconnectedCallback() {
        this.requestSequence += 1;
    }

    async loadPanel() {
        const request = ++this.requestSequence;
        this.panel = undefined;
        this.error = undefined;
        this.loading = Boolean(this.currentRecordId);
        if (!this.currentRecordId) {
            return;
        }
        try {
            const panel = this.directLinksOnly
                ? await getDirectContactLinks({ contactId: this.currentRecordId })
                : await getPanel({ recordId: this.currentRecordId });
            if (request === this.requestSequence) {
                this.panel = panel;
            }
        } catch (error) {
            if (request === this.requestSequence) {
                this.error = error?.body?.message ?? 'Kunne ikkje hente kontaktmodellen.';
            }
        } finally {
            if (request === this.requestSequence) {
                this.loading = false;
            }
        }
    }

    get title() {
        return this.directLinksOnly ? 'Søknader og førespurnader' : 'Kontaktmodell';
    }

    get sections() {
        return (this.panel?.sections ?? []).map((section) => ({
            ...section,
            hasRows: section.rows.length > 0,
            headingId: `cm-panel-${section.key}`
        }));
    }
}
