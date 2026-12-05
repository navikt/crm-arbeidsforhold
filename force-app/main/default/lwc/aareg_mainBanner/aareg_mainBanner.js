import { LightningElement, api, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import { getPortalEnabled } from 'c/aaregPortalFlag';
import { loadAkselStyles } from 'c/aaregAkselStyles';

/**
 * Page title for the legacy Aa-registeret pages. With the new entry portal on, the title is a page heading placed
 * under the portal trail, like the new pages. Otherwise, and when the portal cannot be read, the blue banner is kept.
 */
export default class Aareg_mainBanner extends LightningElement {
    @api title;

    portalEnabled = false;
    resolved = false;
    pageUrl;
    pageReferenceKey;
    requestVersion = 0;

    connectedCallback() {
        this.pageUrl = window.location.href;
        this.pageReferenceKey = undefined;
        this.loadPortal();
    }

    disconnectedCallback() {
        this.requestVersion++;
    }

    @wire(CurrentPageReference)
    setPageReference(pageReference) {
        if (!pageReference || !this.isConnected) {
            return;
        }
        const key = JSON.stringify(pageReference);
        const changed = this.pageReferenceKey !== undefined && this.pageReferenceKey !== key;
        this.pageReferenceKey = key;
        if (changed || this.pageUrl !== window.location.href) {
            this.pageUrl = window.location.href;
            this.loadPortal();
        }
    }

    async loadPortal() {
        const requestVersion = ++this.requestVersion;
        this.resolved = false;
        let enabled;
        try {
            enabled = await getPortalEnabled(this.pageReferenceKey);
        } catch (error) {
            enabled = false;
        }
        if (requestVersion !== this.requestVersion || !this.isConnected) {
            return;
        }
        if (this.pageUrl !== window.location.href) {
            this.pageUrl = window.location.href;
            this.loadPortal();
            return;
        }
        this.portalEnabled = enabled;
        if (enabled) {
            loadAkselStyles(this);
        }
        this.resolved = true;
    }

    get wrapperClass() {
        if (!this.resolved) {
            return 'pending';
        }
        return this.portalEnabled ? 'page-title' : 'mainbanner';
    }

    get titleClass() {
        return this.portalEnabled ? 'aksel-heading aksel-heading--xlarge page-title-text' : 'mainbanner-title';
    }
}
